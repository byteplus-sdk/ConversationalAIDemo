import Testing
@testable import ConversationalAIDemo

/**
 Tests the local URL, JSON-object, and finite-number checks in Settings/Shared/SettingsValidation.swift.
 All inputs are validated locally without network connections or external services.
 */
@Suite("SettingsValidation.swift")
struct SettingsFieldValidationTests {
    @Suite("isHTTPSURL(_:)")
    struct HTTPSURLTests {
        @Test("Accepts HTTPS with a path, query, and port")
        func acceptsHTTPSWithPathQueryAndPort() {
            #expect(SettingsFieldValidation.isHTTPSURL("https://api.example.com:8443/v1/chat?model=demo"))
        }

        @Test("Accepts an uppercase HTTPS scheme")
        func acceptsUppercaseHTTPSScheme() {
            #expect(SettingsFieldValidation.isHTTPSURL("HTTPS://api.example.com:8443/v1/chat?model=demo"))
            #expect(SettingsFieldValidation.isHTTPSURL("hTtPs://api.example.com:8443/v1/chat?model=demo"))
        }

        @Test("Trims surrounding whitespace and newlines")
        func trimsSurroundingWhitespaceAndNewlines() {
            #expect(SettingsFieldValidation.isHTTPSURL("  https://api.example.com:8443/v1/chat?model=demo\n  \n"))
            #expect(SettingsFieldValidation.isHTTPSURL(" \rhttps://api.example.com:8443/v1/chat?model=demo  "))
            #expect(SettingsFieldValidation.isHTTPSURL("\t\rhttps://api.example.com:8443/v1/chat?model=demo\t\t"))
        }

        @Test("Rejects empty and whitespace-only input")
        func rejectsEmptyAndWhitespaceOnlyInput() {
            #expect(!SettingsFieldValidation.isHTTPSURL("    "))
            #expect(!SettingsFieldValidation.isHTTPSURL("\n"))
            #expect(!SettingsFieldValidation.isHTTPSURL(""))
        }

        @Test("Rejects HTTP and other unsupported schemes")
        func rejectsHTTPAndOtherUnsupportedSchemes() {
            #expect(!SettingsFieldValidation.isHTTPSURL("http://api.example.com:8443/v1/chat?model=demo"))
            #expect(!SettingsFieldValidation.isHTTPSURL("ws://api.example.com:8443/v1/chat?model=demo"))
            #expect(!SettingsFieldValidation.isHTTPSURL("wss://api.example.com:8443/v1/chat?model=demo"))
            #expect(!SettingsFieldValidation.isHTTPSURL("file://api/example"))
        }

        @Test(
            "Rejects a missing scheme or host",
            arguments: [
                "api.example.com",
                "/v1/chat",
                "//api.example.com/v1/chat",
                "https://",
                "https:/v1/chat",
                "https:///v1/chat",
                "https:v1/chat",
                "https://:8443/v1/chat",
            ]
        )
        func rejectsMissingSchemeOrHost(url: String) {
            #expect(!SettingsFieldValidation.isHTTPSURL(url))
        }

        @Test(
            "Rejects embedded usernames and passwords",
            arguments: [
                "https://user@api.example.com/v1/chat",
                "https://:password@api.example.com/v1/chat",
                "https://user:password@api.example.com/v1/chat",
            ]
        )
        func rejectsEmbeddedUsernamesAndPasswords(url: String) {
            #expect(!SettingsFieldValidation.isHTTPSURL(url))
        }

        @Test(
            "Rejects URL fragments",
            arguments: [
                "https://api.example.com/v1/chat#section",
                "https://api.example.com/v1/chat#",
            ]
        )
        func rejectsURLFragments(url: String) {
            #expect(!SettingsFieldValidation.isHTTPSURL(url))
        }

        @Test(
            "Rejects whitespace inside a URL",
            arguments: [
                "https://api.exa mple.com/v1/chat",
                "https://api.example.com/v1/ch at",
                "https://api.example.com/v1/chat?model=de mo",
                "https://api.exa\tmple.com/v1/chat",
                "https://api.example.com/v1/ch\tat",
                "https://api.example.com/v1/chat?model=de\tmo",
                "https://api.exa\nmple.com/v1/chat",
                "https://api.example.com/v1/ch\nat",
                "https://api.example.com/v1/chat?model=de\nmo",
            ]
        )
        func rejectsWhitespaceInsideURL(url: String) {
            #expect(!SettingsFieldValidation.isHTTPSURL(url))
        }
    }

    @Suite("isWebSocketURL(_:)")
    struct WebSocketURLTests {
        @Test(
            "Accepts WS and WSS with a path, query, and port",
            arguments: [
                "ws://api.example.com:8080/asr?language=en",
                "wss://api.example.com:8443/asr?language=en",
            ]
        )
        func acceptsWSAndWSSWithPathQueryAndPort(url: String) {
            #expect(SettingsFieldValidation.isWebSocketURL(url))
        }

        @Test(
            "Accepts uppercase WebSocket schemes",
            arguments: [
                "WS://api.example.com/asr",
                "wS://api.example.com/asr",
                "WSS://api.example.com/asr",
                "wSs://api.example.com/asr",
            ]
        )
        func acceptsUppercaseWebSocketSchemes(url: String) {
            #expect(SettingsFieldValidation.isWebSocketURL(url))
        }

        @Test(
            "Trims surrounding whitespace and newlines",
            arguments: [
                "  ws://api.example.com/asr  ",
                "  wss://api.example.com/asr  ",
                "\n\tws://api.example.com/asr\r\n",
                "\n\twss://api.example.com/asr\r\n",
            ]
        )
        func trimsSurroundingWhitespaceAndNewlines(url: String) {
            #expect(SettingsFieldValidation.isWebSocketURL(url))
        }

        @Test(
            "Rejects empty and whitespace-only input",
            arguments: ["", " ", "\n", " \t\r\n "]
        )
        func rejectsEmptyAndWhitespaceOnlyInput(url: String) {
            #expect(!SettingsFieldValidation.isWebSocketURL(url))
        }

        @Test(
            "Rejects HTTP, HTTPS, and other unsupported schemes",
            arguments: [
                "http://api.example.com/asr",
                "https://api.example.com/asr",
                "ftp://api.example.com/asr",
                "file://api/example",
            ]
        )
        func rejectsHTTPHTTPSAndOtherUnsupportedSchemes(url: String) {
            #expect(!SettingsFieldValidation.isWebSocketURL(url))
        }

        @Test(
            "Rejects a missing scheme or host",
            arguments: [
                "api.example.com",
                "/asr",
                "//api.example.com/asr",
                "ws://",
                "wss://",
                "ws:/asr",
                "wss:/asr",
                "ws:///asr",
                "wss:///asr",
            ]
        )
        func rejectsMissingSchemeOrHost(url: String) {
            #expect(!SettingsFieldValidation.isWebSocketURL(url))
        }

        @Test(
            "Rejects embedded usernames and passwords",
            arguments: [
                "ws://user@api.example.com/asr",
                "ws://:password@api.example.com/asr",
                "ws://user:password@api.example.com/asr",
                "wss://user@api.example.com/asr",
                "wss://:password@api.example.com/asr",
                "wss://user:password@api.example.com/asr",
            ]
        )
        func rejectsEmbeddedUsernamesAndPasswords(url: String) {
            #expect(!SettingsFieldValidation.isWebSocketURL(url))
        }

        @Test(
            "Rejects URL fragments",
            arguments: [
                "ws://api.example.com/asr#section",
                "ws://api.example.com/asr#",
                "wss://api.example.com/asr#section",
                "wss://api.example.com/asr#",
            ]
        )
        func rejectsURLFragments(url: String) {
            #expect(!SettingsFieldValidation.isWebSocketURL(url))
        }

        @Test(
            "Rejects whitespace inside a URL",
            arguments: [
                "ws://api.exa mple.com/asr",
                "ws://api.example.com/a sr",
                "ws://api.example.com/asr?language=en US",
                "ws://api.exa\tmple.com/asr",
                "ws://api.example.com/a\tsr",
                "ws://api.example.com/asr?language=en\tUS",
                "ws://api.exa\nmple.com/asr",
                "ws://api.example.com/a\nsr",
                "ws://api.example.com/asr?language=en\nUS",
                "wss://api.exa mple.com/asr",
                "wss://api.example.com/a sr",
                "wss://api.example.com/asr?language=en US",
                "wss://api.exa\tmple.com/asr",
                "wss://api.example.com/a\tsr",
                "wss://api.example.com/asr?language=en\tUS",
                "wss://api.exa\nmple.com/asr",
                "wss://api.example.com/a\nsr",
                "wss://api.example.com/asr?language=en\nUS",
            ]
        )
        func rejectsWhitespaceInsideURL(url: String) {
            #expect(!SettingsFieldValidation.isWebSocketURL(url))
        }
    }

    @Suite("isOptionalJSONObject(_:)")
    struct OptionalJSONObjectTests {
        @Test(
            "Accepts empty and whitespace-only optional input",
            arguments: ["", " ", "\n", " \t\r\n "]
        )
        func acceptsEmptyAndWhitespaceOnlyInput(json: String) {
            #expect(SettingsFieldValidation.isOptionalJSONObject(json))
        }

        @Test("Accepts an empty JSON object")
        func acceptsEmptyJSONObject() {
            #expect(SettingsFieldValidation.isOptionalJSONObject("{}"))
        }

        @Test("Accepts nested objects and mixed JSON values")
        func acceptsNestedObjectsAndMixedJSONValues() {
            let json = """
                {
                    "settings": {"language": "en"},
                    "tools": ["search", {"name": "clock"}],
                    "count": 2,
                    "temperature": 0.5,
                    "enabled": true,
                    "metadata": null
                }
                """

            #expect(SettingsFieldValidation.isOptionalJSONObject(json))
        }

        @Test(
            "Accepts surrounding whitespace and newlines",
            arguments: [
                "  {}  ",
                "\n{\"language\": \"en\"}\n",
                " \t\r\n{\"enabled\": true}\r\n\t ",
            ]
        )
        func acceptsSurroundingWhitespaceAndNewlines(json: String) {
            #expect(SettingsFieldValidation.isOptionalJSONObject(json))
        }

        @Test(
            "Rejects malformed JSON",
            arguments: [
                "{",
                "{\"key\":}",
                "{key: \"value\"}",
                "{\"key\" \"value\"}",
                "{\"first\": 1 \"second\": 2}",
                "{\"key\": \"unterminated}",
                "{\"key\": \"value\"} trailing",
                "not json",
            ]
        )
        func rejectsMalformedJSON(json: String) {
            #expect(!SettingsFieldValidation.isOptionalJSONObject(json))
        }

        @Test(
            "Rejects top-level JSON arrays",
            arguments: ["[]", "[1, 2, 3]", "[{\"language\": \"en\"}]"]
        )
        func rejectsTopLevelJSONArrays(json: String) {
            #expect(!SettingsFieldValidation.isOptionalJSONObject(json))
        }

        @Test(
            "Rejects top-level JSON scalars",
            arguments: ["\"hello\"", "42", "3.5", "true", "false", "null"]
        )
        func rejectsTopLevelJSONScalars(json: String) {
            #expect(!SettingsFieldValidation.isOptionalJSONObject(json))
        }
    }

    @Suite("isOptionalFiniteNumber(_:)")
    struct OptionalFiniteNumberTests {
        @Test(
            "Accepts empty and whitespace-only optional input",
            arguments: ["", " ", "\n", " \t\r\n "]
        )
        func acceptsEmptyAndWhitespaceOnlyInput(number: String) {
            #expect(SettingsFieldValidation.isOptionalFiniteNumber(number))
        }

        @Test(
            "Accepts zero, positive, and negative numbers",
            arguments: ["0", "-0", "1", "+1", "-1", "1000", "-1000", "1.7976931348623157e308"]
        )
        func acceptsZeroPositiveAndNegativeNumbers(number: String) {
            #expect(SettingsFieldValidation.isOptionalFiniteNumber(number))
        }

        @Test(
            "Accepts decimal and scientific notation",
            arguments: ["0.5", "-1.25", ".5", "1.", "6.02e23", "-1.2E-4", "2.2250738585072014e-308"]
        )
        func acceptsDecimalAndScientificNotation(number: String) {
            #expect(SettingsFieldValidation.isOptionalFiniteNumber(number))
        }

        @Test(
            "Trims surrounding whitespace and newlines",
            arguments: ["  1.25  ", "\n-2\n", " \t\r\n6.02e23\r\n\t "]
        )
        func trimsSurroundingWhitespaceAndNewlines(number: String) {
            #expect(SettingsFieldValidation.isOptionalFiniteNumber(number))
        }

        @Test(
            "Rejects NaN and positive or negative infinity",
            arguments: ["nan", "NaN", "NAN", "inf", "+inf", "-inf", "infinity", "-Infinity"]
        )
        func rejectsNaNAndInfinity(number: String) {
            #expect(!SettingsFieldValidation.isOptionalFiniteNumber(number))
        }

        @Test(
            "Rejects numeric overflow to infinity",
            arguments: ["1e309", "-1e309", "1e9999", "-1e9999"]
        )
        func rejectsNumericOverflowToInfinity(number: String) {
            #expect(!SettingsFieldValidation.isOptionalFiniteNumber(number))
        }

        @Test(
            "Rejects nonnumeric text and incomplete numbers",
            arguments: ["hello", "true", "null", "12ms", "+", "-", "1e", "1e+", "1.2.3", "1 2", "1\t2", "1\n2"]
        )
        func rejectsNonnumericTextAndIncompleteNumbers(number: String) {
            #expect(!SettingsFieldValidation.isOptionalFiniteNumber(number))
        }
    }
}
