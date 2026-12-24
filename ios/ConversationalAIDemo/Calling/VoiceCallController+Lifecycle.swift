// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import AVFoundation
import BytePlusRTC
import Foundation
import UIKit

/** Coordinates call preparation, foreground recovery, and cleanup. */
extension VoiceCallController {
    // MARK: - Call Startup

    /**
     Prepares credentials, joins RTC, and starts the requested voice agent.
     */
    func prepare(_ request: VoiceCallRequest) {
        guard cleanup == nil, room == nil, operation == nil, agentReplacement == nil,
            [.idle, .ended, .failed].contains(phase)
        else {
            return
        }
        self.request = request
        terminalError = nil
        isMuted = false
        resetCallLimit()
        hasReachedCallLimit = false
        canToggleSubtitles = request.settings.supportsSubtitles
        subtitlesEnabled = request.settings.subtitlesEnabled
        subtitleLines = []
        subtitleTurns = []
        previousAgentSubtitleLines = []
        preparedAgentConfiguration = nil
        agentVideoInputEnabled = false
        agentJoined = false
        retiredAgentUserIDs = []
        remoteAudioStreamIDs = []
        retiredAudioStreamIDs = []
        isStartingAgent = false
        isUpdatingAgent = false
        agentSubtitleUsesDeltas = false
        agentSubtitleUsesAudioAlignment = false
        subtitlePlaybackPositions = [:]
        interruptedRoundIDs = []
        conversationRoundID = nil
        hasConversationState = false
        pendingInterrupt = nil
        remoteVideoStreamID = nil
        avatarVideoEnabled = true
        avatarVideoUserID = resolvedAvatarVideoUserID(for: request.settings.avatarRole)
        cameraEnabled = false
        cameraCaptureRequested = false
        screenShareEnabled = false
        screenShareRequested = false
        screenCaptureStarted = false
        screenShareStopping = false
        clearScreenBroadcastRequest()
        screenShareStopTimeout?.cancel()
        screenShareStopTimeout = nil
        requestedVideoSource = nil
        publishedVideoSource = nil
        cameraStartTask?.cancel()
        cameraStartTask = nil
        videoSelectionID = UUID()
        phase = .connecting
        print("[INFO] [VoiceCall] Call preparation started.")
        operation = Task {
            do {
                let configuration = try await agentService.prepare(settings: request.settings)
                try Task.checkCancellation()
                preparedAgentConfiguration = configuration
                // Use the requested mode; the packet's "mode" field is a
                // different value.
                let subtitleConfig = configuration.configuration["SubtitleConfig"] as? [String: Any]
                agentSubtitleUsesDeltas = (subtitleConfig?["SubtitleMode"] as? Int) == 1
                agentSubtitleUsesAudioAlignment = (subtitleConfig?["SubtitleMode"] as? Int) == 2
                guard await MicrophonePermission.request() else {
                    throw CallError(message: "Microphone access is required. Enable it in iOS Settings.")
                }
                try Task.checkCancellation()
                let routing = VoiceCallBackendConfiguration.Routing(mode: request.settings.mode)
                let credentials = try await credentialsProvider.credentials(
                    roomID: routing.roomIDPrefix + UUID().uuidString,
                    mode: request.settings.mode
                )
                try Task.checkCancellation()
                let identity = credentials.identity
                guard identity.routing == routing else {
                    throw CallError(message: "RTC credentials do not match the requested call environment.")
                }
                let task = VoiceAgentTask(identity: identity, mode: request.settings.mode)
                self.identity = identity
                agentTask = task
                try microphoneDevices.reserveForCall(id: task.taskID, microphone: request.settings.microphone) { [weak self] notice in
                    guard let self, self.microphoneSessionID == task.taskID,
                        [.connecting, .ready, .listening, .speaking].contains(self.phase)
                    else {
                        return
                    }
                    if let notice { self.reportRecoverableError(notice) }
                }
                microphoneSessionID = task.taskID
                try joinRTC(identity: identity, token: credentials.token, settings: request.settings)
                try await microphoneDevices.applyForCall(id: task.taskID)
                try Task.checkCancellation()
                guard phase != .ending else {
                    return
                }
                guard let room, room.publishStreamAudio(!isMuted) == 0 else {
                    throw CallError(message: "RTC could not publish the selected microphone.")
                }
                agentStartAttempted = true
                try await startAgent(
                    task: task,
                    configuration: configuration.withVideoInputEnabled(false)
                )
                guard phase != .ending else {
                    return
                }
                waitForAgentJoin(task)
            } catch {
                guard phase != .ending, !Task.isCancelled else {
                    return
                }
                finish(error: error.localizedDescription)
            }
        }
    }

    // MARK: - In-Call Settings

    /** Applies confirmed settings; agent changes end the call just like a hangup. */
    func stageSettings(_ updatedRequest: VoiceCallRequest) {
        guard settingsRestartID == nil,
            [.connecting, .ready, .listening, .speaking].contains(phase),
            let request
        else {
            return
        }
        let settings = updatedRequest.settings
        var previousSettings = request.settings
        if previousSettings.selectedCharacterID == nil { previousSettings.selectedCharacterID = request.profile.id }
        if settings.requiresCallRestart(comparedTo: previousSettings) {
            logCallDiagnostic(
                "settings_restart_requested",
                data: [
                    "ttsChanged": settings.voiceType != previousSettings.voiceType,
                    "llmChanged": settings.llmModel != previousSettings.llmModel,
                    "mcpChanged": settings.mcpItems != previousSettings.mcpItems,
                    "interruptModeChanged": settings.voiceInterruption != previousSettings.voiceInterruption,
                ]
            )
            finish()
            // Only the sheet dismissal may launch a new call after this hangup.
            settingsRestartID = UUID()
            return
        }
        if settings.noiseReduction != request.settings.noiseReduction,
            let result = engine?.setAnsMode(settings.noiseReduction ? .high : .disable), result != 0
        {
            reportRecoverableError("Could not change noise reduction (\(result)).")
        }
        canToggleSubtitles = settings.supportsSubtitles
        subtitlesEnabled = settings.subtitlesEnabled
        if let id = microphoneSessionID,
            settings.microphone != request.settings.microphone || microphoneSelection != nil
        {
            // Do not record a requested input as applied until iOS confirms its route.
            var appliedSettings = settings
            appliedSettings.microphone = request.settings.microphone
            self.request = VoiceCallRequest(profile: updatedRequest.profile, settings: appliedSettings)
            selectMicrophone(settings.microphone, id: id)
        } else {
            self.request = updatedRequest
        }
    }

    /** Serializes route changes so cancelled selections cannot overwrite newer settings. */
    private func selectMicrophone(_ microphone: AppSettings.Microphone, id: String) {
        let previousSelection = microphoneSelection
        previousSelection?.cancel()
        let selectionID = UUID()
        microphoneSelectionID = selectionID
        microphoneSelection = Task { @MainActor [weak self] in
            await previousSelection?.value
            guard let self else {
                return
            }
            defer {
                MainQueueCompatibility.run {
                    if self.microphoneSelectionID == selectionID { self.microphoneSelection = nil }
                }
            }
            guard !Task.isCancelled, self.microphoneSessionID == id else {
                return
            }
            do {
                try await self.microphoneDevices.selectForCall(microphone, id: id)
                guard self.microphoneSessionID == id, let request = self.request else {
                    return
                }
                // A queued selection waits for this task; preserve any route that already succeeded.
                var appliedSettings = request.settings
                appliedSettings.microphone = microphone
                self.request = VoiceCallRequest(profile: request.profile, settings: appliedSettings)
            } catch is CancellationError {
                // A newer selection or hangup owns microphone routing now.
            } catch {
                guard !Task.isCancelled, self.microphoneSessionID == id else {
                    return
                }
                self.reportRecoverableError(error.localizedDescription)
            }
        }
    }

    /** Launches a normal new call once settings close and the old call has fully ended. */
    func resumeAfterSettings(_ updatedRequest: VoiceCallRequest) async {
        guard let restartID = settingsRestartID else {
            return
        }
        await cleanup?.value
        guard settingsRestartID == restartID, phase == .ended,
            terminalError == nil, updatedRequest.settings.isValid
        else {
            return
        }
        settingsRestartID = nil
        prepare(updatedRequest)
    }

    // MARK: - Call Cleanup

    /** Ends media and agent activity while preserving any terminal error. */
    func finish(error: String? = nil) {
        // A subsequent hangup also cancels a new call queued by the settings sheet.
        settingsRestartID = nil
        resetCallLimit()
        guard cleanup == nil, phase != .ending, phase != .ended else {
            return
        }
        logCallDiagnostic(
            "call_finishing",
            data: [
                "reason": error == nil ? (hasReachedCallLimit ? "call_limit" : "requested") : "failure",
                "error": error ?? "",
            ]
        )
        beginCleanupBackgroundTask()
        // Silence incoming audio before waiting for agent stop or room leave.
        if let result = engine?.setPlaybackVolume(0), result != 0 {
            print("[WARN] [VoiceCall] Could not mute remote audio during hangup (\(result)).")
        }
        _ = room?.subscribeAllStreamsAudio(false)
        if let error {
            print("[ERROR] [VoiceCall] Call failed in phase \(phase).")
            terminalError = error
        }
        phase = .ending
        isUpdatingAgent = false
        clearConversation()
        let endingMicrophoneSessionID = microphoneSessionID
        if let id = endingMicrophoneSessionID { microphoneDevices.suspendCall(id: id) }
        let pendingMicrophoneSelection = microphoneSelection
        pendingMicrophoneSelection?.cancel()
        microphoneSelection = nil
        microphoneSelectionID = UUID()
        microphoneSessionID = nil
        // Detach first so SwiftUI cannot reattach the stream during cleanup.
        attachRemoteVideoView(nil)
        if let streamID = remoteVideoStreamID {
            _ = room?.subscribeStreamVideo(streamID, subscribe: false)
        }
        remoteVideoStreamID = nil
        readyTimeout?.cancel()
        readyTimeout = nil
        tokenRefresh?.cancel()
        cameraStartTask?.cancel()
        cameraStartTask = nil
        clearScreenBroadcastRequest()
        screenShareStopTimeout?.cancel()
        screenShareStopTimeout = nil
        let wasScreenSharing = screenShareRequested || screenShareEnabled || screenSharePublished || screenShareStopping
        screenShareStopping = false
        videoSelectionID = UUID()
        requestedVideoSource = nil
        if let room { _ = room.publishStreamAudio(false) }
        if publishedVideoSource != nil, let room {
            _ = room.publishStreamVideo(false)
        }
        screenShareRequested = false
        screenCaptureStarted = false
        publishedVideoSource = nil
        screenShareEnabled = false
        cameraEnabled = false
        cameraCaptureRequested = false
        attachLocalVideoView(nil)
        if wasScreenSharing, let stopMessage = "stopShare".data(using: .utf8) {
            _ = engine?.sendScreenCaptureExtensionMessage(stopMessage)
        }
        let screenStop = engine?.stopScreenCapture()
        let cameraStop = engine?.stopVideoCapture()
        let audioStop = engine?.stopAudioCapture()
        if let screenStop, screenStop != 0 {
            print("[WARN] [VoiceCall] Could not stop screen capture during hangup (\(screenStop)).")
        }
        if let cameraStop, cameraStop != 0 {
            print("[WARN] [VoiceCall] Could not stop camera capture during hangup (\(cameraStop)).")
        }
        if let audioStop, audioStop != 0 {
            print("[WARN] [VoiceCall] Could not stop audio capture during hangup (\(audioStop)).")
        }
        // Let an in-flight start settle before stop, avoiding a
        // late-start/early-stop race.
        if !agentStartAttempted { operation?.cancel() }
        let pending = operation
        let pendingReplacement = agentReplacement
        let pendingTokenRefresh = tokenRefresh
        cleanup = Task { @MainActor in
            defer { MainQueueCompatibility.run { self.endCleanupBackgroundTask() } }
            // Local media teardown must not wait for backend requests.
            let localCleanup = Task {
                await leaveRTC()
                await pendingMicrophoneSelection?.value
                if let id = endingMicrophoneSessionID { microphoneDevices.endCall(id: id) }
            }
            await pending?.value
            await pendingReplacement?.value
            if agentStartAttempted, let task = agentTask {
                do {
                    try await agentService.stop(task: task)
                } catch {
                    print("[ERROR] [VoiceCall] Could not confirm the agent stopped.")
                    let stopError = "Could not confirm the agent stopped for task \(task.taskID). \(error.localizedDescription)"
                    terminalError = [terminalError, stopError].compactMap { $0 }.joined(separator: "\n")
                }
            }
            await pendingTokenRefresh?.value
            await localCleanup.value
            identity = nil
            agentTask = nil
            preparedAgentConfiguration = nil
            agentVideoInputEnabled = false
            agentReplacement = nil
            agentJoined = false
            isStartingAgent = false
            retiredAgentUserIDs = []
            remoteAudioStreamIDs = []
            retiredAudioStreamIDs = []
            avatarVideoUserID = nil
            request = nil
            agentStartAttempted = false
            readyDate = nil
            lastSpeechDate = nil
            hasLocalSpeech = false
            subtitleLines = []
            subtitleTurns = []
            previousAgentSubtitleLines = []
            agentSubtitleUsesDeltas = false
            agentSubtitleUsesAudioAlignment = false
            subtitlePlaybackPositions = [:]
            interruptedRoundIDs = []
            conversationRoundID = nil
            hasConversationState = false
            subtitlesEnabled = false
            remoteVideoStreamID = nil
            avatarVideoEnabled = true
            cameraEnabled = false
            screenShareEnabled = false
            screenShareRequested = false
            requestedVideoSource = nil
            publishedVideoSource = nil
            operation = nil
            tokenRefresh = nil
            cleanup = nil
            if terminalError != nil { settingsRestartID = nil }
            resetCallLimit()
            phase = terminalError == nil ? .ended : .failed
            print("[INFO] [VoiceCall] Call cleanup completed.")
        }
    }

    /** Starts cleanup if necessary and waits for it to finish. */
    func close() async {
        settingsRestartID = nil
        if phase != .ended && !(phase == .failed && room == nil && identity == nil) { finish() }
        await cleanup?.value
    }

    /** Releases this scene's multi-engine instances before returning to its host. */
    func shutdown() async {
        await close()
        let engines = retainedEngines.values.map(\.engine)
        retainedEngines.removeAll()
        engine = nil
        screenShareConfigured = false
        for retained in engines {
            retained.delegate = nil
            ByteRTCEngineEx.destroyMulti(retained)
        }
    }

    /** Requests background execution time for asynchronous call cleanup. */
    private func beginCleanupBackgroundTask() {
        guard cleanupBackgroundTask == .invalid else {
            return
        }
        cleanupBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Finish voice call") { [weak self] in
            // UIKit invokes this handler synchronously on the main thread.
            MainQueueCompatibility.run {
                guard self != nil else {
                    return
                }
                print("[WARN] [VoiceCall] Background time expired before call cleanup completed.")
                self?.endCleanupBackgroundTask()
            }
        }
    }

    /** Releases the background execution time reserved for call cleanup. */
    private func endCleanupBackgroundTask() {
        guard cleanupBackgroundTask != .invalid else {
            return
        }
        let task = cleanupBackgroundTask
        cleanupBackgroundTask = .invalid
        UIApplication.shared.endBackgroundTask(task)
    }

    // MARK: - Application Lifecycle

    /** Restores the deadline, renderers, and broadcast state on activation. */
    func applicationDidBecomeActive() {
        updateCallLimit()
        guard [.connecting, .ready, .listening, .speaking].contains(phase) else {
            return
        }
        updateLocalVideoCanvas()
        updateRemoteVideoCanvas()
        if let token = screenBroadcastToken, let broadcastRequest = screenBroadcastRequest,
            let state = ScreenBroadcastRequest.state(for: token)
        {
            applyScreenBroadcastState(state, selectionID: broadcastRequest.id)
        }
    }
}
