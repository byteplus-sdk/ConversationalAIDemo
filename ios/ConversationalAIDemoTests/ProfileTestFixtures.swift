import Testing
@testable import ConversationalAIDemo

/** Explicit profile and language contracts, independent of carousel positions and catalogue filtering. */
enum ProfileTestFixtures {
    static let googleVoiceNames = [
        "Achernar", "Achird", "Algenib", "Algieba", "Alnilam", "Aoede", "Autonoe",
        "Callirrhoe", "Charon", "Despina", "Enceladus", "Erinome", "Fenrir", "Gacrux",
        "Iapetus", "Kore", "Laomedeia", "Leda", "Orus", "Pulcherrima", "Puck",
        "Rasalgethi", "Sadachbia", "Sadaltager", "Schedar", "Sulafat", "Umbriel",
        "Vindemiatrix", "Zephyr", "Zubenelgenubi",
    ]

    static let googleTTSLanguages = languages.filter { $0.language != .russian }

    static let regular: [PresetProfileContract] = [
        .init(
            profile: .aiAssistant,
            identifier: "ai-assistant",
            image: "backgroundAiAssistant",
            voice: .pearl,
            avatar: .none,
            promptMarker: "all-around super assistant",
            greetingMarker: "AI assistant"
        ),
        .init(
            profile: .aiTutor,
            identifier: "ai-tutor",
            image: "backgroundAiTutor",
            voice: .sophie,
            avatar: .akool,
            promptMarker: "professional and patient tutor",
            greetingMarker: "AI tutoring teacher"
        ),
        .init(
            profile: .screenReadingAssistant,
            identifier: "screen-reading-assistant",
            image: "backgroundScreenReadingAssistant",
            voice: .quentin,
            avatar: .none,
            promptMarker: "screen sharing comprehension",
            greetingMarker: "Screen Reader"
        ),
        .init(
            profile: .aiCompanion,
            identifier: "ai-companion",
            image: "backgroundAiCompanion",
            voice: .nadia,
            avatar: .none,
            promptMarker: "romantic virtual girlfriend",
            greetingMarker: "waiting for you"
        ),
        .init(
            profile: .aiCustomerService,
            identifier: "ai-customer-service",
            image: "backgroundAiCustomerService",
            voice: .mabel,
            avatar: .none,
            promptMarker: "after-sales staff",
            greetingMarker: "our restaurant"
        ),
    ]

    static let languages: [LanguageProfileContract] = [
        .init(
            language: .cantonese,
            identifier: "cantonese-helper",
            locale: "zh-HK",
            defaultASR: .seedASR2(model: .seedASR2),
            defaultVoice: .seedTTS1(voice: .cantonese),
            additionalVoices: [.seedTTS1: [.seedTTS1(voice: .cantonese)]]
        ),
        .init(
            language: .japanese,
            identifier: "japanese-helper",
            locale: "ja-JP",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .seedTTS2(voice: .minimi),
            additionalVoices: [
                .seedTTS2: [.seedTTS2(voice: .minimi)],
                .seedTTS1: [
                    .seedTTS1(voice: .satomi), .seedTTS1(voice: .masao), .seedTTS1(voice: .tsuki),
                    .seedTTS1(voice: .akemi), .seedTTS1(voice: .hikaru),
                ],
                .amazonPolly: [.amazonPolly(voice: .mizuki), .amazonPolly(voice: .takumi)],
            ]
        ),
        .init(
            language: .korean,
            identifier: "korean-helper",
            locale: "ko-KR",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .seedTTS2(voice: .jihoon),
            additionalVoices: [
                .seedTTS2: [.seedTTS2(voice: .jihoon)],
                .amazonPolly: [.amazonPolly(voice: .seoyeon)],
            ]
        ),
        .init(
            language: .vietnamese,
            identifier: "vietnamese-helper",
            locale: "vi-VN",
            defaultASR: .seedASR2(model: .seedASR2),
            defaultVoice: .google(voice: .achernar)
        ),
        .init(
            language: .indonesian,
            identifier: "indonesian-helper",
            locale: "id-ID",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .seedTTS2(voice: .vivi),
            additionalVoices: [.seedTTS2: [.seedTTS2(voice: .vivi), .seedTTS2(voice: .mindy), .seedTTS2(voice: .jess), .seedTTS2(voice: .han)]]
        ),
        .init(
            language: .hindi,
            identifier: "hindi-helper",
            locale: "hi-IN",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .amazonPolly(voice: .aditi),
            additionalVoices: [.amazonPolly: [.amazonPolly(voice: .aditi)]]
        ),
        .init(
            language: .thai,
            identifier: "thai-helper",
            locale: "th-TH",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .google(voice: .achernar)
        ),
        .init(
            language: .arabic,
            identifier: "arabic-helper",
            locale: "ar-SA",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .google(voice: .achernar)
        ),
        .init(
            language: .spanish,
            identifier: "spanish-helper",
            locale: "es-ES",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .seedTTS2(voice: .vivi),
            additionalVoices: [
                .seedTTS2: [
                    .seedTTS2(voice: .vivi), .seedTTS2(voice: .mindy), .seedTTS2(voice: .tracy),
                    .seedTTS2(voice: .jess), .seedTTS2(voice: .pinky), .seedTTS2(voice: .felipe), .seedTTS2(voice: .sandy),
                ],
                .seedTTS1: [
                    .seedTTS1(voice: .kazune), .seedTTS1(voice: .haruko), .seedTTS1(voice: .hiroshi),
                    .seedTTS1(voice: .satomi), .seedTTS1(voice: .masao), .seedTTS1(voice: .tsuki),
                    .seedTTS1(voice: .lucia),
                ],
                .amazonPolly: [.amazonPolly(voice: .conchita), .amazonPolly(voice: .lucia), .amazonPolly(voice: .enrique)],
            ]
        ),
        .init(
            language: .portuguese,
            identifier: "portuguese-helper",
            locale: "pt-BR",
            defaultASR: .seedASR2(model: .seedASR2),
            defaultVoice: .seedTTS2(voice: .mindy),
            additionalVoices: [
                .seedTTS2: [.seedTTS2(voice: .mindy), .seedTTS2(voice: .jess)],
                .amazonPolly: [.amazonPolly(voice: .camila), .amazonPolly(voice: .vitoria), .amazonPolly(voice: .ricardo)],
            ]
        ),
        .init(
            language: .french,
            identifier: "french-helper",
            locale: "fr-FR",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .seedTTS2(voice: .maurice),
            additionalVoices: [
                .seedTTS2: [.seedTTS2(voice: .maurice)],
                .amazonPolly: [.amazonPolly(voice: .celine), .amazonPolly(voice: .lea), .amazonPolly(voice: .mathieu)],
            ]
        ),
        .init(
            language: .german,
            identifier: "german-helper",
            locale: "de-DE",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .seedTTS2(voice: .sven),
            additionalVoices: [
                .seedTTS2: [.seedTTS2(voice: .sven)],
                .amazonPolly: [.amazonPolly(voice: .marlene), .amazonPolly(voice: .vicki), .amazonPolly(voice: .hans)],
            ]
        ),
        .init(
            language: .italian,
            identifier: "italian-helper",
            locale: "it-IT",
            defaultASR: .awsTranscribe(model: .awsTranscribe),
            defaultVoice: .amazonPolly(voice: .carla),
            additionalVoices: [.amazonPolly: [.amazonPolly(voice: .carla), .amazonPolly(voice: .bianca), .amazonPolly(voice: .giorgio)]]
        ),
        .init(
            language: .russian,
            identifier: "russian-helper",
            locale: "ru-RU",
            defaultASR: .seedASR2(model: .seedASR2),
            defaultVoice: .amazonPolly(voice: .tatyana),
            additionalVoices: [.amazonPolly: [.amazonPolly(voice: .tatyana), .amazonPolly(voice: .maxim)]]
        ),
    ]
}

struct PresetProfileContract {
    let profile: CircleProfile
    let identifier: String
    let image: String
    let voice: SeedTTS2Voice
    let avatar: AvatarRole.Category
    let promptMarker: String
    let greetingMarker: String
}

struct LanguageProfileContract {
    let language: ProfileLanguage
    let identifier: String
    let locale: String
    let defaultASR: ASRModel
    let defaultVoice: VoiceType
    var additionalVoices: [VoiceCategory: [VoiceType]] = [:]

    var id: CircleProfile.ID { .cascade(identifier: identifier) }

    var googleLocale: String {
        switch language {
        case .cantonese: return "yue-HK"
        case .arabic: return "ar-XA"
        default: return locale
        }
    }
}
