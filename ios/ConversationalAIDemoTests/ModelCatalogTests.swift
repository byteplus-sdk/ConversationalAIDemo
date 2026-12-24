import Testing
@testable import ConversationalAIDemo

/** Catalogue contracts define selectable voices and their display order. */
@Suite("ModelCatalog contracts")
struct ModelCatalogTests {
    @Suite("Standard options")
    struct StandardOptionsTests {
        @Test("Standard catalogues include their supported built-in selections")
        func standardIncludesAllSupportedBuiltInSelections() {
            let options = CharacterConfigurationOptions.standard
            #expect(options.tts[.seedTTS2] == SeedTTS2Voice.standardVoices.map(VoiceType.seedTTS2))
            #expect(options.tts[.seedTTS1] == SeedTTS1Voice.standardVoices.map(VoiceType.seedTTS1))
            #expect(options.tts[.amazonPolly] == [.amazonPolly(voice: .matthew)])
            #expect(options.llm[.modelArk] == [.modelArk(model: .seed21Turbo), .modelArk(model: .seed20Pro), .modelArk(model: .seed20Mini)])
            #expect(options.llm[.openAI] == [.openAI(model: .gpt4o), .openAI(model: .gpt51)])
            #expect(options.llm[.google] == [.google(model: .gemini35FlashLite)])
            #expect(options.asr[.seedASR2] == [.seedASR2(model: .seedASR2)])
            #expect(options.asr[.seedASR1] == [.seedASR1(model: .seedASR1)])
            #expect(options.asr[.awsTranscribe] == [.awsTranscribe(model: .awsTranscribe)])
            #expect(VoiceCategory.allCases.filter { options.tts[$0] != nil } == [.seedTTS2, .seedTTS1, .amazonPolly, .aiGateway])
            #expect(LLMCategory.allCases.filter { options.llm[$0] != nil } == [.modelArk, .openAI, .google, .custom])
            #expect(ASRCategory.allCases.filter { options.asr[$0] != nil } == [.seedASR2, .seedASR1, .awsTranscribe, .aiGateway])
        }

        @Test("Every cascade profile offers Gemini without changing its default LLM")
        func allCascadeProfilesOfferGemini() {
            let profiles = CircleProfile.all + CircleProfile.otherLanguageProfiles + [.customize]
            for profile in profiles {
                #expect(profile.configurationOptions.llm[.google] == [.google(model: .gemini35FlashLite)])
                let expected: LLMModel =
                    profile.characterLanguage == .other ? .openAI(model: .gpt4o) : .modelArk(model: .seed21Turbo)
                #expect(profile.defaultSettings.llmModel == expected)
            }
            #expect(CharacterConfigurationOptions.endToEnd.llm[.google] == nil)
        }

        @Test("Standard Seed 2.0 choices exclude helper-only voices and preserve order")
        func seedTTS2UsesExpectedDisplayOrder() {
            let expected: [SeedTTS2Voice] = [
                .vivi, .mindy, .stokie, .dacey, .tim, .kian, .cedric, .sophie,
                .jean, .magnus, .mabel, .nadia, .opal, .pearl, .quentin, .vienna,
                .alina, .corinne, .esther, .freya, .gigi, .holly, .lyla, .daisy,
                .tracy, .jess, .pinky, .sandy, .felix, .celeste, .monkeyKing,
            ]
            #expect(CharacterConfigurationOptions.standard.tts[.seedTTS2] == expected.map(VoiceType.seedTTS2))
        }

        @Test("Standard Seed 1.0 choices exclude helper-only voices and preserve order")
        func seedTTS1UsesExpectedStandardDisplayOrder() {
            let expected: [SeedTTS1Voice] = [
                .luna, .edward, .emma, .anna, .olivia, .lily, .tina, .william,
                .james, .grace, .sophia, .mia, .ava, .adam, .sarah, .dryw, .smith,
                .isabella, .andrew, .charlotte, .robert, .thomas, .mark, .lila,
                .ethan, .joseph, .elena, .george, .aria, .glen, .sylus, .candice,
                .lauren, .darcie, .nara, .sophie, .dacey, .owen, .lunaNew,
                .delicateGirl,
            ]
            #expect(CharacterConfigurationOptions.standard.tts[.seedTTS1] == expected.map(VoiceType.seedTTS1))
        }

        @Test("Standard profiles and Customize offer only Matthew for Amazon Polly")
        func standardProfilesOfferOnlyMatthew() {
            for profile in CircleProfile.all + [.customize] {
                #expect(profile.configurationOptions.tts[.amazonPolly] == [.amazonPolly(voice: .matthew)])
            }
        }

        @Test("Cascade catalogs never expose realtime voices")
        func cascadeProfilesOfferOnlySynthesisVoices() {
            for profile in CircleProfile.all + CircleProfile.otherLanguageProfiles + [.customize] {
                #expect(profile.configurationOptions.tts[.realtime] == nil)
                for voices in profile.configurationOptions.tts.values {
                    #expect(voices.allSatisfy { $0.cascadeValidationMessage == nil })
                }
                #expect(profile.defaultSettings.isValid)
            }
        }

        @Test("Removed Seed voices are absent from every selectable catalogue", arguments: ProfileTestFixtures.languages)
        func removedSeedVoicesAreAbsentFromAllCatalogues(contract: LanguageProfileContract) {
            let removedNames = ["Bonnie", "Usseau", "Sweety", "Enzo", "Martins", "Simone"]
            for options in [CharacterConfigurationOptions.standard, .forLanguage(contract.language)] {
                let voices = options.tts[.seedTTS2] ?? []
                #expect(removedNames.allSatisfy { name in !voices.contains { $0.rawValue == name } })
            }
        }

        @Test("Every catalogue includes all ModelArk selections in declaration order", arguments: ProfileTestFixtures.languages)
        func includesAllModelArkSelectionsInEveryCatalogue(contract: LanguageProfileContract) {
            for options in [CharacterConfigurationOptions.standard, .forLanguage(contract.language)] {
                #expect(options.llm[.modelArk] == ModelArkLLMModel.allCases.map(LLMModel.modelArk))
            }
        }

        @Test("Custom and Gateway forms are present with empty choice lists")
        func emptyListsEnableCustomAndGatewayForms() {
            let options = CharacterConfigurationOptions.standard
            #expect(options.llm[.custom] == [])
            #expect(options.tts[.aiGateway] == [])
            #expect(options.asr[.aiGateway] == [])
            #expect(options.llm[.custom] != nil)
            #expect(options.tts[.aiGateway] != nil)
            #expect(options.asr[.aiGateway] != nil)
        }

        @Test("Unavailable categories stay absent rather than becoming forms")
        func absentKeysRepresentUnavailableCategories() {
            let realtime = CharacterConfigurationOptions.endToEnd
            #expect(realtime.tts[.seedTTS2] == nil)
            #expect(realtime.tts[.seedTTS1] == nil)
            #expect(realtime.tts[.amazonPolly] == nil)
            #expect(realtime.tts[.google] == nil)
            #expect(realtime.tts[.aiGateway] == nil)
            #expect(CharacterConfigurationOptions.standard.tts[.google] == nil)
            let thai = CharacterConfigurationOptions.forLanguage(.thai)
            #expect(thai.tts[.seedTTS2] == nil)
            #expect(thai.tts[.seedTTS1] == nil)
            #expect(thai.tts[.amazonPolly] == nil)
            #expect(thai.tts[.aiGateway] == [])
        }

        @Test("Avatar options contain only current Akool choices")
        func avatarOptionsContainOnlyCurrentAkoolChoices() {
            let avatar = CharacterConfigurationOptions.standard.avatar
            #expect(avatar.categories == [.none, .akool, .custom])
            #expect(avatar.presets == [.akool])
            #expect(avatar.providers == [.akool])
        }

        @Test("Custom defaults use empty prose and the documented initial selections")
        func customDefaultsKeepPromptAndGreetingEmpty() {
            let configuration = AppSettings.CharacterConfiguration.customDefaults
            #expect(configuration.prompt == "")
            #expect(configuration.welcomeSpeech == "")
            #expect(configuration.voiceType == .seedTTS2(voice: .opal))
            #expect(configuration.llmModel == .modelArk(model: .seed21Turbo))
            #expect(configuration.asrModel == .seedASR2(model: .seedASR2))
            #expect(configuration.avatarRole.category == .none)
        }
    }

    @Suite("Realtime options")
    struct RealtimeOptionsTests {
        @Test("Realtime offers eight supported OpenAI voices in display order")
        func realtimeVoicesUseExpectedDisplayOrder() {
            let expected = ConfigurationTestFixtures.realtimeVoices.map { VoiceType.realtime(voice: $0.voice) }
            #expect(CharacterConfigurationOptions.endToEnd.tts == [.realtime: expected])
        }

        @Test("Realtime has no cascade LLM or ASR catalogue")
        func realtimeHasNoCascadeLLMOrASRCatalogue() {
            #expect(CharacterConfigurationOptions.endToEnd.llm.isEmpty)
            #expect(CharacterConfigurationOptions.endToEnd.asr.isEmpty)
        }

        @Test("Realtime keeps the current supported avatar choices")
        func realtimeAvatarOptionsMatchSupportedChoices() {
            let avatar = CharacterConfigurationOptions.endToEnd.avatar
            #expect(avatar.categories == [.none, .akool, .custom])
            #expect(avatar.presets == [.akool])
            #expect(avatar.providers == [.akool])
        }
    }

    @Suite("Language options")
    struct LanguageOptionsTests {
        @Test("Each language offers its supported voices in display order", arguments: ProfileTestFixtures.languages)
        func filtersVoicesUsingExplicitLanguageExpectations(contract: LanguageProfileContract) throws {
            let options = CharacterConfigurationOptions.forLanguage(contract.language)
            let expectedCategories: [VoiceCategory] =
                [.seedTTS2, .seedTTS1].filter { contract.additionalVoices[$0] != nil }
                + (contract.additionalVoices[.amazonPolly] == nil ? [] : [.amazonPolly])
                + (contract.language == .russian ? [] : [.google]) + [.aiGateway]
            #expect(VoiceCategory.allCases.filter { options.tts[$0] != nil } == expectedCategories)
            if contract.language == .russian {
                #expect(options.tts[.google] == nil)
                #expect(CircleProfile.russianHelper.configurationOptions.tts[.google] == nil)
            } else {
                #expect(options.tts[.google]?.map(\.rawValue) == ProfileTestFixtures.googleVoiceNames)
            }
            for (category, expected) in contract.additionalVoices {
                let actual = try #require(options.tts[category])
                #expect(actual == expected)
            }
        }

        @Test("Language-specific lists contain distinct supported voices", arguments: ProfileTestFixtures.languages)
        func languageVoicesRemainDistinctSupportedSelections(contract: LanguageProfileContract) {
            let options = CharacterConfigurationOptions.forLanguage(contract.language)
            let supported = Set(ConfigurationTestFixtures.builtInVoices + GoogleTTSVoice.allCases.map(VoiceType.google))
            for voices in options.tts.values {
                #expect(voices.allSatisfy { supported.contains($0) })
                #expect(Set(voices).count == voices.count)
            }
        }

        @Test("Presets expose every built-in voice except unassigned Turkish Polly")
        func catalogExcludesVoicesWithoutSupportedProfiles() {
            let options =
                [CharacterConfigurationOptions.standard, .endToEnd]
                + ProfileTestFixtures.languages.map { CharacterConfigurationOptions.forLanguage($0.language) }
            let selectable = Set(options.flatMap { $0.tts.values.flatMap { $0 } })
            let supported = Set(ConfigurationTestFixtures.builtInVoices + GoogleTTSVoice.allCases.map(VoiceType.google))
            #expect(selectable == supported.subtracting([.amazonPolly(voice: .filiz)]))
        }

        @Test("Every language retains the Gateway form", arguments: ProfileTestFixtures.languages)
        func retainsGatewayFormForEveryLanguage(contract: LanguageProfileContract) {
            #expect(CharacterConfigurationOptions.forLanguage(contract.language).tts[.aiGateway] == [])
        }

        @Test("Language helpers offer only their supported ASR providers in display order", arguments: ProfileTestFixtures.languages)
        func languageHelpersFilterASRProviders(contract: LanguageProfileContract) throws {
            let options = CharacterConfigurationOptions.forLanguage(contract.language)
            let standard = CharacterConfigurationOptions.standard
            let exclusions: [ProfileLanguage: ASRCategory] = [
                .cantonese: .googleV2, .thai: .googleV2, .arabic: .googleV2,
                .vietnamese: .googleV1, .french: .googleV1, .italian: .googleV1,
                .russian: .seedASR1,
            ]
            var expectedASR = standard.asr
            expectedASR[.googleV1] = [.google(model: .speechToTextV1)]
            expectedASR[.googleV2] = [.google(model: .speechToTextV2)]
            if let excluded = exclusions[contract.language] {
                expectedASR[excluded] = nil
            }
            let expectedOrder: [ASRCategory] = [.seedASR2, .seedASR1, .awsTranscribe, .googleV1, .googleV2, .aiGateway]
            #expect(options.llm == standard.llm)
            #expect(options.asr == expectedASR)
            let profile = try #require(CircleProfile.character(withID: contract.id))
            #expect(profile.configurationOptions.asr == expectedASR)
            #expect(
                ASRCategory.allCases.filter { options.asr[$0] != nil }
                    == expectedOrder.filter { $0 != exclusions[contract.language] }
            )
            #expect(options.avatar.categories == standard.avatar.categories)
            #expect(options.avatar.presets == standard.avatar.presets)
            #expect(options.avatar.providers == standard.avatar.providers)
        }
    }

    @Suite("Report compatibility")
    struct ReportCompatibilityTests {
        @Test(
            "Legacy reports reject unknown providers and models",
            arguments: [
                "Standard / LLM / ModelArk / Unknown Model",
                "Standard / LLM / Unsupported Provider / Unknown Model",
                "Standard / ASR / Unsupported Provider / Unknown Model",
                "Standard / TTS / Voices / Unsupported Provider / Unknown Voice",
            ]
        )
        func rejectsUnknownProviderOrModelFromLegacyReports(heading: String) {
            let report = """
                \(heading)
                Failed - 16/11/2026, 1:00 PM
                Previously recorded endpoint failure.
                {
                  "Selection": {}
                }
                """
            #expect(throws: ConfigurationTestReport.ImportError.self) {
                try ConfigurationTestReport.decode(report, cases: [], contexts: [])
            }
        }

        @Test(
            "Legacy reports preserve historical voices outside the supplied test cases",
            arguments: ["Bonnie", "Sweety", "Enzo", "Martins", "Usseau", "Simone"]
        )
        func preservesRetiredVoiceResultsFromLegacyReports(voice: String) throws {
            let report = """
                Standard / TTS / Voices / Seed TTS 2.0 / \(voice)
                Failed - 16/11/2026, 1:00 PM
                Previously recorded failure.
                {
                  "Selection": {}
                }
                """
            let records = try ConfigurationTestReport.decode(report, cases: [], contexts: [])
            #expect(records.count == 1)
            let record = try #require(records.values.first)
            #expect(record.status == .failed)
            #expect(record.notes == "Previously recorded failure.")
        }

        @Test("Retired voice matching does not accept unrelated voice names")
        func rejectsUnknownVoiceInsteadOfTreatingItAsRetired() {
            let report = """
                Standard / TTS / Voices / Seed TTS 2.0 / Bonnie Extra
                Failed - 16/11/2026, 1:00 PM
                {
                  "Selection": {}
                }
                """
            #expect(throws: ConfigurationTestReport.ImportError.self) {
                try ConfigurationTestReport.decode(report, cases: [], contexts: [])
            }
        }
    }
}
