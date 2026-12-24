// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import Foundation

/**
 SubtitleAudioFrameObserver reads playback positions without retaining PCM.
 */
final class SubtitleAudioFrameObserver: NSObject, ByteRTCAudioFrameObserver, @unchecked Sendable {
    private let roomID: String
    private let agentUserID: String
    private let onPosition: @Sendable (UInt32, UInt32) -> Void
    private let queue = DispatchQueue(label: "subtitle-audio-positions", qos: .userInitiated)

    // Mutable state is confined to this queue, never the playback or main
    // thread.
    private var isActive = true
    private var lastPositionMetadata: Data?

    /**
     Creates an observer for one agent's room and playback-position events.
     */
    init(
        roomID: String,
        agentUserID: String,
        onPosition: @escaping @Sendable (UInt32, UInt32) -> Void
    ) {
        self.roomID = roomID
        self.agentUserID = agentUserID
        self.onPosition = onPosition
        super.init()
    }

    // MARK: - ByteRTCAudioFrameObserver

    /** Reads bounded timing metadata from the matching agent's audio frame. */
    func onRemoteUserAudioFrame(
        _ streamID: String,
        info: ByteRTCStreamInfo,
        audioFrame: ByteRTCAudioFrame
    ) {
        guard info.roomId == roomID, info.userId == agentUserID else {
            return
        }
        let extraInfo: Data? = audioFrame.extraInfo
        let metadataCount = extraInfo?.count ?? 0
        let metadata = Data((extraInfo ?? Data()).prefix(256))

        // Copy bounded metadata; never retain the frame or read its PCM buffer.
        queue.async { [self] in
            guard isActive else {
                return
            }
            // SubtitleMode 2 stores big-endian round and character indices.
            // https://docs.byteplus.com/docs/byteplus-rtc/docs-1337284#8c3d69df
            if metadataCount == 8, metadata != lastPositionMetadata {
                let roundID = metadata.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
                let characterIndex = metadata.suffix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
                lastPositionMetadata = metadata
                if characterIndex != UInt32.max { onPosition(roundID, characterIndex) }
            }
        }
    }

    /** Stops subsequent playback-position delivery on the observer queue. */
    func stop() {
        queue.async { [self] in
            guard isActive else {
                return
            }
            isActive = false
        }
    }

    /** Ignores recording frames because alignment uses remote playback. */
    func onRecord(_ audioFrame: ByteRTCAudioFrame) {}
    /** Ignores mixed playback because alignment uses per-user frames. */
    func onPlaybackAudioFrame(_ audioFrame: ByteRTCAudioFrame) {}
    /** Ignores mixed audio because it has no per-agent playback cursor. */
    func onMixedAudioFrame(_ audioFrame: ByteRTCAudioFrame) {}
    /** Ignores capture mixes because alignment uses remote playback. */
    func onCaptureMixedAudioFrame(_ audioFrame: ByteRTCAudioFrame) {}
}
