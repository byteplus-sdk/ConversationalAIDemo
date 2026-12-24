import Foundation
import Testing
@testable import ConversationalAIDemo

/** Payload postconditions and invalid-input preconditions are independent of provider connections and UI state. */
@Suite("VoiceAgentConfigurationBuilder contracts")
struct VoiceAgentConfigurationBuilderTests {
    @Suite("Build and mode")
    struct BuildAndModeTests {
        @Test("Non-UI callers cannot build invalid settings")
        func rejectsInvalidSettingsDefensively() {
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .aiGateway(model: AIGatewayTTSModel())
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().build(settings) }
        }

        @Test("Cascade build combines the required provider and media fields")
        func buildsCascadeProviderEnvelope() throws {
            let settings = ConfigurationTestFixtures.cascade()
            let original = settings
            let built = try ConfigurationTestFixtures.builder().build(settings)
            #expect(built.mode == .cascade)
            #expect(built.avatarConfiguration == nil)
            #expect(settings == original)
            #expect(Set(built.configuration.keys) == Set(["ASRConfig", "LLMConfig", "TTSConfig", "AvatarConfig", "InterruptMode", "SubtitleConfig"]))
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(built.configuration["ASRConfig"] as? [String: Any]),
                [
                    "Provider": "BytePlus", "ProviderParams": ["Language": "en-US", "ApiResourceId": "test-asr-resource"],
                ]
            )
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(built.configuration["TTSConfig"] as? [String: Any]),
                [
                    "Provider": "byteplus_Bidirectional_streaming", "ProviderParams": ["audio": ["voice_type": "test-voice"]],
                ]
            )
            ConfigurationTestFixtures.expectJSONEqual(try #require(built.configuration["AvatarConfig"] as? [String: Any]), ["Enabled": false])
            let llm = try #require(built.configuration["LLMConfig"] as? [String: Any])
            #expect(llm["Provider"] as? String == "BytePlus")
            #expect(llm["EndPointId"] as? String == "test-endpoint")
            #expect(llm["SystemMessages"] as? [String] == ["Answer the test question."])
        }

        @Test("Voice interruption maps to the backend interrupt mode", arguments: [(true, 0), (false, 1)])
        func mapsVoiceInterruptionToInterruptMode(enabled: Bool, expected: Int) throws {
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceInterruption = enabled
            let built = try ConfigurationTestFixtures.builder().build(settings)
            #expect(built.configuration["InterruptMode"] as? Int == expected)
        }

        @Test("Realtime serializes every supported voice without cascade configuration", arguments: ConfigurationTestFixtures.realtimeVoices)
        func realtimeUsesSelectedVoiceAndHostedProxyProvider(voice: RealtimeVoice, requestID: String) throws {
            var settings = ConfigurationTestFixtures.realtime()
            settings.voiceType = .realtime(voice: voice)
            let builder = ConfigurationTestFixtures.builder(resolved: VoiceAgentResolvedConfiguration())
            let built = try builder.build(settings)
            ConfigurationTestFixtures.expectJSONEqual(
                built.configuration,
                [
                    "Provider": "gpt-openai", "Voice": requestID, "Instructions": "Answer the test question.", "Url": "",
                ]
            )
            #expect(built.mode == .endToEnd)
            #expect(built.avatarConfiguration == nil)
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .endToEnd)
            let body = try built.startBody(for: task)
            ConfigurationTestFixtures.expectJSONEqual(try #require(body["LLMConfig"] as? [String: Any]), built.configuration)
            #expect(body["Config"] == nil)
        }

        @Test(
            "Realtime construction rejects cascade-only voices and other providers",
            arguments: [
                VoiceType.seedTTS2(voice: .pearl), .seedTTS1(voice: .luna), .amazonPolly(voice: .aditi),
                .google(voice: .achernar), .aiGateway(model: ConfigurationTestFixtures.gatewayTTS()),
            ]
        )
        func realtimeBuilderRejectsUnsupportedVoice(voice: VoiceType) {
            var settings = ConfigurationTestFixtures.realtime()
            settings.voiceType = voice
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().realtime(settings) }
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().build(settings) }
        }

        @Test("Cascade construction rejects realtime voices even with resolved TTS", arguments: RealtimeVoice.allCases)
        func cascadeBuilderRejectsRealtimeVoice(voice: RealtimeVoice) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .realtime(voice: voice)
            let builder = ConfigurationTestFixtures.builder()
            #expect(throws: CallError.self) { try builder.ttsConfiguration(settings.voiceType) }
            #expect(throws: CallError.self) { try builder.build(settings) }
        }

        @Test("Greeting is preserved exactly", arguments: ["", " Hello \n"])
        func preservesWelcomeMessage(greeting: String) throws {
            var settings = ConfigurationTestFixtures.cascade()
            settings.welcomeSpeech = greeting
            #expect(try ConfigurationTestFixtures.builder().build(settings).welcomeMessage == greeting)
        }

        @Test(
            "Only Seed TTS 1.0 uses standard subtitles, regardless of ASR, avatar, or visibility",
            arguments: [
                (VoiceType.seedTTS2(voice: .pearl), 1), (.seedTTS1(voice: .luna), 0),
                (.amazonPolly(voice: .matthew), 1),
                (.google(voice: .achernar), 1), (.aiGateway(model: ConfigurationTestFixtures.gatewayTTS()), 1),
            ]
        )
        @MainActor
        func subtitleModeDependsOnlyOnTTSProvider(voice: VoiceType, expected: Int) throws {
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            for (useGatewayASR, hasAvatar) in [(false, false), (true, false), (false, true), (true, true)] {
                for visible in [false, true] {
                    var settings = ConfigurationTestFixtures.cascade()
                    settings.voiceType = voice
                    settings.subtitlesEnabled = visible
                    if case .google = voice {
                        settings.selectedCharacterID = .cascade(identifier: "japanese-helper")
                    }
                    if useGatewayASR {
                        settings.asrModel = .aiGateway(model: ConfigurationTestFixtures.gatewayASR())
                    }
                    if hasAvatar {
                        settings.avatarRole = AvatarRole(category: .akool)
                    }
                    let resolved = resolver.resolvedConfiguration(for: settings)
                    let built = try ConfigurationTestFixtures.builder(resolved: resolved).build(settings)
                    let subtitles = try #require(built.configuration["SubtitleConfig"] as? [String: Any])
                    #expect(subtitles["SubtitleMode"] as? Int == expected)
                    #expect(subtitles["DisableRTSSubtitle"] as? Bool == false)
                }
            }
        }

        @Test("Every Amazon Polly voice requests fast subtitles independently of visibility", arguments: AmazonPollyVoice.allCases)
        func amazonPollyVoicesUseFastSubtitles(voice: AmazonPollyVoice) throws {
            var settings = ConfigurationTestFixtures.cascade()
            settings.voiceType = .amazonPolly(voice: voice)
            var resolved = ConfigurationTestFixtures.resolved()
            resolved.ttsConfiguration = ["Provider": "amazon", "ProviderParams": ["VoiceID": voice.requestID]]
            let builder = ConfigurationTestFixtures.builder(resolved: resolved)
            let hidden = try builder.build(settings)
            let subtitles = try #require(hidden.configuration["SubtitleConfig"] as? [String: Any])
            #expect(subtitles["SubtitleMode"] as? Int == 1)
            #expect(subtitles["DisableRTSSubtitle"] as? Bool == false)

            settings.subtitlesEnabled = true
            let visible = try builder.build(settings)
            ConfigurationTestFixtures.expectJSONEqual(visible.configuration, hidden.configuration)
        }

        @Test("Local subtitle visibility does not disable backend subtitle generation")
        func subtitleVisibilityDoesNotDisableBackendSubtitles() throws {
            var settings = ConfigurationTestFixtures.cascade()
            let hidden = try ConfigurationTestFixtures.builder().build(settings)
            settings.subtitles = true
            let visible = try ConfigurationTestFixtures.builder().build(settings)
            ConfigurationTestFixtures.expectJSONEqual(visible.configuration, hidden.configuration)
        }
    }

    @Suite("LLM providers")
    struct LLMProviderTests {
        @Test("Custom payload trims required fields without mutating settings")
        func customTrimsHTTPSURLModelNameAndAPIKey() throws {
            var settings = ConfigurationTestFixtures.custom()
            settings.llmModel = .custom(
                model: CustomLLMModel(
                    modelName: " test-model \n",
                    endpointURL: " https://llm.example.com/chat \n",
                    apiKey: " synthetic-llm-key \n"
                )
            )
            let original = settings
            let config = try ConfigurationTestFixtures.builder().llmConfiguration(settings)
            #expect(config["Mode"] as? String == "CustomLLM")
            #expect(config["ModelName"] as? String == "test-model")
            #expect(config["Url"] as? String == "https://llm.example.com/chat")
            #expect(config["APIKey"] as? String == "synthetic-llm-key")
            #expect(settings == original)
        }

        @Test(
            "Direct Custom construction rejects missing fields and unsupported endpoints",
            arguments: [
                ("", "https://llm.example.com"), (" \n", "https://llm.example.com"),
                ("test", ""), ("test", "http://llm.example.com"), ("test", "https://user:key@llm.example.com"),
            ]
        )
        func customRejectsMissingNameOrInvalidURL(name: String, url: String) {
            var settings = ConfigurationTestFixtures.custom()
            settings.llmModel = .custom(model: CustomLLMModel(modelName: name, endpointURL: url, apiKey: "synthetic-llm-key"))
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().llmConfiguration(settings) }
        }

        @Test("Direct Custom construction rejects blank API keys", arguments: ConfigurationTestFixtures.blankStrings)
        func customRejectsBlankAPIKey(key: String) {
            var settings = ConfigurationTestFixtures.custom()
            settings.llmModel = .custom(
                model: CustomLLMModel(modelName: "test-model", endpointURL: "https://llm.example.com", apiKey: key)
            )
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().llmConfiguration(settings) }
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().build(settings) }
        }

        @Test("Built-in selections require resolved LLM configuration")
        func requiresResolvedBuiltInLLMConfiguration() {
            #expect(throws: CallError.self) {
                try ConfigurationTestFixtures.builder(resolved: VoiceAgentResolvedConfiguration()).llmConfiguration(ConfigurationTestFixtures.cascade())
            }
        }

        @Test("ModelArk requires an endpoint and emits the requested thinking policy", arguments: [false, true])
        func modelArkRequiresEndpointAndMapsThinkingType(thinking: Bool) throws {
            var settings = ConfigurationTestFixtures.cascade()
            settings.deepThinking = thinking
            let config = try ConfigurationTestFixtures.builder().llmConfiguration(settings)
            #expect(config["ThinkingType"] as? String == (thinking ? "enabled" : "disabled"))
            for endpoint: Any in ["", 123] {
                let resolved = VoiceAgentResolvedConfiguration(llmConfiguration: ["Provider": "BytePlus", "EndPointId": endpoint])
                #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder(resolved: resolved).llmConfiguration(settings) }
            }
        }

        @Test(
            "OpenAI requires a model name and safe gateway URL",
            arguments: [
                ("", "https://gateway.example.com"), (" \n", "https://gateway.example.com"),
                ("test-model", ""), ("test-model", "http://gateway.example.com"), ("test-model", "https://user:key@gateway.example.com"),
            ]
        )
        func openAIRequiresModelNameAndGatewayURL(name: String, url: String) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = .openAI(model: .gpt4o)
            let resolved = VoiceAgentResolvedConfiguration(llmConfiguration: ["Provider": "GPT-OpenAI", "ModelName": name, "Url": url])
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder(resolved: resolved).llmConfiguration(settings) }
        }

        @Test(
            "Google requires a model name and a safe HTTPS endpoint",
            arguments: [
                ("", "https://generativelanguage.googleapis.com/v1beta/models"),
                (" \n", "https://generativelanguage.googleapis.com/v1beta/models"),
                ("test-model", ""), ("test-model", "http://llm.example.com"),
                ("test-model", "https://user:key@llm.example.com"),
                ("test-model", "https://llm.example.com/#fragment"),
            ]
        )
        func googleRequiresModelNameAndHTTPSURL(name: String, url: String) {
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = .google(model: .gemini35FlashLite)
            let resolved = VoiceAgentResolvedConfiguration(llmConfiguration: ["Provider": "Google", "ModelName": name, "Url": url])
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder(resolved: resolved).llmConfiguration(settings) }
        }

        @MainActor
        @Test("Gemini preserves provider fields and supports capture without tools or a thinking override")
        func googleBuildsVisionCapableCascadeWithoutTools() throws {
            let fixture = try TestInfoBundle()
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = .google(model: .gemini35FlashLite)
            settings.deepThinking = true
            settings.mcpItems = [ConfigurationTestFixtures.mcp()]
            var resolved = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
                .resolvedConfiguration(for: settings)
            var expected = try #require(resolved.llmConfiguration)
            resolved.llmConfiguration?["MCP"] = [["Name": "stale"]]
            let prepared = try ConfigurationTestFixtures.builder(resolved: resolved).build(settings)
            #expect(prepared.allowsVideoUnderstanding)
            #expect(prepared.configuration["WebSearchAgentConfig"] == nil)
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)
            for enabled in [false, true, false] {
                let adjusted = prepared.withVideoInputEnabled(enabled)
                #expect(adjusted.allowsVideoUnderstanding == enabled)
                let body = try adjusted.startBody(for: task)
                let config = try #require(body["Config"] as? [String: Any])
                let llm = try #require(config["LLMConfig"] as? [String: Any])
                #expect(llm["ThinkingType"] == nil)
                #expect(llm["MCP"] == nil)
                expected["SystemMessages"] = [settings.prompt]
                expected["VisionConfig"] = [
                    "Enable": enabled,
                    "SnapshotConfig": ["StreamType": 0, "Height": 480, "Interval": 1000, "ImagesLimit": 1],
                ]
                ConfigurationTestFixtures.expectJSONEqual(llm, expected)
            }
        }

        @Test("The selected prompt replaces stale resolved system messages")
        func writesSelectedPromptAsSystemMessages() throws {
            var resolved = ConfigurationTestFixtures.resolved()
            resolved.llmConfiguration?["SystemMessages"] = ["Stale prompt"]
            let settings = ConfigurationTestFixtures.cascade()
            let config = try ConfigurationTestFixtures.builder(resolved: resolved).llmConfiguration(settings)
            #expect(config["SystemMessages"] as? [String] == ["Answer the test question."])
            #expect(resolved.llmConfiguration?["SystemMessages"] as? [String] == ["Stale prompt"])
        }

        @Test("Diagnostic construction can describe invalid fields without granting call admission")
        func diagnosticLLMBuildSkipsSupportedValidationChecks() throws {
            var settings = ConfigurationTestFixtures.custom()
            settings.llmModel = .custom(model: CustomLLMModel())
            settings.mcpItems = [AppSettings.MCPItem()]
            #expect(!settings.isValid)
            let config = try ConfigurationTestFixtures.builder().llmConfiguration(settings, validate: false)
            #expect(config["Mode"] as? String == "CustomLLM")
            #expect(config["ModelName"] as? String == "")
            #expect(config["Url"] as? String == "")
            #expect(config["APIKey"] as? String == "")
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().build(settings) }
        }

        @MainActor
        @Test("Blank bundled ModelArk endpoints cannot build a call", arguments: ConfigurationTestFixtures.blankStrings)
        func rejectsBlankModelArkEndpointThroughBuild(endpoint: String) throws {
            let settings = ConfigurationTestFixtures.cascade()
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": [ModelArkLLMModel.seed21Turbo.rawValue: endpoint]
            ])
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            let resolved = resolver.resolvedConfiguration(for: settings)
            #expect(resolved.llmConfiguration?["EndPointId"] as? String == "")
            #expect(throws: CallError.self) {
                try ConfigurationTestFixtures.builder(resolved: resolved).build(settings)
            }
        }

        @Test(
            "Call construction rejects unsafe editable Custom LLM URLs",
            arguments: ConfigurationTestFixtures.unsafeHTTPSURLs
        )
        func rejectsUnsafeCustomLLMEndpointsThroughBuild(url: String) {
            var settings = ConfigurationTestFixtures.custom()
            settings.llmModel = .custom(model: CustomLLMModel(modelName: "test-model", endpointURL: url, apiKey: "synthetic-llm-key"))
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().build(settings) }
        }

        @MainActor
        @Test(
            "Call construction rejects fragment-bearing OpenAI gateway configuration",
            arguments: [
                "https://gateway.example.com/chat#section", "https://gateway.example.com/chat#",
            ]
        )
        func rejectsInvalidResolvedOpenAIGatewayThroughBuild(url: String) throws {
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = .openAI(model: .gpt4o)
            let fixture = try TestInfoBundle([
                "CONVAI_GPT_5_1_PROXY_URL": url,
                "CONVAI_GPT_5_1_AUTH_KEY": "synthetic-key",
            ])
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            let resolved = resolver.resolvedConfiguration(for: settings)
            #expect(resolved.llmConfiguration?["Url"] as? String == "")
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder(resolved: resolved).build(settings) }
        }
    }

    @Suite("Tools and vision")
    struct ToolAndVisionTests {
        @Test("Disabled search never emits search configuration")
        func omitsSearchConfigurationWhenDisabled() throws {
            let built = try ConfigurationTestFixtures.builder().build(ConfigurationTestFixtures.cascade())
            #expect(built.configuration["WebSearchAgentConfig"] == nil)
        }

        @Test("MCP sends only name, URL, and fixed comfort speech", arguments: [false, true])
        func serializesMCPWithTrimmedNamesURLsAndFixedSpeech(useCustomModel: Bool) throws {
            var settings = useCustomModel ? ConfigurationTestFixtures.custom() : ConfigurationTestFixtures.cascade()
            settings.mcpItems = [
                AppSettings.MCPItem(
                    name: " calendar \n",
                    url: " https://tools.example.com/sse \n"
                )
            ]
            let config = try ConfigurationTestFixtures.builder().llmConfiguration(settings)
            let rows = try #require(config["MCP"] as? [[String: Any]])
            #expect(rows.count == 1)
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(rows.first),
                [
                    "Name": "calendar", "URL": "https://tools.example.com/sse",
                    "ComfortWords": "Processing your request",
                ]
            )
        }

        @Test("Saved MCP fields replace stale resolved tool filters and comfort speech")
        func replacesStaleMCPFields() throws {
            var settings = ConfigurationTestFixtures.cascade()
            settings.mcpItems = [AppSettings.MCPItem(name: "calendar", url: "https://tools.example.com")]
            var resolved = ConfigurationTestFixtures.resolved()
            resolved.llmConfiguration?["MCP"] = [["InterestedTools": ["read"], "ComfortWords": "Old speech."]]
            let config = try ConfigurationTestFixtures.builder(resolved: resolved).llmConfiguration(settings)
            let rows = try #require(config["MCP"] as? [[String: Any]])
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(rows.first),
                ["Name": "calendar", "URL": "https://tools.example.com", "ComfortWords": "Processing your request"]
            )
        }

        @Test("Stale resolved MCP cannot leak into inactive or unsupported routes")
        func removesResolvedMCPOnInactiveOrUnsupportedRoutes() throws {
            var resolved = ConfigurationTestFixtures.resolved()
            resolved.llmConfiguration?["MCP"] = [["Name": "stale"]]
            let cascade = try ConfigurationTestFixtures.builder(resolved: resolved).llmConfiguration(ConfigurationTestFixtures.cascade())
            #expect(cascade["MCP"] == nil)
            var settings = ConfigurationTestFixtures.cascade()
            settings.llmModel = .openAI(model: .gpt4o)
            settings.mcpItems = [ConfigurationTestFixtures.mcp()]
            resolved.llmConfiguration = [
                "Provider": "GPT-OpenAI", "ModelName": "test-model", "Url": "https://gateway.example.com", "MCP": [["Name": "stale"]],
            ]
            #expect(try ConfigurationTestFixtures.builder(resolved: resolved).llmConfiguration(settings)["MCP"] == nil)
        }

        @Test("Invalid active tool registrations cannot be built")
        func rejectsInvalidActiveToolConfiguration() {
            let first = ConfigurationTestFixtures.mcp()
            var badURL = first
            badURL.url = "http://tools.example.com"
            for items in [
                [first, ConfigurationTestFixtures.mcp()], [badURL],
            ] {
                var settings = ConfigurationTestFixtures.cascade()
                settings.mcpItems = items
                #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().build(settings) }
            }
        }

        @Test("MCP permits vision while web search still disables it", arguments: [false, true])
        func activeMCPAllowsVisionUnlessWebSearchIsEnabled(useCustomModel: Bool) throws {
            for (search, mcp) in [(false, false), (true, false), (false, true), (true, true)] {
                var settings = useCustomModel ? ConfigurationTestFixtures.custom() : ConfigurationTestFixtures.cascade()
                settings.webSearch = search
                settings.mcpItems = mcp ? [ConfigurationTestFixtures.mcp()] : []
                let config = try ConfigurationTestFixtures.builder().llmConfiguration(settings)
                let vision = try #require(config["VisionConfig"] as? [String: Any])
                #expect(vision["Enable"] as? Bool == !search)
                #expect((config["MCP"] != nil) == mcp)
            }
        }

        @Test("MCP remains registered when capture enables and disables vision", arguments: [false, true])
        func videoInputChangesPreserveActiveMCP(useCustomModel: Bool) throws {
            var settings = useCustomModel ? ConfigurationTestFixtures.custom() : ConfigurationTestFixtures.cascade()
            settings.mcpItems = [ConfigurationTestFixtures.mcp()]
            let prepared = try ConfigurationTestFixtures.builder().build(settings)
            #expect(prepared.allowsVideoUnderstanding)
            var expectedLLM = try #require(prepared.configuration["LLMConfig"] as? [String: Any])
            let mcp = try #require(expectedLLM["MCP"] as? [[String: Any]])
            #expect(mcp.count == 1)
            #expect(mcp.first?["Name"] as? String == "calendar")
            var expectedVision = try #require(expectedLLM["VisionConfig"] as? [String: Any])
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)

            // Each replacement starts from the prepared capability, not the previous audio-only request.
            for enabled in [false, true, false] {
                let adjusted = prepared.withVideoInputEnabled(enabled)
                #expect(adjusted.allowsVideoUnderstanding == enabled)
                let body = try adjusted.startBody(for: task)
                let config = try #require(body["Config"] as? [String: Any])
                expectedVision["Enable"] = enabled
                expectedLLM["VisionConfig"] = expectedVision
                ConfigurationTestFixtures.expectJSONEqual(
                    try #require(config["LLMConfig"] as? [String: Any]),
                    expectedLLM
                )
            }
            #expect(prepared.allowsVideoUnderstanding)
        }

        @Test("Snapshot publication uses the documented unified main-stream contract")
        func visionSnapshotUsesUnifiedMainStreamContract() throws {
            let config = try ConfigurationTestFixtures.builder().llmConfiguration(ConfigurationTestFixtures.cascade())
            let vision = try #require(config["VisionConfig"] as? [String: Any])
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(vision["SnapshotConfig"] as? [String: Any]),
                [
                    "StreamType": 0, "Height": 480, "Interval": 1000, "ImagesLimit": 1,
                ]
            )
        }

        @Test("Initial no-capture adjustment prevents model vision")
        func initialAudioOnlyAdjustmentDisablesPreparedVision() throws {
            let prepared = try ConfigurationTestFixtures.builder().build(ConfigurationTestFixtures.cascade())
            let initial = prepared.withVideoInputEnabled(false)
            #expect(!initial.allowsVideoUnderstanding)
            #expect(prepared.allowsVideoUnderstanding)
        }
    }

    @Suite("Search contract")
    struct SearchContractTests {
        // Cascade search IDs come from Bundle.main and cannot be replaced through the current API.

        @Test("Realtime never emits cascade search configuration")
        func realtimeNeverEmitsSearchAgentConfiguration() throws {
            var settings = ConfigurationTestFixtures.realtime()
            settings.webSearch = true
            let built = try ConfigurationTestFixtures.builder().build(settings)
            #expect(built.configuration["WebSearchAgentConfig"] == nil)
            ConfigurationTestFixtures.expectJSONEqual(
                built.configuration,
                [
                    "Provider": "gpt-openai", "Voice": "alloy", "Instructions": "Answer the test question.", "Url": "",
                ]
            )
        }
    }

    @Suite("ASR providers")
    struct ASRProviderTests {
        @Test("Gateway request uses trimmed session credentials without editing their source")
        func gatewayEmitsTrimmedURLAndSessionAPIKey() throws {
            let model = AIGatewayASRModel(gatewayURL: " wss://asr.example.com \n", apiKey: " synthetic-key \t")
            let config = try ConfigurationTestFixtures.builder().asrConfiguration(.aiGateway(model: model))
            #expect(config["Provider"] as? String == "ai_gateway")
            let params = try #require(config["ProviderParams"] as? [String: Any])
            #expect(params["URL"] as? String == "wss://asr.example.com")
            #expect(params["APIKey"] as? String == "synthetic-key")
            #expect(model.apiKey == " synthetic-key \t")
        }

        @Test("Empty Gateway extras serialize as empty objects")
        func gatewayConvertsEmptyExtrasToEmptyObjects() throws {
            let config = try ConfigurationTestFixtures.builder().asrConfiguration(.aiGateway(model: ConfigurationTestFixtures.gatewayASR()))
            let params = try #require(config["ProviderParams"] as? [String: Any])
            ConfigurationTestFixtures.expectJSONEqual(try #require(params["ExtraData"] as? [String: Any]), [:])
            ConfigurationTestFixtures.expectJSONEqual(try #require(params["ExtraHeader"] as? [String: Any]), [:])
        }

        @Test("Gateway extras preserve parsed nested JSON values")
        func gatewayParsesNestedJSONObjectExtras() throws {
            var model = ConfigurationTestFixtures.gatewayASR()
            model.extraData = "{\"nested\":{\"enabled\":true},\"list\":[1,null]}"
            model.extraHeader = "{\"X-Test\":\"synthetic\"}"
            let config = try ConfigurationTestFixtures.builder().asrConfiguration(.aiGateway(model: model))
            let params = try #require(config["ProviderParams"] as? [String: Any])
            ConfigurationTestFixtures.expectJSONEqual(
                try #require(params["ExtraData"] as? [String: Any]),
                [
                    "nested": ["enabled": true], "list": [1, NSNull()],
                ]
            )
            ConfigurationTestFixtures.expectJSONEqual(try #require(params["ExtraHeader"] as? [String: Any]), ["X-Test": "synthetic"])
        }

        @Test("Every required and JSON Gateway field is validated")
        func gatewayRejectsEachInvalidRequiredOrJSONField() {
            for field in [\AIGatewayASRModel.gatewayURL, \.apiKey, \.extraData, \.extraHeader] {
                var model = ConfigurationTestFixtures.gatewayASR()
                model[keyPath: field] = "invalid"
                if field == \AIGatewayASRModel.apiKey { model.apiKey = " \n" }
                #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().asrConfiguration(.aiGateway(model: model)) }
            }
        }

        @Test("Built-in ASR selections require resolved configuration")
        func requiresResolvedBuiltInASRConfiguration() {
            #expect(throws: CallError.self) {
                try ConfigurationTestFixtures.builder(resolved: VoiceAgentResolvedConfiguration()).asrConfiguration(.seedASR2(model: .seedASR2))
            }
        }

        @Test("Known ASR providers require their contracted string fields")
        func validatesRequiredASRStringFields() throws {
            for (provider, model, fields) in [
                ("BytePlus", ASRModel.seedASR2(model: .seedASR2), ["Language", "ApiResourceId"]),
                ("amazon", .awsTranscribe(model: .awsTranscribe), ["Language"]),
                ("Amazon", .awsTranscribe(model: .awsTranscribe), ["Language"]),
                ("Google", .google(model: .speechToTextV1), ["Language", "Model"]),
            ] {
                let params = Dictionary(uniqueKeysWithValues: fields.map { ($0, "test-value") })
                let valid = VoiceAgentResolvedConfiguration(asrConfiguration: ["Provider": provider, "ProviderParams": params])
                let result = try ConfigurationTestFixtures.builder(resolved: valid).asrConfiguration(model)
                #expect(result["Provider"] as? String == provider)
                for field in fields {
                    var invalid = params
                    invalid[field] = " \n"
                    let resolved = VoiceAgentResolvedConfiguration(asrConfiguration: ["Provider": provider, "ProviderParams": invalid])
                    #expect(throws: CallError.self) {
                        try ConfigurationTestFixtures.builder(resolved: resolved).asrConfiguration(model)
                    }
                }
            }
        }

        @Test("Google v2 requires a nonempty language-code array and model")
        func googleV2ValidatesLanguageCodesAndModel() throws {
            let validParams: [String: Any] = ["LanguageCodes": ["en-US"], "Model": "chirp_2"]
            let model = ASRModel.google(model: .speechToTextV2)
            let valid = VoiceAgentResolvedConfiguration(asrConfiguration: ["Provider": "GoogleV2", "ProviderParams": validParams])
            let result = try ConfigurationTestFixtures.builder(resolved: valid).asrConfiguration(model)
            #expect(result["Provider"] as? String == "GoogleV2")
            let invalidParams: [[String: Any]] = [
                ["Model": "chirp_2"],
                ["LanguageCodes": [], "Model": "chirp_2"],
                ["LanguageCodes": "en-US", "Model": "chirp_2"],
                ["LanguageCodes": ["en-US", " \n"], "Model": "chirp_2"],
                ["LanguageCodes": ["en-US"]],
                ["LanguageCodes": ["en-US"], "Model": " \n"],
            ]
            for params in invalidParams {
                let resolved = VoiceAgentResolvedConfiguration(asrConfiguration: ["Provider": "GoogleV2", "ProviderParams": params])
                #expect(throws: CallError.self) {
                    try ConfigurationTestFixtures.builder(resolved: resolved).asrConfiguration(model)
                }
            }
        }
    }

    @Suite("TTS providers")
    struct TTSProviderTests {
        @Test("Gateway voice is required and trimmed")
        func gatewayRequiresAndTrimsVoice() throws {
            for text in ConfigurationTestFixtures.blankStrings {
                var model = ConfigurationTestFixtures.gatewayTTS()
                model.voice = text
                #expect(throws: CallError.self) {
                    try ConfigurationTestFixtures.builder().ttsConfiguration(.aiGateway(model: model))
                }
            }
            var model = ConfigurationTestFixtures.gatewayTTS()
            model.voice = " test-voice \n"
            let config = try ConfigurationTestFixtures.builder().ttsConfiguration(.aiGateway(model: model))
            let params = try #require(config["ProviderParams"] as? [String: Any])
            #expect(params["Voice"] as? String == "test-voice")
        }

        @Test("Gateway credentials and URL are validated before constructing a request")
        func gatewayRejectsInvalidCredentialsAndURL() {
            let cases: [(WritableKeyPath<AIGatewayTTSModel, String>, String)] = [
                (\.gatewayURL, ""), (\.gatewayURL, "https://tts.example.com"),
                (\.gatewayURL, "wss://user:key@tts.example.com"),
                (\.gatewayURL, "wss://tts.example.com/#fragment"), (\.gatewayURL, "wss://tts.example.com/ch at"),
                (\.apiKey, ""), (\.apiKey, " \t\n"),
            ]
            for (field, value) in cases {
                var model = ConfigurationTestFixtures.gatewayTTS()
                model[keyPath: field] = value
                #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().ttsConfiguration(.aiGateway(model: model)) }
            }
        }

        @Test("Blank audio values are absent rather than empty strings")
        func gatewayOmitsBlankAudioValues() throws {
            var model = ConfigurationTestFixtures.gatewayTTS()
            model.speed = " \n"
            model.volume = "\t"
            let config = try ConfigurationTestFixtures.builder().ttsConfiguration(.aiGateway(model: model))
            let params = try #require(config["ProviderParams"] as? [String: Any])
            ConfigurationTestFixtures.expectJSONEqual(
                params,
                [
                    "URL": "wss://tts.example.com/synthesize", "APIKey": "synthetic-tts-key",
                    "Voice": "test-voice", "ExtraData": [:], "ExtraHeader": [:],
                ]
            )
        }

        @Test("Finite numeric text becomes JSON numbers", arguments: [(" -1.25 ", -1.25), ("0", 0.0), ("2e2", 200.0)])
        func gatewayConvertsFiniteAudioValuesToNumbers(text: String, expected: Double) throws {
            var model = ConfigurationTestFixtures.gatewayTTS()
            model.pitch = text
            model.speed = text
            model.volume = text
            let config = try ConfigurationTestFixtures.builder().ttsConfiguration(.aiGateway(model: model))
            let params = try #require(config["ProviderParams"] as? [String: Any])
            #expect(params["OutputAudioPitchRate"] as? Double == expected)
            #expect(params["OutputAudioSpeedRate"] as? Double == expected)
            #expect(params["OutputAudioVolume"] as? Double == expected)
        }

        @Test("Every numeric and object field rejects invalid input independently")
        func gatewayRejectsInvalidNumbersAndJSON() {
            for field in [\AIGatewayTTSModel.pitch, \.speed, \.volume] {
                for text in ConfigurationTestFixtures.invalidNumbers {
                    var model = ConfigurationTestFixtures.gatewayTTS()
                    model[keyPath: field] = text
                    #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().ttsConfiguration(.aiGateway(model: model)) }
                }
            }
            for field in [\AIGatewayTTSModel.extraData, \.extraHeader] {
                for text in ConfigurationTestFixtures.invalidJSONObjects {
                    var model = ConfigurationTestFixtures.gatewayTTS()
                    model[keyPath: field] = text
                    #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().ttsConfiguration(.aiGateway(model: model)) }
                }
            }
        }

        @Test("Gateway payload includes trimmed session credentials and parsed JSON", arguments: ["ws", "wss"])
        func gatewayEmitsURLAndSessionAPIKey(scheme: String) throws {
            let model = AIGatewayTTSModel(
                gatewayURL: " \(scheme)://tts.example.com/synthesize \n",
                apiKey: " synthetic-tts-key \t",
                voice: "test-voice",
                extraData: "{\"enabled\":true}",
                extraHeader: "{\"X-Test\":\"value\"}"
            )
            let original = model
            let config = try ConfigurationTestFixtures.builder().ttsConfiguration(.aiGateway(model: model))
            ConfigurationTestFixtures.expectJSONEqual(
                config,
                [
                    "Provider": "ai_gateway",
                    "ProviderParams": [
                        "URL": "\(scheme)://tts.example.com/synthesize", "APIKey": "synthetic-tts-key",
                        "Voice": "test-voice", "ExtraData": ["enabled": true], "ExtraHeader": ["X-Test": "value"],
                    ],
                ]
            )
            #expect(model == original)
        }

        @Test("Built-in TTS selections require resolved configuration")
        func requiresResolvedBuiltInTTSConfiguration() {
            #expect(throws: CallError.self) {
                try ConfigurationTestFixtures.builder(resolved: VoiceAgentResolvedConfiguration()).ttsConfiguration(.seedTTS2(voice: .pearl))
            }
        }

        @Test("Audio and voice-selection request shapes require their voice fields")
        func requiresVoiceInResolvedAudioAndVoiceSelectionShapes() throws {
            for (key, field) in [("audio", "voice_type"), ("VoiceSelection", "Name")] {
                let params: [String: Any] = [key: [field: "test-voice"]]
                let resolved = VoiceAgentResolvedConfiguration(ttsConfiguration: ["Provider": "test", "ProviderParams": params])
                let config = try ConfigurationTestFixtures.builder(resolved: resolved).ttsConfiguration(.seedTTS2(voice: .pearl))
                ConfigurationTestFixtures.expectJSONEqual(try #require(config["ProviderParams"] as? [String: Any]), params)
                for value in ConfigurationTestFixtures.blankStrings {
                    let invalid = VoiceAgentResolvedConfiguration(ttsConfiguration: ["Provider": "test", "ProviderParams": [key: [field: value]]])
                    #expect(throws: CallError.self) {
                        try ConfigurationTestFixtures.builder(resolved: invalid).ttsConfiguration(.seedTTS2(voice: .pearl))
                    }
                }
            }
        }

        @Test("Resolved Polly dictionaries preserve valid provider values")
        func preservesValidResolvedPollyVoiceID() throws {
            let voice = VoiceType.amazonPolly(voice: .aditi)
            let input: [String: Any] = ["Provider": "amazon", "ProviderParams": ["VoiceID": "test-voice"]]
            let resolved = VoiceAgentResolvedConfiguration(ttsConfiguration: input)
            let result = try ConfigurationTestFixtures.builder(resolved: resolved).ttsConfiguration(voice)
            ConfigurationTestFixtures.expectJSONEqual(result, input)
        }

        @MainActor
        @Test(
            "Built-in Polly selections produce nonempty voice identifiers",
            arguments: AmazonPollyVoice.allCases.map(VoiceType.amazonPolly)
        )
        func buildsNonemptyVoiceIdentifiersFromBuiltInSelections(voice: VoiceType) throws {
            var settings = ConfigurationTestFixtures.custom()
            settings.voiceType = voice
            let fixture = try TestInfoBundle()
            let resolver = VoiceAgentConfigurationResolver(runtime: ModelEndpointConfiguration(bundle: fixture.bundle))
            let resolved = resolver.resolvedConfiguration(for: settings)
            let built = try ConfigurationTestFixtures.builder(resolved: resolved).build(settings)
            let tts = try #require(built.configuration["TTSConfig"] as? [String: Any])
            let params = try #require(tts["ProviderParams"] as? [String: Any])
            let identifier = try #require(params["VoiceID"] as? String)
            #expect(!identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            ConfigurationTestFixtures.expectJSONEqual(tts, try #require(resolved.ttsConfiguration))
        }
    }

    @Suite("Avatar payload")
    struct AvatarPayloadTests {
        @Test("None emits an explicitly disabled avatar")
        func noneEmitsDisabledAvatar() throws {
            ConfigurationTestFixtures.expectJSONEqual(try ConfigurationTestFixtures.builder().avatarConfiguration(AvatarRole()), ["Enabled": false])
        }

        @Test("Preset and Custom emit the Akool contract with backend-owned credentials")
        func presetAndCustomEmitAkoolContract() throws {
            for (role, id) in [
                (AvatarRole(category: .akool), "dvp_Alinna_realisticbg_20241224"),
                (AvatarRole(category: .custom, provider: .akool, digitalAvatarID: " test-avatar \n"), "test-avatar"),
            ] {
                let builder = ConfigurationTestFixtures.builder()
                ConfigurationTestFixtures.expectJSONEqual(
                    try builder.avatarConfiguration(role),
                    [
                        "Enabled": true, "Provider": "Akool", "AvatarUserID": id, "ProviderParams": ["ApiKey": "", "AvatarId": id],
                    ]
                )
                var settings = ConfigurationTestFixtures.realtime()
                settings.avatarRole = role
                let built = try builder.build(settings)
                ConfigurationTestFixtures.expectJSONEqual(
                    try #require(built.avatarConfiguration),
                    [
                        "Enabled": true, "Provider": "Akool", "AvatarUserID": id, "ProviderParams": ["ApiKey": "", "AvatarId": id],
                    ]
                )
            }
        }

        @Test("Incomplete Custom avatars cannot produce an enabled payload")
        func rejectsInvalidCustomAvatar() {
            #expect(throws: CallError.self) { try ConfigurationTestFixtures.builder().avatarConfiguration(AvatarRole(category: .custom)) }
        }
    }
}
