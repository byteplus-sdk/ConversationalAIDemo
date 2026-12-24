import Testing
@testable import ConversationalAIDemo

/** Voice selection obeys identity and metadata preservation laws independent of provider provisioning. */
@Suite("VoiceType contracts")
struct VoiceTypeTests {
    @Suite("Identity and metadata")
    struct IdentityAndMetadataTests {
        @Test("Realtime voices contain exactly the eight supported selections in display order")
        func realtimeVoicesMatchSupportedCatalog() {
            #expect(RealtimeVoice.allCases == ConfigurationTestFixtures.realtimeVoices.map(\.voice))
        }

        @Test("Removed voices are deleted from the Seed enum, not merely hidden", arguments: ["Bonnie", "Usseau", "Sweety", "Enzo", "Martins", "Simone"])
        func removedVoiceNamesCannotConstructSeedSelections(name: String) {
            #expect(SeedTTS2Voice(rawValue: name) == nil)
        }

        @Test("Selecting a voice preserves its category and display name")
        func mapsCategoryAndDisplayForEveryBuiltInVoice() {
            for voice in SeedTTS2Voice.allCases {
                let selection = VoiceType.seedTTS2(voice: voice)
                #expect(selection.category == .seedTTS2)
                #expect(selection.rawValue == voice.rawValue)
                #expect(selection.subtitle == voice.subtitle)
            }
            for voice in SeedTTS1Voice.allCases {
                let selection = VoiceType.seedTTS1(voice: voice)
                #expect(selection.category == .seedTTS1)
                #expect(selection.rawValue == voice.rawValue)
                #expect(selection.subtitle == voice.subtitle)
            }
            for voice in RealtimeVoice.allCases {
                let selection = VoiceType.realtime(voice: voice)
                #expect(selection.category == .realtime)
                #expect(selection.rawValue == voice.rawValue)
                #expect(selection.subtitle == "")
                #expect(selection.realtimeValidationMessage == nil)
                #expect(selection.cascadeValidationMessage != nil)
            }
            for voice in AmazonPollyVoice.allCases {
                let selection = VoiceType.amazonPolly(voice: voice)
                #expect(selection.category == .amazonPolly)
                #expect(selection.rawValue == voice.rawValue)
                #expect(selection.subtitle == "")
            }
            for voice in GoogleTTSVoice.allCases {
                let selection = VoiceType.google(voice: voice)
                #expect(selection.category == .google)
                #expect(selection.rawValue == voice.rawValue)
                #expect(selection.subtitle == "")
                #expect(selection.iconName == "googleLogo")
                #expect(selection.isValid)
                #expect(selection.realtimeValidationMessage != nil)
            }
        }

        @Test("Built-in voice identities are injective across selections")
        func builtInVoiceIDsAreUnique() {
            let voices = ConfigurationTestFixtures.builtInVoices + GoogleTTSVoice.allCases.map(VoiceType.google)
            #expect(Set(voices.map(\.id)).count == voices.count)
            for voice in voices {
                #expect(voice.id == "\(voice.category.rawValue):\(voice.rawValue)")
            }
        }

        @Test("Editing a Gateway form does not change selection identity")
        func gatewayIdentityRemainsStableWhileEditing() {
            let empty = VoiceType.aiGateway(model: AIGatewayTTSModel())
            let filled = VoiceType.aiGateway(
                model: AIGatewayTTSModel(
                    gatewayURL: "wss://tts.example.com",
                    apiKey: "synthetic-tts-key",
                    voice: "test-voice",
                    pitch: "1",
                    speed: "2",
                    volume: "3",
                    extraData: "{}",
                    extraHeader: "{}"
                )
            )
            #expect(empty.id == "AI Gateway")
            #expect(filled.id == empty.id)
            #expect(empty != filled)
            #expect(filled.category == .aiGateway)
            #expect(filled.rawValue == "AI Gateway")
        }

        @Test("Category icons and representative voice descriptions are stable")
        func mapsIconAndSubtitleForEachCategory() {
            #expect(VoiceType.seedTTS2(voice: .pearl).iconName == nil)
            #expect(VoiceType.seedTTS1(voice: .cantonese).iconName == nil)
            #expect(VoiceType.realtime(voice: .alloy).iconName == "openaiLogo")
            #expect(VoiceType.amazonPolly(voice: .aditi).iconName == "awsLogo")
            #expect(VoiceType.google(voice: .achernar).iconName == "googleLogo")
            #expect(VoiceType.aiGateway(model: AIGatewayTTSModel()).iconName == "customLogo")
            #expect(VoiceType.seedTTS2(voice: .pearl).subtitle == "English, Chinese, Clear")
            #expect(VoiceType.seedTTS1(voice: .akemi).subtitle == "Japanese")
            #expect(VoiceType.seedTTS2(voice: .vivi).subtitle == "English, Chinese, Spanish, Indonesian")
            #expect(VoiceType.seedTTS2(voice: .jess).subtitle == "Spanish, Indonesian, Portuguese, English, Chinese")
            #expect(VoiceType.seedTTS2(voice: .pinky).subtitle == "Spanish, English, Chinese, Sweet")
            #expect(
                VoiceType.aiGateway(model: AIGatewayTTSModel()).subtitle
                    == "Credentials are kept only for this session. Prefer wss:// on untrusted networks."
            )
        }
    }

    @Suite("Validation")
    struct ValidationTests {
        @Test("Built-in voices are structurally valid without credentials", arguments: ConfigurationTestFixtures.builtInVoices)
        func builtInVoicesAreStructurallyValid(voice: VoiceType) {
            #expect(voice.isValid)
        }

        @Test(
            "Gateway selection validity follows its form contract",
            arguments: [
                (AIGatewayTTSModel(), false),
                (AIGatewayTTSModel(voice: "test-voice"), false),
                (ConfigurationTestFixtures.gatewayTTS(), true),
            ]
        )
        func gatewayVoiceDelegatesValidation(model: AIGatewayTTSModel, valid: Bool) {
            #expect(VoiceType.aiGateway(model: model).isValid == valid)
        }

        @Test("Gateway selection rejects each invalid field with other inputs complete")
        func gatewayVoiceRejectsInvalidFields() {
            let cases: [(WritableKeyPath<AIGatewayTTSModel, String>, String)] = [
                (\.gatewayURL, "https://tts.example.com"), (\.apiKey, " \n"),
                (\.speed, "NaN"), (\.extraHeader, "[]"),
            ]
            for (field, value) in cases {
                var model = ConfigurationTestFixtures.gatewayTTS()
                model[keyPath: field] = value
                #expect(!VoiceType.aiGateway(model: model).isValid)
            }
        }
    }
}
