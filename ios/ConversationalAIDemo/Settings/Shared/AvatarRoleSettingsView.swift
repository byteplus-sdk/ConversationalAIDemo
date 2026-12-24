// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/**
 AvatarRoleSettingsView edits enabled, preset, and custom avatar selections.
 */
struct AvatarRoleSettingsView: View {
    /** the editable avatar selection */
    @Binding var selection: AvatarRole
    /** the avatar choices available to the current character */
    let options: CharacterConfigurationOptions.AvatarOptions

    /** the avatar category selector and its provider-specific controls */
    var body: some View {
        VStack(spacing: 0) {
            Picker("Avatar category", selection: $selection.category) {
                ForEach(options.categories) { category in
                    Text(category.rawValue).tag(category)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            switch selection.category {
            case .none:
                Text("No avatar will be used.")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .akool:
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(options.presets) { preset in
                            presetButton(preset)
                        }
                    }
                    .padding(.leading)
                    .padding(.trailing)
                }
            case .custom:
                Form {
                    Section {
                        Picker(selection: $selection.provider) {
                            Text("Select provider")
                                .tag(Optional<AvatarRole.Provider>.none)
                            ForEach(options.providers) { provider in
                                Text(provider.rawValue).tag(Optional(provider))
                            }
                        } label: {
                            SettingsValidationLabel(title: "Avatar Provider", isInvalid: selection.provider != .akool)
                        }
                        .pickerStyle(.menu)
                    } footer: {
                        if selection.provider != .akool {
                            SettingsValidationMessage(message: "Choose an avatar provider.")
                        }
                    }

                    Section {
                        SettingsValidatedTextField(
                            title: "Digital Avatar ID",
                            text: $selection.digitalAvatarID,
                            error: selection.trimmedID.isEmpty ? "Enter the Digital Avatar ID." : nil
                        )
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .accessibilityLabel("Custom Digital Avatar")
                        .accessibilityHint("Required. Enter the Digital Avatar ID")
                    } header: {
                        Text("Custom Digital Avatar")
                    } footer: {
                        Text("Required")
                    }

                    if !selection.isValid {
                        Section {
                            SettingsValidationMessage(message: "Choose a provider and enter a Digital Avatar ID to use this avatar.")
                        }
                    }
                }
                .demoScrollDismissesKeyboard()
            }
        }
        .onChange(of: selection.category) { category in
            if category == .akool { selection.preset = .akool }
        }
        .demoBackground(Color(.systemGroupedBackground))
        .navigationTitle("Avatar Role")
        .navigationBarTitleDisplayMode(.inline)
    }

    /** Creates a preset row with its summary and selection marker. */
    private func presetButton(_ preset: AvatarRole.Preset) -> some View {
        Button {
            selection.preset = preset
        } label: {
            HStack(spacing: 12) {
                SettingsOptionIcon(name: preset.iconName)
                VStack(alignment: .leading, spacing: 8) {
                    Text(preset.rawValue)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(preset.subtitle)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer(minLength: 0)

                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.demoIndigo)
                    .opacity(selection.preset == preset ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .demoBackground(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            .demoOverlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selection.preset == preset ? Color.demoIndigo : .clear, lineWidth: 2)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection.preset == preset ? [.isSelected] : [])
    }
}

#if DEBUG
private struct AvatarRoleSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        DemoNavigationView {
            AvatarRoleSettingsView(
                selection: .constant(AvatarRole()),
                options: .standard
            )
        }
    }
}
#endif
