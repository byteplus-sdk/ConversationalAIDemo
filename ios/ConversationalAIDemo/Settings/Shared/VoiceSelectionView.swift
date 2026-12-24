// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** VoiceSelectionView filters selectable voices by the allowed providers. */
struct VoiceSelectionView: View {
    @Binding private var selection: VoiceType
    @State private var category: VoiceCategory
    /** the voices available to the current character, grouped by provider */
    let options: [VoiceCategory: [VoiceType]]

    private var categories: [VoiceCategory] {
        VoiceCategory.allCases.filter { options[$0] != nil }
    }

    /** Initializes voice selection with an available provider category. */
    init(selection: Binding<VoiceType>, options: [VoiceCategory: [VoiceType]]) {
        _selection = selection
        self.options = options
        let categories = VoiceCategory.allCases.filter { options[$0] != nil }
        let selectedCategory = selection.wrappedValue.category
        _category = State(
            initialValue: categories.contains(selectedCategory)
                ? selectedCategory : (categories.first ?? .seedTTS2)
        )
    }

    /** the provider selector and the corresponding voice list */
    var body: some View {
        VStack(spacing: 0) {
            Picker("Voice category", selection: $category) {
                ForEach(categories) { category in
                    Text(category.rawValue).tag(category)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            VoiceOptionsList(selection: $selection, voices: options[category] ?? [])
        }
        .demoBackground(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/** VoiceOptionsList presents selectable voices and their provider summaries. */
struct VoiceOptionsList: View {
    /** the voice currently selected by the caller */
    @Binding var selection: VoiceType
    /** the ordered voices displayed as selection rows */
    let voices: [VoiceType]

    /** the accessible voice rows with current selection markers */
    var body: some View {
        List(voices) { voice in
            Button {
                selection = voice
            } label: {
                HStack(spacing: 16) {
                    SettingsOptionIcon(name: voice.iconName)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(voice.rawValue)
                            .font(.headline)
                            .foregroundColor(.primary)
                        Text(voice.subtitle)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark")
                        .foregroundColor(.demoIndigo)
                        .opacity(selection == voice ? 1 : 0)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selection == voice ? [.isSelected] : [])
        }
        .listStyle(.insetGrouped)
    }
}

#if DEBUG
    private struct VoiceSelectionView_Previews: PreviewProvider {
        static var previews: some View {
            DemoNavigationView {
                VoiceSelectionView(
                    selection: .constant(.realtime(voice: .alloy)),
                    options: CharacterConfigurationOptions.endToEnd.tts
                )
            }
        }
    }
#endif
