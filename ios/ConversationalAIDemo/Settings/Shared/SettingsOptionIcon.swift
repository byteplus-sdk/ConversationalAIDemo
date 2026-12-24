// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** SettingsOptionIcon displays an available provider or preset icon asset. */
struct SettingsOptionIcon: View {
    /** the optional icon asset name */
    var name: String?

    /** the optional icon excluded from accessibility navigation */
    var body: some View {
        if let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            Image(name, bundle: DemoResources.bundle)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
        }
    }
}
