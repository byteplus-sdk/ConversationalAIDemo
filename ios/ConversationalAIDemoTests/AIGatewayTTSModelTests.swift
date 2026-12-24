import Testing
@testable import ConversationalAIDemo

/** Validity requires session credentials, a voice, object-shaped extras, and finite optional audio values. */
@Suite("AIGatewayTTSModel contracts")
struct AIGatewayTTSModelTests {
    @Suite("Required fields")
    struct RequiredFieldTests {
        @Test("Every required field independently rejects blank input", arguments: ConfigurationTestFixtures.blankStrings)
        func rejectsBlankRequiredFields(text: String) {
            for field in [\AIGatewayTTSModel.gatewayURL, \.apiKey, \.voice] {
                var model = ConfigurationTestFixtures.gatewayTTS()
                model[keyPath: field] = text
                #expect(!model.hasRequiredFields)
                #expect(!model.isValid)
            }
        }

        @Test("Both WebSocket schemes are accepted", arguments: ["ws://tts.example.com", "wss://tts.example.com/synthesize"])
        func acceptsWebSocketEndpoints(url: String) {
            var model = ConfigurationTestFixtures.gatewayTTS()
            model.gatewayURL = url
            #expect(model.isGatewayURLValid)
            #expect(model.isValid)
        }

        @Test(
            "Unsafe or non-WebSocket endpoints are rejected",
            arguments: [
                "https://tts.example.com", "wss://", "wss://user:key@tts.example.com",
                "wss://tts.example.com/#fragment", "wss://tts.example.com/#", "wss://tts.example.com/ch at",
            ]
        )
        func rejectsInvalidGatewayEndpoints(url: String) {
            var model = ConfigurationTestFixtures.gatewayTTS()
            model.gatewayURL = url
            #expect(!model.isGatewayURLValid)
            #expect(!model.isValid)
        }

        @Test("Blank voice cannot form a valid configuration", arguments: ConfigurationTestFixtures.blankStrings)
        func rejectsEmptyOrWhitespaceOnlyVoice(voice: String) {
            var model = ConfigurationTestFixtures.gatewayTTS()
            model.voice = voice
            #expect(!model.isVoiceValid)
            #expect(!model.hasRequiredFields)
            #expect(!model.isValid)
            #expect(model.validationMessage == "Enter the TTS Gateway voice.")
        }

        @Test("Validation accepts surrounding whitespace without editing required fields")
        func acceptsRequiredFieldsWithSurroundingWhitespace() {
            let model = AIGatewayTTSModel(
                gatewayURL: " \t wss://tts.example.com \n",
                apiKey: " \t synthetic-tts-key \n",
                voice: " \t test-voice \n"
            )
            let original = model
            #expect(model.hasRequiredFields)
            #expect(model.isValid)
            #expect(model == original)
            #expect(model.gatewayURL == " \t wss://tts.example.com \n")
            #expect(model.apiKey == " \t synthetic-tts-key \n")
            #expect(model.voice == " \t test-voice \n")
        }

        @Test("Field errors are exposed in form order")
        func reportsErrorsInFormOrder() {
            var model = AIGatewayTTSModel(pitch: "NaN", speed: "NaN", volume: "NaN", extraData: "[]", extraHeader: "[]")
            #expect(model.validationMessage == "Enter a valid ws:// or wss:// TTS Gateway WebSocket URL.")
            model.gatewayURL = "wss://tts.example.com"
            #expect(model.validationMessage == "Enter the TTS Gateway API key.")
            model.apiKey = "synthetic-tts-key"
            #expect(model.validationMessage == "Enter the TTS Gateway voice.")
            model.voice = "test-voice"
            #expect(model.hasRequiredFields)
            #expect(model.validationMessage == "TTS Pitch must be a finite number or empty.")
            model.pitch = ""
            #expect(model.validationMessage == "TTS Speed must be a finite number or empty.")
            model.speed = ""
            #expect(model.validationMessage == "TTS Volume must be a finite number or empty.")
            model.volume = ""
            #expect(model.validationMessage == "TTS ExtraData must be a JSON object or empty.")
            model.extraData = ""
            #expect(model.validationMessage == "TTS ExtraHeader must be a JSON object or empty.")
            model.extraHeader = ""
            #expect(model.validationMessage == nil)
            #expect(model.isValid)
        }
    }

    @Suite("Optional fields")
    struct OptionalFieldTests {
        @Test("Blank optional fields are valid", arguments: ConfigurationTestFixtures.blankStrings)
        func acceptsEmptyOptionalFields(text: String) {
            var model = ConfigurationTestFixtures.gatewayTTS()
            for field in [\AIGatewayTTSModel.pitch, \.speed, \.volume, \.extraData, \.extraHeader] {
                model[keyPath: field] = text
            }
            #expect(model.isValid)
        }

        @Test(
            "Each extra must independently be empty or an object",
            arguments: [
                ("{}", true), ("{\"nested\":{\"enabled\":true}}", true), ("[]", false), ("{", false), ("null", false),
            ]
        )
        func validatesEachOptionalJSONObjectIndependently(text: String, valid: Bool) {
            var data = ConfigurationTestFixtures.gatewayTTS()
            data.extraData = text
            var header = ConfigurationTestFixtures.gatewayTTS()
            header.extraHeader = text
            #expect(data.isExtraDataValid == valid)
            #expect(data.isExtraHeaderValid)
            #expect(data.isValid == valid)
            #expect(header.isExtraHeaderValid == valid)
            #expect(header.isExtraDataValid)
            #expect(header.isValid == valid)
        }

        @Test(
            "Each audio value must independently be finite or empty",
            arguments: [
                ("", true), (" -1.25 ", true), ("6.02e23", true), ("NaN", false), ("inf", false), ("1e309", false), ("text", false),
            ]
        )
        func validatesEachAudioValueIndependently(text: String, valid: Bool) {
            var pitch = ConfigurationTestFixtures.gatewayTTS()
            pitch.pitch = text
            var speed = ConfigurationTestFixtures.gatewayTTS()
            speed.speed = text
            var volume = ConfigurationTestFixtures.gatewayTTS()
            volume.volume = text
            #expect(pitch.isPitchValid == valid)
            #expect(pitch.isSpeedValid && pitch.isVolumeValid)
            #expect(pitch.isValid == valid)
            #expect(speed.isSpeedValid == valid)
            #expect(speed.isPitchValid && speed.isVolumeValid)
            #expect(speed.isValid == valid)
            #expect(volume.isVolumeValid == valid)
            #expect(volume.isPitchValid && volume.isSpeedValid)
            #expect(volume.isValid == valid)
        }

        @Test("Finite numbers do not acquire undocumented provider ranges", arguments: ["-1000", "0", "1e100"])
        func doesNotApplyUndocumentedNumericRanges(text: String) {
            var model = ConfigurationTestFixtures.gatewayTTS()
            model.pitch = text
            model.speed = text
            model.volume = text
            #expect(model.isValid)
        }
    }
}
