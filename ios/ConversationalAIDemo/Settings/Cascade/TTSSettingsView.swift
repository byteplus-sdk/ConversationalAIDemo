// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** TTSSettingsView selects a synthesis voice or edits gateway parameters. */
struct TTSSettingsView: View {
    @Binding private var selection: VoiceType
    @State private var category: VoiceCategory
    @State private var gatewayModel: AIGatewayTTSModel
    /** the synthesis voices available to the current character */
    let options: [VoiceCategory: [VoiceType]]

    private var categories: [VoiceCategory] {
        VoiceCategory.allCases.filter { options[$0] != nil }
    }

    /**
     Initializes synthesis selection and preserves editable gateway values.
     */
    init(selection: Binding<VoiceType>, options: [VoiceCategory: [VoiceType]]) {
        _selection = selection
        self.options = options
        let categories = VoiceCategory.allCases.filter { options[$0] != nil }
        let selectedCategory = selection.wrappedValue.category
        _category = State(
            initialValue: categories.contains(selectedCategory)
                ? selectedCategory : (categories.first ?? .seedTTS2)
        )
        if case .aiGateway(let model) = selection.wrappedValue {
            _gatewayModel = State(initialValue: model)
        } else {
            _gatewayModel = State(initialValue: AIGatewayTTSModel())
        }
    }

    /** the provider selector and its voice list or gateway editor */
    var body: some View {
        VStack(spacing: 0) {
            categoryPicker

            if categories.isEmpty {
                Text("No TTS options available for this character.")
                    .foregroundColor(.secondary)
            } else if category == .aiGateway {
                AIGatewayTTSConfigurationView(model: gatewayModelBinding)
            } else {
                VoiceOptionsList(selection: $selection, voices: options[category] ?? [])
            }
        }
        .onChange(of: category) { newCategory in
            if newCategory == .aiGateway {
                selection = .aiGateway(model: gatewayModel)
            }
        }
        .demoBackground(Color(.systemGroupedBackground))
        .navigationTitle("TTS")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var categoryPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories) { option in
                        Button {
                            category = option
                        } label: {
                            Text(option.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .demoBackground(
                                    category == option
                                        ? Color.demoIndigo.opacity(0.3) : Color.secondary.opacity(0.1),
                                    in: RoundedRectangle(cornerRadius: 8)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(category == option ? [.isSelected] : [])
                        .id(option)
                    }
                }
                .padding()
            }
            .onAppear {
                proxy.scrollTo(category, anchor: .center)
            }
            .onChange(of: category) { newCategory in
                proxy.scrollTo(newCategory, anchor: .center)
            }
        }
    }

    private var gatewayModelBinding: Binding<AIGatewayTTSModel> {
        Binding(
            get: { gatewayModel },
            set: {
                gatewayModel = $0
                selection = .aiGateway(model: $0)
            }
        )
    }
}

/** AIGatewayTTSConfigurationView edits session credentials and voice parameters. */
private struct AIGatewayTTSConfigurationView: View {
    @Binding var model: AIGatewayTTSModel

    var body: some View {
        Form {
            Section {
                Text(AIGatewayTTSModel.subtitle)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Gateway WebSocket URL")
                    SettingsValidatedTextField(
                        title: "Gateway WebSocket URL",
                        text: $model.gatewayURL,
                        error: model.isGatewayURLValid ? nil : "Enter a ws:// or wss:// URL without embedded credentials or a fragment.",
                        placeholder: "ws:// or wss://"
                    )
                    .keyboardType(.URL)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("API Key")
                    SettingsValidatedSecureField(
                        title: "API Key",
                        text: $model.apiKey,
                        error: model.isAPIKeyValid ? nil : "Enter an API key."
                    )
                }
                SettingsValidatedTextField(
                    title: "Voice",
                    text: $model.voice,
                    error: model.isVoiceValid ? nil : "Enter the gateway voice."
                )
                SettingsValidatedTextField(
                    title: "Pitch (optional)",
                    text: $model.pitch,
                    error: model.isPitchValid ? nil : "Enter a finite number, or leave Pitch empty."
                )
                SettingsValidatedTextField(
                    title: "Speed (optional)",
                    text: $model.speed,
                    error: model.isSpeedValid ? nil : "Enter a finite number, or leave Speed empty."
                )
                SettingsValidatedTextField(
                    title: "Volume (optional)",
                    text: $model.volume,
                    error: model.isVolumeValid ? nil : "Enter a finite number, or leave Volume empty."
                )
            } header: {
                Text("AI Gateway")
                    .font(.headline)
                    .textCase(nil)
            } footer: {
                Text("Gateway WebSocket URL, API Key, and Voice are required. Optional pitch, speed, and volume must be finite numbers.")
            }

            Section {
                TextEditor(text: $model.extraData)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 120)
                    .accessibilityLabel("ExtraData (JSON object, optional)")
            } header: {
                SettingsValidationLabel(title: "ExtraData (JSON object, optional)", isInvalid: !model.isExtraDataValid)
                    .textCase(nil)
            } footer: {
                if !model.isExtraDataValid {
                    SettingsValidationMessage(message: "Enter a valid JSON object, or leave ExtraData empty.")
                }
            }

            Section {
                TextEditor(text: $model.extraHeader)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 120)
                    .accessibilityLabel("ExtraHeader (JSON object, optional)")
            } header: {
                SettingsValidationLabel(title: "ExtraHeader (JSON object, optional)", isInvalid: !model.isExtraHeaderValid)
                    .textCase(nil)
            } footer: {
                if !model.isExtraHeaderValid {
                    SettingsValidationMessage(message: "Enter a valid JSON object, or leave ExtraHeader empty.")
                }
            }
        }
        .autocapitalization(.none)
        .disableAutocorrection(true)
        .demoScrollDismissesKeyboard()
    }
}

#if DEBUG
private struct TTSSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        DemoNavigationView {
            TTSSettingsView(
                selection: .constant(.seedTTS2(voice: .pearl)),
                options: CharacterConfigurationOptions.standard.tts
            )
        }
    }
}
#endif
