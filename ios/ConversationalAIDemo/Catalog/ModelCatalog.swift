// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/** Adds the standard provider catalog and language-specific voice choices. */
extension CharacterConfigurationOptions {
    // MARK: - Constants

    /** the default provider and avatar choices for cascade characters */
    static let standard = Self(
        tts: [
            .seedTTS2: SeedTTS2Voice.standardVoices.map(VoiceType.seedTTS2),
            .seedTTS1: SeedTTS1Voice.standardVoices.map(VoiceType.seedTTS1),
            .amazonPolly: [.amazonPolly(voice: .matthew)],
            .aiGateway: [],
        ],
        llm: [
            .modelArk: ModelArkLLMModel.allCases.map(LLMModel.modelArk),
            .openAI: [.openAI(model: .gpt4o), .openAI(model: .gpt51)],
            .google: GoogleLLMModel.allCases.map(LLMModel.google),
            .custom: [],
        ],
        asr: [
            .seedASR2: [.seedASR2(model: .seedASR2)],
            .seedASR1: [.seedASR1(model: .seedASR1)],
            .awsTranscribe: [.awsTranscribe(model: .awsTranscribe)],
            .aiGateway: [],
        ],
        avatar: .standard
    )

    // MARK: - Language Options

    /** Builds the provider choices and ordered voices for a language helper. */
    static func forLanguage(_ language: ProfileLanguage) -> Self {
        var options = standard
        options.tts = languageVoices(language)
        if language != .russian {
            options.tts[.google] = GoogleTTSVoice.allCases.map(VoiceType.google)
        }
        options.tts[.aiGateway] = []
        options.asr[.googleV1] = [.google(model: .speechToTextV1)]
        options.asr[.googleV2] = [.google(model: .speechToTextV2)]
        switch language {
        case .cantonese, .thai, .arabic:
            options.asr[.googleV2] = nil
        case .vietnamese, .french, .italian:
            options.asr[.googleV1] = nil
        case .russian:
            options.asr[.seedASR1] = nil
        default:
            break
        }
        return options
    }

    /** Returns the synthesis voices available for the selected language. */
    private static func languageVoices(
        _ language: ProfileLanguage
    ) -> [VoiceCategory: [VoiceType]] {
        switch language {
        case .cantonese:
            return [
                .seedTTS1: [.seedTTS1(voice: .cantonese)]
            ]
        case .japanese:
            return [
                .seedTTS2: [.seedTTS2(voice: .minimi)],
                .seedTTS1: [
                    .seedTTS1(voice: .satomi), .seedTTS1(voice: .masao), .seedTTS1(voice: .tsuki),
                    .seedTTS1(voice: .akemi), .seedTTS1(voice: .hikaru),
                ],
                .amazonPolly: [.amazonPolly(voice: .mizuki), .amazonPolly(voice: .takumi)],
            ]
        case .korean:
            return [
                .seedTTS2: [.seedTTS2(voice: .jihoon)],
                .amazonPolly: [.amazonPolly(voice: .seoyeon)],
            ]
        case .vietnamese, .thai, .arabic:
            return [:]
        case .indonesian:
            return [
                .seedTTS2: [.seedTTS2(voice: .vivi), .seedTTS2(voice: .mindy), .seedTTS2(voice: .jess), .seedTTS2(voice: .han)]
            ]
        case .hindi:
            return [
                .amazonPolly: [.amazonPolly(voice: .aditi)]
            ]
        case .spanish:
            return [
                .seedTTS2: [
                    .seedTTS2(voice: .vivi), .seedTTS2(voice: .mindy), .seedTTS2(voice: .tracy), .seedTTS2(voice: .jess),
                    .seedTTS2(voice: .pinky), .seedTTS2(voice: .felipe), .seedTTS2(voice: .sandy),
                ],
                .seedTTS1: [
                    .seedTTS1(voice: .kazune), .seedTTS1(voice: .haruko), .seedTTS1(voice: .hiroshi),
                    .seedTTS1(voice: .satomi), .seedTTS1(voice: .masao), .seedTTS1(voice: .tsuki),
                    .seedTTS1(voice: .lucia),
                ],
                .amazonPolly: [.amazonPolly(voice: .conchita), .amazonPolly(voice: .lucia), .amazonPolly(voice: .enrique)],
            ]
        case .portuguese:
            return [
                .seedTTS2: [.seedTTS2(voice: .mindy), .seedTTS2(voice: .jess)],
                .amazonPolly: [.amazonPolly(voice: .camila), .amazonPolly(voice: .vitoria), .amazonPolly(voice: .ricardo)],
            ]
        case .french:
            return [
                .seedTTS2: [.seedTTS2(voice: .maurice)],
                .amazonPolly: [.amazonPolly(voice: .celine), .amazonPolly(voice: .lea), .amazonPolly(voice: .mathieu)],
            ]
        case .german:
            return [
                .seedTTS2: [.seedTTS2(voice: .sven)],
                .amazonPolly: [.amazonPolly(voice: .marlene), .amazonPolly(voice: .vicki), .amazonPolly(voice: .hans)],
            ]
        case .italian:
            return [
                .amazonPolly: [.amazonPolly(voice: .carla), .amazonPolly(voice: .bianca), .amazonPolly(voice: .giorgio)]
            ]
        case .russian:
            return [
                .amazonPolly: [.amazonPolly(voice: .tatyana), .amazonPolly(voice: .maxim)]
            ]
        }
    }
}

/** Adds the initial configuration for a user-customized character. */
extension AppSettings.CharacterConfiguration {
    // MARK: - Constants

    /** the editable defaults used before a custom character is configured */
    static let customDefaults = Self(
        prompt: "",
        welcomeSpeech: "",
        voiceType: .seedTTS2(voice: .opal),
        llmModel: .modelArk(model: .seed21Turbo),
        asrModel: .seedASR2(model: .seedASR2),
        avatarRole: AvatarRole()
    )
}
