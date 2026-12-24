// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 VoiceAgentConfigurationResolver resolves cascade provider selections.
 It supplies provider values to VoiceAgentConfigurationBuilder.
 */
@MainActor
final class VoiceAgentConfigurationResolver {
    private let runtime: ModelEndpointConfiguration

    /** Creates a resolver with the configured model endpoint selections. */
    init(runtime: ModelEndpointConfiguration = ModelEndpointConfiguration()) {
        self.runtime = runtime
    }

    /** Resolves cascade providers or returns empty values for realtime mode. */
    func resolvedConfiguration(for settings: AppSettings) -> VoiceAgentResolvedConfiguration {
        guard settings.mode == .cascade else {
            return VoiceAgentResolvedConfiguration()
        }

        return VoiceAgentResolvedConfiguration(
            llmConfiguration: llmConfiguration(for: settings),
            asrConfiguration: asrConfiguration(for: settings),
            ttsConfiguration: ttsConfiguration(for: settings)
        )
    }

    /**
     Resolves a built-in LLM provider and its model or endpoint identifier.
     */
    private func llmConfiguration(for settings: AppSettings) -> [String: Any]? {
        let model = settings.llmModel
        let identifier = runtime.modelIdentifier(for: model)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        switch model {
        case .modelArk:
            return [
                "Provider": "BytePlus",
                "EndPointId": identifier,
            ]
        case .openAI:
            return [
                "Provider": "GPT-OpenAI",
                "Url": runtime.gptGatewayURL ?? "",
                "ModelName": identifier,
                "APIKey": "",
                "UserMessages": [],
            ]
        case .google:
            return [
                "Provider": "Google",
                "Url": "https://generativelanguage.googleapis.com/v1beta/models",
                "ModelName": identifier,
                "APIKey": "",
                "UserMessages": [],
                "maxTokens": 1024,
            ]
        case .custom:
            return nil
        }
    }

    /**
     Resolves speech recognition provider parameters for the chosen locale.
     */
    private func asrConfiguration(for settings: AppSettings) -> [String: Any]? {
        let language = settings.asrLanguage
        switch settings.asrModel {
        case .seedASR2:
            return [
                "Provider": "BytePlus",
                "ProviderParams": [
                    "Mode": "SeedASR",
                    "Language": language,
                    "StreamMode": seedASR2StreamMode(for: language),
                    "ApiResourceId": "volc.seedasr.sauc.duration",
                    "enable_nonstream": true,
                ],
            ]
        case .seedASR1:
            return [
                "Provider": "BytePlus",
                "ProviderParams": [
                    "Mode": "SeedASR",
                    "Language": language,
                    "StreamMode": seedASR1StreamMode(for: settings),
                    "ApiResourceId": "volc.bigasr.sauc.duration",
                ],
            ]
        case .awsTranscribe:
            return [
                // Match the hosted frontend's provider key for credential injection.
                "Provider": "amazon",
                "ProviderParams": [
                    "Region": "us-west-2",
                    "Language": language,
                ],
            ]
        case .google(let model):
            // Google recognition uses a different Cantonese locale from Seed ASR.
            let googleLanguage = language == "zh-HK" ? "yue-Hant-HK" : language
            switch model {
            case .speechToTextV1:
                return [
                    "Provider": "Google",
                    "ProviderParams": ["Language": googleLanguage, "Model": "latest_long"],
                ]
            case .speechToTextV2:
                return [
                    "Provider": "GoogleV2",
                    "ProviderParams": ["LanguageCodes": [googleLanguage], "Model": "chirp_2"],
                ]
            }
        case .aiGateway:
            return nil
        }
    }

    /** Uses mode 1 for language helpers other than Cantonese and Russian. */
    private func seedASR1StreamMode(for settings: AppSettings) -> Int {
        guard let language = ProfileLanguage(profileID: settings.selectedCharacterID) else {
            return 0
        }
        switch language {
        case .cantonese, .russian:
            return 0
        default:
            return 1
        }
    }

    /** Uses bidirectional recognition for Chinese, Cantonese, and English only. */
    private func seedASR2StreamMode(for language: String) -> Int {
        let languageCode = language.lowercased().split(separator: "-").first ?? ""
        switch languageCode {
        case "zh", "yue", "en":
            return 2
        default:
            return 1
        }
    }

    /** Resolves synthesis provider parameters for a built-in voice. */
    private func ttsConfiguration(for settings: AppSettings) -> [String: Any]? {
        let voice = settings.voiceType
        switch voice {
        // The hosted proxy expects the lowercase resourceId field.
        case .seedTTS2:
            return [
                "Provider": "byteplus_Bidirectional_streaming",
                "ProviderParams": [
                    "app": [:],
                    "audio": ["voice_type": seedVoiceType(for: voice)],
                    "resourceId": "seed-tts-2.0",
                ],
            ]
        case .seedTTS1:
            return [
                "Provider": "byteplus_Bidirectional_streaming",
                "ProviderParams": [
                    "app": [:],
                    "audio": ["voice_type": seedVoiceType(for: voice)],
                    "resourceId": "volc.service_type.1000009",
                ],
            ]
        case .amazonPolly(let selected):
            return [
                "Provider": "amazon",
                "ProviderParams": [
                    "Region": "us-west-2",
                    "Language": pollyLanguage(for: selected, settings: settings),
                    "VoiceID": selected.requestID,
                ],
            ]
        case .google(let selected):
            guard let language = ProfileLanguage(profileID: settings.selectedCharacterID), language != .russian else { return nil }
            return [
                "Provider": "Google",
                "ProviderParams": [
                    "VoiceSelection": [
                        "LanguageCode": language.googleTTSLocale,
                        "Name": selected.requestID(for: language),
                    ],
                    "StreamingAudioConfig": ["SampleRateHertz": 24000, "SpeakingRate": 1.0],
                ],
                "IgnoreBracketText": [1, 2],
            ]
        case .aiGateway, .realtime:
            return nil
        }
    }

    /** Selects a voice's speech locale independently of recognition input. */
    private func pollyLanguage(for voice: AmazonPollyVoice, settings: AppSettings) -> String {
        switch voice {
        case .aditi:
            // Aditi is bilingual; use the character's response language.
            return settings.asrLanguage == "hi-IN" ? "hi-IN" : "en-IN"
        case .tatyana, .maxim: return "ru-RU"
        case .matthew: return "en-US"
        case .mizuki, .takumi: return "ja-JP"
        case .seoyeon: return "ko-KR"
        case .filiz: return "tr-TR"
        case .conchita, .lucia, .enrique: return "es-ES"
        case .camila, .vitoria, .ricardo: return "pt-BR"
        case .celine, .lea, .mathieu: return "fr-FR"
        case .marlene, .vicki, .hans: return "de-DE"
        case .carla, .bianca, .giorgio: return "it-IT"
        }
    }

    /** Maps a selected Seed voice to its case-sensitive provider identifier. */
    private func seedVoiceType(for voice: VoiceType) -> String {
        switch voice {
        case .seedTTS2(let voice):
            switch voice {
            case .vivi: return "zh_female_vv_uranus_bigtts"
            case .mindy: return "zh_female_xiaohe_uranus_bigtts"
            case .stokie: return "en_female_stokie_uranus_bigtts"
            case .dacey: return "en_female_dacey_uranus_bigtts"
            case .tim: return "en_male_tim_uranus_bigtts"
            case .kian: return "zh_male_m191_uranus_bigtts"
            case .cedric: return "zh_male_taocheng_uranus_bigtts"
            case .sophie: return "zh_male_sophie_uranus_bigtts"
            case .jean: return "zh_female_yingyujiaoxue_uranus_bigtts"
            case .magnus: return "zh_male_dayi_uranus_bigtts"
            case .mabel: return "zh_female_mizai_uranus_bigtts"
            case .nadia: return "zh_female_jitangnv_uranus_bigtts"
            case .opal: return "zh_female_meilinvyou_uranus_bigtts"
            case .pearl: return "zh_female_liuchangnv_uranus_bigtts"
            case .quentin: return "zh_male_ruyayichen_uranus_bigtts"
            case .vienna: return "zh_female_vivo_uranus_bigtts"
            case .alina: return "zh_female_xiaoai_uranus_bigtts"
            case .corinne: return "zh_female_cancan_uranus_bigtts"
            case .esther: return "zh_female_tianmeixiaoyuan_uranus_bigtts"
            case .freya: return "zh_female_tianmeitaozi_uranus_bigtts"
            case .gigi: return "zh_female_shuangkuaisisi_uranus_bigtts"
            case .holly: return "zh_female_peiqi_uranus_bigtts"
            case .lyla: return "zh_female_xiaoxue_uranus_bigtts"
            case .daisy: return "zh_female_yuanqi_uranus_bigtts"
            case .tracy: return "zh_female_kefunvsheng_uranus_bigtts"
            case .jess: return "zh_male_shaonianzixin_uranus_bigtts"
            case .pinky: return "zh_female_linjianvhai_uranus_bigtts"
            case .sandy: return "zh_female_sajiaoxuemei_uranus_bigtts"
            case .felix: return "zh_male_liufei_uranus_bigtts"
            case .celeste: return "zh_female_qingxinnvsheng_uranus_bigtts"
            case .monkeyKing: return "zh_male_sunwukong_uranus_bigtts"
            case .minimi: return "jp_female_minimi_uranus_bigtts"
            case .jihoon: return "kr_male_shane_uranus_bigtts"
            case .han: return "id_male_han_uranus_bigtts"
            case .felipe: return "es_male_felipe_uranus_bigtts"
            case .maurice: return "fr_male_fr_m29_uranus_bigtts"
            case .sven: return "de_male_seven_uranus_bigtts"
            }
        case .seedTTS1(let voice):
            switch voice {
            case .luna: return "zh_female_cancan_mars_bigtts"
            case .edward: return "zh_male_baqiqingshu_mars_bigtts"
            case .emma: return "zh_female_wenroushunv_mars_bigtts"
            case .anna: return "en_female_anna_mars_bigtts"
            case .olivia: return "zh_female_qingxinnvsheng_mars_bigtts"
            case .lily: return "zh_female_linjia_mars_bigtts"
            case .tina: return "zh_female_shaoergushi_mars_bigtts"
            case .william: return "zh_male_silang_mars_bigtts"
            case .james: return "zh_male_jieshuonansheng_mars_bigtts"
            case .grace: return "zh_female_jitangmeimei_mars_bigtts"
            case .sophia: return "zh_female_tiexinnvsheng_mars_bigtts"
            case .mia: return "zh_female_qiaopinvsheng_mars_bigtts"
            case .ava: return "zh_female_mengyatou_mars_bigtts"
            case .adam: return "en_male_adam_mars_bigtts"
            case .sarah: return "en_female_sarah_mars_bigtts"
            case .dryw: return "en_male_dryw_mars_bigtts"
            case .smith: return "en_male_smith_mars_bigtts"
            case .isabella: return "zh_female_wanwanxiaohe_moon_bigtts"
            case .andrew: return "zh_male_guozhoudege_moon_bigtts"
            case .charlotte: return "zh_female_gaolengyujie_moon_bigtts"
            case .robert: return "zh_female_wanqudashu_moon_bigtts"
            case .thomas: return "zh_male_jingqiangkanye_moon_bigtts"
            case .mark: return "zh_male_wennuanahu_moon_bigtts"
            case .lila: return "zh_female_linjianvhai_moon_bigtts"
            case .ethan: return "zh_male_shaonianzixin_moon_bigtts"
            case .joseph: return "zh_male_yuanboxiaoshu_moon_bigtts"
            case .elena: return "zh_female_daimengchuanmei_moon_bigtts"
            case .george: return "zh_male_yangguangqingnian_moon_bigtts"
            case .aria: return "zh_female_shuangkuaisisi_moon_bigtts"
            case .glen: return "en_male_glen_emo_v2_mars_bigtts"
            case .sylus: return "en_male_sylus_emo_v2_mars_bigtts"
            case .candice: return "en_female_candice_emo_v2_mars_bigtts"
            case .lauren: return "en_female_lauren_moon_bigtts"
            case .darcie: return "en_female_product_darcie_moon_bigtts"
            case .nara: return "en_female_nara_moon_bigtts"
            case .sophie: return "zh_female_sophie_conversation_wvae_bigtts"
            case .dacey: return "en_female_dacey_conversation_wvae_bigtts"
            case .owen: return "en_male_charlie_conversation_wvae_bigtts"
            case .lunaNew: return "en_female_sarah_new_conversation_wvae_bigtts"
            case .delicateGirl: return "en_female_daisy_moon_bigtts"
            case .cantonese: return "zh_female_yueyunv_mars_bigtts"
            case .satomi: return "multi_female_sophie_conversation_wvae_bigtts"
            case .masao: return "multi_male_xudong_conversation_wvae_bigtts"
            case .tsuki: return "multi_female_maomao_conversation_wvae_bigtts"
            case .akemi: return "multi_female_gaolengyujie_moon_bigtts"
            case .hikaru: return "multi_zh_male_youyoujunzi_moon_bigtts"
            case .kazune: return "multi_male_jingqiangkanye_moon_bigtts"
            case .haruko: return "multi_female_shuangkuaisisi_moon_bigtts"
            case .hiroshi: return "multi_male_wanqudashu_moon_bigtts"
            case .lucia: return "multi_male_M100_conversation_wvae_bigtts"
            }
        case .amazonPolly, .google, .aiGateway, .realtime:
            return voice.rawValue
        }
    }

}
