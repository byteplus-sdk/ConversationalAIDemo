// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import Foundation

/** Coordinates agent readiness, replacement, and each call's deadline. */
extension VoiceCallController {
    // MARK: - Readiness and Call Deadline

    /** Marks the agent ready and starts its call's monotonic deadline. */
    func agentReady() {
        guard [.connecting, .ready, .listening, .speaking].contains(phase),
            !agentJoined, identity != nil,
            let task = agentTask, !retiredAgentUserIDs.contains(task.agentUserID)
        else {
            return
        }
        agentJoined = true
        phase = .ready
        print("[INFO] [VoiceCall] Agent joined the RTC room.")
        readyTimeout?.cancel()
        readyDate = Date()
        logCallDiagnostic("agent_ready")
        completeAgentTransitionIfReady()
        guard callDeadline == nil else {
            updateCallLimit()
            return
        }
        // Every agent restart is a fresh call; reconnect callbacks must not extend it.
        let deadline = CallClock.now + TimeInterval(Self.callDuration)
        callDeadline = deadline
        countdown = Task {
            while !Task.isCancelled, callDeadline == deadline {
                updateCallLimit()
                guard !Task.isCancelled, callDeadline == deadline else {
                    return
                }
                do {
                    let interval = max(0, min(1, deadline - CallClock.now))
                    try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                } catch { return }
            }
        }
    }

    /** Refreshes the remaining duration and ends calls past their deadline. */
    func updateCallLimit() {
        guard let callDeadline,
            [.connecting, .ready, .listening, .speaking].contains(phase)
        else {
            return
        }
        let remaining = callDeadline - CallClock.now
        guard remaining > 0 else {
            secondsRemaining = 0
            hasReachedCallLimit = true
            finish()
            return
        }
        secondsRemaining = min(Self.callDuration, Int(ceil(remaining)))
    }

    /** Clears the old deadline for an agent restart, new call, or completed hangup. */
    func resetCallLimit() {
        countdown?.cancel()
        countdown = nil
        callDeadline = nil
        secondsRemaining = Self.callDuration
    }

    // MARK: - Agent Startup

    /** Ends the call if the matching agent does not join within 45 seconds. */
    func waitForAgentJoin(_ task: VoiceAgentTask) {
        readyTimeout?.cancel()
        guard [.connecting, .ready, .listening, .speaking].contains(phase),
            agentTask?.taskID == task.taskID, !agentJoined
        else {
            return
        }
        readyTimeout = Task {
            do { try await Task.sleep(nanoseconds: 45 * 1_000_000_000) } catch { return }
            guard agentTask?.taskID == task.taskID, !agentJoined,
                [.connecting, .ready, .listening, .speaking].contains(phase)
            else {
                return
            }
            print("[ERROR] [VoiceCall] Agent did not join the RTC room within 45 seconds.")
            finish(error: "The agent did not join the RTC room within 45 seconds.")
        }
    }

    /** Tracks the in-flight start request while call controls are locked. */
    func startAgent(task: VoiceAgentTask, configuration: VoiceAgentConfiguration) async throws {
        resetCallLimit()
        hasReachedCallLimit = false
        isStartingAgent = true
        defer { isStartingAgent = false }
        try await agentService.start(task: task, configuration: configuration)
    }

    /** Reconciles capture after both the start response and RTC join arrive. */
    private func completeAgentTransitionIfReady() {
        guard [.ready, .listening, .speaking].contains(phase),
            agentJoined, !isStartingAgent, agentReplacement == nil
        else {
            return
        }
        // A system-initiated capture change may have arrived during the start request.
        synchronizeAgentVideoSource()
        if agentReplacement == nil { isUpdatingAgent = false }
    }

    // MARK: - Agent Replacement

    /** Replaces the agent when its active video input needs to change. */
    func synchronizeAgentVideoSource() {
        updateCallLimit()
        guard [.ready, .listening, .speaking].contains(phase),
            let configuration = preparedAgentConfiguration,
            configuration.allowsVideoUnderstanding,
            let currentRoom = room, let identity,
            agentJoined, !isStartingAgent, agentReplacement == nil,
            let videoInputEnabled = settledVideoInputEnabled,
            agentVideoInputEnabled != videoInputEnabled
        else {
            return
        }
        logCallDiagnostic(
            "agent_replacement_requested",
            data: [
                "reason": "capture_change", "previousVisionEnabled": agentVideoInputEnabled,
                "requestedVisionEnabled": videoInputEnabled,
            ]
        )
        isUpdatingAgent = true
        resetCallLimit()
        hasReachedCallLimit = false
        readyTimeout?.cancel()
        agentJoined = false
        if let oldTask = agentTask { retiredAgentUserIDs.insert(oldTask.agentUserID) }
        clearConversation()
        retiredAudioStreamIDs.formUnion(remoteAudioStreamIDs)
        remoteAudioStreamIDs = []
        // Silence and discard the previous session before waiting for backend stop.
        guard engine?.setPlaybackVolume(0) == 0,
            currentRoom.subscribeAllStreamsAudio(false) == 0
        else {
            finish(error: "Could not stop the previous agent's audio.")
            return
        }
        let initialStart = operation
        agentReplacement = Task { @MainActor in
            defer {
                MainQueueCompatibility.run {
                    self.agentReplacement = nil
                    self.completeAgentTransitionIfReady()
                }
            }
            // The RTC join can arrive before the initial HTTP start has
            // returned.
            await initialStart?.value
            updateCallLimit()
            do {
                guard room === currentRoom, self.identity?.roomID == identity.roomID,
                    [.ready, .listening, .speaking].contains(phase)
                else {
                    return
                }
                phase = .ready
                if agentStartAttempted, let oldTask = agentTask {
                    try await agentService.stop(task: oldTask)
                    agentStartAttempted = false
                    agentTask = nil
                }
                updateCallLimit()
                guard room === currentRoom, self.identity?.roomID == identity.roomID,
                    [.ready, .listening, .speaking].contains(phase)
                else {
                    return
                }

                if let streamID = remoteVideoStreamID {
                    _ = engine?.setRemoteVideoCanvas(streamID, withCanvas: nil)
                    _ = currentRoom.subscribeStreamVideo(streamID, subscribe: false)
                }
                remoteVideoStreamID = nil

                // Re-read after stop to use the latest requested input.
                // Camera and screen share the same vision-enabled payload.
                let enableVideo = activeVideoSource != nil
                let task = VoiceAgentTask(identity: identity, mode: configuration.mode)
                agentTask = task
                agentVideoInputEnabled = enableVideo
                try configureSubtitleAudioObserver()
                guard engine?.setPlaybackVolume(100) == 0 else {
                    throw CallError(message: "Could not restore audio for the new agent.")
                }
                agentStartAttempted = true
                try await startAgent(
                    task: task,
                    configuration: configuration.withVideoInputEnabled(enableVideo)
                )
                // Hangup waits for this start, then stops this exact task.
                updateCallLimit()
                guard room === currentRoom,
                    [.ready, .listening, .speaking].contains(phase)
                else {
                    return
                }
                // Reconcile later changes after both the response and RTC join.
                waitForAgentJoin(task)
            } catch {
                guard [.ready, .listening, .speaking].contains(phase) else {
                    return
                }
                // An unconfirmed stop must not create a second active agent.
                finish(error: "Could not update video understanding. \(error.localizedDescription)")
            }
        }
    }
}
