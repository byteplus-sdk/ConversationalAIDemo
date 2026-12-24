// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/** Defines subtitle packets, assembled turns, and displayed transcript lines. */
extension VoiceCallController {
    // MARK: - Wire Payload

    /** SubtitleEnvelope groups subtitle entries received in one message. */
    struct SubtitleEnvelope: Decodable {
        /** Entry represents one subtitle packet and its text boundaries. */
        struct Entry: Decodable, Equatable {
            var text: String
            var definite: Bool?
            let userID: String?
            var paragraph: Bool?
            let roundID: String?
            let sequence: String?
            var firstCharacterPosition: Int?
            var lastCharacterPosition: Int?

            /** CodingKeys maps subtitle fields to their wire names. */
            private enum CodingKeys: String, CodingKey {
                case text
                case definite
                case userID = "userId"
                case paragraph
                case roundID = "roundId"
                case sequence
                case firstCharacterPosition = "firstCharPos"
                case lastCharacterPosition = "lastCharPos"
            }

            /** Decodes subtitle text, flags, and normalized identifiers. */
            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                text = try container.decode(String.self, forKey: .text)
                definite = try container.decodeIfPresent(Bool.self, forKey: .definite)
                paragraph = try container.decodeIfPresent(Bool.self, forKey: .paragraph)
                userID = MessageDecoding.string(from: container, forKey: .userID)
                roundID = MessageDecoding.string(from: container, forKey: .roundID)
                sequence = MessageDecoding.string(from: container, forKey: .sequence)
                firstCharacterPosition = MessageDecoding.string(from: container, forKey: .firstCharacterPosition).flatMap(Int.init)
                lastCharacterPosition = MessageDecoding.string(from: container, forKey: .lastCharacterPosition).flatMap(Int.init)
            }
        }

        let data: [Entry]?
    }

    // MARK: - Turn Assembly

    /** SubtitleTurn assembles packets into one displayed conversation turn. */
    struct SubtitleTurn {
        let id = UUID().uuidString
        let userID: String?
        let roundID: String?
        let speaker: SubtitleLine.Speaker
        let usesDeltas: Bool
        let usesAudioAlignment: Bool
        var entries: [SubtitleEnvelope.Entry] = []
        var isInterrupted = false
        var playbackCharacterIndex: Int?
        var alignedCharacters: [Int: Unicode.Scalar] = [:]

        var isComplete: Bool {
            entries.last?.paragraph == true
        }

        /** Merges a packet and returns whether the turn's content changed. */
        mutating func absorb(_ entry: SubtitleEnvelope.Entry) -> Bool {
            // Sequences identify packets; replays must not append text again.
            if let sequence = entry.sequence,
                let index = entries.firstIndex(where: { $0.sequence == sequence })
            {
                let previous = entries[index]
                var update = entry
                if update.text.isEmpty || (previous.definite == true && update.definite != true && !previous.text.isEmpty) {
                    update.text = previous.text
                    update.firstCharacterPosition = previous.firstCharacterPosition
                    update.lastCharacterPosition = previous.lastCharacterPosition
                }
                // Completion may arrive before this sequence's text.
                if previous.definite == true { update.definite = true }
                if previous.paragraph == true { update.paragraph = true }
                if update.firstCharacterPosition == nil { update.firstCharacterPosition = previous.firstCharacterPosition }
                if update.lastCharacterPosition == nil { update.lastCharacterPosition = previous.lastCharacterPosition }
                guard previous != update else {
                    return false
                }
                entries[index] = update
            } else if entry.sequence == nil, entries.last == entry {
                return false
            } else if let sequence = entry.sequence.flatMap(Int.init),
                let index = entries.firstIndex(where: {
                    guard let other = $0.sequence.flatMap(Int.init) else {
                        return false
                    }
                    return other > sequence
                })
            {
                entries.insert(entry, at: index)
            } else {
                entries.append(entry)
            }
            if usesAudioAlignment {
                alignedCharacters = [:]
                for entry in entries {
                    guard let first = entry.firstCharacterPosition, let last = entry.lastCharacterPosition,
                        first >= 0, last >= first
                    else {
                        continue
                    }
                    // RTC indices count code points, not bytes or graphemes.
                    for (offset, scalar) in entry.text.unicodeScalars.enumerated() {
                        guard offset <= last - first else {
                            break
                        }
                        alignedCharacters[first + offset] = scalar
                    }
                }
            }
            return true
        }

        var line: SubtitleLine {
            if usesAudioAlignment {
                var scalars = String.UnicodeScalarView()
                if let playbackCharacterIndex {
                    var index = 0
                    // Wait for missing text before joining later packets.
                    while index <= playbackCharacterIndex, let scalar = alignedCharacters[index] {
                        scalars.append(scalar)
                        index += 1
                    }
                }
                let finalIndex = entries.compactMap(\.lastCharacterPosition).max()
                let playbackComplete =
                    finalIndex.map {
                        (playbackCharacterIndex ?? -1) >= $0 && scalars.count > $0
                    } ?? false
                return SubtitleLine(
                    id: id,
                    speaker: speaker,
                    text: String(scalars),
                    isFinal: isComplete && playbackComplete,
                    isInterrupted: isInterrupted
                )
            }
            var completedText = ""
            var currentText = ""
            var previousCompleted = false
            for entry in entries {
                let completed =
                    entry.paragraph == true
                    || (speaker == .agent && !usesDeltas && entry.definite == true)
                if entry.text.isEmpty {
                    previousCompleted = previousCompleted || completed
                    continue
                }
                // The previous packet's boundary decides whether this is a new
                // segment.
                if previousCompleted {
                    completedText += currentText
                    currentText = ""
                }
                if speaker == .agent && usesDeltas {
                    currentText += entry.text
                } else {
                    currentText = entry.text
                }
                previousCompleted = completed
            }
            return SubtitleLine(
                id: id,
                speaker: speaker,
                text: completedText + currentText,
                isFinal: isComplete,
                isInterrupted: isInterrupted
            )
        }
    }

    // MARK: - Interrupt Delivery

    /** PendingInterrupt tracks delivery of one agent interrupt command. */
    struct PendingInterrupt {
        let messageID: Int64
        let roundID: String?
        let turnID: String?
    }

    // MARK: - Display Model

    /** SubtitleLine represents a displayed transcript bubble. */
    struct SubtitleLine: Identifiable, Equatable {
        /**
         Speaker distinguishes local, agent, and unrecognized participants.
         */
        enum Speaker {
            case localUser
            case agent
            case unknown
        }

        /** the stable identity of the transcript bubble */
        let id: String
        /** the participant category associated with the text */
        let speaker: Speaker
        /** the subtitle text currently available for display */
        var text: String
        /** whether the turn's text and required playback are complete */
        var isFinal: Bool
        /** whether an interrupt command ended this turn */
        var isInterrupted: Bool
    }
}
