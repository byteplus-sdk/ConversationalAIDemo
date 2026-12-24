// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/** VoiceCategory lists the cascade synthesis and integrated realtime providers. */
enum VoiceCategory: String, CaseIterable, Identifiable {
    case seedTTS2 = "Seed TTS 2.0"
    case seedTTS1 = "Seed TTS 1.0"
    case amazonPolly = "Amazon Polly"
    case google = "Google"
    case aiGateway = "AI Gateway"
    case realtime = "OpenAI Realtime"

    /** the category's stable display identifier */
    var id: String { rawValue }
}

/** SeedTTS2Voice lists the supported voices in display order. */
enum SeedTTS2Voice: String, CaseIterable {
    case vivi = "Vivi"
    case mindy = "Mindy"
    case stokie = "Stokie"
    case dacey = "Dacey"
    case tim = "Tim"
    case kian = "Kian"
    case cedric = "Cedric"
    case sophie = "Sophie"
    case jean = "Jean"
    case magnus = "Magnus"
    case mabel = "Mabel"
    case nadia = "Nadia"
    case opal = "Opal"
    case pearl = "Pearl"
    case quentin = "Quentin"
    case vienna = "Vienna"
    case alina = "Alina"
    case corinne = "Corinne"
    case esther = "Esther"
    case freya = "Freya"
    case gigi = "Gigi"
    case holly = "Holly"
    case lyla = "Lyla"
    case daisy = "Daisy"
    case tracy = "Tracy"
    case jess = "Jess"
    case pinky = "Pinky"
    case sandy = "Sandy"
    case felix = "Felix"
    case celeste = "Celeste"
    case monkeyKing = "Monkey King"
    case minimi = "Minimi"
    case jihoon = "지훈"
    case han = "Han"
    case felipe = "Felipe"
    case maurice = "Maurice"
    case sven = "Sven"

    /** Language-helper voices remain available only in their matching presets. */
    static let helperOnlyVoices: Set<Self> = [
        .minimi, .jihoon, .han, .felipe, .maurice, .sven,
    ]

    /** the ordered Seed 2.0 voices available to standard presets */
    static let standardVoices = allCases.filter { !helperOnlyVoices.contains($0) }

    /** the voice's supported languages and speaking style */
    var subtitle: String {
        switch self {
        case .vivi: return "English, Chinese, Spanish, Indonesian"
        case .mindy: return "English, Chinese, Spanish, Indonesian, Portuguese"
        case .stokie: return "English, General Scene"
        case .dacey: return "English, Sweet"
        case .tim: return "English, Clear"
        case .kian: return "English, Chinese, Clear"
        case .cedric: return "English, Chinese, Clear"
        case .sophie: return "English, Chinese, Clear"
        case .jean: return "English, Chinese, Warm"
        case .magnus: return "English, Chinese, Clear"
        case .mabel: return "English, Chinese, Sweet"
        case .nadia: return "English, Chinese, Warm"
        case .opal: return "English, Chinese, Charming"
        case .pearl: return "English, Chinese, Clear"
        case .quentin: return "English, Chinese, Warm"
        case .vienna: return "English, Chinese, Clear"
        case .alina: return "English, Chinese, Clear"
        case .corinne: return "English, Chinese, Vivid"
        case .esther: return "English, Chinese, Sweet"
        case .freya: return "English, Chinese, Sweet"
        case .gigi: return "English, Chinese, Vivid"
        case .holly: return "English, Chinese, Cute"
        case .lyla: return "English, Chinese, Warm"
        case .daisy: return "English, Chinese, Vivid"
        case .tracy: return "Spanish, Chinese, Warm"
        case .jess: return "Spanish, Indonesian, Portuguese, English, Chinese"
        case .pinky: return "Spanish, English, Chinese, Sweet"
        case .sandy: return "Spanish, English, Chinese, Sweet"
        case .felix: return "Chinese, Clear"
        case .celeste: return "Chinese, Clear"
        case .monkeyKing: return "Chinese, Clear"
        case .minimi: return "Japanese, Clear"
        case .jihoon: return "Korean, Clear"
        case .han: return "Indonesian, Clear"
        case .felipe: return "Spanish, Clear"
        case .maurice: return "French, Clear"
        case .sven: return "German, Clear"
        }
    }
}

/** SeedTTS1Voice lists the supported voices in display order. */
enum SeedTTS1Voice: String, CaseIterable {
    case luna = "Luna"
    case edward = "Edward"
    case emma = "Emma"
    case anna = "Anna"
    case olivia = "Olivia"
    case lily = "Lily"
    case tina = "Tina"
    case william = "William"
    case james = "James"
    case grace = "Grace"
    case sophia = "Sophia"
    case mia = "Mia"
    case ava = "Ava"
    case adam = "Adam"
    case sarah = "Sarah"
    case dryw = "Dryw"
    case smith = "Smith"
    case isabella = "Isabella"
    case andrew = "Andrew"
    case charlotte = "Charlotte"
    case robert = "Robert"
    case thomas = "Thomas"
    case mark = "Mark"
    case lila = "Lila"
    case ethan = "Ethan"
    case joseph = "Joseph"
    case elena = "Elena"
    case george = "George"
    case aria = "Aria"
    case glen = "Glen"
    case sylus = "Sylus"
    case candice = "Candice"
    case lauren = "Lauren"
    case darcie = "Darcie"
    case nara = "Nara"
    case sophie = "Sophie"
    case dacey = "Dacey"
    case owen = "Owen"
    case lunaNew = "Luna New"
    case delicateGirl = "Delicate Girl"
    case cantonese = "Cantonese"
    case satomi = "さとみ"
    case masao = "まさお"
    case tsuki = "つき"
    case akemi = "あけみ"
    case hikaru = "ひかる"
    case kazune = "かずね"
    case haruko = "はるこ"
    case hiroshi = "ひろし"
    case lucia = "Lucia"

    /** Language-helper voices remain available only in their matching presets. */
    static let helperOnlyVoices: Set<Self> = [
        .cantonese, .satomi, .masao, .tsuki, .akemi, .hikaru, .kazune, .haruko, .hiroshi, .lucia,
    ]

    /** the ordered Seed 1.0 voices available to standard presets */
    static let standardVoices = allCases.filter { !helperOnlyVoices.contains($0) }

    /** the voice's supported languages and speaking style */
    var subtitle: String {
        switch self {
        case .luna: return "English & Chinese, General Scene"
        case .edward: return "Chinese, Audio Book Scene"
        case .emma: return "Chinese, Audio Book Scene"
        case .anna: return "English, General Scene"
        case .olivia: return "English & Chinese, General Scene"
        case .lily: return "English & Chinese, General Scene"
        case .tina: return "English & Chinese, Dubbing Scene"
        case .william: return "English & Chinese, Dubbing Scene"
        case .james: return "English & Chinese, Dubbing Scene"
        case .grace: return "English & Chinese, Dubbing Scene"
        case .sophia: return "English & Chinese, Dubbing Scene"
        case .mia: return "English & Chinese, Dubbing Scene"
        case .ava: return "English & Chinese, Dubbing Scene"
        case .adam: return "American English, General Scene"
        case .sarah: return "American English, General Scene"
        case .dryw: return "American English, General Scene"
        case .smith: return "British English, General Scene"
        case .isabella: return "Chinese, Taiwanese Accent"
        case .andrew: return "Chinese, Cantonese Accent"
        case .charlotte: return "Chinese, Role Scene"
        case .robert: return "Chinese, Cantonese Accent"
        case .thomas: return "Chinese, Beijing Accent"
        case .mark: return "English & Chinese, General Scene"
        case .lila: return "Chinese, General Scene"
        case .ethan: return "English & Chinese, General Scene"
        case .joseph: return "Chinese, General Scene"
        case .elena: return "Chinese, Sichuan Accent"
        case .george: return "Chinese, General Scene"
        case .aria: return "English & Chinese, General Scene"
        case .glen, .sylus, .candice: return "American English, Emotion Scene"
        case .lauren, .darcie, .nara, .sophie, .dacey, .owen, .lunaNew: return "American English, General Scene"
        case .delicateGirl: return "British English, General Scene"
        case .cantonese: return "Cantonese"
        case .satomi, .masao, .tsuki, .akemi, .hikaru: return "Japanese"
        case .kazune, .haruko, .hiroshi, .lucia: return "Spanish"
        }
    }
}

/** RealtimeVoice lists the voices supported by integrated end-to-end calls. */
enum RealtimeVoice: String, CaseIterable {
    case alloy = "Alloy"
    case ash = "Ash"
    case ballad = "Ballad"
    case coral = "Coral"
    case echo = "Echo"
    case sage = "Sage"
    case shimmer = "Shimmer"
    case verse = "Verse"
}

/** AmazonPollyVoice lists the built-in Amazon Polly voices. */
enum AmazonPollyVoice: String, CaseIterable {
    case matthew = "Matthew"
    case mizuki = "Mizuki"
    case takumi = "Takumi"
    case seoyeon = "Seoyeon"
    case aditi = "Aditi"
    case filiz = "Filiz"
    case conchita = "Conchita"
    case lucia = "Lucia"
    case enrique = "Enrique"
    case camila = "Camila"
    case vitoria = "Vitoria"
    case ricardo = "Ricardo"
    case celine = "Celine"
    case lea = "Léa"
    case mathieu = "Mathieu"
    case marlene = "Marlene"
    case vicki = "Vicki"
    case hans = "Hans"
    case carla = "Carla"
    case bianca = "Bianca"
    case giorgio = "Giorgio"
    case tatyana = "Tatyana"
    case maxim = "Maxim"

    /** the optional voice summary displayed in settings */
    var subtitle: String { "" }
    /** the provider identifier, normalizing accented display names */
    var requestID: String { self == .lea ? "Lea" : rawValue }
}

/** GoogleTTSVoice lists the Chirp 3 HD voices available to language helpers. */
enum GoogleTTSVoice: String, CaseIterable {
    case achernar = "Achernar"
    case achird = "Achird"
    case algenib = "Algenib"
    case algieba = "Algieba"
    case alnilam = "Alnilam"
    case aoede = "Aoede"
    case autonoe = "Autonoe"
    case callirrhoe = "Callirrhoe"
    case charon = "Charon"
    case despina = "Despina"
    case enceladus = "Enceladus"
    case erinome = "Erinome"
    case fenrir = "Fenrir"
    case gacrux = "Gacrux"
    case iapetus = "Iapetus"
    case kore = "Kore"
    case laomedeia = "Laomedeia"
    case leda = "Leda"
    case orus = "Orus"
    case pulcherrima = "Pulcherrima"
    case puck = "Puck"
    case rasalgethi = "Rasalgethi"
    case sadachbia = "Sadachbia"
    case sadaltager = "Sadaltager"
    case schedar = "Schedar"
    case sulafat = "Sulafat"
    case umbriel = "Umbriel"
    case vindemiatrix = "Vindemiatrix"
    case zephyr = "Zephyr"
    case zubenelgenubi = "Zubenelgenubi"

    /** the locale-qualified synthesis identifier for a language helper */
    func requestID(for language: ProfileLanguage) -> String {
        "\(language.googleTTSLocale)-Chirp3-HD-\(rawValue)"
    }
}

/** VoiceType represents a cascade synthesis selection or an integrated realtime voice. */
enum VoiceType: Hashable, Identifiable {
    case seedTTS2(voice: SeedTTS2Voice)
    case seedTTS1(voice: SeedTTS1Voice)
    case amazonPolly(voice: AmazonPollyVoice)
    case google(voice: GoogleTTSVoice)
    case aiGateway(model: AIGatewayTTSModel)
    case realtime(voice: RealtimeVoice)

    // MARK: - Constants

    // optional voice icon assets
    private static let iconNames: [Self: String] = [:]

    // MARK: - Voice Properties

    /** the icon asset associated with the selected voice provider */
    var iconName: String? {
        switch self {
        case .realtime: return "openaiLogo"
        case .amazonPolly: return "awsLogo"
        case .google: return "googleLogo"
        case .aiGateway: return "customLogo"
        case .seedTTS2, .seedTTS1: return nil
        }
    }

    /** the stable category-qualified identifier used for saved settings */
    var id: String {
        if case .aiGateway = self { return VoiceCategory.aiGateway.rawValue }
        return "\(category.rawValue):\(rawValue)"
    }

    /** the selected voice's display name */
    var rawValue: String {
        switch self {
        case .seedTTS2(let voice): return voice.rawValue
        case .seedTTS1(let voice): return voice.rawValue
        case .realtime(let voice): return voice.rawValue
        case .amazonPolly(let voice): return voice.rawValue
        case .google(let voice): return voice.rawValue
        case .aiGateway: return "AI Gateway"
        }
    }

    /** the provider category associated with the selected voice */
    var category: VoiceCategory {
        switch self {
        case .seedTTS2: return .seedTTS2
        case .seedTTS1: return .seedTTS1
        case .realtime: return .realtime
        case .amazonPolly: return .amazonPolly
        case .google: return .google
        case .aiGateway: return .aiGateway
        }
    }

    /** the selected voice's summary or gateway setup guidance */
    var subtitle: String {
        switch self {
        case .seedTTS2(let voice): return voice.subtitle
        case .seedTTS1(let voice): return voice.subtitle
        case .amazonPolly(let voice): return voice.subtitle
        case .google, .realtime: return ""
        case .aiGateway: return AIGatewayTTSModel.subtitle
        }
    }

    /** whether the selected voice's editable configuration is valid */
    var isValid: Bool {
        switch self {
        case .aiGateway(let model): return model.isValid
        case .seedTTS2, .seedTTS1, .amazonPolly, .google, .realtime: return true
        }
    }

    /** the error preventing use of this selection as a cascade synthesis voice */
    var cascadeValidationMessage: String? {
        switch self {
        case .realtime:
            return "Realtime voices are only available in end-to-end mode."
        case .aiGateway(let model):
            return model.validationMessage
        case .seedTTS2, .seedTTS1, .amazonPolly, .google:
            return nil
        }
    }

    /** the error for a voice outside the supported end-to-end catalog */
    var realtimeValidationMessage: String? {
        guard case .realtime = self else {
            return "Select a supported OpenAI voice for end-to-end mode."
        }
        return nil
    }
}
