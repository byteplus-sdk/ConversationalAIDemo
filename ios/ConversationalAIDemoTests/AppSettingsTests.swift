import Foundation
import Testing
@testable import ConversationalAIDemo

/** Settings transformations preserve unrelated state, restore character edits, and enforce active-route preconditions. */
@Suite("AppSettings contracts")
struct AppSettingsTests {
    @Suite("Defaults and identity")
    struct DefaultsAndIdentityTests {
        @Test("Base settings have no character-specific prose")
        func basePromptAndGreetingAreEmpty() {
            #expect(AppSettings().prompt == "")
            #expect(AppSettings().welcomeSpeech == "")
        }

        @Test("Base settings select cascade without tools or avatar")
        func defaultsToCascadeWithoutToolsOrAvatar() {
            let settings = AppSettings()
            #expect(settings.mode == .cascade)
            #expect(!settings.webSearch)
            #expect(settings.mcpItems.isEmpty)
            #expect(settings.avatarRole.category == .none)
            #expect(settings.microphone == .automatic)
        }

        @Test("Microphone identity is independent of display name")
        func microphoneIdentityUsesPortUIDRatherThanName() {
            let first = AppSettings.Microphone(portUID: "first", name: "Same name")
            let renamed = AppSettings.Microphone(portUID: "first", name: "New name")
            let second = AppSettings.Microphone(portUID: "second", name: "Same name")
            #expect(first.id == "input:first")
            #expect(first.id == renamed.id)
            #expect(first.id != second.id)
            #expect(AppSettings.Microphone.automatic.id == "automatic")
            #expect(first.rawValue == "Same name")
        }

        @Test("Runtime capture sources retain distinct identities")
        func visionSourceMetadataOnlyDescribesRuntimeCapture() {
            #expect(AppSettings.VisionSource.allCases == [.camera, .screen])
            #expect(AppSettings.VisionSource.camera.id == 0)
            #expect(AppSettings.VisionSource.screen.id == 1)
            #expect(AppSettings.VisionSource.camera.displayName == "Camera")
            #expect(AppSettings.VisionSource.screen.displayName == "Screen share")
        }
    }

    @Suite("Subtitle controls")
    struct SubtitleControlTests {
        @Test("Every Amazon Polly voice preserves and allows subtitle visibility changes", arguments: AmazonPollyVoice.allCases)
        func amazonPollySupportsSubtitleControls(voice: AmazonPollyVoice) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.subtitlesEnabled = true
            settings.voiceType = .amazonPolly(voice: voice)
            #expect(settings.supportsSubtitles)
            #expect(settings.subtitlesEnabled)
            let original = settings

            settings.subtitlesEnabled = false
            #expect(!settings.subtitles)
            #expect(!settings.subtitlesEnabled)
            #expect(!settings.requiresCallRestart(comparedTo: original))

            settings.subtitlesEnabled = true
            #expect(settings.subtitles)
            #expect(settings.subtitlesEnabled)
        }
    }

    @Suite("Character validation")
    struct CharacterValidationTests {
        @Test("Explicitly configured cascade settings are valid")
        func validCascadeConfigurationHasNoError() {
            let settings = ConfigurationTestFixtures.cascade()
            #expect(settings.isValid)
            #expect(settings.characterConfiguration.isValid)
            #expect(settings.validationMessage == nil)
        }

        @Test("Character errors take precedence over tool errors")
        func reportsCharacterErrorsBeforeToolErrors() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .aiGateway(model: AIGatewayTTSModel())
            settings.mcpItems = [AppSettings.MCPItem()]
            #expect(settings.validationMessage == "Enter a valid ws:// or wss:// TTS Gateway WebSocket URL.")
            #expect(settings.toolsValidationMessage != nil)
        }

        @Test("Correcting components exposes validation errors in UI order")
        func reportsComponentErrorsInOrder() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .aiGateway(model: AIGatewayTTSModel())
            settings.llmModel = .custom(model: CustomLLMModel())
            settings.asrModel = .aiGateway(model: AIGatewayASRModel())
            settings.avatarRole = AvatarRole(category: .custom)
            #expect(settings.validationMessage == "Enter a valid ws:// or wss:// TTS Gateway WebSocket URL.")
            settings.voiceType = .seedTTS2(voice: .pearl)
            #expect(settings.validationMessage == "Enter the Custom LLM model name.")
            settings.llmModel = ConfigurationTestFixtures.custom().llmModel
            #expect(settings.validationMessage == "Enter a valid ws:// or wss:// ASR Gateway WebSocket URL.")
            settings.asrModel = .awsTranscribe(model: .awsTranscribe)
            #expect(settings.validationMessage == "Choose an avatar provider and enter a Digital Avatar ID.")
            settings.avatarRole = AvatarRole()
            #expect(settings.isValid)
        }

        @Test(
            "Built-in models require no editable request identifiers",
            arguments: ModelArkLLMModel.allCases.map(LLMModel.modelArk)
                + OpenAILLMModel.allCases.map(LLMModel.openAI) + GoogleLLMModel.allCases.map(LLMModel.google)
        )
        func builtInModelsNeedNoEditableIdentifiers(model: LLMModel) {
            #expect(AppSettings.llmValidationMessage(model: model) == nil)
        }

        @Test("Custom model reports name, URL, and API key errors in form order")
        func customRequiresNameURLAndAPIKeyInOrder() {
            var settings = ConfigurationTestFixtures.custom()
            settings.llmModel = .custom(model: CustomLLMModel())
            #expect(settings.validationMessage == "Enter the Custom LLM model name.")
            settings.llmModel = .custom(model: CustomLLMModel(modelName: "test-model"))
            #expect(settings.validationMessage == "Enter a valid HTTPS endpoint URL for the Custom LLM.")
            settings.llmModel = .custom(model: CustomLLMModel(modelName: "test-model", endpointURL: "https://llm.example.com"))
            #expect(settings.validationMessage == "Enter the Custom LLM API key.")
            settings.llmModel = ConfigurationTestFixtures.custom().llmModel
            #expect(settings.validationMessage == nil)
        }

        @Test("Gateway settings surface credential, voice, and optional field errors")
        func gatewaySurfacesFieldValidationMessages() {
            var settings = ConfigurationTestFixtures.cascade()
            let cases: [(WritableKeyPath<AIGatewayTTSModel, String>, String, String)] = [
                (\.apiKey, " \n", "Enter the TTS Gateway API key."),
                (\.voice, " \n", "Enter the TTS Gateway voice."),
                (\.pitch, "NaN", "TTS Pitch must be a finite number or empty."),
                (\.extraData, "[]", "TTS ExtraData must be a JSON object or empty."),
            ]
            for (field, value, message) in cases {
                var model = ConfigurationTestFixtures.gatewayTTS()
                model[keyPath: field] = value
                settings.voiceType = .aiGateway(model: model)
                #expect(settings.validationMessage == message)
                #expect(!settings.isValid)
            }
            settings.voiceType = .aiGateway(model: ConfigurationTestFixtures.gatewayTTS())
            #expect(settings.validationMessage == nil)
        }

        @Test("Recognition follows the selected profile across provider and saved configuration changes")
        func recognitionLanguageIsFixedByProfile() {
            var settings = ConfigurationTestFixtures.cascade()
            for contract in ProfileTestFixtures.languages {
                settings.selectCharacter(contract.id)
                for model in [ASRModel.seedASR2(model: .seedASR2), .seedASR1(model: .seedASR1), .awsTranscribe(model: .awsTranscribe)] {
                    settings.asrModel = model
                    #expect(settings.asrLanguage == contract.locale)
                }
                settings.characterConfiguration = ConfigurationTestFixtures.cascade().characterConfiguration
                #expect(settings.asrLanguage == contract.locale)
                settings.selectCharacter(.customize)
                #expect(settings.asrLanguage == "en-US")
                settings.selectCharacter(contract.id)
                #expect(settings.asrLanguage == contract.locale)
            }
            settings.selectCharacterLanguage(.chineseEnglish)
            #expect(settings.asrLanguage == "ru-RU")
            settings.selectCharacter(CircleProfile.aiAssistant.id)
            #expect(settings.asrLanguage == "en-US")
        }
    }

    @Suite("Realtime validation")
    struct RealtimeValidationTests {
        @Test(
            "Realtime accepts exactly the supported OpenAI voices",
            arguments: ConfigurationTestFixtures.builtInVoices + [.aiGateway(model: ConfigurationTestFixtures.gatewayTTS())]
        )
        func requiresSupportedRealtimeVoice(voice: VoiceType) {
            var settings = ConfigurationTestFixtures.realtime()
            settings.voiceType = voice
            let supported = ConfigurationTestFixtures.realtimeVoices.contains { voice == .realtime(voice: $0.voice) }
            #expect(settings.isValid == supported)
            #expect(settings.validationMessage == voice.realtimeValidationMessage)
            #expect(
                settings.validationMessage == (supported ? nil : "Select a supported OpenAI voice for end-to-end mode.")
            )
        }

        @Test("Realtime still validates its active avatar for every supported voice", arguments: ConfigurationTestFixtures.realtimeVoices.map(\.voice))
        func validatesRealtimeAvatar(voice: RealtimeVoice) {
            var settings = ConfigurationTestFixtures.realtime()
            settings.voiceType = .realtime(voice: voice)
            settings.avatarRole = AvatarRole(category: .custom)
            #expect(!settings.isValid)
            settings.avatarRole = AvatarRole(category: .custom, provider: .akool, digitalAvatarID: "test-avatar")
            #expect(settings.isValid)
            settings.avatarRole = AvatarRole(category: .akool)
            #expect(settings.isValid)
            settings.avatarRole = AvatarRole()
            #expect(settings.isValid)
        }

        @Test("Cascade settings reject integrated realtime voices", arguments: RealtimeVoice.allCases)
        func cascadeRejectsRealtimeVoices(voice: RealtimeVoice) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .realtime(voice: voice)
            #expect(!settings.isValid)
            #expect(settings.validationMessage == "Realtime voices are only available in end-to-end mode.")
            #expect(!settings.characterConfiguration.isValid)
        }

        @Test("Inactive cascade fields cannot invalidate realtime settings")
        func doesNotValidateInactiveCascadeFields() {
            var settings = ConfigurationTestFixtures.realtime()
            settings.llmModel = .custom(model: CustomLLMModel())
            settings.asrModel = .aiGateway(model: AIGatewayASRModel())
            settings.mcpItems = [AppSettings.MCPItem()]
            settings.webSearch = true
            #expect(settings.isValid)
            #expect(settings.toolsValidationMessage == nil)
            #expect(!settings.supportsTools)
        }
    }

    @Suite("Tool support")
    struct ToolSupportTests {
        @Test(
            "Tools require both cascade mode and a supported LLM route",
            arguments: [
                (AppSettings.Mode.cascade, LLMModel.modelArk(model: .seed21Turbo), true),
                (.cascade, .custom(model: CustomLLMModel()), true),
                (.cascade, .openAI(model: .gpt4o), false),
                (.cascade, .google(model: .gemini35FlashLite), false),
                (.endToEnd, .modelArk(model: .seed21Turbo), false),
                (.endToEnd, .custom(model: CustomLLMModel()), false),
                (.endToEnd, .openAI(model: .gpt4o), false),
                (.endToEnd, .google(model: .gemini35FlashLite), false),
            ]
        )
        func supportsToolsOnlyOnCascadeModelArkOrCustom(mode: AppSettings.Mode, model: LLMModel, supported: Bool) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.mode = mode
            settings.llmModel = model
            #expect(settings.supportsTools == supported)
        }

        @Test(
            "Search cannot be enabled on an unsupported cascade route",
            arguments: [LLMModel.openAI(model: .gpt4o), .google(model: .gemini35FlashLite)]
        )
        func rejectsSearchOnUnsupportedCascadeRoute(model: LLMModel) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = model
            settings.webSearch = true
            #expect(settings.toolsValidationMessage == "Web search requires a ModelArk or Custom LLM.")
            #expect(!settings.isValid)
        }

        @Test("Remembered MCP entries do not activate on an unsupported route")
        func inactiveMCPDoesNotBecomeActive() {
            var settings = ConfigurationTestFixtures.realtime()
            settings.mcpItems = [ConfigurationTestFixtures.mcp()]
            #expect(!settings.hasActiveMCP)
            settings.mode = .cascade
            settings.llmModel = .openAI(model: .gpt4o)
            #expect(!settings.hasActiveMCP)
            settings.llmModel = .google(model: .gemini35FlashLite)
            #expect(!settings.hasActiveMCP)
            settings.llmModel = .modelArk(model: .seed21Turbo)
            #expect(settings.hasActiveMCP)
            settings.mcpItems = []
            #expect(!settings.hasActiveMCP)
        }

        @Test("MCP validity applies only to tool-capable routes")
        func validatesMCPOnlyWhenRouteSupportsTools() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.mcpItems = [AppSettings.MCPItem()]
            #expect(settings.toolsValidationMessage != nil)
            #expect(!settings.isValid)
            settings.llmModel = .openAI(model: .gpt4o)
            #expect(settings.toolsValidationMessage == nil)
            #expect(settings.isValid)
        }

        @Test("The first invalid MCP item determines the actionable error")
        func reportsFirstInvalidMCPItem() {
            var settings = ConfigurationTestFixtures.cascade()
            var first = ConfigurationTestFixtures.mcp(name: "first")
            first.url = ""
            let second = AppSettings.MCPItem()
            settings.mcpItems = [first, second]
            #expect(settings.toolsValidationMessage == first.urlValidationMessage)
            settings.mcpItems.reverse()
            #expect(settings.toolsValidationMessage == "Enter a name for each MCP service, or delete the unused entry.")
        }
    }

    @Suite("MCP item validation")
    struct MCPItemValidationTests {
        @Test("Service names must be nonblank and unique after trimming")
        func requiresTrimmedUniqueServiceName() {
            for name in ConfigurationTestFixtures.blankStrings {
                let item = ConfigurationTestFixtures.mcp(name: name)
                #expect(item.nameValidationMessage(in: [item], webSearchEnabled: false) != nil)
            }
            let first = ConfigurationTestFixtures.mcp(name: " calendar ")
            let second = ConfigurationTestFixtures.mcp(name: "calendar\n")
            #expect(first.nameValidationMessage(in: [first, second], webSearchEnabled: false) != nil)
            #expect(second.nameValidationMessage(in: [first, second], webSearchEnabled: false) != nil)
        }

        @Test("An item does not conflict with its own saved identity")
        func excludesOwnUUIDFromDuplicateCheck() {
            let item = ConfigurationTestFixtures.mcp()
            var edited = item
            edited.name = " calendar \n"
            #expect(edited.nameValidationMessage(in: [item], webSearchEnabled: false) == nil)
            #expect(edited.id == item.id)
        }

        @Test("Service name equality is case-sensitive")
        func nameComparisonIsCurrentlyCaseSensitive() {
            let first = ConfigurationTestFixtures.mcp(name: "Calendar")
            let second = ConfigurationTestFixtures.mcp(name: "calendar")
            #expect(first.nameValidationMessage(in: [first, second], webSearchEnabled: false) == nil)
            #expect(second.nameValidationMessage(in: [first, second], webSearchEnabled: false) == nil)
        }

        @Test("Only the exact search function name is reserved while search is active")
        func reservesExactWebSearchNameOnlyWhileSearchIsEnabled() {
            let reserved = ConfigurationTestFixtures.mcp(name: " web_search \n")
            #expect(reserved.nameValidationMessage(in: [reserved], webSearchEnabled: true) != nil)
            #expect(reserved.nameValidationMessage(in: [reserved], webSearchEnabled: false) == nil)
            let distinct = ConfigurationTestFixtures.mcp(name: "Web_Search")
            #expect(distinct.nameValidationMessage(in: [distinct], webSearchEnabled: true) == nil)
        }

        @Test("MCP requires a safe HTTPS URL", arguments: ConfigurationTestFixtures.unsafeHTTPSURLs)
        func requiresSyntacticallyValidHTTPSURL(url: String) {
            var item = ConfigurationTestFixtures.mcp()
            item.url = url
            #expect(item.urlValidationMessage != nil)
            item.url = " https://tools.example.com/sse \n"
            #expect(item.urlValidationMessage == nil)
        }

        @Test("MCP requires only a valid name and URL")
        func reportsMCPFieldErrorsInOrder() {
            var item = AppSettings.MCPItem()
            #expect(item.validationMessage(in: [item], webSearchEnabled: false) == "Enter a name for each MCP service, or delete the unused entry.")
            item.name = "calendar"
            #expect(item.validationMessage(in: [item], webSearchEnabled: false) == item.urlValidationMessage)
            item.url = "https://tools.example.com"
            #expect(item.validationMessage(in: [item], webSearchEnabled: false) == nil)
        }
    }

    @Suite("Character configuration round trip")
    struct CharacterConfigurationRoundTripTests {
        @Test("Writing a character configuration then reading it is lossless")
        func copiesAllCharacterFieldsThroughGetterAndSetter() {
            var settings = ConfigurationTestFixtures.cascade()
            var gateway = ConfigurationTestFixtures.gatewayTTS()
            gateway.speed = "1.5"
            let configuration = AppSettings.CharacterConfiguration(
                prompt: "Edited prompt",
                welcomeSpeech: "Edited greeting",
                voiceType: .aiGateway(model: gateway),
                llmModel: .custom(
                    model: CustomLLMModel(
                        modelName: "edited-model",
                        endpointURL: "https://llm.example.com",
                        apiKey: "synthetic-llm-key"
                    )
                ),
                asrModel: .aiGateway(model: ConfigurationTestFixtures.gatewayASR()),
                avatarRole: AvatarRole(category: .custom, provider: .akool, digitalAvatarID: "test-avatar")
            )
            settings.characterConfiguration = configuration
            #expect(settings.characterConfiguration == configuration)
            #expect(settings.prompt == "Edited prompt")
            #expect(settings.welcomeSpeech == "Edited greeting")
            #expect(settings.asrLanguage == "en-US")
            let original = settings
            settings.characterConfiguration = settings.characterConfiguration
            #expect(settings == original)
        }

        @Test("Writing character fields preserves all call-wide state")
        func doesNotOverwriteCallWideSettings() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.webSearch = true
            settings.mcpItems = [ConfigurationTestFixtures.mcp()]
            settings.microphone = .init(portUID: "input", name: "Test input")
            settings.subtitles = true
            settings.noiseReduction = false
            settings.voiceInterruption = false
            settings.deepThinking = true
            let original = settings
            settings.characterConfiguration = ConfigurationTestFixtures.custom().characterConfiguration
            settings.characterConfiguration = original.characterConfiguration
            #expect(settings == original)
        }
    }

    @Suite("Character selection")
    struct CharacterSelectionTests {
        @Test("First selection loads that character's defaults")
        func loadsProfileDefaultsOnFirstSelection() {
            for profile in CircleProfile.all {
                var settings = ConfigurationTestFixtures.cascade()
                settings.selectCharacter(profile.id)
                #expect(settings.selectedCharacterID == profile.id)
                #expect(settings.characterConfiguration == profile.defaultSettings.characterConfiguration)
            }
            var realtime = ConfigurationTestFixtures.cascade()
            realtime.selectCharacter(.endToEnd)
            #expect(realtime.characterConfiguration == CircleProfile.endToEnd.defaultSettings.characterConfiguration)
        }

        @Test("Switching away and back restores edits without altering call-wide fields")
        func savesAndRestoresEditsWhenChangingCharacter() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectCharacter(CircleProfile.aiAssistant.id)
            settings.characterConfiguration = ConfigurationTestFixtures.custom().characterConfiguration
            settings.asrModel = .aiGateway(model: ConfigurationTestFixtures.gatewayASR())
            settings.prompt = "Persistent edit"
            settings.webSearch = true
            let edited = settings.characterConfiguration
            settings.selectCharacter(CircleProfile.aiTutor.id)
            settings.selectCharacter(CircleProfile.aiAssistant.id)
            #expect(settings.characterConfiguration == edited)
            #expect(settings.webSearch)
            #expect(settings.characterConfigurations[CircleProfile.aiAssistant.id] == edited)
        }

        @Test("Reselecting the current character is the identity transformation")
        func reselectingSameCharacterPreservesCurrentEdits() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectCharacter(CircleProfile.aiTutor.id)
            settings.prompt = "Do not reset"
            let original = settings
            settings.selectCharacter(CircleProfile.aiTutor.id)
            #expect(settings == original)
        }

        @Test("Customize starts without another character's prompt")
        func customizeStartsWithEmptyPromptAndGreeting() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectCharacter(.customize)
            #expect(settings.prompt == "")
            #expect(settings.welcomeSpeech == "")
            #expect(settings.selectedCharacterID == .customize)
        }

        @Test("Unknown characters receive a deterministic empty-prose fallback")
        func unknownCharacterUsesDocumentedFallback() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectCharacter(.cascade(identifier: "unknown-character"))
            #expect(settings.prompt == "")
            #expect(settings.welcomeSpeech == "")
            #expect(settings.voiceType == .seedTTS2(voice: .pearl))
            #expect(settings.avatarRole == AvatarRole())
            #expect(settings.characterLanguage == .chineseEnglish)
        }

        @Test("Options come from the selected profile or the standard fallback")
        func resolvesCharacterOptionsForPresetRealtimeCustomizeAndUnknown() {
            var settings = ConfigurationTestFixtures.cascade()
            ConfigurationTestFixtures.expectOptionsEqual(settings.characterOptions, .standard)
            for profile in CircleProfile.all + CircleProfile.otherLanguageProfiles {
                settings.selectedCharacterID = profile.id
                ConfigurationTestFixtures.expectOptionsEqual(settings.characterOptions, profile.configurationOptions)
            }
            settings.selectedCharacterID = .endToEnd
            ConfigurationTestFixtures.expectOptionsEqual(settings.characterOptions, .endToEnd)
            for id in [CircleProfile.ID.customize, .cascade(identifier: "unknown")] {
                settings.selectedCharacterID = id
                ConfigurationTestFixtures.expectOptionsEqual(settings.characterOptions, .standard)
            }
        }
    }

    @Suite("Language selection")
    struct LanguageSelectionTests {
        @Test(
            "Switching language groups saves character edits and preserves call preferences",
            arguments: [CircleProfile.aiTutor.id, .cascade(identifier: "japanese-helper"), .customize]
        )
        func switchesLanguageAndRestoresCharacterEdits(id: CircleProfile.ID) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectCharacter(id)
            settings.characterConfiguration = ConfigurationTestFixtures.custom().characterConfiguration
            settings.asrModel = .aiGateway(model: ConfigurationTestFixtures.gatewayASR())
            settings.webSearch = true
            settings.mcpItems = [ConfigurationTestFixtures.mcp()]
            settings.noiseReduction = false
            settings.voiceInterruption = false
            settings.deepThinking = true
            settings.subtitles = true
            settings.microphone = .init(portUID: "test-microphone", name: "Synthetic Input")
            settings.characterConfigurations[CircleProfile.aiAssistant.id] = ConfigurationTestFixtures.cascade().characterConfiguration
            let original = settings

            let destination: CircleProfile = original.characterLanguage == .other ? .aiAssistant : .cantoneseHelper
            let destinationConfiguration = original.characterConfigurations[destination.id] ?? destination.defaultSettings.characterConfiguration
            var expected = original
            expected.characterLanguage = destination.characterLanguage
            expected.selectedCharacterID = destination.id
            expected.selectedCharactersByLanguage[original.characterLanguage] = id
            expected.selectedCharactersByLanguage[destination.characterLanguage] = destination.id
            expected.characterConfigurations[id] = original.characterConfiguration
            expected.characterConfiguration = destinationConfiguration

            settings.selectCharacterLanguage(destination.characterLanguage)
            #expect(settings == expected)

            expected.characterConfigurations[destination.id] = destinationConfiguration
            expected.characterLanguage = original.characterLanguage
            expected.selectedCharacterID = id
            expected.characterConfiguration = original.characterConfiguration
            settings.selectCharacterLanguage(original.characterLanguage)
            #expect(settings == expected)
        }

        @Test(
            "Switching groups restores valid remembered characters and replaces stale or wrong-group IDs",
            arguments: [
                CircleProfile.ID.cascade(identifier: "removed-character"), CircleProfile.aiTutor.id, .endToEnd, .customize,
                .cascade(identifier: "japanese-helper"),
            ]
        )
        func restoresValidRememberedSelectionOrFirstCharacter(id: CircleProfile.ID) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectCharacter(CircleProfile.aiTutor.id)
            settings.prompt = "Retain the active character."
            settings.selectedCharactersByLanguage[.other] = id
            settings.selectedCharactersByLanguage[.chineseEnglish] = .cascade(identifier: "japanese-helper")
            let editedTutor = settings.characterConfiguration
            let expectedProfile: CircleProfile = id == .cascade(identifier: "japanese-helper") ? .japaneseHelper : .cantoneseHelper

            settings.selectCharacterLanguage(.other)
            #expect(settings.characterLanguage == .other)
            #expect(settings.selectedCharacterID == expectedProfile.id)
            #expect(settings.characterConfiguration == expectedProfile.defaultSettings.characterConfiguration)
            #expect(settings.characterConfigurations[CircleProfile.aiTutor.id] == editedTutor)
            #expect(settings.selectedCharactersByLanguage[.other] == expectedProfile.id)
            #expect(settings.selectedCharactersByLanguage[.chineseEnglish] == CircleProfile.aiTutor.id)

            settings.selectCharacterLanguage(.chineseEnglish)
            #expect(settings.characterLanguage == .chineseEnglish)
            #expect(settings.selectedCharacterID == CircleProfile.aiTutor.id)
            #expect(settings.characterConfiguration == editedTutor)
            #expect(settings.characterConfigurations[expectedProfile.id] == expectedProfile.defaultSettings.characterConfiguration)
        }

        @Test("Switching groups without an active character selects the remembered or first profile", arguments: [false, true])
        func switchingLanguagesCreatesASelection(remembered: Bool) {
            var settings = ConfigurationTestFixtures.custom()
            if remembered {
                settings.selectedCharactersByLanguage[.other] = CircleProfile.japaneseHelper.id
            }
            let expectedProfile: CircleProfile = remembered ? .japaneseHelper : .cantoneseHelper

            settings.selectCharacterLanguage(.other)
            #expect(settings.characterLanguage == .other)
            #expect(settings.selectedCharacterID == expectedProfile.id)
            #expect(settings.characterConfiguration == expectedProfile.defaultSettings.characterConfiguration)
            #expect(settings.characterConfigurations.isEmpty)
            #expect(settings.selectedCharactersByLanguage == [.other: expectedProfile.id])

            settings.selectCharacterLanguage(.chineseEnglish)
            #expect(settings.characterLanguage == .chineseEnglish)
            #expect(settings.selectedCharacterID == CircleProfile.aiAssistant.id)
            #expect(settings.characterConfiguration == CircleProfile.aiAssistant.defaultSettings.characterConfiguration)
            #expect(settings.characterConfigurations[expectedProfile.id] == expectedProfile.defaultSettings.characterConfiguration)
            #expect(settings.selectedCharactersByLanguage == [.other: expectedProfile.id, .chineseEnglish: CircleProfile.aiAssistant.id])
        }

        @Test("Reselecting the active language is the identity transformation")
        func reselectingSameLanguageDoesNotResetEdits() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectCharacter(CircleProfile.aiTutor.id)
            settings.prompt = "Do not reset"
            settings.mcpItems = [ConfigurationTestFixtures.mcp()]
            let original = settings
            settings.selectCharacterLanguage(.chineseEnglish)
            #expect(settings == original)
            settings.selectCharacterLanguage(.other)
            settings.prompt = "Another edit"
            let other = settings
            settings.selectCharacterLanguage(.other)
            #expect(settings == other)
        }

        @Test("Explicit character choices still switch profiles and restore each character's edits")
        func explicitProfileSelectionChangesCharacterAndRestoresEdits() throws {
            let otherID = CircleProfile.ID.cascade(identifier: "japanese-helper")
            let other = try #require(CircleProfile.character(withID: otherID))
            var settings = ConfigurationTestFixtures.cascade()
            settings.selectCharacter(CircleProfile.aiTutor.id)
            settings.characterConfiguration = ConfigurationTestFixtures.custom().characterConfiguration
            settings.prompt = "Tutor edit"
            let editedTutor = settings.characterConfiguration

            settings.selectCharacterLanguage(.other)
            #expect(settings.selectedCharacterID == CircleProfile.cantoneseHelper.id)
            #expect(settings.characterConfiguration == CircleProfile.cantoneseHelper.defaultSettings.characterConfiguration)
            #expect(settings.characterConfigurations[CircleProfile.aiTutor.id] == editedTutor)
            settings.selectCharacter(otherID)
            #expect(settings.selectedCharacterID == otherID)
            #expect(settings.characterLanguage == .other)
            #expect(settings.characterConfiguration == other.defaultSettings.characterConfiguration)
            #expect(settings.characterConfigurations[CircleProfile.aiTutor.id] == editedTutor)

            settings.prompt = "Language edit"
            let editedOther = settings.characterConfiguration
            settings.selectCharacterLanguage(.chineseEnglish)
            #expect(settings.selectedCharacterID == CircleProfile.aiTutor.id)
            #expect(settings.characterLanguage == .chineseEnglish)
            #expect(settings.characterConfiguration == editedTutor)
            #expect(settings.characterConfigurations[otherID] == editedOther)

            settings.selectCharacterLanguage(.other)
            #expect(settings.selectedCharacterID == otherID)
            #expect(settings.characterLanguage == .other)
            #expect(settings.characterConfiguration == editedOther)

            settings.selectCharacter(CircleProfile.aiTutor.id)
            #expect(settings.selectedCharacterID == CircleProfile.aiTutor.id)
            #expect(settings.characterLanguage == .chineseEnglish)
            #expect(settings.characterConfiguration == editedTutor)
        }
    }
}
