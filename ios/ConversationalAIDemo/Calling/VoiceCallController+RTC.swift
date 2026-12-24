// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import Foundation

/** Owns RTC room setup, credential renewal, and SDK delegate callbacks. */
extension VoiceCallController: ByteRTCEngineDelegate, ByteRTCRoomDelegate {
    // MARK: - Retained Engines

    /** RTCEngineKey distinguishes retained engines by account and routing. */
    struct RTCEngineKey: Hashable {
        let appID: String
        let routing: VoiceCallBackendConfiguration.Routing
    }

    /** RetainedRTCEngine preserves an engine and its broadcast configuration. */
    struct RetainedRTCEngine {
        let engine: ByteRTCEngineEx
        let screenShareConfigured: Bool
    }

    // MARK: - Room Lifecycle

    /** Configures an RTC engine and joins the room without publishing audio. */
    func joinRTC(identity: RTCIdentity, token: String, settings: AppSettings) throws {
        let key = RTCEngineKey(appID: identity.appID, routing: identity.routing)
        let retained = retainedEngines[key]
        if let retained {
            engine = retained.engine
            screenShareConfigured = retained.screenShareConfigured
        } else {
            guard ByteRTCEngineEx.responds(to: NSSelectorFromString("createRTCEngineExMulti:delegate:")) else {
                throw CallError(message: "This RTC SDK cannot create separate engines for the call environments.")
            }
            let config = ByteRTCEngineConfig()
            config.appID = identity.appID
            config.parameters = identity.routing.engineParameters
            guard let created = ByteRTCEngineEx.createRTCEngineExMulti(config, delegate: self) as? ByteRTCEngineEx else {
                throw CallError(message: "Could not create the RTC engine for this call environment.")
            }
            engine = created
            screenShareConfigured = false
            if let appGroupID = screenShareConfiguration.appGroupID {
                let extensionConfigResult = created.setExtensionConfig(appGroupID)
                screenShareConfigured = extensionConfigResult == 0
                if extensionConfigResult != 0 {
                    print("[WARN] [VoiceCall] Could not configure the broadcast extension (\(extensionConfigResult)).")
                }
            }
            // Audio reporting also drives the fallback active-speaker callback.
            let audio = ByteRTCAudioPropertiesConfig()
            audio.interval = 700
            audio.smooth = 0.3
            created.enableAudioPropertiesReport(audio)
            retainedEngines[key] = RetainedRTCEngine(
                engine: created,
                screenShareConfigured: screenShareConfigured
            )
        }
        guard let engine, let room = engine.createRTCRoomEx(identity.roomID) else {
            throw CallError(message: "Could not create the RTC engine or room.")
        }
        self.room = room
        room.delegate = self
        guard engine.setAudioScenario(.aiClient) == 0 else {
            throw CallError(message: "RTC could not configure the AI dialogue audio scenario.")
        }
        guard engine.setAudioProfile(.standard) == 0 else {
            throw CallError(message: "RTC could not configure the speech audio profile.")
        }
        // Every new call starts with audible remote playback.
        guard engine.setPlaybackVolume(100) == 0 else {
            throw CallError(message: "RTC could not restore remote audio playback.")
        }
        try configureSubtitleAudioObserver()
        let info = ByteRTCUserInfo()
        info.userId = identity.userID
        info.extraInfo = ""
        let config = ByteRTCRoomConfig()
        config.profile = .call
        // Publish only after iOS confirms the requested microphone is active.
        config.isPublishAudio = false
        config.isPublishVideo = false
        // Subscribe explicitly so retired agents cannot become audible after a restart.
        config.isAutoSubscribeAudio = false
        config.isAutoSubscribeVideo = false
        let result = room.joinRoom(token, userInfo: info, userVisibility: true, roomConfig: config)
        guard result == 0 else {
            print("[ERROR] [VoiceCall] RTC room join failed (\(result)).")
            throw CallError(message: "RTC could not join the room (\(result)).")
        }
        guard engine.setAnsMode(settings.noiseReduction ? .high : .disable) == 0 else {
            throw CallError(message: "RTC could not configure noise reduction.")
        }
        guard engine.startAudioCapture() == 0 else {
            throw CallError(message: "RTC could not start the microphone.")
        }
    }

    // MARK: - Microphone Publication

    /** Toggles microphone publication when the call is active. */
    func toggleMute() {
        guard let room, [.ready, .listening, .speaking].contains(phase) else {
            return
        }
        let result = room.publishStreamAudio(isMuted)
        if result == 0 {
            isMuted.toggle()
        } else {
            reportRecoverableError("Could not change microphone publication (\(result)).")
        }
    }

    // MARK: - Room Cleanup

    /** Leaves and destroys the room after confirmation or a timeout. */
    func leaveRTC() async {
        guard let leavingRoom = room else {
            return
        }
        await withCheckedContinuation { continuation in
            leaveWaiter = continuation
            let result = leavingRoom.leave()
            if result != 0 {
                print("[WARN] [VoiceCall] RTC room leave failed (\(result)); continuing local cleanup.")
                completeLeave()
            } else {
                leaveTimeout = Task {
                    do { try await Task.sleep(nanoseconds: 2 * 1_000_000_000) } catch { return }
                    if self.room === leavingRoom {
                        print("[WARN] [VoiceCall] RTC room leave callback timed out; continuing local cleanup.")
                        completeLeave()
                    }
                }
            }
        }
        // Room leave releases call media; retained engines outlive each call.
        leavingRoom.delegate = nil
        leavingRoom.destroy()
        room = nil
    }

    /** Resumes the pending room-leave waiter exactly once. */
    private func completeLeave() {
        guard let waiter = leaveWaiter else {
            return
        }
        leaveWaiter = nil
        leaveTimeout?.cancel()
        leaveTimeout = nil
        waiter.resume()
    }

    // MARK: - Token Renewal

    /** Renews credentials only for the matching active RTC room. */
    private func refreshToken(for rtcRoom: ByteRTCRoom) {
        guard room === rtcRoom, phase != .ending, tokenRefresh == nil, let identity else {
            return
        }
        tokenRefresh = Task { @MainActor in
            defer { MainQueueCompatibility.run { self.tokenRefresh = nil } }
            do {
                let token = try await credentialsProvider.refreshToken(for: identity)
                try Task.checkCancellation()
                guard room === rtcRoom, phase != .ending else {
                    return
                }
                guard rtcRoom.updateToken(token) == 0 else {
                    throw CallError(message: "RTC could not refresh the room token.")
                }
            } catch {
                if !Task.isCancelled { finish(error: error.localizedDescription) }
            }
        }
    }

    // MARK: - ByteRTCRoomDelegate

    /** Ends the matching call when RTC reports a room error. */
    nonisolated func rtcRoom(
        _ rtcRoom: ByteRTCRoom,
        onRoomStateChanged roomID: String,
        withUid uid: String,
        state: Int,
        extraInfo: String
    ) {
        Task { @MainActor [weak self] in
            guard let self, self.room === rtcRoom, self.phase != .ending else {
                return
            }
            if state < 0 {
                print("[ERROR] [VoiceCall] RTC room reported an error (\(state)).")
                self.finish(error: "RTC room error \(state).")
            }
        }
    }

    /** Marks the matching voice agent ready when it joins the room. */
    nonisolated func rtcRoom(_ rtcRoom: ByteRTCRoom, onUserJoined userInfo: ByteRTCUserInfo) {
        let userID = userInfo.userId
        Task { @MainActor [weak self] in
            guard let self, self.room === rtcRoom, userID == self.agentTask?.agentUserID else {
                return
            }
            self.agentReady()
        }
    }

    /** Subscribes new audio streams without reviving streams from a retired session. */
    nonisolated func rtcRoom(
        _ rtcRoom: ByteRTCRoom,
        onUserPublishStreamAudio streamID: String,
        info: ByteRTCStreamInfo,
        isPublish: Bool
    ) {
        let userID = info.userId
        Task { @MainActor [weak self] in
            guard let self, self.room === rtcRoom else {
                return
            }
            if !isPublish {
                self.remoteAudioStreamIDs.remove(streamID)
                self.retiredAudioStreamIDs.remove(streamID)
                return
            }
            guard [.connecting, .ready, .listening, .speaking].contains(self.phase),
                let agentTask = self.agentTask,
                !self.retiredAgentUserIDs.contains(agentTask.agentUserID),
                !self.retiredAgentUserIDs.contains(userID),
                !self.retiredAudioStreamIDs.contains(streamID)
            else {
                _ = rtcRoom.subscribeStreamAudio(streamID, subscribe: false)
                return
            }
            guard rtcRoom.subscribeStreamAudio(streamID, subscribe: true) == 0 else {
                self.finish(error: "Could not subscribe to the agent's audio.")
                return
            }
            self.remoteAudioStreamIDs.insert(streamID)
        }
    }

    /** Updates avatar rendering when an accepted publisher changes video. */
    nonisolated func rtcRoom(
        _ rtcRoom: ByteRTCRoom,
        onUserPublishStreamVideo streamID: String,
        info: ByteRTCStreamInfo,
        isPublish: Bool
    ) {
        Task { @MainActor [weak self] in
            guard let self, self.room === rtcRoom,
                [.connecting, .ready, .listening, .speaking].contains(self.phase),
                self.shouldAcceptRemoteVideoPublisher(info.userId)
            else {
                return
            }
            if isPublish {
                if self.remoteVideoStreamID == nil || self.shouldPreferRemoteVideoPublisher(info.userId) {
                    self.remoteVideoStreamID = streamID
                    self.updateRemoteVideoSubscription()
                }
            } else if self.remoteVideoStreamID == streamID {
                self.attachRemoteVideoView(nil)
                self.remoteVideoStreamID = nil
            }
        }
    }

    /**
     Handles room messages delivered through the message-ID callback.
     Deprecated overloads can also fire and are intentionally not handled.
     */
    nonisolated func rtcRoom(
        _ rtcRoom: ByteRTCRoom,
        onRoomBinaryMessageReceived msgid: Int,
        uid: String,
        message: Data
    ) {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            self.handleBinaryMessage(message, from: uid, in: rtcRoom)
        }
    }

    /** Handles direct binary messages through the message-ID callback. */
    nonisolated func rtcRoom(
        _ rtcRoom: ByteRTCRoom,
        onUserBinaryMessageReceived msgid: Int,
        uid: String,
        message: Data
    ) {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            self.handleBinaryMessage(message, from: uid, in: rtcRoom)
        }
    }

    /** Applies the delivery result of the pending interrupt command. */
    nonisolated func rtcRoom(
        _ rtcRoom: ByteRTCRoom,
        onUserMessageSendResult msgid: Int,
        error: ByteRTCUserMessageSendResult
    ) {
        let result = error.rawValue
        Task { @MainActor [weak self] in
            guard let self, self.room === rtcRoom,
                [.ready, .listening, .speaking].contains(self.phase),
                let pending = self.pendingInterrupt, pending.messageID == Int64(msgid)
            else {
                return
            }
            self.logCallDiagnostic(
                "interrupt_delivery",
                data: [
                    "messageID": msgid, "result": result, "targetRoundID": pending.roundID ?? "unavailable",
                ]
            )
            self.pendingInterrupt = nil
            guard result == 0 else {
                print("[ERROR] [VoiceCall] Interrupt command delivery failed (\(result)).")
                self.reportRecoverableError("The interrupt command could not be delivered (\(result)).")
                return
            }
            if pending.roundID != nil || pending.turnID != nil {
                self.interruptSubtitles(roundID: pending.roundID, turnID: pending.turnID)
            }
            let targetsCurrentResponse =
                pending.roundID != nil
                ? self.conversationRoundID == pending.roundID
                : self.subtitleTurns.last(where: { $0.speaker == .agent })?.id == pending.turnID
            if self.phase == .speaking, targetsCurrentResponse {
                self.phase = .ready
            }
        }
    }

    /** Completes cleanup when the matching room confirms its departure. */
    nonisolated func rtcRoom(_ rtcRoom: ByteRTCRoom, onLeaveRoom stats: ByteRTCRoomStats) {
        Task { @MainActor [weak self] in
            guard let self, self.room === rtcRoom else {
                return
            }
            self.completeLeave()
        }
    }

    // MARK: - ByteRTCEngineDelegate

    /** Uses speaker activity when conversation-stage callbacks are absent. */
    nonisolated func rtcEngine(_ engine: ByteRTCEngine, onActiveSpeaker roomID: String, uid: String) {
        Task { @MainActor [weak self] in
            guard let self, self.engine === engine, self.identity?.roomID == roomID,
                self.agentJoined, !self.isUpdatingAgent, !self.hasConversationState,
                let readyDate = self.readyDate, Date().timeIntervalSince(readyDate) >= 2,
                [.ready, .listening, .speaking].contains(self.phase)
            else {
                return
            }
            let now = Date()
            if uid == self.identity?.userID {
                if let lastSpeechDate = self.lastSpeechDate, now.timeIntervalSince(lastSpeechDate) < 1 { return }
                self.hasLocalSpeech = true
                self.phase = .listening
            } else if uid == self.agentTask?.agentUserID, self.hasLocalSpeech {
                self.phase = .speaking
            }
            self.lastSpeechDate = now
        }
    }

    /**
     Forwards video device state to the active call on the main actor.
     The SDK requires the original external labels for callback dispatch.
     */
    // swift-format-ignore: AlwaysUseLowerCamelCase
    nonisolated func rtcEngine(
        _ engine: ByteRTCEngine,
        onVideoDeviceStateChanged deviceID: String,
        device_type deviceType: ByteRTCVideoDeviceType,
        device_state deviceState: ByteRTCMediaDeviceState,
        device_error deviceError: ByteRTCMediaDeviceError
    ) {
        let deviceTypeCode = deviceType.rawValue
        let deviceStateCode = deviceState.rawValue
        let deviceErrorCode = deviceError.rawValue
        Task { @MainActor [weak self] in
            guard let self, self.engine === engine else {
                return
            }
            self.applyVideoDeviceState(
                deviceType: deviceTypeCode,
                deviceState: deviceStateCode,
                deviceError: deviceErrorCode
            )
        }
    }

    // MARK: - ByteRTCRoomDelegate Token Renewal

    /** Requests renewal before the matching room's token expires. */
    nonisolated func onTokenWillExpire(_ rtcRoom: ByteRTCRoom) {
        Task { @MainActor [weak self] in self?.refreshToken(for: rtcRoom) }
    }

    /**
     Requests renewal before the matching room's publish privilege expires.
     */
    nonisolated func onPublishPrivilegeTokenWillExpire(_ rtcRoom: ByteRTCRoom) {
        Task { @MainActor [weak self] in self?.refreshToken(for: rtcRoom) }
    }

    /** Renews the matching room token before subscription privileges expire. */
    nonisolated func onSubscribePrivilegeTokenWillExpire(_ rtcRoom: ByteRTCRoom) {
        Task { @MainActor [weak self] in self?.refreshToken(for: rtcRoom) }
    }
}
