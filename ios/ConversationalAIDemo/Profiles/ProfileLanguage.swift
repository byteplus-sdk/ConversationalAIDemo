// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

/** ProfileLanguage lists the supported language-helper profile locales. */
enum ProfileLanguage: String {
    case cantonese
    case japanese
    case korean
    case vietnamese
    case indonesian
    case hindi
    case thai
    case arabic
    case spanish
    case portuguese
    case french
    case german
    case italian
    case russian

    /** Resolves a language from a recognized cascade helper identifier. */
    init?(profileID: CircleProfile.ID?) {
        guard case .cascade(let value)? = profileID, value.hasSuffix("-helper") else {
            return nil
        }
        self.init(rawValue: String(value.dropLast("-helper".count)))
    }

    /** Google's Cantonese and Arabic voices use different locale identifiers than ASR. */
    var googleTTSLocale: String {
        switch self {
        case .cantonese: return "yue-HK"
        case .arabic: return "ar-XA"
        default: return recognitionLocale
        }
    }

    /** the speech recognition locale associated with this language */
    var recognitionLocale: String {
        switch self {
        case .cantonese: return "zh-HK"
        case .japanese: return "ja-JP"
        case .korean: return "ko-KR"
        case .vietnamese: return "vi-VN"
        case .indonesian: return "id-ID"
        case .hindi: return "hi-IN"
        case .thai: return "th-TH"
        case .arabic: return "ar-SA"
        case .spanish: return "es-ES"
        case .portuguese: return "pt-BR"
        case .french: return "fr-FR"
        case .german: return "de-DE"
        case .italian: return "it-IT"
        case .russian: return "ru-RU"
        }
    }

}
