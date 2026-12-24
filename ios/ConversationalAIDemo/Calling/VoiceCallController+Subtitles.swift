// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import Foundation

/** Manages transcript visibility, interruption, and playback alignment. */
extension VoiceCallController {
    // MARK: - Subtitle Availability

    static let subtitleTimingUnavailableMessage =
        "The service did not provide playback timing for this response. Audio can continue, but synchronized subtitles are unavailable."

    /** whether an interrupt command is awaiting delivery confirmation */
    var isInterrupting: Bool { pendingInterrupt != nil }

    /** whether the current agent response can be interrupted */
    var canInterrupt: Bool {
        request?.settings.mode == .cascade && phase == .speaking && agentJoined
            && !isInterrupting && !isStartingAgent && !isUpdatingAgent
    }

    // MARK: - Playback Timing

    /** Registers playback metadata callbacks when subtitles need alignment. */
    func configureSubtitleAudioObserver() throws {
        if let observer = subtitleAudioObserver {
            _ = engine?.disableAudioFrameCallback(.remoteUser)
            _ = engine?.registerAudioFrameObserver(nil)
            observer.stop()
            subtitleAudioObserver = nil
        }
        guard agentSubtitleUsesAudioAlignment, let engine, let agentTask else {
            return
        }
        let taskID = agentTask.taskID
        let observer = SubtitleAudioFrameObserver(
            roomID: agentTask.identity.roomID,
            agentUserID: agentTask.agentUserID
        ) { [weak self] roundID, characterIndex in
            Task { @MainActor [weak self] in
                self?.advanceSubtitlePlayback(
                    roundID: String(roundID),
                    characterIndex: Int(characterIndex),
                    taskID: taskID
                )
            }
        }
        let registrationResult = engine.registerAudioFrameObserver(observer)
        let format = ByteRTCAudioFormat()
        format.sampleRate = .rateAuto
        format.channel = .auto
        let callbackResult =
            registrationResult == 0
            ? engine.enableAudioFrameCallback(.remoteUser, format: format) : nil
        if registrationResult == 0, callbackResult == 0 {
            subtitleAudioObserver = observer
        } else if registrationResult == 0 {
            _ = engine.disableAudioFrameCallback(.remoteUser)
            _ = engine.registerAudioFrameObserver(nil)
        }
        guard subtitleAudioObserver != nil else {
            throw CallError(message: "RTC could not enable playback-aligned subtitles.")
        }
    }

    // MARK: - Transcript Controls

    /** Drops displayed text, buffered packets, and callbacks before an old session can finish. */
    func clearConversation() {
        if let observer = subtitleAudioObserver {
            _ = engine?.disableAudioFrameCallback(.remoteUser)
            _ = engine?.registerAudioFrameObserver(nil)
            observer.stop()
            subtitleAudioObserver = nil
        }
        subtitleLines = []
        subtitleTurns = []
        previousAgentSubtitleLines = []
        subtitlePlaybackPositions = [:]
        interruptedRoundIDs = []
        conversationRoundID = nil
        hasConversationState = false
        pendingInterrupt = nil
        lastSpeechDate = nil
        hasLocalSpeech = false
    }

    /** Sends an interrupt command and waits for its delivery result. */
    func interrupt() {
        guard canInterrupt, let room, let agentTask else {
            return
        }
        do {
            let payload = try JSONSerialization.data(withJSONObject: [
                "Command": "interrupt"
            ])
            var packet = Data("ctrl".utf8)
            var length = UInt32(payload.count).bigEndian
            withUnsafeBytes(of: &length) { packet.append(contentsOf: $0) }
            packet.append(payload)
            let messageID = room.sendUserBinaryMessage(
                agentTask.agentUserID,
                message: packet,
                config: .reliableOrdered
            )
            logCallDiagnostic("interrupt_sent", data: ["messageID": messageID])
            guard messageID > 0 else {
                reportRecoverableError("Could not send the interrupt command (\(messageID)).")
                return
            }
            let turn = subtitleTurns.last(where: { $0.speaker == .agent })
            pendingInterrupt = PendingInterrupt(
                messageID: messageID,
                roundID: conversationRoundID ?? turn?.roundID,
                turnID: turn?.id
            )
        } catch {
            reportRecoverableError("Could not prepare the interrupt command: \(error.localizedDescription)")
        }
    }

    /** Toggles transcript visibility without changing agent configuration. */
    func toggleSubtitles() {
        guard canToggleSubtitles else { return }
        subtitlesEnabled.toggle()
    }

    // MARK: - Transcript Assembly

    /** Classifies a subtitle participant as local, agent, or unknown. */
    private func speaker(for userID: String?) -> SubtitleLine.Speaker {
        guard let userID, !retiredAgentUserIDs.contains(userID) else {
            return .unknown
        }
        if userID == identity?.userID {
            return .localUser
        }
        if userID == agentTask?.agentUserID || userID == avatarVideoUserID || userID.contains("voiceChat_") {
            return .agent
        }
        return .unknown
    }

    /** Merges an accepted subtitle packet into its conversation turn. */
    private func absorbSubtitle(_ entry: SubtitleEnvelope.Entry) {
        let speaker = speaker(for: entry.userID)
        guard speaker != .unknown else {
            return
        }
        if speaker == .agent, let roundID = entry.roundID, interruptedRoundIDs.contains(roundID) {
            return
        }

        // Realtime reuses round 0; paragraph boundaries distinguish responses.
        let usesParagraphBoundaries = request?.settings.mode == .endToEnd && entry.roundID == "0"
        let existingIndex: Int?
        if let roundID = entry.roundID, !usesParagraphBoundaries {
            existingIndex = subtitleTurns.firstIndex {
                $0.userID == entry.userID && $0.roundID == roundID
            }
        } else if let sequence = entry.sequence,
            let replayIndex = subtitleTurns.lastIndex(where: {
                $0.userID == entry.userID && $0.roundID == entry.roundID
                    && $0.entries.contains(where: { $0.sequence == sequence })
            })
        {
            existingIndex = replayIndex
        } else if let lastIndex = subtitleTurns.indices.last,
            subtitleTurns[lastIndex].userID == entry.userID,
            subtitleTurns[lastIndex].roundID == entry.roundID,
            !subtitleTurns[lastIndex].isComplete || subtitleTurns[lastIndex].entries.last == entry
        {
            // Missing or placeholder round IDs use the previous paragraph's
            // boundary.
            existingIndex = lastIndex
        } else {
            existingIndex = nil
        }

        let index: Int
        if let existingIndex {
            index = existingIndex
        } else {
            // Empty packets complete existing turns without creating bubbles.
            guard !entry.text.isEmpty else {
                return
            }
            subtitleTurns.append(
                SubtitleTurn(
                    userID: entry.userID,
                    roundID: entry.roundID,
                    speaker: speaker,
                    usesDeltas: speaker == .agent && agentSubtitleUsesDeltas,
                    usesAudioAlignment: speaker == .agent && agentSubtitleUsesAudioAlignment,
                    playbackCharacterIndex: entry.roundID.flatMap { subtitlePlaybackPositions[$0] }
                )
            )
            index = subtitleTurns.count - 1
        }
        guard !subtitleTurns[index].isInterrupted, subtitleTurns[index].absorb(entry) else {
            return
        }
        if subtitleTurns.count > 40 {
            let excess = subtitleTurns.count - 40
            subtitleTurns.removeFirst(excess)
        }
        publishSubtitleLines()
    }

    /** Publishes the latest nonempty transcript bubbles when they change. */
    private func publishSubtitleLines() {
        // Audio-aligned turns can be buffered before their first played
        // character.
        let lines = Array(
            (previousAgentSubtitleLines + subtitleTurns.map(\.line).filter { !$0.text.isEmpty })
                .suffix(40)
        )
        if subtitleLines != lines { subtitleLines = lines }
    }

    /** Advances subtitle text to the matching agent's playback position. */
    private func advanceSubtitlePlayback(roundID: String, characterIndex: Int, taskID: String) {
        guard agentSubtitleUsesAudioAlignment, agentTask?.taskID == taskID,
            let agentTask, !retiredAgentUserIDs.contains(agentTask.agentUserID),
            [.connecting, .ready, .listening, .speaking].contains(phase),
            !interruptedRoundIDs.contains(roundID),
            characterIndex > (subtitlePlaybackPositions[roundID] ?? -1)
        else {
            return
        }
        // Audio may arrive first; retain its cursor for later subtitle text.
        subtitlePlaybackPositions[roundID] = characterIndex
        if subtitlePlaybackPositions.count > 40,
            let oldest = subtitlePlaybackPositions.keys.min(by: {
                (UInt32($0) ?? 0) < (UInt32($1) ?? 0)
            })
        {
            subtitlePlaybackPositions.removeValue(forKey: oldest)
        }
        for index in subtitleTurns.indices
        where subtitleTurns[index].speaker == .agent
            && subtitleTurns[index].roundID == roundID && !subtitleTurns[index].isInterrupted
        {
            subtitleTurns[index].playbackCharacterIndex = characterIndex
        }
        publishSubtitleLines()
    }

    /** Marks the targeted agent turn interrupted and republishes subtitles. */
    func interruptSubtitles(roundID: String?, turnID: String? = nil) {
        if let roundID {
            interruptedRoundIDs.insert(roundID)
            for index in subtitleTurns.indices
            where subtitleTurns[index].speaker == .agent
                && subtitleTurns[index].roundID == roundID
            {
                subtitleTurns[index].isInterrupted = true
            }
        } else if let index = subtitleTurns.lastIndex(where: {
            $0.speaker == .agent && (turnID == nil || $0.id == turnID)
        }) {
            subtitleTurns[index].isInterrupted = true
            if let roundID = subtitleTurns[index].roundID {
                interruptedRoundIDs.insert(roundID)
            }
        }
        publishSubtitleLines()
    }

    /** Decodes and merges subtitle packets without logging their text. */
    func handleSubtitleEvent(_ payload: String) {
        guard let data = payload.data(using: .utf8),
            let envelope = try? JSONDecoder().decode(SubtitleEnvelope.self, from: data),
            let entries = envelope.data
        else {
            #if DEBUG
                print("[DEBUG] [VoiceCall] Could not decode a subtitle message.")
            #endif
            return
        }
        for entry in entries {
            absorbSubtitle(entry)
        }
    }
}
