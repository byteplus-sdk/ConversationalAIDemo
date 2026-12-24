// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

/**
 CharacterConfigurationOptions groups the choices available to a character.
 */
struct CharacterConfigurationOptions {
    // Missing keys hide categories; empty lists enable form-only categories.
    /** the available cascade or realtime voices grouped by provider */
    var tts: [VoiceCategory: [VoiceType]]
    /** the available language models grouped by provider */
    var llm: [LLMCategory: [LLMModel]]
    /** the available recognition models grouped by provider */
    var asr: [ASRCategory: [ASRModel]]
    /** the available avatar categories, presets, and providers */
    var avatar: AvatarOptions

    /** AvatarOptions groups the avatar choices available to a character. */
    struct AvatarOptions {
        /** the enabled avatar categories */
        var categories: [AvatarRole.Category]
        /** the available built-in avatar presets */
        var presets: [AvatarRole.Preset]
        /** the providers available for custom avatars */
        var providers: [AvatarRole.Provider]

        // MARK: - Constants

        /** the avatar choices offered for standard cascade characters */
        static let standard = Self(
            categories: [.none, .akool, .custom],
            presets: [.akool],
            providers: [.akool]
        )

        /** the avatar choices supported by the hosted realtime deployment */
        static let realtime = standard
    }

    // MARK: - Constants

    /** the voice and avatar choices supported by end-to-end mode */
    static let endToEnd = Self(
        tts: [.realtime: RealtimeVoice.allCases.map(VoiceType.realtime)],
        llm: [:],
        asr: [:],
        avatar: .realtime
    )
}
