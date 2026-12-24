import Testing
@testable import ConversationalAIDemo

/** ASR admission is local validation, not proof of provider connectivity or authorization. */
@Suite("ASRModel contracts")
struct ASRModelTests {
    @Suite("Gateway validation")
    struct GatewayValidationTests {
        @Test("Both the WebSocket URL and session key are required")
        func requiresWebSocketURLAndAPIKey() {
            #expect(!AIGatewayASRModel().isValid)
            #expect(!AIGatewayASRModel(gatewayURL: "wss://asr.example.com").isValid)
            #expect(!AIGatewayASRModel(apiKey: "synthetic-key").isValid)
            #expect(ConfigurationTestFixtures.gatewayASR().isValid)
        }

        @Test("WS and WSS are structurally valid with a nonblank key", arguments: ["ws", "wss"])
        func acceptsWSAndWSSWithNonemptyTrimmedKey(scheme: String) {
            let model = AIGatewayASRModel(gatewayURL: " \(scheme)://asr.example.com:8443/recognize?language=en \n", apiKey: " test-key \n")
            #expect(model.isValid)
            #expect(model.validationMessage == nil)
        }

        @Test(
            "Invalid URL shapes cannot form a Gateway model",
            arguments: [
                "https://asr.example.com", "wss://", "wss://user:key@asr.example.com", "wss://asr.example.com#",
                "wss://asr.example.com/a sr",
            ]
        )
        func rejectsNonWebSocketURL(url: String) {
            let model = AIGatewayASRModel(gatewayURL: url, apiKey: "synthetic-key")
            #expect(!model.isGatewayURLValid)
            #expect(!model.isValid)
        }

        @Test("Blank keys do not satisfy authentication input", arguments: ConfigurationTestFixtures.blankStrings)
        func rejectsWhitespaceOnlyAPIKey(key: String) {
            var model = ConfigurationTestFixtures.gatewayASR()
            model.apiKey = key
            #expect(!model.isAPIKeyValid)
            #expect(!model.isValid)
        }

        @Test("Each extra must be an object or empty", arguments: [("", true), ("{}", true), ("[]", false), ("{", false)])
        func requiresJSONObjectOrEmptyForExtras(text: String, valid: Bool) {
            var data = ConfigurationTestFixtures.gatewayASR()
            data.extraData = text
            var header = ConfigurationTestFixtures.gatewayASR()
            header.extraHeader = text
            #expect(data.isExtraDataValid == valid)
            #expect(data.isExtraHeaderValid)
            #expect(data.isValid == valid)
            #expect(header.isExtraHeaderValid == valid)
            #expect(header.isExtraDataValid)
            #expect(header.isValid == valid)
        }

        @Test("Correcting one invalid field exposes the next actionable error")
        func reportsFirstInvalidFieldInOrder() {
            var model = AIGatewayASRModel(extraData: "[]", extraHeader: "{")
            #expect(model.validationMessage == "Enter a valid ws:// or wss:// ASR Gateway WebSocket URL.")
            model.gatewayURL = "wss://asr.example.com"
            #expect(model.validationMessage == "Enter the ASR Gateway API key.")
            model.apiKey = "synthetic-key"
            #expect(model.validationMessage == "ASR ExtraData must be a JSON object or empty.")
            model.extraData = "{}"
            #expect(model.validationMessage == "ASR ExtraHeader must be a JSON object or empty.")
            model.extraHeader = "{}"
            #expect(model.validationMessage == nil)
            #expect(model.isValid)
        }

        @Test("Validation leaves original session input unchanged")
        func preservesSessionValuesDuringValidation() {
            let model = AIGatewayASRModel(gatewayURL: " wss://asr.example.com \n", apiKey: " synthetic-key \t")
            let original = model
            #expect(model.isValid)
            #expect(model == original)
            #expect(model.gatewayURL == " wss://asr.example.com \n")
            #expect(model.apiKey == " synthetic-key \t")
        }
    }

    @Suite("Selection properties")
    struct SelectionPropertiesTests {
        @Test(
            "Built-in selections require no client credential fields",
            arguments: [
                ASRModel.seedASR2(model: .seedASR2), .seedASR1(model: .seedASR1), .awsTranscribe(model: .awsTranscribe),
                .google(model: .speechToTextV1), .google(model: .speechToTextV2),
            ]
        )
        func builtInSelectionsAreStructurallyValid(model: ASRModel) {
            #expect(model.isValid)
            #expect(model.validationMessage == nil)
        }

        @Test("Gateway selection has the same validity contract as its value", arguments: [true, false])
        func gatewaySelectionDelegatesValidation(valid: Bool) {
            let gateway = valid ? ConfigurationTestFixtures.gatewayASR() : AIGatewayASRModel()
            let selection = ASRModel.aiGateway(model: gateway)
            #expect(selection.isValid == valid)
            #expect(selection.validationMessage == gateway.validationMessage)
            #expect(selection.id == ASRModel.aiGateway(model: AIGatewayASRModel()).id)
        }

        @Test(
            "Each ASR selection has a distinct category-qualified identity",
            arguments: [
                (ASRModel.seedASR2(model: .seedASR2), ASRCategory.seedASR2, "Seed ASR 2.0", nil as String?),
                (.seedASR1(model: .seedASR1), .seedASR1, "Seed ASR 1.0", nil),
                (.awsTranscribe(model: .awsTranscribe), .awsTranscribe, "AWS Transcribe", "awsLogo"),
                (.google(model: .speechToTextV1), .googleV1, "Google Speech-to-Text v1", "googleLogo"),
                (.google(model: .speechToTextV2), .googleV2, "Google Speech-to-Text v2", "googleLogo"),
                (.aiGateway(model: AIGatewayASRModel()), .aiGateway, "AI Gateway", "customLogo"),
            ]
        )
        func mapsCategoryIdentityAndIconForEverySelection(model: ASRModel, category: ASRCategory, name: String, icon: String?) {
            #expect(model.category == category)
            #expect(model.rawValue == name)
            #expect(model.id == "\(category.rawValue):\(name)")
            #expect(model.iconName == icon)
        }
    }
}
