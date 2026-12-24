import Foundation
import Testing
@testable import ConversationalAIDemo

/** Synthetic settings and payload inputs for tests without provider requests. */
enum ConfigurationTestFixtures {
    static func cascade() -> AppSettings {
        var settings = AppSettings()
        settings.prompt = "Answer the test question."
        settings.welcomeSpeech = "Hello from the fixture."
        return settings
    }

    static func custom() -> AppSettings {
        var settings = cascade()
        settings.llmModel = .custom(
            model: CustomLLMModel(
                modelName: "test-model",
                endpointURL: "https://llm.example.com/chat",
                apiKey: "synthetic-llm-key"
            )
        )
        return settings
    }

    static func realtime() -> AppSettings {
        var settings = cascade()
        settings.mode = .endToEnd
        settings.voiceType = .realtime(voice: .alloy)
        return settings
    }

    static func gatewayASR() -> AIGatewayASRModel {
        AIGatewayASRModel(gatewayURL: "wss://asr.example.com/recognize", apiKey: "synthetic-session-key")
    }

    static func gatewayTTS() -> AIGatewayTTSModel {
        AIGatewayTTSModel(gatewayURL: "wss://tts.example.com/synthesize", apiKey: "synthetic-tts-key", voice: "test-voice")
    }

    static func mcp(name: String = "calendar") -> AppSettings.MCPItem {
        AppSettings.MCPItem(name: name, url: "https://tools.example.com/sse")
    }

    static func identity() -> RTCIdentity {
        RTCIdentity(appID: "test-app", roomID: "test-room", userID: "test-user")
    }

    static func resolved() -> VoiceAgentResolvedConfiguration {
        VoiceAgentResolvedConfiguration(
            llmConfiguration: ["Provider": "BytePlus", "EndPointId": "test-endpoint"],
            asrConfiguration: [
                "Provider": "BytePlus",
                "ProviderParams": ["Language": "en-US", "ApiResourceId": "test-asr-resource"],
            ],
            ttsConfiguration: [
                "Provider": "byteplus_Bidirectional_streaming",
                "ProviderParams": ["audio": ["voice_type": "test-voice"]],
            ]
        )
    }

    static func builder(resolved: VoiceAgentResolvedConfiguration = ConfigurationTestFixtures.resolved())
        -> VoiceAgentConfigurationBuilder
    {
        VoiceAgentConfigurationBuilder(resolvedConfiguration: resolved)
    }

    static var builtInVoices: [VoiceType] {
        SeedTTS2Voice.allCases.map(VoiceType.seedTTS2)
            + SeedTTS1Voice.allCases.map(VoiceType.seedTTS1)
            + RealtimeVoice.allCases.map(VoiceType.realtime)
            + AmazonPollyVoice.allCases.map(VoiceType.amazonPolly)
    }

    static let realtimeVoices: [(voice: RealtimeVoice, requestID: String)] = [
        (.alloy, "alloy"), (.ash, "ash"), (.ballad, "ballad"), (.coral, "coral"),
        (.echo, "echo"), (.sage, "sage"), (.shimmer, "shimmer"), (.verse, "verse"),
    ]

    static let blankStrings = ["", " ", "\t\r\n"]
    static let invalidJSONObjects = ["{", "[]", "\"text\"", "null", "123"]
    static let invalidNumbers = ["NaN", "inf", "-infinity", "1e309", "text", "1e", "1 2"]
    static let unsafeHTTPSURLs = [
        "http://llm.example.com/chat",
        "https://",
        "https://user:password@llm.example.com/chat",
        "https://llm.example.com/chat#fragment",
        "https://llm.example.com/chat#",
        "https://llm.example.com/ch at",
    ]

    static func expectJSONEqual(_ actual: [String: Any], _ expected: [String: Any]) {
        #expect(NSDictionary(dictionary: actual).isEqual(to: expected))
    }

    static func expectOptionsEqual(_ actual: CharacterConfigurationOptions, _ expected: CharacterConfigurationOptions) {
        #expect(actual.tts == expected.tts)
        #expect(actual.llm == expected.llm)
        #expect(actual.asr == expected.asr)
        #expect(actual.avatar.categories == expected.avatar.categories)
        #expect(actual.avatar.presets == expected.avatar.presets)
        #expect(actual.avatar.providers == expected.avatar.providers)
    }
}

/** Owns a unique, synthetic Info.plist bundle and removes only its test-owned directory. */
final class TestInfoBundle {
    let bundle: Bundle
    private let directory: URL

    init(_ info: [String: Any] = [:]) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigurationTests-\(UUID().uuidString).bundle", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            var dictionary = info
            dictionary["CFBundleIdentifier"] = "tests.configuration.\(UUID().uuidString)"
            dictionary["CFBundlePackageType"] = "BNDL"
            let data = try PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0)
            try data.write(to: directory.appendingPathComponent("Info.plist"), options: .atomic)
            self.bundle = try #require(Bundle(url: directory))
            self.directory = directory
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }
}
