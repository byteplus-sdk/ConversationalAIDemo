// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import Foundation

/** Coordinates ReplayKit requests, publication, and capture shutdown. */
extension VoiceCallController {
    // MARK: - Broadcast Configuration

    /** ScreenShareConfiguration holds the host's broadcast target identifiers. */
    struct ScreenShareConfiguration {
        let appGroupID: String?
        let extensionBundleID: String?

        /** Loads the standalone app's processed screen-sharing identifiers. */
        init(bundle: Bundle = .main) {
            self.init(
                appGroupID: DemoConfiguration.object(forKey: "RTC_SCREEN_SHARE_APP_GROUP", bundle: bundle) as? String,
                extensionBundleID: DemoConfiguration.object(forKey: "RTC_SCREEN_SHARE_EXTENSION_BUNDLE_ID", bundle: bundle) as? String
            )
        }

        /** Embedded hosts supply identifiers independently of provider settings. */
        init(appGroupID: String?, extensionBundleID: String?) {
            self.appGroupID = Self.configuredIdentifier(appGroupID)
            self.extensionBundleID = Self.configuredIdentifier(extensionBundleID)
        }

        /** Returns a configured identifier without unresolved placeholders. */
        private static func configuredIdentifier(_ value: String?) -> String? {
            guard let value else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.contains("$("), !trimmed.contains("${") else {
                return nil
            }
            return trimmed
        }
    }

    // MARK: - Broadcast Availability

    /** whether the current call permits screen broadcasting */
    var canShareScreen: Bool {
        canToggleCamera && request?.settings.mode == .cascade
    }

    /** whether a confirmed broadcast is waiting for its first screen frame */
    var isStartingScreenShare: Bool {
        requestedVideoSource == .screen && screenBroadcastStarted && !screenShareEnabled
    }

    /** whether the current mode permits handling screen capture callbacks */
    var canUseScreenCapture: Bool {
        canUseVideoCapture && request?.settings.mode == .cascade
    }

    var screenSharePublished: Bool { publishedVideoSource == .screen }

    // MARK: - Broadcast Lifecycle

    /** Toggles the requested screen source and synchronizes agent input. */
    func toggleScreenShare() {
        guard canShareScreen else {
            return
        }
        defer { synchronizeAgentVideoSource() }
        cameraStartTask?.cancel()
        cameraStartTask = nil
        videoSelectionID = UUID()
        if screenBroadcastStarted || screenShareEnabled {
            requestedVideoSource = nil
            _ = stopScreenShare()
        } else {
            // Clear a dismissed picker before starting a fresh request.
            if screenShareRequested {
                requestedVideoSource = nil
                guard stopScreenShare() else { return }
            }
            requestedVideoSource = .screen
            guard stopCamera() else {
                requestedVideoSource = nil
                return
            }
            startRequestedVideoCaptureIfReady()
        }
    }

    /** Starts a broadcast after validating its extension and shared group. */
    func startScreenShare() {
        guard canUseScreenCapture, let engine else {
            return
        }
        guard let extensionBundleID = screenShareConfiguration.extensionBundleID,
            let appGroupID = screenShareConfiguration.appGroupID
        else {
            requestedVideoSource = nil
            reportRecoverableError("Screen sharing needs a valid App Group and Broadcast Upload Extension ID matching the host's signing configuration.")
            return
        }
        guard screenShareConfigured,
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil
        else {
            requestedVideoSource = nil
            reportRecoverableError("Screen sharing cannot access its App Group. Enable the same App Group for the app and BroadcastUpload signing targets.")
            return
        }
        let encoderResult = engine.setVideoEncoderConfig(videoEncoderConfig(for: .screen))
        guard encoderResult == 0 else {
            requestedVideoSource = nil
            reportRecoverableError("Could not configure screen sharing (\(encoderResult)).")
            return
        }
        clearScreenBroadcastRequest()
        let selectionID = videoSelectionID
        guard let broadcastRequest = ScreenBroadcastRequest(appGroupID: appGroupID, id: selectionID),
            let token = broadcastRequest.observe({ [weak self] state in
                self?.applyScreenBroadcastState(state, selectionID: selectionID)
            })
        else {
            requestedVideoSource = nil
            reportRecoverableError("Could not observe the screen broadcast.")
            return
        }
        screenBroadcastRequest = broadcastRequest
        screenBroadcastToken = token
        do {
            try broadcastRequest.prepare()
            UserDefaults(suiteName: appGroupID)?.set("convai", forKey: "shareType")
        } catch {
            clearScreenBroadcastRequest()
            requestedVideoSource = nil
            reportRecoverableError("Could not prepare the screen broadcast: \(error.localizedDescription)")
            return
        }
        // Opening the system picker is not confirmation that the user started a broadcast.
        screenShareRequested = true
        screenCaptureStarted = false
        let startResult = engine.startScreenCapture(.videoOnly, bundleId: extensionBundleID)
        guard startResult == 0 else {
            clearScreenBroadcastRequest()
            screenShareRequested = false
            requestedVideoSource = nil
            reportRecoverableError("Could not start screen sharing (\(startResult)).")
            return
        }
    }

    /** Applies ReplayKit lifecycle signals only to the matching selection. */
    func applyScreenBroadcastState(_ state: ScreenBroadcastRequest.State, selectionID: UUID) {
        guard screenBroadcastRequest?.id == selectionID, canUseScreenCapture
        else {
            return
        }
        if state == .failedBeforeCapture {
            requestedVideoSource = nil
            _ = stopScreenShare()
            reportRecoverableError("The screen broadcast ended before capture started.")
            synchronizeAgentVideoSource()
            return
        }
        if state == .finished {
            screenBroadcastStopReceived = true
            if !screenShareStopping {
                if requestedVideoSource == .screen { requestedVideoSource = nil }
                _ = stopScreenShare()
            }
            completeScreenShareStopIfReady()
            synchronizeAgentVideoSource()
            return
        }
        guard videoSelectionID == selectionID, screenShareRequested,
            requestedVideoSource == .screen, !screenShareStopping
        else {
            return
        }
        switch state {
        case .waiting:
            break
        case .started:
            screenBroadcastStarted = true
            publishScreenShareIfNeeded()
            updateLocalVideoCanvas()
        case .finished, .failedBeforeCapture:
            break
        }
    }

    /** Removes the broadcast observer and invalidates the matching request. */
    func clearScreenBroadcastRequest() {
        if let appGroupID = screenShareConfiguration.appGroupID,
            let defaults = UserDefaults(suiteName: appGroupID),
            defaults.string(forKey: "shareType") == "convai"
        {
            defaults.removeObject(forKey: "shareType")
        }
        if let token = screenBroadcastToken {
            ScreenBroadcastRequest.stopObserving(token)
            screenBroadcastToken = nil
        }
        screenBroadcastRequest?.invalidate()
        screenBroadcastRequest = nil
        screenBroadcastStarted = false
        screenBroadcastStopReceived = false
        screenCaptureStopReceived = false
    }

    /** Confirms screen capture from the matching broadcast's first frame. */
    func confirmScreenShareFrame(selectionID: UUID) -> Bool {
        guard videoSelectionID == selectionID, canUseScreenCapture, !screenShareStopping,
            screenShareRequested, requestedVideoSource == .screen, screenSharePublished,
            screenBroadcastStarted
        else {
            return false
        }
        if !screenShareEnabled {
            print("[INFO] [VoiceCall] Screen capture confirmed.")
            screenShareEnabled = true
            updateLocalVideoCanvas()
            synchronizeAgentVideoSource()
        }
        return true
    }

    /** whether the broadcast started, including undelivered lifecycle signals */
    var hasStartedScreenBroadcast: Bool {
        if screenBroadcastStarted || screenShareEnabled || screenSharePublished {
            return true
        }
        // The extension may have signaled before its main-queue notification was delivered.
        guard let token = screenBroadcastToken, let state = ScreenBroadcastRequest.state(for: token) else {
            return false
        }
        return state == .started || state == .finished
    }

    /** Stops screen publication and waits for capture shutdown if needed. */
    func stopScreenShare() -> Bool {
        guard !screenShareStopping else {
            return true
        }
        let shouldWaitForStop = hasStartedScreenBroadcast
        let wasSharing = screenShareRequested || shouldWaitForStop
        guard unpublishLocalVideo(source: .screen) else {
            return false
        }
        screenShareRequested = false
        screenCaptureStarted = false
        screenShareEnabled = false
        screenShareStopTimeout?.cancel()
        screenShareStopTimeout = nil
        updateLocalVideoCanvas()
        guard wasSharing, let engine else {
            clearScreenBroadcastRequest()
            return true
        }
        // A dismissed picker has no running extension and may never produce a stopped callback.
        guard shouldWaitForStop, let broadcastRequest = screenBroadcastRequest else {
            clearScreenBroadcastRequest()
            let result = engine.stopScreenCapture()
            if result != 0 {
                reportRecoverableError("Could not cancel screen sharing (\(result)).")
            }
            return result == 0
        }
        screenShareStopping = true
        screenBroadcastStarted = false
        broadcastRequest.invalidate()
        if let token = screenBroadcastToken, ScreenBroadcastRequest.state(for: token) == .finished {
            screenBroadcastStopReceived = true
        }
        // Let extension shutdown produce the SDK's service-stop event.
        // Calling stopScreenCapture here emits an early stop; later service
        // cleanup could then stop a newly selected camera.
        if !screenBroadcastStopReceived, !broadcastRequest.requestStop() {
            finish(error: "Could not request screen broadcast shutdown.")
            return false
        }
        // The shared capture pipeline must stop before camera starts.
        screenShareStopTimeout = Task {
            do { try await Task.sleep(nanoseconds: 10 * 1_000_000_000) } catch { return }
            guard screenShareStopping,
                [.ready, .listening, .speaking].contains(phase)
            else {
                return
            }
            finish(error: "Screen sharing did not finish stopping. Please start a new call.")
        }
        completeScreenShareStopIfReady()
        return true
    }

    /** Resumes capture selection after extension and RTC shutdown complete. */
    func completeScreenShareStopIfReady() {
        guard screenShareStopping else { return }
        guard screenBroadcastStopReceived, screenCaptureStopReceived else { return }
        print("[INFO] [VoiceCall] Screen capture shutdown completed.")
        screenShareStopTimeout?.cancel()
        screenShareStopTimeout = nil
        clearScreenBroadcastRequest()
        screenShareStopping = false
        updateLocalVideoCanvas()
        startRequestedVideoCaptureIfReady()
        synchronizeAgentVideoSource()
    }

    // MARK: - Publication and Errors

    /** Publishes screen video only while the requested broadcast is active. */
    func publishScreenShareIfNeeded() {
        guard canUseScreenCapture, screenShareRequested, screenBroadcastStarted, screenCaptureStarted,
            !screenShareStopping, requestedVideoSource == .screen,
            !screenSharePublished, let room
        else {
            return
        }
        let publishResult = room.publishStreamVideo(true)
        guard publishResult == 0 else {
            requestedVideoSource = nil
            _ = stopScreenShare()
            reportRecoverableError("Could not publish screen sharing (\(publishResult)).")
            return
        }
        publishedVideoSource = .screen
    }

    /** Maps screen-capture error codes to user-facing recovery guidance. */
    func screenShareDeviceErrorMessage(code: Int) -> String {
        switch code {
        case ByteRTCMediaDeviceError.deviceNoPermission.rawValue:
            return "Screen sharing is not permitted for the current broadcast target."
        case ByteRTCMediaDeviceError.deviceNotFound.rawValue:
            return "No screen-sharing source is available."
        case ByteRTCMediaDeviceError.notFindGroupId.rawValue:
            return "Screen sharing needs an iOS App Group and Broadcast Upload Extension configuration."
        default:
            return "Screen sharing reported an error (\(code))."
        }
    }
}
