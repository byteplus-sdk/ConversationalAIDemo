import Foundation
import Testing
@testable import ConversationalAIDemo

/** Session credentials affect fingerprints but must never appear in display or recorded snapshots. */
@MainActor
@Suite("ConfigurationTestSnapshot credential contracts")
struct ConfigurationTestSnapshotTests {
    @Test("Provider keys are redacted in both requests and validation snapshots", arguments: [false, true])
    func redactsSessionCredentials(invalid: Bool) throws {
        var settings = Self.gatewaySettings()
        var tts = ConfigurationTestFixtures.gatewayTTS()
        tts.extraHeader = "{\"Authorization\":\"synthetic-header-secret\"}"
        if invalid { tts.voice = "" }
        settings.voiceType = .aiGateway(model: tts)
        let original = settings

        let text = ConfigurationTestSnapshot.configuration(settings)
        for secret in ["synthetic-llm-key", "synthetic-tts-key", "synthetic-session-key", "synthetic-header-secret"] {
            #expect(!text.contains(secret))
        }
        let decoded = try JSONSerialization.jsonObject(with: Data(text.utf8))
        let object = try #require(decoded as? [String: Any])
        let selection = try #require(object["Selection"] as? [String: Any])
        let voice = try #require(selection["voice"] as? [String: Any])
        let gateway = try #require(voice["gateway"] as? [String: Any])
        let llm = try #require(selection["llm"] as? [String: Any])
        let asr = try #require(selection["asr"] as? [String: Any])
        #expect(gateway["url"] as? String == "wss://tts.example.com/synthesize")
        #expect(gateway["APIKey"] as? String == "[redacted]")
        #expect(gateway["extraHeader"] as? String == "[redacted]")
        #expect(llm["APIKey"] as? String == "[redacted]")
        #expect(asr["APIKey"] as? String == "[redacted]")
        #expect(settings == original)

        if invalid {
            #expect(object["ValidationError"] as? String == "Enter the TTS Gateway voice.")
            #expect(object["RequestConfiguration"] == nil)
        } else {
            #expect(object["ValidationError"] == nil)
            let request = try #require(object["RequestConfiguration"] as? [String: Any])
            let config = try #require(request["Config"] as? [String: Any])
            let llmConfig = try #require(config["LLMConfig"] as? [String: Any])
            #expect(llmConfig["APIKey"] as? String == "[redacted]")
            for name in ["TTSConfig", "ASRConfig"] {
                let provider = try #require(config[name] as? [String: Any])
                let params = try #require(provider["ProviderParams"] as? [String: Any])
                #expect(params["APIKey"] as? String == "[redacted]")
            }
        }
    }

    @Test("Gateway URL and key edits invalidate the configuration fingerprint")
    func fingerprintTracksGatewayFields() {
        let settings = Self.gatewaySettings()
        let original = ConfigurationTestSnapshot.fingerprint(settings)
        #expect(ConfigurationTestSnapshot.fingerprint(settings) == original)
        for field in [\AIGatewayTTSModel.gatewayURL, \.apiKey] {
            var edited = settings
            var gateway = ConfigurationTestFixtures.gatewayTTS()
            gateway[keyPath: field] = field == \AIGatewayTTSModel.gatewayURL
                ? "wss://other-tts.example.com/synthesize" : "another-synthetic-tts-key"
            edited.voiceType = .aiGateway(model: gateway)
            #expect(ConfigurationTestSnapshot.fingerprint(edited) != original)
            if field == \AIGatewayTTSModel.apiKey {
                #expect(ConfigurationTestSnapshot.configuration(edited) == ConfigurationTestSnapshot.configuration(settings))
            }
        }
    }

    @Test("Custom API key edits change only the fingerprint, not the redacted display")
    func fingerprintTracksCustomAPIKey() throws {
        let settings = Self.gatewaySettings()
        let original = ConfigurationTestSnapshot.fingerprint(settings)
        var edited = settings
        let model = try #require(customModel(in: edited))
        var changed = model
        changed.apiKey = "another-synthetic-llm-key"
        edited.llmModel = .custom(model: changed)
        #expect(ConfigurationTestSnapshot.fingerprint(edited) != original)
        #expect(ConfigurationTestSnapshot.configuration(edited) == ConfigurationTestSnapshot.configuration(settings))
    }

    private static func gatewaySettings() -> AppSettings {
        var settings = ConfigurationTestFixtures.custom()
        settings.voiceType = .aiGateway(model: ConfigurationTestFixtures.gatewayTTS())
        settings.asrModel = .aiGateway(model: ConfigurationTestFixtures.gatewayASR())
        return settings
    }

    private func customModel(in settings: AppSettings) -> CustomLLMModel? {
        if case .custom(let model) = settings.llmModel { return model }
        return nil
    }
}
