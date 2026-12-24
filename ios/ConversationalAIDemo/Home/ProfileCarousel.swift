// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 ProfileCarousel tracks wrapped character selection and temporary profiles.
 */
struct ProfileCarousel {
    /**
     TemporaryProfile retains a nonstandard character at a carousel position.
     */
    struct TemporaryProfile: Identifiable {
        /** the identity of this temporary carousel presentation */
        let id = UUID()
        /** the character temporarily shown at the carousel position */
        let profile: CircleProfile
        /** the wrapped carousel position occupied by the character */
        let position: Int
    }

    /** the selected wrapped carousel position */
    private(set) var position = 0
    /** the custom or language-helper character replacing a standard position */
    private(set) var temporaryProfile: TemporaryProfile?

    /** the standard characters displayed in carousel order */
    var regularProfiles: [CircleProfile] {
        CircleProfile.characters(for: .chineseEnglish)
    }

    /** the character displayed at the currently selected position */
    var selectedProfile: CircleProfile { profile(at: position) }

    /**
     Resolves a position while preserving any temporary transition artwork.
     */
    func profile(at position: Int, departingProfile: TemporaryProfile? = nil) -> CircleProfile {
        if let temporaryProfile, temporaryProfile.position == position {
            return temporaryProfile.profile
        }
        // Retain the outgoing artwork only while the committed swipe settles.
        if let departingProfile, departingProfile.position == position {
            return departingProfile.profile
        }
        return CircleProfile.at(position: position, in: regularProfiles)
    }

    /** Selects a standard character or temporarily displays another profile. */
    mutating func select(_ profile: CircleProfile) {
        if let index = regularProfiles.firstIndex(where: { $0.id == profile.id }) {
            position = index
            temporaryProfile = nil
        } else if profile.id == .customize || profile.characterLanguage == .other {
            temporaryProfile = TemporaryProfile(profile: profile, position: position)
        }
    }

    /**
     Moves to a wrapped position and returns any departing temporary profile.
     */
    @discardableResult
    mutating func move(to newPosition: Int) -> TemporaryProfile? {
        guard newPosition != position else {
            return nil
        }
        let outgoing = temporaryProfile
        temporaryProfile = nil
        position = newPosition
        return outgoing
    }
}
