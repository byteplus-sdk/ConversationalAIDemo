import Testing
@testable import ConversationalAIDemo

/** Language identity parsing and recognition locales are explicit contracts, not network capability checks. */
@Suite("ProfileLanguage contracts")
struct ProfileLanguageTests {
    @Suite("Identity parsing")
    struct IdentityParsingTests {
        @Test("Every supported helper identifier resolves to its language", arguments: ProfileTestFixtures.languages)
        func recognizesAllFourteenHelperIdentifiers(contract: LanguageProfileContract) {
            #expect(ProfileLanguage(profileID: contract.id) == contract.language)
            #expect(ProfileTestFixtures.languages.count == 14)
            #expect(Set(ProfileTestFixtures.languages.map(\.identifier)).count == 14)
        }

        @Test("Reserved, unknown, and unsuffixed IDs do not imply a language")
        func rejectsNilReservedUnknownOrUnsuffixedIDs() {
            let ids: [CircleProfile.ID?] = [
                nil, .endToEnd, .customize, .cascade(identifier: "japanese"),
                .cascade(identifier: "unknown-helper"), .cascade(identifier: "ai-assistant"),
            ]
            for id in ids { #expect(ProfileLanguage(profileID: id) == nil) }
        }

        @Test(
            "Only the exact helper suffix is accepted",
            arguments: [
                "japanese-helper-extra", "japanese-Helper", "japanese-helper ", "helper-japanese", "japanese-helpers",
            ]
        )
        func requiresExactHelperSuffix(identifier: String) {
            #expect(ProfileLanguage(profileID: .cascade(identifier: identifier)) == nil)
        }
    }

    @Suite("Locales")
    struct LocaleTests {
        @Test("Each supported language has the documented recognition locale", arguments: ProfileTestFixtures.languages)
        func mapsEveryLanguageToExpectedRecognitionLocale(contract: LanguageProfileContract) {
            #expect(contract.language.recognitionLocale == contract.locale)
        }
    }
}
