import Foundation
import Testing
@testable import ConversationalAIDemo

/** Resolver contracts are provider identifiers and field shapes, checked against explicit synthetic configuration. */
@Suite("VoiceAgentConfigurationResolver contracts")
@MainActor
struct VoiceAgentConfigurationResolverTests {
    @Suite("LLM resolution")
    @MainActor
    struct LLMResolutionTests {
        @Test("Realtime has no cascade provider configuration")
        func realtimeReturnsNoCascadeProviderValues() throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            let result = resolver.resolvedConfiguration(for: ConfigurationTestFixtures.realtime())
            #expect(result.llmConfiguration == nil)
            #expect(result.asrConfiguration == nil)
            #expect(result.ttsConfiguration == nil)
        }

        @Test("ModelArk resolves the selected model's bundled endpoint", arguments: ModelArkLLMModel.allCases)
        func modelArkUsesBundledMapping(model: ModelArkLLMModel) throws {
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": [model.rawValue: " mapped-endpoint \n"]
            ])
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = .modelArk(model: model)
            let result = resolver.resolvedConfiguration(for: settings)
            ConfigurationTestFixtures.expectJSONEqual(try #require(result.llmConfiguration), ["Provider": "BytePlus", "EndPointId": "mapped-endpoint"])
        }

        @Test("OpenAI uses the configured gateway and leaves provider authentication backend-owned")
        func openAIUsesGatewayRequestNameAndBackendOwnedAPIKey() throws {
            let fixture = try TestInfoBundle([
                "CONVAI_GPT_5_1_PROXY_URL": "https://gateway.example.com/chat",
                "CONVAI_GPT_5_1_AUTH_KEY": "synthetic-gateway-key",
            ])
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = .openAI(model: .gpt4o)
            let result = resolver.resolvedConfiguration(for: settings)
            let llm = try #require(result.llmConfiguration)
            #expect(llm["Provider"] as? String == "GPT-OpenAI")
            #expect(llm["ModelName"] as? String == "gpt-4o-2024-11-20")
            #expect(llm["APIKey"] as? String == "")
            #expect(llm["UserMessages"] as? [String] == [])
            let gatewayURL = try #require(llm["Url"] as? String)
            let url = try #require(URLComponents(string: gatewayURL))
            #expect(url.host == "gateway.example.com")
            #expect(url.queryItems == [URLQueryItem(name: "ak", value: "synthetic-gateway-key")])
            settings.llmModel = .openAI(model: .gpt51)
            #expect(resolver.resolvedConfiguration(for: settings).llmConfiguration?["ModelName"] as? String == "gpt-5.1-2025-11-13")
        }

        @Test("Google uses its own endpoint and leaves authentication backend-owned")
        func googleUsesGeminiRequestWithoutGatewayConfiguration() throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = .google(model: .gemini35FlashLite)
            let result = resolver.resolvedConfiguration(for: settings)
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(result.llmConfiguration),
                [
                    "Provider": "Google",
                    "Url": "https://generativelanguage.googleapis.com/v1beta/models",
                    "ModelName": "gemini-3.5-flash-lite",
                    "APIKey": "",
                    "UserMessages": [],
                    "maxTokens": 1024,
                ]
            )
            settings.mode = .endToEnd
            #expect(resolver.resolvedConfiguration(for: settings).llmConfiguration == nil)
        }

        @Test("Custom LLM configuration is owned by the builder")
        func customReturnsNoResolvedLLM() throws {
            let fixture = try TestInfoBundle()
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
                .resolvedConfiguration(for: ConfigurationTestFixtures.custom())
            #expect(result.llmConfiguration == nil)
            #expect(result.asrConfiguration != nil)
            #expect(result.ttsConfiguration != nil)
        }
    }

    @Suite("ASR resolution")
    @MainActor
    struct ASRResolutionTests {
        @Test(
            "Seed ASR 2 uses the selected profile's fixed language and streaming mode",
            arguments: [
                ("ai-assistant", "en-US", 2), ("cantonese-helper", "zh-HK", 2),
                ("japanese-helper", "ja-JP", 1), ("korean-helper", "ko-KR", 1), ("vietnamese-helper", "vi-VN", 1),
                ("indonesian-helper", "id-ID", 1), ("hindi-helper", "hi-IN", 1), ("thai-helper", "th-TH", 1),
                ("arabic-helper", "ar-SA", 1), ("spanish-helper", "es-ES", 1), ("portuguese-helper", "pt-BR", 1),
                ("french-helper", "fr-FR", 1), ("german-helper", "de-DE", 1), ("italian-helper", "it-IT", 1),
                ("russian-helper", "ru-RU", 1),
            ]
        )
        func seed2UsesProfileLanguageStreamMode(identifier: String, language: String, streamMode: Int) throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectedCharacterID = .cascade(identifier: identifier)
            let result = resolver.resolvedConfiguration(for: settings)
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(result.asrConfiguration),
                [
                    "Provider": "BytePlus",
                    "ProviderParams": [
                        "Mode": "SeedASR", "Language": language, "StreamMode": streamMode,
                        "ApiResourceId": "volc.seedasr.sauc.duration", "enable_nonstream": true,
                    ],
                ]
            )
        }

        @Test("Seed ASR 1 uses mode 0 and its own resource for non-helper profiles")
        func seed1UsesMode0ForStandardProfiles() throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            settings.asrModel = .seedASR1(model: .seedASR1)
            let profiles: [CircleProfile.ID?] =
                [nil, .customize, .endToEnd, .cascade(identifier: "unknown-helper")]
                + CircleProfile.all.map { Optional($0.id) }
            for id in profiles {
                settings.selectedCharacterID = id
                let result = resolver.resolvedConfiguration(for: settings)
                ConfigurationTestFixtures.expectJSONEqual(
                    try #require(result.asrConfiguration),
                    [
                        "Provider": "BytePlus",
                        "ProviderParams": ["Mode": "SeedASR", "Language": "en-US", "StreamMode": 0, "ApiResourceId": "volc.bigasr.sauc.duration"],
                    ]
                )
            }
        }

        @Test(
            "Seed ASR 1 helper requests use the fixed language and expected stream mode",
            arguments: [
                ("cantonese-helper", "zh-HK", 0),
                ("japanese-helper", "ja-JP", 1), ("korean-helper", "ko-KR", 1), ("vietnamese-helper", "vi-VN", 1),
                ("indonesian-helper", "id-ID", 1), ("hindi-helper", "hi-IN", 1), ("thai-helper", "th-TH", 1),
                ("arabic-helper", "ar-SA", 1), ("spanish-helper", "es-ES", 1), ("portuguese-helper", "pt-BR", 1),
                ("french-helper", "fr-FR", 1), ("german-helper", "de-DE", 1), ("italian-helper", "it-IT", 1),
                ("russian-helper", "ru-RU", 0),
            ]
        )
        func seed1UsesProfileLanguageStreamMode(identifier: String, language: String, streamMode: Int) throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectedCharacterID = .cascade(identifier: identifier)
            settings.asrModel = .seedASR1(model: .seedASR1)
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            let result = resolver.resolvedConfiguration(for: settings)
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(result.asrConfiguration),
                [
                    "Provider": "BytePlus",
                    "ProviderParams": ["Mode": "SeedASR", "Language": language, "StreamMode": streamMode, "ApiResourceId": "volc.bigasr.sauc.duration"],
                ]
            )
        }

        @Test(
            "Both Seed recognition versions preserve the helper's fixed locale",
            arguments: ProfileTestFixtures.languages
        )
        func seedLanguageUsesProfileLocale(contract: LanguageProfileContract) throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            for model in [ASRModel.seedASR2(model: .seedASR2), .seedASR1(model: .seedASR1)] {
                var settings = ConfigurationTestFixtures.cascade()
                settings.asrModel = model
                settings.selectedCharacterID = contract.id
                let result = resolver.resolvedConfiguration(for: settings)
                let params = try #require(result.asrConfiguration?["ProviderParams"] as? [String: Any])
                #expect(params["Language"] as? String == contract.locale)
            }
        }

        @Test(
            "Every language helper resolves its configured ASR provider and locale",
            arguments: ProfileTestFixtures.languages
        )
        func languageHelpersUseExpectedASRProviderAndLocale(contract: LanguageProfileContract) throws {
            let fixture = try TestInfoBundle()
            let profile = try #require(CircleProfile.character(withID: contract.id))
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
                .resolvedConfiguration(for: profile.defaultSettings)
            let config = try #require(result.asrConfiguration)
            switch contract.defaultASR {
            case .seedASR2:
                let streamMode = contract.language == .cantonese ? 2 : 1
                ConfigurationTestFixtures.expectJSONEqual(
                    config,
                    [
                        "Provider": "BytePlus",
                        "ProviderParams": [
                            "Mode": "SeedASR", "Language": contract.locale, "StreamMode": streamMode,
                            "ApiResourceId": "volc.seedasr.sauc.duration", "enable_nonstream": true,
                        ],
                    ]
                )
            case .awsTranscribe:
                ConfigurationTestFixtures.expectJSONEqual(
                    config,
                    [
                        "Provider": "amazon",
                        "ProviderParams": ["Region": "us-west-2", "Language": contract.locale],
                    ]
                )
            case .seedASR1, .google, .aiGateway:
                Issue.record("Add expected ASR parameters for the new default provider of \(contract.identifier).")
            }
        }

        @Test("Unselected and non-helper profiles use the standard recognition locale")
        func standardProfilesUseEnglishRecognition() throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            let profiles: [CircleProfile.ID?] =
                [nil, .customize, .endToEnd, .cascade(identifier: "unknown")]
                + CircleProfile.all.map { Optional($0.id) }
            for id in profiles {
                settings.selectedCharacterID = id
                let result = resolver.resolvedConfiguration(for: settings)
                let params = try #require(result.asrConfiguration?["ProviderParams"] as? [String: Any])
                #expect(params["Language"] as? String == "en-US")
                #expect(params["StreamMode"] as? Int == 2)
            }
        }

        @Test("AWS recognition uses the backend provider contract and mapped Cantonese")
        func amazonUsesLowercaseProviderRegionAndMappedCantonese() throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.asrModel = .awsTranscribe(model: .awsTranscribe)
            settings.selectedCharacterID = CircleProfile.cantoneseHelper.id
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle)).resolvedConfiguration(for: settings)
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(result.asrConfiguration),
                [
                    "Provider": "amazon", "ProviderParams": ["Region": "us-west-2", "Language": "zh-HK"],
                ]
            )
        }

        @Test(
            "AWS uses the selected profile's recognition locale",
            arguments: [("ai-assistant", "en-US"), ("japanese-helper", "ja-JP"), ("portuguese-helper", "pt-BR")]
        )
        func amazonUsesProfileLocale(identifier: String, locale: String) throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.asrModel = .awsTranscribe(model: .awsTranscribe)
            settings.selectedCharacterID = .cascade(identifier: identifier)
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle)).resolvedConfiguration(for: settings)
            let params = try #require(result.asrConfiguration?["ProviderParams"] as? [String: Any])
            #expect(params["Language"] as? String == locale)
        }

        @Test(
            "Google recognition versions use each helper's provider-specific locale",
            arguments: ProfileTestFixtures.languages,
            GoogleASRModel.allCases
        )
        func googleUsesVersionedRequestAndHelperLocale(contract: LanguageProfileContract, model: GoogleASRModel) throws {
            let fixture = try TestInfoBundle()
            let profile = try #require(CircleProfile.character(withID: contract.id))
            var settings = profile.defaultSettings
            settings.asrModel = .google(model: model)
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
                .resolvedConfiguration(for: settings)
            let locale = contract.language == .cantonese ? "yue-Hant-HK" : contract.locale
            let expected: [String: Any]
            switch model {
            case .speechToTextV1:
                expected = [
                    "Provider": "Google",
                    "ProviderParams": ["Language": locale, "Model": "latest_long"],
                ]
            case .speechToTextV2:
                expected = [
                    "Provider": "GoogleV2",
                    "ProviderParams": ["LanguageCodes": [locale], "Model": "chirp_2"],
                ]
            }
            ConfigurationTestFixtures.expectJSONEqual(try #require(result.asrConfiguration), expected)
            let config = try VoiceAgentConfigurationBuilder(resolvedConfiguration: result).asrConfiguration(settings.asrModel)
            ConfigurationTestFixtures.expectJSONEqual(config, expected)
        }

        @Test("Google recognition rejects an empty locale", arguments: GoogleASRModel.allCases)
        func googleRejectsEmptyLocale(model: GoogleASRModel) throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.asrModel = .google(model: model)
            var result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
                .resolvedConfiguration(for: settings)
            if model == .speechToTextV1 {
                result.asrConfiguration?["ProviderParams"] = ["Language": " ", "Model": "latest_long"]
            } else {
                result.asrConfiguration?["ProviderParams"] = ["LanguageCodes": [" "], "Model": "chirp_2"]
            }
            #expect(throws: CallError.self) {
                try VoiceAgentConfigurationBuilder(resolvedConfiguration: result).asrConfiguration(settings.asrModel)
            }
        }

        @Test("Gateway ASR is assembled by the builder")
        func gatewayReturnsNoResolvedASR() throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.asrModel = .aiGateway(model: ConfigurationTestFixtures.gatewayASR())
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle)).resolvedConfiguration(for: settings)
            #expect(result.asrConfiguration == nil)
        }
    }

    @Suite("TTS resolution")
    @MainActor
    struct TTSResolutionTests {
        @Test("Every Seed voice maps to its explicit backend identifier", arguments: SeedVoiceContract.all)
        func mapsEverySeedVoiceToExpectedBackendID(contract: SeedVoiceContract) throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = contract.voice
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle)).resolvedConfiguration(for: settings)
            let params = try #require(result.ttsConfiguration?["ProviderParams"] as? [String: Any])
            let audio = try #require(params["audio"] as? [String: Any])
            #expect(audio["voice_type"] as? String == contract.backendID)
        }

        @Test("Seed generations use exact streaming-provider and resourceId casing")
        func seedGenerationsUseExactResourceIdAndStreamingProvider() throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            for (voice, resource) in [
                (VoiceType.seedTTS2(voice: .pearl), "seed-tts-2.0"),
                (.seedTTS2(voice: .sven), "seed-tts-2.0"),
                (.seedTTS1(voice: .luna), "volc.service_type.1000009"),
            ] {
                var settings = ConfigurationTestFixtures.cascade()
                settings.voiceType = voice
                let config = try #require(resolver.resolvedConfiguration(for: settings).ttsConfiguration)
                #expect(config["Provider"] as? String == "byteplus_Bidirectional_streaming")
                let params = try #require(config["ProviderParams"] as? [String: Any])
                #expect(params["resourceId"] as? String == resource)
                #expect(params["ResourceId"] == nil)
                ConfigurationTestFixtures.expectJSONEqual(try #require(params["app"] as? [String: Any]), [:])
            }
        }

        @Test("Explicit Seed mapping fixtures cover exactly the remaining enum cases")
        func mappingFixturesCoverAllRemainingSeedVoices() {
            let expected = SeedTTS2Voice.allCases.map(VoiceType.seedTTS2) + SeedTTS1Voice.allCases.map(VoiceType.seedTTS1)
            #expect(Set(SeedVoiceContract.all.map(\.voice)) == Set(expected))
            #expect(SeedVoiceContract.all.count == expected.count)
        }

        @Test("Realtime voices never resolve a cascade synthesis provider", arguments: RealtimeVoice.allCases)
        func realtimeVoiceDoesNotResolveTTS(voice: RealtimeVoice) throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .realtime(voice: voice)
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle)).resolvedConfiguration(for: settings)
            #expect(result.ttsConfiguration == nil)
        }

        @Test(
            "Amazon TTS uses selected VoiceID and the expected regional contract",
            arguments: [
                (AmazonPollyVoice.aditi, "Aditi", "en-IN"), (.tatyana, "Tatyana", "ru-RU"), (.matthew, "Matthew", "en-US"),
            ]
        )
        func amazonUsesVoiceIDAndExpectedRegionLanguage(voice: AmazonPollyVoice, expected: String, language: String) throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .amazonPolly(voice: voice)
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle)).resolvedConfiguration(for: settings)
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(result.ttsConfiguration),
                [
                    "Provider": "amazon", "ProviderParams": ["Region": "us-west-2", "Language": language, "VoiceID": expected],
                ]
            )
        }

        @Test(
            "Polly language helpers request their own spoken language",
            arguments: [("hindi-helper", "Aditi", "hi-IN"), ("russian-helper", "Tatyana", "ru-RU"), ("italian-helper", "Carla", "it-IT")]
        )
        func pollyHelpersUseTheirSpokenLanguage(identifier: String, voice: String, language: String) throws {
            let fixture = try TestInfoBundle()
            let profile = try #require(CircleProfile.character(withID: .cascade(identifier: identifier)))
            var settings = profile.defaultSettings
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            for model in [ASRModel.seedASR2(model: .seedASR2), .awsTranscribe(model: .awsTranscribe)] {
                settings.asrModel = model
                let result = resolver.resolvedConfiguration(for: settings)
                let params = try #require(result.ttsConfiguration?["ProviderParams"] as? [String: Any])
                #expect(params["VoiceID"] as? String == voice)
                #expect(params["Language"] as? String == language)
            }
        }

        @Test(
            "Google-default helpers resolve a localized built-in voice",
            arguments: [("vietnamese-helper", "vi-VN"), ("thai-helper", "th-TH"), ("arabic-helper", "ar-XA")]
        )
        func googleDefaultHelpersResolveLocalizedVoice(identifier: String, locale: String) throws {
            let fixture = try TestInfoBundle()
            let profile = try #require(CircleProfile.character(withID: .cascade(identifier: identifier)))
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
                .resolvedConfiguration(for: profile.defaultSettings)
            let tts = try #require(result.ttsConfiguration)
            #expect(tts["Provider"] as? String == "Google")
            let params = try #require(tts["ProviderParams"] as? [String: Any])
            let voice = try #require(params["VoiceSelection"] as? [String: Any])
            #expect(voice["Name"] as? String == "\(locale)-Chirp3-HD-Achernar")
            #expect(voice["LanguageCode"] as? String == locale)
            #expect(profile.defaultSettings.isValid)
        }

        @Test("Aditi uses Hindi only for the Hindi helper")
        func aditiUsesCharacterLanguage() throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .amazonPolly(voice: .aditi)
            for (profile, language) in [(CircleProfile.hindiHelper.id, "hi-IN"), (.customize, "en-IN")] {
                settings.selectedCharacterID = profile
                let result = resolver.resolvedConfiguration(for: settings)
                let params = try #require(result.ttsConfiguration?["ProviderParams"] as? [String: Any])
                #expect(params["Language"] as? String == language)
            }
        }

        @Test(
            "Google voices use the helper's locale and fast subtitles",
            arguments: ProfileTestFixtures.googleTTSLanguages
        )
        func googleUsesHelperLocaleAndFastSubtitles(contract: LanguageProfileContract) throws {
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": [ModelArkLLMModel.seed21Turbo.rawValue: "test-endpoint"]
            ])
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectedCharacterID = contract.id
            settings.avatarRole.category = .none
            for name in ProfileTestFixtures.googleVoiceNames {
                let voice = try #require(GoogleTTSVoice(rawValue: name))
                settings.voiceType = .google(voice: voice)
                let resolved = resolver.resolvedConfiguration(for: settings)
                ConfigurationTestFixtures.expectJSONEqual(
                    try #require(resolved.ttsConfiguration),
                    [
                        "Provider": "Google",
                        "ProviderParams": [
                            "VoiceSelection": [
                                "LanguageCode": contract.googleLocale,
                                "Name": "\(contract.googleLocale)-Chirp3-HD-\(name)",
                            ],
                            "StreamingAudioConfig": ["SampleRateHertz": 24000, "SpeakingRate": 1.0],
                        ],
                        "IgnoreBracketText": [1, 2],
                    ]
                )
                let config = try VoiceAgentConfigurationBuilder(resolvedConfiguration: resolved).build(settings)
                let subtitles = try #require(config.configuration["SubtitleConfig"] as? [String: Any])
                #expect(subtitles["SubtitleMode"] as? Int == 1)
                #expect(subtitles["DisableRTSSubtitle"] as? Bool == false)
            }
        }

        @Test("Google cannot resolve TTS for Russian or non-helper profiles")
        func googleRequiresSupportedLanguageHelper() throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .google(voice: .achernar)
            let profiles: [CircleProfile.ID?] = [nil, CircleProfile.aiAssistant.id, CircleProfile.russianHelper.id, .customize, .endToEnd]
            for id in profiles {
                settings.selectedCharacterID = id
                let resolved = resolver.resolvedConfiguration(for: settings)
                #expect(resolved.ttsConfiguration == nil)
                #expect(throws: CallError.self) {
                    try VoiceAgentConfigurationBuilder(resolvedConfiguration: resolved).build(settings)
                }
            }
        }

        @Test("Gateway TTS is assembled by the builder")
        func gatewayReturnsNoResolvedTTS() throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .aiGateway(model: ConfigurationTestFixtures.gatewayTTS())
            let result = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle)).resolvedConfiguration(for: settings)
            #expect(result.ttsConfiguration == nil)
        }

        @Test("The independent mapping fixture covers every current Seed selection exactly once")
        func seedVoiceContractIsComplete() {
            let expected = Set(SeedTTS2Voice.allCases.map(VoiceType.seedTTS2) + SeedTTS1Voice.allCases.map(VoiceType.seedTTS1))
            #expect(Set(SeedVoiceContract.all.map(\.voice)) == expected)
            #expect(SeedVoiceContract.all.count == expected.count)
            #expect(SeedVoiceContract.all.allSatisfy { !$0.backendID.isEmpty })
        }
    }
}

/** Explicit wire identifiers, not expectations derived by calling the resolver. */
struct SeedVoiceContract {
    let voice: VoiceType
    let backendID: String

    static let all: [Self] =
        seed2.map { Self(voice: .seedTTS2(voice: $0.0), backendID: $0.1) }
        + seed1.map { Self(voice: .seedTTS1(voice: $0.0), backendID: $0.1) }

    private static let seed2: [(SeedTTS2Voice, String)] = [
        (.vivi, "zh_female_vv_uranus_bigtts"), (.mindy, "zh_female_xiaohe_uranus_bigtts"),
        (.stokie, "en_female_stokie_uranus_bigtts"), (.dacey, "en_female_dacey_uranus_bigtts"),
        (.tim, "en_male_tim_uranus_bigtts"), (.kian, "zh_male_m191_uranus_bigtts"),
        (.cedric, "zh_male_taocheng_uranus_bigtts"), (.sophie, "zh_male_sophie_uranus_bigtts"),
        (.jean, "zh_female_yingyujiaoxue_uranus_bigtts"), (.magnus, "zh_male_dayi_uranus_bigtts"),
        (.mabel, "zh_female_mizai_uranus_bigtts"), (.nadia, "zh_female_jitangnv_uranus_bigtts"),
        (.opal, "zh_female_meilinvyou_uranus_bigtts"), (.pearl, "zh_female_liuchangnv_uranus_bigtts"),
        (.quentin, "zh_male_ruyayichen_uranus_bigtts"), (.vienna, "zh_female_vivo_uranus_bigtts"),
        (.alina, "zh_female_xiaoai_uranus_bigtts"), (.corinne, "zh_female_cancan_uranus_bigtts"),
        (.esther, "zh_female_tianmeixiaoyuan_uranus_bigtts"), (.freya, "zh_female_tianmeitaozi_uranus_bigtts"),
        (.gigi, "zh_female_shuangkuaisisi_uranus_bigtts"), (.holly, "zh_female_peiqi_uranus_bigtts"),
        (.lyla, "zh_female_xiaoxue_uranus_bigtts"), (.daisy, "zh_female_yuanqi_uranus_bigtts"),
        (.tracy, "zh_female_kefunvsheng_uranus_bigtts"), (.jess, "zh_male_shaonianzixin_uranus_bigtts"),
        (.pinky, "zh_female_linjianvhai_uranus_bigtts"), (.sandy, "zh_female_sajiaoxuemei_uranus_bigtts"),
        (.felix, "zh_male_liufei_uranus_bigtts"),
        (.celeste, "zh_female_qingxinnvsheng_uranus_bigtts"), (.monkeyKing, "zh_male_sunwukong_uranus_bigtts"),
        (.minimi, "jp_female_minimi_uranus_bigtts"),
        (.jihoon, "kr_male_shane_uranus_bigtts"), (.han, "id_male_han_uranus_bigtts"),
        (.felipe, "es_male_felipe_uranus_bigtts"), (.maurice, "fr_male_fr_m29_uranus_bigtts"),
        (.sven, "de_male_seven_uranus_bigtts"),
    ]

    private static let seed1: [(SeedTTS1Voice, String)] = [
        (.luna, "zh_female_cancan_mars_bigtts"),
        (.edward, "zh_male_baqiqingshu_mars_bigtts"), (.emma, "zh_female_wenroushunv_mars_bigtts"),
        (.anna, "en_female_anna_mars_bigtts"), (.olivia, "zh_female_qingxinnvsheng_mars_bigtts"),
        (.lily, "zh_female_linjia_mars_bigtts"), (.tina, "zh_female_shaoergushi_mars_bigtts"),
        (.william, "zh_male_silang_mars_bigtts"), (.james, "zh_male_jieshuonansheng_mars_bigtts"),
        (.grace, "zh_female_jitangmeimei_mars_bigtts"), (.sophia, "zh_female_tiexinnvsheng_mars_bigtts"),
        (.mia, "zh_female_qiaopinvsheng_mars_bigtts"), (.ava, "zh_female_mengyatou_mars_bigtts"),
        (.adam, "en_male_adam_mars_bigtts"), (.sarah, "en_female_sarah_mars_bigtts"),
        (.dryw, "en_male_dryw_mars_bigtts"), (.smith, "en_male_smith_mars_bigtts"),
        (.isabella, "zh_female_wanwanxiaohe_moon_bigtts"), (.andrew, "zh_male_guozhoudege_moon_bigtts"),
        (.charlotte, "zh_female_gaolengyujie_moon_bigtts"), (.robert, "zh_female_wanqudashu_moon_bigtts"),
        (.thomas, "zh_male_jingqiangkanye_moon_bigtts"), (.mark, "zh_male_wennuanahu_moon_bigtts"),
        (.lila, "zh_female_linjianvhai_moon_bigtts"), (.ethan, "zh_male_shaonianzixin_moon_bigtts"),
        (.joseph, "zh_male_yuanboxiaoshu_moon_bigtts"), (.elena, "zh_female_daimengchuanmei_moon_bigtts"),
        (.george, "zh_male_yangguangqingnian_moon_bigtts"), (.aria, "zh_female_shuangkuaisisi_moon_bigtts"),
        (.glen, "en_male_glen_emo_v2_mars_bigtts"), (.sylus, "en_male_sylus_emo_v2_mars_bigtts"),
        (.candice, "en_female_candice_emo_v2_mars_bigtts"), (.lauren, "en_female_lauren_moon_bigtts"),
        (.darcie, "en_female_product_darcie_moon_bigtts"), (.nara, "en_female_nara_moon_bigtts"),
        (.sophie, "zh_female_sophie_conversation_wvae_bigtts"), (.dacey, "en_female_dacey_conversation_wvae_bigtts"),
        (.owen, "en_male_charlie_conversation_wvae_bigtts"), (.lunaNew, "en_female_sarah_new_conversation_wvae_bigtts"),
        (.delicateGirl, "en_female_daisy_moon_bigtts"), (.cantonese, "zh_female_yueyunv_mars_bigtts"),
        (.satomi, "multi_female_sophie_conversation_wvae_bigtts"), (.masao, "multi_male_xudong_conversation_wvae_bigtts"),
        (.tsuki, "multi_female_maomao_conversation_wvae_bigtts"), (.akemi, "multi_female_gaolengyujie_moon_bigtts"),
        (.hikaru, "multi_zh_male_youyoujunzi_moon_bigtts"), (.kazune, "multi_male_jingqiangkanye_moon_bigtts"),
        (.haruko, "multi_female_shuangkuaisisi_moon_bigtts"), (.hiroshi, "multi_male_wanqudashu_moon_bigtts"),
        (.lucia, "multi_male_M100_conversation_wvae_bigtts"),
    ]
}
