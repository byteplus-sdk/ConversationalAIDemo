import Testing
@testable import ConversationalAIDemo

/** Profile lookup preserves stable identities, language membership, and total carousel indexing. */
@Suite("CircleProfile contracts")
struct CircleProfileTests {
    @Suite("Lookup")
    struct LookupTests {
        @Test("Regular profiles have unique stable IDs in the documented order")
        func regularProfilesHaveUniqueIDsAndExpectedOrder() {
            let expected: [CircleProfile.ID] = [
                .cascade(identifier: "ai-assistant"), .cascade(identifier: "ai-tutor"),
                .cascade(identifier: "screen-reading-assistant"), .cascade(identifier: "ai-companion"),
                .cascade(identifier: "ai-customer-service"),
            ]
            #expect(CircleProfile.all.map(\.id) == expected)
            #expect(Set(CircleProfile.all.map(\.id)).count == 5)
            #expect(!CircleProfile.all.contains { $0.id == .customize || $0.id == .endToEnd })
        }

        @Test("Language groups contain only their own characters")
        func charactersReturnsOnlyRequestedLanguageGroup() {
            let regular = CircleProfile.characters(for: .chineseEnglish)
            let other = CircleProfile.characters(for: .other)
            #expect(regular.map(\.id) == CircleProfile.all.map(\.id))
            #expect(other.map(\.id) == ProfileTestFixtures.languages.map(\.id))
            #expect(regular.allSatisfy { $0.characterLanguage == .chineseEnglish })
            #expect(other.allSatisfy { $0.characterLanguage == .other })
            #expect(Set(regular.map(\.id)).isDisjoint(with: Set(other.map(\.id))))
        }

        @Test("Known regular, other-language, and Customize IDs resolve")
        func lookupFindsRegularOtherLanguageAndCustomize() throws {
            for contract in ProfileTestFixtures.regular {
                let id = CircleProfile.ID.cascade(identifier: contract.identifier)
                let found = try #require(CircleProfile.character(withID: id))
                #expect(found.id == id)
                #expect(found.image == contract.image)
            }
            for contract in ProfileTestFixtures.languages {
                let found = try #require(CircleProfile.character(withID: contract.id))
                #expect(found.id == contract.id)
                #expect(found.characterLanguage == .other)
            }
            #expect(CircleProfile.character(withID: .customize)?.id == .customize)
        }

        @Test("Realtime and unknown IDs remain outside ordinary character lookup")
        func ordinaryLookupDoesNotReturnRealtimeOrUnknownID() {
            #expect(CircleProfile.character(withID: .endToEnd) == nil)
            #expect(CircleProfile.character(withID: .cascade(identifier: "unknown-character")) == nil)
        }

        @Test(
            "Indexing wraps positive, negative, and extreme positions",
            arguments: [
                (-6, "ai-customer-service"), (-1, "ai-customer-service"), (0, "ai-assistant"),
                (5, "ai-assistant"), (6, "ai-tutor"),
                (Int.max, "screen-reading-assistant"), (Int.min, "screen-reading-assistant"),
            ]
        )
        func wrapsPositiveNegativeAndLargePositions(position: Int, identifier: String) {
            #expect(CircleProfile.at(position: position).id == .cascade(identifier: identifier))
            let custom = [CircleProfile.aiTutor, .aiCompanion]
            #expect(CircleProfile.at(position: 2, in: custom).id == .cascade(identifier: "ai-tutor"))
            #expect(CircleProfile.at(position: -1, in: custom).id == .cascade(identifier: "ai-companion"))
        }

        @Test("Empty profile lists use the default assistant without division by zero", arguments: [0, -1, Int.min, Int.max])
        func emptyListFallsBackToAIAssistant(position: Int) {
            #expect(CircleProfile.at(position: position, in: []).id == .cascade(identifier: "ai-assistant"))
        }
    }
}
