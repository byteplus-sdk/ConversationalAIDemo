// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import AVFoundation
import BytePlusRTC
import Foundation
import UIKit

/** Controls camera capture and reconciles RTC video device state. */
extension VoiceCallController {
    // MARK: - Capture Availability

    /** whether the current call permits changing camera capture */
    var canToggleCamera: Bool {
        canUseVideoCapture && agentJoined && !isStartingAgent && !isUpdatingAgent && !screenShareStopping
    }

    /** whether capture callbacks may proceed while user controls are locked */
    var canUseVideoCapture: Bool {
        [.ready, .listening, .speaking].contains(phase) && room != nil && request?.settings.webSearch != true
    }

    var activeVideoSource: AppSettings.VisionSource? {
        if publishedVideoSource == .camera, cameraEnabled { return .camera }
        if publishedVideoSource == .screen, screenShareEnabled { return .screen }
        return nil
    }

    /** the settled vision state, or nil while capture is changing sources */
    var settledVideoInputEnabled: Bool? {
        // Temporary handoff gaps must not toggle the agent's vision settings.
        guard !screenShareStopping else { return nil }
        if activeVideoSource != nil { return true }
        if requestedVideoSource == .camera, cameraStartTask != nil || cameraCaptureRequested {
            return nil
        }
        if requestedVideoSource == .screen, screenShareRequested {
            return nil
        }
        return false
    }

    // MARK: - Capture Selection

    /** Toggles the requested camera source and synchronizes agent input. */
    func toggleCamera() {
        guard canToggleCamera else {
            return
        }
        defer { synchronizeAgentVideoSource() }
        cameraStartTask?.cancel()
        cameraStartTask = nil
        videoSelectionID = UUID()
        if requestedVideoSource == .camera || cameraEnabled {
            requestedVideoSource = nil
            _ = stopCamera()
        } else {
            requestedVideoSource = .camera
            guard stopScreenShare() else {
                requestedVideoSource = nil
                return
            }
            startRequestedVideoCaptureIfReady()
        }
    }

    /** Starts the requested capture after the previous source has stopped. */
    func startRequestedVideoCaptureIfReady() {
        guard canUseVideoCapture, !screenShareStopping else {
            return
        }
        switch requestedVideoSource {
        case .camera:
            guard !cameraEnabled, cameraStartTask == nil else {
                return
            }
            let selectionID = videoSelectionID
            cameraStartTask = Task {
                await startCamera(selectionID: selectionID)
                if videoSelectionID == selectionID { cameraStartTask = nil }
            }
        case .screen:
            guard !screenShareRequested, !screenShareEnabled else {
                return
            }
            startScreenShare()
        case nil:
            break
        }
    }

    // MARK: - Camera Capture

    /** Builds capture settings while preserving the screen's aspect ratio. */
    func videoEncoderConfig(for source: AppSettings.VisionSource) -> ByteRTCVideoEncoderConfig {
        let config = ByteRTCVideoEncoderConfig()
        config.width = 640
        config.height = 360
        config.frameRate = 15
        config.maxBitrate = -1
        if source == .screen {
            // Preserve the display's aspect ratio, using even H.264 dimensions.
            let screenSize = UIScreen.main.nativeBounds.size
            let scale = 640 / max(max(screenSize.width, screenSize.height), 1)
            config.width = max(2, Int(screenSize.width * scale) / 2 * 2)
            config.height = max(2, Int(screenSize.height * scale) / 2 * 2)
            config.keyFrameIntervalMS = 1000
        }
        return config
    }

    /**
     Starts camera capture if permission and the selection are still valid.
     */
    private func startCamera(selectionID: UUID) async {
        defer { synchronizeAgentVideoSource() }
        guard canUseVideoCapture, let engine, let room else {
            return
        }
        let authorized = await requestCameraPermissionIfNeeded()
        guard !Task.isCancelled, videoSelectionID == selectionID,
            self.engine === engine, self.room === room,
            requestedVideoSource == .camera, !screenShareStopping,
            canUseVideoCapture
        else {
            return
        }
        guard authorized else {
            requestedVideoSource = nil
            reportRecoverableError("Camera access is required. Enable it in iOS Settings.")
            return
        }
        // The encoder is shared with screen capture; restore the camera's default profile.
        let encoderResult = engine.setVideoEncoderConfig(videoEncoderConfig(for: .camera))
        guard encoderResult == 0 else {
            requestedVideoSource = nil
            reportRecoverableError("Could not configure the camera (\(encoderResult)).")
            return
        }
        if request?.settings.mode == .cascade {
            // Keep uplink frames unmirrored so the agent sees readable text.
            let mirrorResult = engine.setLocalVideoMirrorType(.none)
            guard mirrorResult == 0 else {
                requestedVideoSource = nil
                reportRecoverableError("Could not configure camera mirroring (\(mirrorResult)).")
                return
            }
        }
        // SDK 3.60 selects the local video source through the capture start
        // APIs.
        let startResult = engine.startVideoCapture()
        guard startResult == 0 else {
            requestedVideoSource = nil
            reportRecoverableError("Could not start the camera (\(startResult)).")
            return
        }
        cameraCaptureRequested = true
        // End-to-end camera footage stays local and is never published to RTC.
        guard request?.settings.mode == .cascade else {
            return
        }
        let publishResult = room.publishStreamVideo(true)
        guard publishResult == 0 else {
            requestedVideoSource = nil
            cameraCaptureRequested = false
            _ = engine.stopVideoCapture()
            reportRecoverableError("Could not publish the camera video (\(publishResult)).")
            return
        }
        publishedVideoSource = .camera
    }

    /** Stops camera publication and capture, returning whether both succeed. */
    func stopCamera() -> Bool {
        let wasCapturing = cameraCaptureRequested || cameraEnabled || publishedVideoSource == .camera
        guard unpublishLocalVideo(source: .camera) else {
            return false
        }
        cameraCaptureRequested = false
        cameraEnabled = false
        updateLocalVideoCanvas()
        guard wasCapturing, let engine else {
            return true
        }
        let stopResult = engine.stopVideoCapture()
        if stopResult != 0 {
            cameraCaptureRequested = true
            reportRecoverableError("Could not stop the camera (\(stopResult)).")
        }
        return stopResult == 0
    }

    // MARK: - Publication and Permissions

    /**
     Unpublishes the matching local source and reports whether it succeeds.
     */
    func unpublishLocalVideo(source: AppSettings.VisionSource) -> Bool {
        guard publishedVideoSource == source else {
            return true
        }
        guard let room else {
            publishedVideoSource = nil
            return true
        }
        let unpublishResult = room.publishStreamVideo(false)
        if unpublishResult != 0 {
            reportRecoverableError("Could not stop publishing \(source.displayName.lowercased()) (\(unpublishResult)).")
            return false
        }
        publishedVideoSource = nil
        return true
    }

    /** Returns camera authorization, requesting permission when undecided. */
    private func requestCameraPermissionIfNeeded() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    continuation.resume(returning: granted)
                }
            }
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    // MARK: - Device State

    /** Updates capture state and user feedback from RTC device callbacks. */
    func applyVideoDeviceState(deviceType: Int, deviceState: Int, deviceError: Int) {
        guard [.ready, .listening, .speaking].contains(phase) else {
            // Late callbacks must not revive media or replace terminal
            // feedback.
            if deviceState == ByteRTCMediaDeviceState.stateStarted.rawValue {
                if deviceType == ByteRTCVideoDeviceType.captureDevice.rawValue {
                    _ = engine?.stopVideoCapture()
                } else if deviceType == ByteRTCVideoDeviceType.screenCaptureDevice.rawValue
                    || deviceType == ByteRTCMediaDeviceType.screenVideoCaptureDevice.rawValue
                {
                    _ = engine?.stopScreenCapture()
                }
            }
            return
        }
        if deviceState == ByteRTCMediaDeviceState.stateRuntimeError.rawValue {
            print("[ERROR] [VoiceCall] Video device failed (type: \(deviceType), error: \(deviceError)).")
        }
        defer { synchronizeAgentVideoSource() }
        switch deviceType {
        case ByteRTCVideoDeviceType.captureDevice.rawValue:
            switch deviceState {
            case ByteRTCMediaDeviceState.stateStarted.rawValue:
                guard canUseVideoCapture, requestedVideoSource == .camera
                else {
                    if cameraCaptureRequested { _ = stopCamera() }
                    return
                }
                cameraEnabled = true
                updateLocalVideoCanvas()
            case ByteRTCMediaDeviceState.stateStopped.rawValue:
                cameraCaptureRequested = false
                cameraEnabled = false
                updateLocalVideoCanvas()
            case ByteRTCMediaDeviceState.stateRuntimeError.rawValue:
                cameraCaptureRequested = false
                cameraEnabled = false
                if requestedVideoSource == .camera { requestedVideoSource = nil }
                _ = unpublishLocalVideo(source: .camera)
                updateLocalVideoCanvas()
                reportRecoverableError(cameraDeviceErrorMessage(code: deviceError))
            default:
                break
            }
        // Preserve screen-video callbacks using either SDK device enum.
        case ByteRTCVideoDeviceType.screenCaptureDevice.rawValue,
            ByteRTCMediaDeviceType.screenVideoCaptureDevice.rawValue:
            switch deviceState {
            case ByteRTCMediaDeviceState.stateStarted.rawValue:
                guard !screenShareStopping else {
                    return
                }
                guard canUseScreenCapture,
                    requestedVideoSource == .screen, screenShareRequested
                else {
                    _ = engine?.stopScreenCapture()
                    return
                }
                screenCaptureStarted = true
                // Host readiness alone is not consent. Publication also requires the extension's start signal.
                publishScreenShareIfNeeded()
                updateLocalVideoCanvas()
            case ByteRTCMediaDeviceState.stateStopped.rawValue:
                // A late stop from an abandoned picker must not clear a newer pending request.
                guard screenShareStopping || hasStartedScreenBroadcast else {
                    return
                }
                screenCaptureStopReceived = true
                screenShareEnabled = false
                screenCaptureStarted = false
                if !screenShareStopping {
                    if requestedVideoSource == .screen { requestedVideoSource = nil }
                    _ = stopScreenShare()
                }
                completeScreenShareStopIfReady()
            case ByteRTCMediaDeviceState.stateRuntimeError.rawValue:
                requestedVideoSource = nil
                _ = stopScreenShare()
                reportRecoverableError(screenShareDeviceErrorMessage(code: deviceError))
            default:
                break
            }
        default:
            break
        }
    }

    /** Maps camera error codes to user-facing recovery guidance. */
    private func cameraDeviceErrorMessage(code: Int) -> String {
        switch code {
        case ByteRTCMediaDeviceError.deviceNoPermission.rawValue:
            return "Camera access is required. Enable it in iOS Settings."
        case ByteRTCMediaDeviceError.deviceBusy.rawValue:
            return "The camera is busy in another app."
        case ByteRTCMediaDeviceError.deviceNotFound.rawValue:
            return "No camera is available on this device."
        default:
            return "The camera reported an error (\(code))."
        }
    }
}
