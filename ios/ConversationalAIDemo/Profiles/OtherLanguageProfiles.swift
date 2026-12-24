// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

/** Adds assistant presets for the supported language-helper locales. */
extension CircleProfile {
    // MARK: - Constants

    /** the language-helper characters in selection order */
    static let otherLanguageProfiles: [CircleProfile] = [
        .cantoneseHelper, .japaneseHelper, .koreanHelper, .vietnameseHelper, .indonesianHelper,
        .hindiHelper, .thaiHelper, .arabicHelper, .spanishHelper, .portugueseHelper,
        .frenchHelper, .germanHelper, .italianHelper, .russianHelper,
    ]

    /** the Cantonese-speaking assistant preset */
    static let cantoneseHelper = otherLanguageProfile(
        id: "cantonese-helper",
        name: "Cantonese Helper",
        description: "Your Cantonese-speaking assistant",
        voice: .seedTTS1(voice: .cantonese),
        welcome: "你好，今日有乜嘢可以帮到你呀？",
        language: .cantonese
    )

    /** the Japanese-speaking assistant preset */
    static let japaneseHelper = otherLanguageProfile(
        id: "japanese-helper",
        name: "Japanese Helper",
        description: "Your Japanese-speaking assistant",
        voice: .seedTTS2(voice: .minimi),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "こんにちは、今日はどのようにお手伝いできますか？",
        language: .japanese
    )

    /** the Korean-speaking assistant preset */
    static let koreanHelper = otherLanguageProfile(
        id: "korean-helper",
        name: "Korean Helper",
        description: "Your Korean-speaking assistant",
        voice: .seedTTS2(voice: .jihoon),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "안녕하세요, 오늘 무엇을 도와드릴까요?",
        language: .korean
    )

    /** the Vietnamese-speaking assistant preset */
    static let vietnameseHelper = otherLanguageProfile(
        id: "vietnamese-helper",
        name: "Vietnamese Helper",
        description: "Your Vietnamese-speaking assistant",
        voice: .google(voice: .achernar),
        welcome: "Xin chào, hôm nay tôi có thể giúp gì được cho bạn?",
        language: .vietnamese
    )

    /** the Indonesian-speaking assistant preset */
    static let indonesianHelper = otherLanguageProfile(
        id: "indonesian-helper",
        name: "Indonesian Helper",
        description: "Your Indonesian-speaking assistant",
        voice: .seedTTS2(voice: .vivi),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "Halo, ada yang bisa saya bantu hari ini?",
        language: .indonesian
    )

    /** the Hindi-speaking assistant preset */
    static let hindiHelper = otherLanguageProfile(
        id: "hindi-helper",
        name: "Hindi Helper",
        description: "Your Hindi-speaking assistant",
        voice: .amazonPolly(voice: .aditi),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "नमस्ते, मैं आज आपकी कैसे मदद कर सकता हूँ?",
        language: .hindi
    )

    /** the Thai-speaking assistant preset */
    static let thaiHelper = otherLanguageProfile(
        id: "thai-helper",
        name: "Thai Helper",
        description: "Your Thai-speaking assistant",
        voice: .google(voice: .achernar),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "สวัสดีค่ะ/ครับ, วันนี้ให้ช่วยอะไรดีคะ/ครับ?",
        language: .thai
    )

    /** the Arabic-speaking assistant preset */
    static let arabicHelper = otherLanguageProfile(
        id: "arabic-helper",
        name: "Arabic Helper",
        description: "Your Arabic-speaking assistant",
        voice: .google(voice: .achernar),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "مرحباً، كيف يمكنني مساعدتك اليوم؟",
        language: .arabic
    )

    /** the Spanish-speaking assistant preset */
    static let spanishHelper = otherLanguageProfile(
        id: "spanish-helper",
        name: "Spanish Helper",
        description: "Your Spanish-speaking assistant",
        voice: .seedTTS2(voice: .vivi),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "Hola, ¿cómo te puedo ayudar hoy?",
        language: .spanish
    )

    /** the Portuguese-speaking assistant preset */
    static let portugueseHelper = otherLanguageProfile(
        id: "portuguese-helper",
        name: "Portuguese Helper",
        description: "Your Portuguese-speaking assistant",
        voice: .seedTTS2(voice: .mindy),
        welcome: "Olá, como posso ajudar você hoje?",
        language: .portuguese
    )

    /** the French-speaking assistant preset */
    static let frenchHelper = otherLanguageProfile(
        id: "french-helper",
        name: "French Helper",
        description: "Your French-speaking assistant",
        voice: .seedTTS2(voice: .maurice),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "Bonjour, comment puis-je vous aider aujourd'hui ?",
        language: .french
    )

    /** the German-speaking assistant preset */
    static let germanHelper = otherLanguageProfile(
        id: "german-helper",
        name: "German Helper",
        description: "Your German-speaking assistant",
        voice: .seedTTS2(voice: .sven),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "Hallo, wie kann ich Ihnen heute helfen?",
        language: .german
    )

    /** the Italian-speaking assistant preset */
    static let italianHelper = otherLanguageProfile(
        id: "italian-helper",
        name: "Italian Helper",
        description: "Your Italian-speaking assistant",
        voice: .amazonPolly(voice: .carla),
        asr: .awsTranscribe(model: .awsTranscribe),
        welcome: "Ciao, come posso aiutarti oggi?",
        language: .italian
    )

    /** the Russian-speaking assistant preset */
    static let russianHelper = otherLanguageProfile(
        id: "russian-helper",
        name: "Russian Helper",
        description: "Your Russian-speaking assistant",
        voice: .amazonPolly(voice: .tatyana),
        welcome: "Здравствуйте, чем я могу вам сегодня помочь?",
        language: .russian
    )

    /** Creates a language-helper character with localized speech defaults. */
    private static func otherLanguageProfile(
        id: String,
        name: String,
        description: String,
        voice: VoiceType,
        asr: ASRModel = .seedASR2(model: .seedASR2),
        welcome: String,
        language: ProfileLanguage
    ) -> CircleProfile {
        let profileID = CircleProfile.ID.cascade(identifier: id)
        var settings = AppSettings()
        settings.mode = .cascade
        settings.characterLanguage = .other
        settings.selectedCharacterID = profileID
        settings.voiceType = voice
        settings.llmModel = .openAI(model: .gpt4o)
        settings.asrModel = asr
        settings.avatarRole.category = .none
        settings.prompt = "You are \(name), a helpful assistant. Respond in \(language.rawValue) unless the user explicitly requests another language."
        settings.welcomeSpeech = welcome

        return CircleProfile(
            id: profileID,
            name: name,
            image: "defaultProfile",
            defaultSettings: settings,
            configurationOptions: .forLanguage(language),
            characterLanguage: .other
        )
    }
}
