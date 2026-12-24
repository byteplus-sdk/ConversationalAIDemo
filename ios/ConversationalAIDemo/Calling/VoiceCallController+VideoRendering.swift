// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import Foundation
import UIKit

/** Binds local previews and selects and renders remote avatar video. */
extension VoiceCallController {
    // MARK: - View Controls

    /** Toggles remote avatar video subscription and rendering. */
    func toggleAvatarVideo() {
        guard [.connecting, .ready, .listening, .speaking].contains(phase) else {
            return
        }
        avatarVideoEnabled.toggle()
        updateRemoteVideoSubscription()
    }

    /** Attaches or detaches the local media preview's rendering view. */
    func attachLocalVideoView(_ view: UIView?) {
        guard view == nil || [.connecting, .ready, .listening, .speaking].contains(phase) else {
            return
        }
        localVideoView = view
        updateLocalVideoCanvas()
    }

    /** Attaches or detaches the remote avatar's rendering view. */
    func attachRemoteVideoView(_ view: UIView?) {
        guard view == nil || [.connecting, .ready, .listening, .speaking].contains(phase) else {
            return
        }
        remoteVideoView = view
        updateRemoteVideoCanvas()
    }

    // MARK: - Subscriptions and Canvases

    /** Applies the current avatar visibility to remote video subscription. */
    func updateRemoteVideoSubscription() {
        guard [.connecting, .ready, .listening, .speaking].contains(phase),
            let room, let streamID = remoteVideoStreamID
        else {
            return
        }
        let result = room.subscribeStreamVideo(streamID, subscribe: avatarVideoEnabled)
        if result != 0 {
            reportRecoverableError("Could not update avatar video subscription (\(result)).")
        }
        updateRemoteVideoCanvas()
    }

    /** Binds the active local source without recreating unchanged renderers. */
    func updateLocalVideoCanvas() {
        guard let engine else {
            return
        }
        guard [.connecting, .ready, .listening, .speaking].contains(phase),
            cameraEnabled || screenShareEnabled || (screenShareRequested && screenSharePublished), let localVideoView
        else {
            detachScreenPreview()
            _ = engine.setLocalVideoCanvas(withCanvas: nil)
            boundLocalVideoView = nil
            boundLocalVideoSource = nil
            boundLocalVideoSize = .zero
            return
        }
        let source: AppSettings.VisionSource = screenShareRequested || screenShareEnabled ? .screen : .camera
        let size = localVideoView.bounds.size
        // SwiftUI updates this wrapper for every subtitle/audio-state change.
        // Reuse the existing renderer until its view, source, or layout
        // changes.
        guard
            boundLocalVideoView !== localVideoView
                || boundLocalVideoSource != source || boundLocalVideoSize != size
        else {
            return
        }
        let result: Int32
        if source == .screen {
            if screenPreviewRenderer != nil, boundLocalVideoView === localVideoView {
                boundLocalVideoSize = size
                return
            }
            detachScreenPreview()
            _ = engine.setLocalVideoCanvas(withCanvas: nil)
            // This SDK release has previously declared selectors absent at
            // runtime.
            guard engine.responds(to: NSSelectorFromString("registerLocalEncodedVideoFrameObserver:")) else {
                reportRecoverableError("This RTC build does not support the local screen-preview renderer.")
                return
            }
            let selectionID = videoSelectionID
            let renderer = ScreenSharePreviewRenderer(view: localVideoView) { [weak self] in
                self?.confirmScreenShareFrame(selectionID: selectionID) ?? false
            }
            result = engine.registerLocalEncodedVideoFrameObserver(renderer)
            if result == 0 {
                screenPreviewRenderer = renderer
            } else {
                renderer.stop()
                reportRecoverableError("Could not attach the screen preview (\(result)).")
            }
        } else {
            detachScreenPreview()
            let canvas = ByteRTCVideoCanvas()
            canvas.view = localVideoView
            canvas.renderMode = .hidden
            canvas.backgroundColor = 0x000000
            result = engine.setLocalVideoCanvas(withCanvas: canvas)
        }
        if result == 0 {
            boundLocalVideoView = localVideoView
            boundLocalVideoSource = source
            boundLocalVideoSize = size
        }
    }

    /** Unregisters and stops the screen-preview decoder. */
    private func detachScreenPreview() {
        guard let renderer = screenPreviewRenderer else {
            return
        }
        if let engine, engine.responds(to: NSSelectorFromString("registerLocalEncodedVideoFrameObserver:")) {
            _ = engine.registerLocalEncodedVideoFrameObserver(nil)
        }
        renderer.stop()
        screenPreviewRenderer = nil
    }

    /** Binds or clears the avatar stream's remote rendering canvas. */
    func updateRemoteVideoCanvas() {
        guard let engine else {
            return
        }
        guard [.connecting, .ready, .listening, .speaking].contains(phase),
            let streamID = remoteVideoStreamID, avatarVideoEnabled, let remoteVideoView
        else {
            if let streamID = remoteVideoStreamID {
                _ = engine.setRemoteVideoCanvas(streamID, withCanvas: nil)
            }
            return
        }
        let canvas = ByteRTCVideoCanvas()
        canvas.view = remoteVideoView
        canvas.renderMode = .hidden
        canvas.backgroundColor = 0x000000
        _ = engine.setRemoteVideoCanvas(streamID, withCanvas: canvas)
    }

    // MARK: - Publisher Selection

    /** Returns the expected avatar publisher identifier for the selection. */
    func resolvedAvatarVideoUserID(for avatarRole: AvatarRole) -> String? {
        switch avatarRole.category {
        case .none:
            return nil
        case .custom, .akool:
            return avatarRole.requestID.isEmpty ? nil : avatarRole.requestID
        }
    }

    /** Rejects local and retired publishers before selecting remote video. */
    func shouldAcceptRemoteVideoPublisher(_ userID: String) -> Bool {
        guard userID != identity?.userID, !retiredAgentUserIDs.contains(userID) else {
            return false
        }
        // Accept the backend's actual avatar publisher in this one-to-one room.
        if let request, request.settings.avatarRole.category != .none { return true }
        let expectedUserIDs = [agentTask?.agentUserID, avatarVideoUserID].compactMap { $0 }
        return expectedUserIDs.contains(userID)
    }

    /** Checks whether a publisher should replace the current avatar stream. */
    func shouldPreferRemoteVideoPublisher(_ userID: String) -> Bool {
        guard let request else {
            return false
        }
        return userID == avatarVideoUserID
            || (request.settings.avatarRole.category != .none && userID != agentTask?.agentUserID)
    }
}
