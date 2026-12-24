import Foundation
import Testing
@testable import ConversationalAIDemo

/** Endpoint lookup and redaction operate on synthetic bundles and values, never production credentials. */
@Suite("ModelEndpointConfiguration contracts")
struct ModelEndpointConfigurationTests {
    @Suite("Bundle lookup")
    struct BundleLookupTests {
        @Test("Current keys take precedence over legacy values")
        func prefersCurrentEndpointKeysOverLegacyKeys() throws {
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": ["selected": "current-map"],
                "ModelArkEndpoints": ["selected": "legacy-map"],
            ])
            let runtime = ModelEndpointConfiguration(bundle: fixture.bundle)
            #expect(runtime.modelArkEndpoints == ["selected": "current-map"])
            let legacy = try TestInfoBundle(["ModelArkEndpoints": ["selected": "legacy-map"]])
            let legacyRuntime = ModelEndpointConfiguration(bundle: legacy.bundle)
            #expect(legacyRuntime.modelArkEndpoints == ["selected": "legacy-map"])
        }

        @Test("Blank current maps allow legacy map fallback", arguments: ConfigurationTestFixtures.blankStrings)
        func fallsBackWhenCurrentMapIsEmptyText(text: String) throws {
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": text,
                "ModelArkEndpoints": ["selected": "legacy-map"],
            ])
            #expect(ModelEndpointConfiguration(bundle: fixture.bundle).modelArkEndpoints == ["selected": "legacy-map"])
        }

        @Test("Endpoint maps accept native dictionaries and JSON objects", arguments: [false, true])
        func loadsNativeDictionaryAndJSONEncodedMap(encoded: Bool) throws {
            let map = ["selected": "test-endpoint"]
            let value: Any = encoded ? "{\"selected\":\"test-endpoint\"}" : map
            let fixture = try TestInfoBundle(["CONVAI_MODELARK_ENDPOINTS": value])
            #expect(ModelEndpointConfiguration(bundle: fixture.bundle).modelArkEndpoints == map)
        }

        @Test("Malformed maps cannot supply endpoints", arguments: ["{", "[]", "{\"selected\":123}", "not JSON"])
        func ignoresMalformedOrWrongTypedMaps(text: String) throws {
            let empty = try TestInfoBundle(["CONVAI_MODELARK_ENDPOINTS": text])
            #expect(ModelEndpointConfiguration(bundle: empty.bundle).modelArkEndpoints == [:])
            let fallback = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": text,
                "ModelArkEndpoints": ["selected": "legacy-map"],
            ])
            #expect(ModelEndpointConfiguration(bundle: fallback.bundle).modelArkEndpoints == ["selected": "legacy-map"])
            let wrongType = try TestInfoBundle(["CONVAI_MODELARK_ENDPOINTS": ["selected": 123]])
            #expect(ModelEndpointConfiguration(bundle: wrongType.bundle).modelArkEndpoints == [:])
        }

        @Test("Gateway configuration removes surrounding whitespace")
        func trimsConfiguredStrings() throws {
            let fixture = try TestInfoBundle([
                "CONVAI_GPT_5_1_PROXY_URL": " https://gateway.example.com/chat \n",
                "CONVAI_GPT_5_1_AUTH_KEY": " synthetic-key \t",
            ])
            let runtime = ModelEndpointConfiguration(bundle: fixture.bundle)
            let url = try #require(runtime.gptGatewayURL)
            let components = try #require(URLComponents(string: url))
            #expect(components.host == "gateway.example.com")
            #expect(components.queryItems == [URLQueryItem(name: "ak", value: "synthetic-key")])
        }
    }

    @Suite("Model identifiers")
    struct ModelIdentifierTests {
        @Test("Every ModelArk model resolves only its own trimmed endpoint", arguments: ModelArkLLMModel.allCases)
        func resolvesOnlySelectedModelMapping(model: ModelArkLLMModel) throws {
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": [model.rawValue: " selected \n"],
            ])
            let runtime = ModelEndpointConfiguration(bundle: fixture.bundle)
            #expect(runtime.modelIdentifier(for: .modelArk(model: model)) == "selected")
            for other in ModelArkLLMModel.allCases where other != model {
                #expect(runtime.modelIdentifier(for: .modelArk(model: other)) == "")
            }
        }

        @Test("Retired scalar endpoints cannot substitute for missing model mappings", arguments: ModelArkLLMModel.allCases)
        func ignoresRetiredScalarEndpoints(model: ModelArkLLMModel) throws {
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINT_ID": "unused-endpoint",
                "ModelArkEndpointID": "unused-legacy-endpoint",
            ])
            let runtime = ModelEndpointConfiguration(bundle: fixture.bundle)
            #expect(runtime.modelIdentifier(for: .modelArk(model: model)) == "")
        }

        @Test("Blank mappings stay empty for every ModelArk model", arguments: ModelArkLLMModel.allCases)
        func blankMappingNeverFallsBack(model: ModelArkLLMModel) throws {
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": [model.rawValue: " \n"],
            ])
            let runtime = ModelEndpointConfiguration(bundle: fixture.bundle)
            #expect(runtime.modelIdentifier(for: .modelArk(model: model)) == "")
        }

        @Test("Non-ModelArk identifiers do not use ModelArk configuration")
        func builtInsUseRequestNamesAndCustomUsesEnteredName() throws {
            let fixture = try TestInfoBundle([
                "CONVAI_MODELARK_ENDPOINTS": [ModelArkLLMModel.seed21Turbo.rawValue: "unrelated"],
            ])
            let runtime = ModelEndpointConfiguration(bundle: fixture.bundle)
            #expect(runtime.modelIdentifier(for: .openAI(model: .gpt4o)) == "gpt-4o-2024-11-20")
            #expect(runtime.modelIdentifier(for: .openAI(model: .gpt51)) == "gpt-5.1-2025-11-13")
            #expect(runtime.modelIdentifier(for: .google(model: .gemini35FlashLite)) == "gemini-3.5-flash-lite")
            #expect(runtime.modelIdentifier(for: .custom(model: CustomLLMModel(modelName: "entered-model"))) == "entered-model")
        }
    }

    @Suite("GPT gateway URL")
    struct GPTGatewayURLTests {
        @Test(
            "Both URL and key must be explicitly configured",
            arguments: [
                "", " \n", "$(UNRESOLVED)", "REPLACE_WITH_VALUE", "replace_with_value",
            ]
        )
        func requiresConfiguredHTTPSURLAndAuthKey(text: String) throws {
            let invalidKey = try TestInfoBundle([
                "CONVAI_GPT_5_1_PROXY_URL": "https://gateway.example.com/chat",
                "CONVAI_GPT_5_1_AUTH_KEY": text,
            ])
            #expect(ModelEndpointConfiguration(bundle: invalidKey.bundle).gptGatewayURL == nil)
            let invalidURL = try TestInfoBundle([
                "CONVAI_GPT_5_1_PROXY_URL": text,
                "CONVAI_GPT_5_1_AUTH_KEY": "synthetic-key",
            ])
            #expect(ModelEndpointConfiguration(bundle: invalidURL.bundle).gptGatewayURL == nil)
            let absent = try TestInfoBundle()
            #expect(ModelEndpointConfiguration(bundle: absent.bundle).gptGatewayURL == nil)
        }

        @Test(
            "Gateway URLs require HTTPS without placeholder host or URL authentication",
            arguments: [
                "http://gateway.example.com", "https://", "https://replace_with_host.example.com",
                "https://user:password@gateway.example.com", "https://gateway.example.com#", "https://gateway.example.com#section",
            ]
        )
        func rejectsPlaceholderHostCredentialsAndFragments(url: String) throws {
            let fixture = try TestInfoBundle(["CONVAI_GPT_5_1_PROXY_URL": url, "CONVAI_GPT_5_1_AUTH_KEY": "synthetic-key"])
            #expect(ModelEndpointConfiguration(bundle: fixture.bundle).gptGatewayURL == nil)
        }

        @Test("Non-authentication query parameters survive gateway construction")
        func preservesOtherQueryParameters() throws {
            let fixture = try TestInfoBundle([
                "CONVAI_GPT_5_1_PROXY_URL": "https://gateway.example.com:8443/chat?model=test&option=first&option=second",
                "CONVAI_GPT_5_1_AUTH_KEY": "synthetic-key",
            ])
            let url = try #require(ModelEndpointConfiguration(bundle: fixture.bundle).gptGatewayURL)
            let components = try #require(URLComponents(string: url))
            #expect(components.scheme == "https")
            #expect(components.host == "gateway.example.com")
            #expect(components.port == 8443)
            #expect(components.path == "/chat")
            #expect(
                components.queryItems == [
                    URLQueryItem(name: "model", value: "test"), URLQueryItem(name: "option", value: "first"),
                    URLQueryItem(name: "option", value: "second"), URLQueryItem(name: "ak", value: "synthetic-key"),
                ]
            )
        }

        @Test("Existing AK parameters are replaced case-insensitively")
        func replacesAllAKParametersCaseInsensitively() throws {
            let fixture = try TestInfoBundle([
                "CONVAI_GPT_5_1_PROXY_URL": "https://gateway.example.com?ak=old&AK=older&aK=oldest&model=test",
                "CONVAI_GPT_5_1_AUTH_KEY": "synthetic-key",
            ])
            let url = try #require(ModelEndpointConfiguration(bundle: fixture.bundle).gptGatewayURL)
            let components = try #require(URLComponents(string: url))
            #expect(components.queryItems == [URLQueryItem(name: "model", value: "test"), URLQueryItem(name: "ak", value: "synthetic-key")])
        }

        @Test(
            "Query encoding round-trips reserved characters without changing authentication",
            arguments: [
                "a+b", "a&b=c", "a b", "caf\u{00E9}+value",
            ]
        )
        func percentEncodesPlusInQueryValues(key: String) throws {
            let fixture = try TestInfoBundle([
                "CONVAI_GPT_5_1_PROXY_URL": "https://gateway.example.com?other=a+b",
                "CONVAI_GPT_5_1_AUTH_KEY": key,
            ])
            let url = try #require(ModelEndpointConfiguration(bundle: fixture.bundle).gptGatewayURL)
            let components = try #require(URLComponents(string: url))
            #expect(components.queryItems == [URLQueryItem(name: "other", value: "a+b"), URLQueryItem(name: "ak", value: key)])
            #expect(!(components.percentEncodedQuery ?? "").contains("+"))
        }

        @Test("Setup error names the selected model without substituting another", arguments: OpenAILLMModel.allCases)
        func setupMessageNamesSelectedModelAndConfigurationKeys(model: OpenAILLMModel) {
            let message = ModelEndpointConfiguration.gptSetupMessage(for: model)
            #expect(message.contains(model.rawValue))
            #expect(message.contains("CONVAI_GPT_5_1_PROXY_URL"))
            #expect(message.contains("CONVAI_GPT_5_1_AUTH_KEY"))
            #expect(message.contains("No alternative model has been selected."))
        }
    }

    @Suite("Secret redaction")
    struct SecretRedactionTests {
        @Test(
            "Recognized credential fields are masked regardless of key formatting",
            arguments: [
                "ak", "APIKey", "app_key", "TOKEN", "access-token", "Access_Key", "Authorization", "ExtraHeader", "pass.word",
            ]
        )
        func redactsEveryRecognizedCredentialKey(key: String) throws {
            let result = try #require(ModelEndpointConfiguration.redactingSecrets(in: [key: "synthetic-secret"]) as? [String: Any])
            #expect(result[key] as? String == "[redacted]")
        }

        @Test("Redaction recurses through nested objects and arrays")
        func recursesThroughNestedDictionariesAndArrays() throws {
            let input: [String: Any] = ["rows": [["APIKey": "synthetic-secret", "name": "safe"], ["nested": ["token": "synthetic-token"]]]]
            let result = try #require(ModelEndpointConfiguration.redactingSecrets(in: input) as? [String: Any])
            ConfigurationTestFixtures.expectJSONEqual(
                result,
                [
                    "rows": [["APIKey": "[redacted]", "name": "safe"], ["nested": ["token": "[redacted]"]]]
                ]
            )
        }

        @Test("URL authentication is masked while endpoint and public query remain", arguments: ["http", "https", "ws", "wss"])
        func masksURLQueryAndUserPasswordAuthentication(scheme: String) throws {
            let input = "\(scheme)://user:password@gateway.example.com/path?API_KEY=synthetic-secret&model=test"
            let redacted = try #require(ModelEndpointConfiguration.redactingSecrets(in: input) as? String)
            let url = try #require(URLComponents(string: redacted))
            #expect(url.user == "[redacted]")
            #expect(url.password == "[redacted]")
            #expect(url.host == "gateway.example.com")
            #expect(url.path == "/path")
            #expect(url.queryItems == [URLQueryItem(name: "API_KEY", value: "[redacted]"), URLQueryItem(name: "model", value: "test")])
            #expect(!redacted.contains("synthetic-secret"))
            #expect(!redacted.contains("password"))
        }

        @Test("Nonsecret JSON values retain their meaning")
        func preservesNonsecretFieldsAndValues() throws {
            let input: [String: Any] = ["name": "safe", "count": 2, "enabled": true, "null": NSNull(), "url": "https://example.com?model=test"]
            let result = try #require(ModelEndpointConfiguration.redactingSecrets(in: input) as? [String: Any])
            ConfigurationTestFixtures.expectJSONEqual(result, input)
        }

        @Test("ExtraHeader is masked as a whole object")
        func redactsExtraHeaderAsAWholeField() throws {
            let result = try #require(
                ModelEndpointConfiguration.redactingSecrets(in: [
                    "ExtraHeader": ["X-Custom-Auth": "synthetic-secret"]
                ]) as? [String: Any]
            )
            #expect(result["ExtraHeader"] as? String == "[redacted]")
        }

        @Test("Redaction is idempotent")
        func redactionIsIdempotentForParsedValues() throws {
            let input: [String: Any] = [
                "APIKey": "synthetic-secret", "rows": [["Token": "synthetic-token"]],
                "url": "wss://user:password@example.com?ak=synthetic-key&safe=yes",
            ]
            let once = try #require(ModelEndpointConfiguration.redactingSecrets(in: input) as? [String: Any])
            let twice = try #require(ModelEndpointConfiguration.redactingSecrets(in: once) as? [String: Any])
            ConfigurationTestFixtures.expectJSONEqual(twice, once)
        }
    }
}
