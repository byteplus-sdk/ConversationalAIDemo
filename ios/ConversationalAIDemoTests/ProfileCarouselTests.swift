import Foundation
import Testing
@testable import ConversationalAIDemo

/** Carousel contracts separate regular positions from temporary selections and departing artwork. */
@Suite("ProfileCarousel contracts")
struct ProfileCarouselTests {
    @Suite("Regular selection")
    struct RegularSelectionTests {
        @Test("The carousel starts at the first of five regular profiles")
        func startsAtFirstRegularProfile() {
            let carousel = ProfileCarousel()
            #expect(carousel.position == 0)
            #expect(carousel.selectedProfile.id == .cascade(identifier: "ai-assistant"))
            #expect(carousel.regularProfiles.map(\.id) == ProfileTestFixtures.regular.map { CircleProfile.ID.cascade(identifier: $0.identifier) })
            #expect(carousel.temporaryProfile == nil)
        }

        @Test("Regular selection uses its canonical position and clears temporary state")
        func regularSelectionUsesCanonicalIndexAndClearsTemporaryState() {
            for (index, contract) in ProfileTestFixtures.regular.enumerated() {
                var carousel = ProfileCarousel()
                carousel.move(to: -17)
                carousel.select(.customize)
                carousel.select(contract.profile)
                #expect(carousel.position == index)
                #expect(carousel.selectedProfile.id == .cascade(identifier: contract.identifier))
                #expect(carousel.temporaryProfile == nil)
            }
        }

        @Test(
            "Displayed regular profiles wrap independently of stored position",
            arguments: [
                (-6, "ai-customer-service"), (-5, "ai-assistant"), (-1, "ai-customer-service"),
                (0, "ai-assistant"), (4, "ai-customer-service"), (5, "ai-assistant"), (6, "ai-tutor"),
            ]
        )
        func wrapsPositiveAndNegativePositions(position: Int, identifier: String) {
            var carousel = ProfileCarousel()
            carousel.move(to: position)
            #expect(carousel.position == position)
            #expect(carousel.selectedProfile.id == .cascade(identifier: identifier))
        }

        @Test("Realtime selection does not enter the regular carousel")
        func unsupportedNonregularSelectionDoesNotChangeState() throws {
            var carousel = ProfileCarousel()
            carousel.move(to: 7)
            carousel.select(.customize)
            let original = try #require(carousel.temporaryProfile)
            carousel.select(.endToEnd)
            #expect(carousel.position == 7)
            #expect(carousel.selectedProfile.id == .customize)
            #expect(carousel.temporaryProfile?.id == original.id)
        }
    }

    @Suite("Temporary selection")
    struct TemporarySelectionTests {
        @Test("Customize and other-language selections overlay only the current position")
        func customizeAndOtherLanguageUseCurrentPosition() throws {
            for profile in [CircleProfile.customize, .japaneseHelper] {
                var carousel = ProfileCarousel()
                carousel.move(to: 6)
                carousel.select(profile)
                let temporary = try #require(carousel.temporaryProfile)
                #expect(carousel.position == 6)
                #expect(temporary.position == 6)
                #expect(temporary.profile.id == profile.id)
                #expect(carousel.selectedProfile.id == profile.id)
                #expect(carousel.profile(at: 5).id == .cascade(identifier: "ai-assistant"))
            }
        }

        @Test("Moving returns the outgoing temporary selection and clears it")
        func movingReturnsAndClearsOutgoingTemporaryProfile() throws {
            var carousel = ProfileCarousel()
            carousel.select(.customize)
            let original = try #require(carousel.temporaryProfile)
            let movementResult = carousel.move(to: 1)
            let outgoing = try #require(movementResult)
            #expect(outgoing.id == original.id)
            #expect(outgoing.position == 0)
            #expect(outgoing.profile.id == .customize)
            #expect(carousel.temporaryProfile == nil)
            #expect(carousel.selectedProfile.id == .cascade(identifier: "ai-tutor"))
        }

        @Test("Moving to the current position preserves the temporary instance")
        func samePositionMovePreservesTemporaryProfile() throws {
            var carousel = ProfileCarousel()
            carousel.select(.customize)
            let original = try #require(carousel.temporaryProfile)
            let movementResult = carousel.move(to: 0)
            #expect(movementResult == nil)
            #expect(carousel.position == 0)
            #expect(carousel.temporaryProfile?.id == original.id)
            #expect(carousel.selectedProfile.id == .customize)
        }

        @Test("Departing artwork is used only at its original position")
        func departingProfileAppearsOnlyAtMatchingPosition() {
            let carousel = ProfileCarousel()
            let departing = ProfileCarousel.TemporaryProfile(profile: .customize, position: 0)
            #expect(carousel.profile(at: 0, departingProfile: departing).id == .customize)
            #expect(carousel.profile(at: 1, departingProfile: departing).id == .cascade(identifier: "ai-tutor"))
        }

        @Test("Current temporary selection takes precedence over departing artwork")
        func currentTemporaryProfileWinsOverDepartingArtwork() {
            var carousel = ProfileCarousel()
            carousel.select(.japaneseHelper)
            let departing = ProfileCarousel.TemporaryProfile(profile: .customize, position: 0)
            #expect(carousel.profile(at: 0, departingProfile: departing).id == .cascade(identifier: "japanese-helper"))
        }

        @Test("Temporary instances have distinct identities that remain stable while selected")
        func temporarySelectionsHaveDistinctStableInstanceIDs() throws {
            var carousel = ProfileCarousel()
            carousel.select(.customize)
            let first = try #require(carousel.temporaryProfile)
            #expect(carousel.temporaryProfile?.id == first.id)
            carousel.select(.customize)
            let second = try #require(carousel.temporaryProfile)
            #expect(first.id != second.id)
            #expect(first.profile.id == second.profile.id)
            #expect(first.position == second.position)
        }
    }
}
