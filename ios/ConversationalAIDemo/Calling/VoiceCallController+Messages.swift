// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import Foundation

/** Decodes RTC messages and applies conversation stages and provider errors. */
extension VoiceCallController {
    // MARK: - Wire Decoding

    /** MessageDecoding normalizes numeric and string message identifiers. */
    enum MessageDecoding {
        /** Decodes a string or numeric value as a message identifier. */
        static func string<Key: CodingKey>(
            from container: KeyedDecodingContainer<Key>,
            forKey key: Key
        ) -> String? {
            if let string = try? container.decodeIfPresent(String.self, forKey: key) {
                return string
            }
            if let int = try? container.decodeIfPresent(Int.self, forKey: key) {
                return String(int)
            }
            if let double = try? container.decodeIfPresent(Double.self, forKey: key) {
                return String(double)
            }
            return nil
        }
    }

    /** ConversationEnvelope represents an agent conversation-stage event. */
    private struct ConversationEnvelope: Decodable {
        /** StagePayload describes a conversation stage and its status code. */
        struct StagePayload: Decodable {
            let code: Int?
            let description: String?

            /** CodingKeys maps the stage fields to their wire names. */
            private enum CodingKeys: String, CodingKey {
                case code = "Code"
                case description = "Description"
            }
        }

        let stage: StagePayload?
        let roundID: String?

        /** CodingKeys maps the conversation fields to their wire names. */
        private enum CodingKeys: String, CodingKey {
            case stage = "Stage"
            case roundID = "RoundID"
        }

        /** Decodes the stage and normalizes its optional round identifier. */
        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            stage = try container.decodeIfPresent(StagePayload.self, forKey: .stage)
            roundID = MessageDecoding.string(from: container, forKey: .roundID)
        }
    }

    // MARK: - Message Handling

    /** Records event IDs and provider errors, not subtitle text or full RTC payloads. */
    private func logConversationDiagnostic(_ payload: String, from userID: String, disposition: String) {
        guard let data = payload.data(using: .utf8),
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return }
        let error = object["ErrorInfo"] as? [String: Any] ?? [:]
        let stage = object["Stage"] as? [String: Any] ?? [:]
        let errorCode = (error["ErrorCode"] as? NSNumber)?.intValue ?? Int(error["ErrorCode"] as? String ?? "") ?? 0
        var fields: [String: Any] = ["senderUserID": userID, "disposition": disposition, "errorCode": errorCode]
        fields["eventRoundID"] = object["RoundID"]
        fields["eventTaskID"] = object["TaskId"] ?? object["TaskID"]
        fields["eventRequestID"] = error["RequestId"] ?? error["RequestID"] ?? object["RequestId"] ?? object["RequestID"]
        fields["stageCode"] = stage["Code"]
        if errorCode != 0 {
            fields["reason"] = error["Reason"] as? String
        }
        logCallDiagnostic("conversation_event", data: fields, level: errorCode == 0 ? "INFO" : "ERROR")
    }

    /** Extracts the type and bounded payload from an RTC binary message. */
    private func parseTLVMessage(_ data: Data) -> (type: String, value: String)? {
        guard data.count >= 8 else {
            #if DEBUG
                print("[DEBUG] [VoiceCall] Ignored a truncated RTC message header (\(data.count) bytes).")
            #endif
            return nil
        }
        let type = String(decoding: data.prefix(4), as: UTF8.self)
        let lengthBytes = data.dropFirst(4).prefix(4)
        let length = lengthBytes.reduce(0) { ($0 << 8) | Int($1) }
        let payload = data.dropFirst(8)
        guard payload.count >= length else {
            #if DEBUG
                print("[DEBUG] [VoiceCall] RTC message length mismatch (expected: \(length), received: \(payload.count)).")
            #endif
            return nil
        }
        let value = String(decoding: payload.prefix(length), as: UTF8.self)
        return (type, value)
    }

    /** Applies conversation stages and provider failures to the active call. */
    func handleConversationEvent(_ payload: String) {
        guard [.connecting, .ready, .listening, .speaking].contains(phase) else {
            return
        }
        if let data = payload.data(using: .utf8),
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let error = object["ErrorInfo"] as? [String: Any]
        {
            let errorCode =
                (error["ErrorCode"] as? NSNumber)?.intValue
                ?? Int(error["ErrorCode"] as? String ?? "") ?? 0
            let reason = String((error["Reason"] as? String ?? "Unknown agent error").prefix(1000))
            if errorCode != 0 {
                let errorMessage = "Agent error \(errorCode): \(reason)"
                if errorCode == 1000002, reason.hasPrefix("preParamCheck:unknown fields:") {
                    // RTC can keep serving audio after reporting unused request
                    // parameters.
                    // Do not end the call or let this warning mask a later
                    // provider failure.
                    #if DEBUG
                        print("[DEBUG] [VoiceCall] Agent reported ignored configuration fields (\(errorCode)); continuing the call.")
                    #endif
                } else if errorCode == 1000002 {
                    // Invalid configuration cannot recover with more audio.
                    print("[ERROR] [VoiceCall] Agent configuration failed (\(errorCode)).")
                    finish(error: errorMessage)
                    return
                } else if errorCode == 1004002, reason.contains("InvalidEndpoint.ClosedEndpoint") {
                    // This task cannot answer while its configured LLM endpoint is unavailable.
                    let model = request?.settings.llmModel.rawValue ?? "Selected model"
                    print("[ERROR] [VoiceCall] The selected LLM endpoint is closed or unavailable.")
                    finish(
                        error: """
                            The endpoint for \(model) is closed or unavailable. Reopen it in ModelArk or configure an active endpoint for this model.
                            \(errorMessage)
                            """
                    )
                    return
                } else {
                    reportRecoverableError(errorMessage)
                }
                // A nonfatal error can accompany a valid conversation stage.
            }
        }
        guard let data = payload.data(using: .utf8),
            let envelope = try? JSONDecoder().decode(ConversationEnvelope.self, from: data)
        else {
            #if DEBUG
                print("[DEBUG] [VoiceCall] Could not decode a conversation message.")
            #endif
            return
        }
        guard let code = envelope.stage?.code else {
            return
        }
        guard (1...5).contains(code) else {
            return
        }
        hasConversationState = true
        if code == 4 {
            interruptSubtitles(roundID: envelope.roundID ?? conversationRoundID)
            if pendingInterrupt?.roundID == (envelope.roundID ?? conversationRoundID) {
                pendingInterrupt = nil
            }
        }
        // Older rounds must not change the current speaking state.
        if let incoming = envelope.roundID.flatMap(Int.init),
            let current = conversationRoundID.flatMap(Int.init), incoming < current
        {
            return
        }
        if let roundID = envelope.roundID { conversationRoundID = roundID }
        if code != 4, let roundID = envelope.roundID, interruptedRoundIDs.contains(roundID) {
            return
        }
        if code == 5, agentSubtitleUsesAudioAlignment, let roundID = envelope.roundID,
            subtitlePlaybackPositions[roundID] == nil,
            subtitleTurns.contains(where: { $0.speaker == .agent && $0.roundID == roundID })
        {
            reportRecoverableError(Self.subtitleTimingUnavailableMessage)
        }
        switch code {
        case 1:
            if phase != .connecting { phase = .listening }
        case 2:
            if phase != .connecting { phase = .ready }
        case 3:
            if [.ready, .listening, .speaking].contains(phase) {
                phase = .speaking
            }
        case 4, 5:
            if phase == .speaking {
                phase = .ready
            }
        default:
            break
        }
    }

    /**
     Routes accepted RTC binary messages to conversation or subtitle logic.
     */
    func handleBinaryMessage(_ data: Data, from userID: String, in rtcRoom: ByteRTCRoom) {
        guard room === rtcRoom else {
            return
        }
        guard !retiredAgentUserIDs.contains(userID) else {
            if let tlv = parseTLVMessage(data), tlv.type == "conv" {
                logConversationDiagnostic(tlv.value, from: userID, disposition: "ignored_retired_agent")
            }
            return
        }
        guard phase != .ending, phase != .ended, phase != .failed else {
            if let tlv = parseTLVMessage(data), tlv.type == "conv" {
                logConversationDiagnostic(tlv.value, from: userID, disposition: "ignored_ending_call")
            }
            return
        }
        guard let tlv = parseTLVMessage(data) else {
            return
        }
        switch tlv.type {
        case "conv":
            logConversationDiagnostic(tlv.value, from: userID, disposition: "received")
            handleConversationEvent(tlv.value)
        case "subv":
            handleSubtitleEvent(tlv.value)
        default:
            break
        }
    }
}
