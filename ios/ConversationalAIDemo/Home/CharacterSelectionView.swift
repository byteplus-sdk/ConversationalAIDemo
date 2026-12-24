// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** CharacterSelectionView presents characters grouped by language. */
struct CharacterSelectionView: View {
    @Environment(\.presentationMode) private var presentationMode
    @State private var language: AppSettings.CharacterLanguage
    /** the identity of the character currently selected by the caller */
    let selectedProfileID: CircleProfile.ID
    /** the action invoked when the user selects a character */
    let select: (CircleProfile) -> Void

    /** Creates a picker initially showing the selected character's language. */
    init(selectedProfile: CircleProfile, select: @escaping (CircleProfile) -> Void) {
        _language = State(initialValue: selectedProfile.characterLanguage)
        selectedProfileID = selectedProfile.id
        self.select = select
    }

    /** the language selector and scrollable character choices */
    var body: some View {
        DemoNavigationView {
            VStack(spacing: 0) {
                CharacterLanguagePicker(selection: $language)
                    .padding()

                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(CircleProfile.characters(for: language)) { profile in
                            characterButton(profile)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom)
                }
                .id(language)
            }
            .demoBackground(Color(.systemGroupedBackground))
            .navigationTitle("AI character selection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Back")
                }
            }
        }
        .demoTint(.demoIndigo)
    }

    /** Creates a selectable character row with its current selection state. */
    private func characterButton(_ profile: CircleProfile) -> some View {
        let isSelected = selectedProfileID == profile.id
        return Button {
            select(profile)
            presentationMode.wrappedValue.dismiss()
        } label: {
            HStack(spacing: 16) {
                Image(profile.circleImage ?? profile.image, bundle: DemoResources.bundle)
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: 64,
                        height: profile.circleImage == nil ? 64 * 1.3 : 64,
                        alignment: .top
                    )
                    .frame(width: 64, height: 64, alignment: .top)
                    .clipShape(Circle())
                    .demoOverlay {
                        Circle().strokeBorder(
                            isSelected ? Color.purple : Color.white,
                            lineWidth: isSelected ? 3 : 1
                        )
                    }
                    .accessibilityHidden(true)

                Text(profile.name)
                    .font(.headline)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "checkmark")
                    .foregroundColor(.demoIndigo)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .demoBackground(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(profile.name)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/** CharacterLanguagePicker selects the group used to filter characters. */
struct CharacterLanguagePicker: View {
    /** the currently selected character language group */
    @Binding var selection: AppSettings.CharacterLanguage

    /** the language-group selection buttons */
    var body: some View {
        HStack(spacing: 8) {
            ForEach(AppSettings.CharacterLanguage.allCases) { language in
                Button {
                    selection = language
                } label: {
                    Text(language.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .demoBackground(
                            selection == language
                                ? Color.demoIndigo.opacity(0.3) : Color.secondary.opacity(0.1),
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == language ? [.isSelected] : [])
            }
        }
    }
}

#if DEBUG
private struct CharacterSelectionView_Previews: PreviewProvider {
    static var previews: some View {
        CharacterSelectionView(selectedProfile: .aiAssistant) { _ in }
            .preferredColorScheme(.dark)
    }
}
#endif
