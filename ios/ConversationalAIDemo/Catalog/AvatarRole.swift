// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/** AvatarRole stores a selected avatar preset or custom provider identity. */
struct AvatarRole: Equatable {
    /** Category lists disabled, preset, and custom avatar choices. */
    enum Category: String, CaseIterable, Identifiable {
        case none = "None"
        case akool = "Akool Avatar"
        case custom = "My AI Avatar"

        /** the category's stable display identifier */
        var id: String { rawValue }

        /** the icon asset used for the category */
        var iconName: String? {
            switch self {
            case .none: return nil
            case .akool: return "customLogo"
            case .custom: return "customLogo"
            }
        }
    }

    /** Preset lists the built-in avatar identities. */
    enum Preset: String, CaseIterable, Identifiable {
        case akool = "Akool Avatar"

        // MARK: - Constants

        // optional per-preset icons, falling back to the category logo
        private static let iconNames: [Self: String] = [:]

        // MARK: - Preset Properties

        /** the preset icon asset, falling back to the category icon */
        var iconName: String? {
            if let icon = Self.iconNames[self] {
                return icon
            }
            switch self {
            case .akool: return Category.akool.iconName
            }
        }

        /** the preset's stable display identifier */
        var id: String { rawValue }

        /** the preset summary displayed in avatar settings */
        var subtitle: String {
            switch self {
            case .akool: return "Akool Avatar"
            }
        }

        /** the provider identity used in agent avatar requests */
        var requestID: String {
            switch self {
            case .akool: return "dvp_Alinna_realisticbg_20241224"
            }
        }
    }

    /** Provider lists the supported custom avatar providers. */
    enum Provider: String, CaseIterable, Identifiable {
        case akool = "Akool"

        /** the provider's stable display identifier */
        var id: String { rawValue }
    }

    /** the selected avatar category */
    var category: Category = .none
    /** the selected built-in avatar preset */
    var preset: Preset = .akool
    /** the provider selected for a custom avatar */
    var provider: Provider?
    /** the editable custom avatar identifier */
    var digitalAvatarID = ""

    /** the custom avatar identifier without surrounding whitespace */
    var trimmedID: String {
        digitalAvatarID.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /** whether the avatar selection has its required provider and identity */
    var isValid: Bool {
        switch category {
        case .none, .akool: return true
        case .custom: return provider == .akool && !trimmedID.isEmpty
        }
    }

    /** the avatar name or entered identity displayed in settings */
    var displayName: String {
        switch category {
        case .none: return "None"
        case .akool: return Preset.akool.rawValue
        case .custom: return trimmedID.isEmpty ? "My AI Avatar" : trimmedID
        }
    }

    /** the selected avatar's provider identity, or empty when disabled */
    var requestID: String {
        switch category {
        case .none: return ""
        case .akool: return Preset.akool.requestID
        case .custom: return trimmedID
        }
    }
}
