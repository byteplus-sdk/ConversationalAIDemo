// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/** CircleProfile describes a selectable character and its default settings. */
struct CircleProfile: Identifiable {
    /**
     ID distinguishes character identities independently of carousel order.
     */
    enum ID: Hashable {
        case cascade(identifier: String)
        case endToEnd
        case customize
    }

    /** the stable character identity */
    let id: ID
    /** the character's display name */
    let name: String
    /** the background artwork asset name */
    let image: String
    /** the optional portrait asset used instead of the background artwork */
    var circleImage: String? = nil

    /** the initial call settings for the character */
    let defaultSettings: AppSettings
    /** the provider choices available when editing this character */
    let configurationOptions: CharacterConfigurationOptions
    /** the language group used in character selection */
    var characterLanguage: AppSettings.CharacterLanguage = .chineseEnglish

    // MARK: - Constants

    /** the standard cascade characters in carousel order */
    static let all: [CircleProfile] = [
        .aiAssistant,
        .aiTutor,
        .screenReadingAssistant,
        .aiCompanion,
        .aiCustomerService,
    ]

    /** the character preset for user-defined prompts and settings */
    static let customize: CircleProfile = {
        var settings = AppSettings()
        settings.selectedCharacterID = .customize
        settings.characterConfiguration = .customDefaults
        return CircleProfile(
            id: .customize,
            name: "Customize",
            image: "defaultProfile",
            defaultSettings: settings,
            configurationOptions: .standard
        )
    }()

    // MARK: - Profile Lookup

    /** Returns the characters belonging to the selected language group. */
    static func characters(for language: AppSettings.CharacterLanguage) -> [CircleProfile] {
        [all, otherLanguageProfiles].joined().filter { $0.characterLanguage == language }
    }

    /** Finds a character by its stable identity, including customization. */
    static func character(withID id: ID) -> CircleProfile? {
        if id == .customize { return .customize }
        return [all, otherLanguageProfiles].joined().first { $0.id == id }
    }

    /**
     Resolves a wrapped carousel position within the supplied profiles.
     It returns the default assistant when the profile list is empty.
     */
    static func at(position: Int, in profiles: [CircleProfile] = all) -> CircleProfile {
        guard !profiles.isEmpty else {
            return .aiAssistant
        }
        return profiles[(position % profiles.count + profiles.count) % profiles.count]
    }
}
