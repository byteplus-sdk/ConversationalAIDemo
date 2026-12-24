import Testing
@testable import ConversationalAIDemo

/** Model identities are independent of editable form contents; only supported routes admit tools. */
@Suite("LLMModel contracts")
struct LLMModelTests {
    @Suite("Custom validation")
    struct CustomValidationTests {
        @Test("Custom model requires a name, a safe HTTPS endpoint, and an API key")
        func requiresNameHTTPSURLAndAPIKey() {
            #expect(!CustomLLMModel().isValid)
            let complete = CustomLLMModel(
                modelName: "test-model", endpointURL: "https://llm.example.com", apiKey: "synthetic-llm-key"
            )
            #expect(complete.isValid)
            for field in [\CustomLLMModel.modelName, \.endpointURL, \.apiKey] {
                for text in ConfigurationTestFixtures.blankStrings {
                    var model = complete
                    model[keyPath: field] = text
                    #expect(!model.isValid)
                    #expect(!LLMModel.custom(model: model).isValid)
                }
            }
        }

        @Test("API key validation accepts surrounding whitespace without editing the key")
        func validatesAPIKeyWithoutMutatingInput() {
            let model = CustomLLMModel(
                modelName: "test-model", endpointURL: "https://llm.example.com", apiKey: " \t synthetic-llm-key \n"
            )
            #expect(model.isAPIKeyValid)
            #expect(model.isValid)
            #expect(model.apiKey == " \t synthetic-llm-key \n")
            for key in ConfigurationTestFixtures.blankStrings {
                var invalid = model
                invalid.apiKey = key
                #expect(!invalid.isAPIKeyValid)
                #expect(!invalid.isValid)
            }
        }

        @Test("Display trims nonempty names but validation never edits stored text")
        func trimsNameForValidityAndDisplay() {
            let value = CustomLLMModel(
                modelName: " \t test-model \n", endpointURL: "https://llm.example.com", apiKey: "synthetic-llm-key"
            )
            #expect(value.isValid)
            #expect(LLMModel.custom(model: value).rawValue == "test-model")
            #expect(value.modelName == " \t test-model \n")
            for name in ConfigurationTestFixtures.blankStrings {
                let blank = CustomLLMModel(modelName: name, endpointURL: "https://llm.example.com", apiKey: "synthetic-llm-key")
                #expect(!blank.isValid)
                #expect(LLMModel.custom(model: blank).rawValue == "Custom")
            }
        }

        @Test("Unsafe endpoint forms are rejected", arguments: ConfigurationTestFixtures.unsafeHTTPSURLs)
        func rejectsInvalidEndpointForms(url: String) {
            let value = CustomLLMModel(modelName: "test-model", endpointURL: url, apiKey: "synthetic-llm-key")
            #expect(!value.isEndpointURLValid)
            #expect(!value.isValid)
        }
    }

    @Suite("Selection properties")
    struct SelectionPropertiesTests {
        @Test("Custom identity remains stable across every editable field")
        func customIdentityRemainsStableWhileEditing() {
            let empty = LLMModel.custom(model: CustomLLMModel())
            let model = CustomLLMModel(
                modelName: "test-model", endpointURL: "https://llm.example.com", apiKey: "synthetic-llm-key"
            )
            let filled = LLMModel.custom(model: model)
            #expect(empty.id == "Custom")
            #expect(filled.id == empty.id)
            #expect(empty != filled)
            var changedKey = model
            changedKey.apiKey = "another-synthetic-key"
            #expect(LLMModel.custom(model: changedKey).id == filled.id)
            #expect(LLMModel.custom(model: changedKey) != filled)
        }

        @Test("Every built-in identity is category-qualified and unique")
        func builtInIdentityIncludesCategoryAndName() {
            #expect(ModelArkLLMModel.allCases == [.seed21Turbo, .seed20Pro, .seed20Mini])
            let models =
                ModelArkLLMModel.allCases.map(LLMModel.modelArk)
                + OpenAILLMModel.allCases.map(LLMModel.openAI)
                + GoogleLLMModel.allCases.map(LLMModel.google)
            #expect(Set(models.map(\.id)).count == models.count)
            for model in models {
                #expect(model.id == "\(model.category.rawValue):\(model.rawValue)")
            }
        }

        @Test(
            "Tool support is a route contract",
            arguments: [
                (LLMCategory.modelArk, true), (.custom, true), (.openAI, false), (.google, false),
            ]
        )
        func onlyModelArkAndCustomCategoriesSupportTools(category: LLMCategory, supported: Bool) {
            #expect(category.supportsTools == supported)
        }

        @Test(
            "OpenAI request identifiers are explicit",
            arguments: [
                (OpenAILLMModel.gpt4o, "gpt-4o-2024-11-20"), (.gpt51, "gpt-5.1-2025-11-13"),
            ]
        )
        func usesExactOpenAIRequestNames(model: OpenAILLMModel, name: String) {
            #expect(model.requestName == name)
        }

        @Test("Google exposes Gemini with its explicit request name and provider logo")
        func googleUsesGeminiMetadata() {
            #expect(GoogleLLMModel.allCases == [.gemini35FlashLite])
            let selection = LLMModel.google(model: .gemini35FlashLite)
            #expect(selection.category == .google)
            #expect(selection.rawValue == "Gemini-3.5-flash-lite")
            #expect(selection.subtitle == "Multimodal Model, Deep Thinking")
            #expect(selection.iconName == "googleLogo")
            #expect(selection.isValid)
            #expect(GoogleLLMModel.gemini35FlashLite.requestName == "gemini-3.5-flash-lite")
        }

        @Test("Every ModelArk selection uses a built-in identifier without editable fields", arguments: ModelArkLLMModel.allCases)
        func validatesBuiltInModelArkSelection(model: ModelArkLLMModel) {
            let selection = LLMModel.modelArk(model: model)
            #expect(ModelArkLLMModel(rawValue: model.rawValue) == model)
            #expect(selection.isValid)
            #expect(AppSettings.llmValidationMessage(model: selection) == nil)
        }

        @Test("A built-in selection preserves its selected model metadata")
        func mapsDisplayMetadataForEverySelection() {
            for model in ModelArkLLMModel.allCases {
                let selection = LLMModel.modelArk(model: model)
                #expect(selection.category == .modelArk)
                #expect(selection.rawValue == model.rawValue)
                #expect(selection.subtitle == "Multimodal Model, Deep Thinking")
                #expect(selection.iconName == "arkLogo")
                #expect(selection.isValid)
            }
            for model in OpenAILLMModel.allCases {
                let selection = LLMModel.openAI(model: model)
                #expect(selection.category == .openAI)
                #expect(selection.rawValue == model.rawValue)
                #expect(selection.subtitle == "Multimodal Model")
                #expect(selection.iconName == "openaiLogo")
                #expect(selection.isValid)
            }
            let value = CustomLLMModel(
                modelName: "test-model", endpointURL: "https://llm.example.com", apiKey: "synthetic-llm-key"
            )
            let custom = LLMModel.custom(model: value)
            #expect(custom.category == .custom)
            #expect(custom.rawValue == "test-model")
            #expect(custom.subtitle == "https://llm.example.com")
            #expect(custom.iconName == "customLogo")
            #expect(custom.isValid)
        }
    }
}
