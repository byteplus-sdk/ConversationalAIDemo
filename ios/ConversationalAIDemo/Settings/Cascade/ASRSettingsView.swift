// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** ASRSettingsView selects a recognition model or edits gateway parameters. */
struct ASRSettingsView: View {
    @Binding private var selection: ASRModel
    @State private var category: ASRCategory
    @State private var gatewayModel: AIGatewayASRModel
    /** the recognition models available to the current character */
    let options: [ASRCategory: [ASRModel]]

    private var categories: [ASRCategory] {
        ASRCategory.allCases.filter { options[$0] != nil }
    }

    /**
     Initializes recognition selection and preserves editable gateway values.
     */
    init(selection: Binding<ASRModel>, options: [ASRCategory: [ASRModel]]) {
        _selection = selection
        self.options = options
        let categories = ASRCategory.allCases.filter { options[$0] != nil }
        let selectedCategory = selection.wrappedValue.category
        _category = State(
            initialValue: categories.contains(selectedCategory)
                ? selectedCategory : (categories.first ?? .seedASR2)
        )
        if case .aiGateway(let model) = selection.wrappedValue {
            _gatewayModel = State(initialValue: model)
        } else {
            _gatewayModel = State(initialValue: AIGatewayASRModel())
        }
    }

    /** the provider selector and its model list or gateway editor */
    var body: some View {
        VStack(spacing: 0) {
            categoryPicker

            if categories.isEmpty {
                Text("No ASR options available for this character.")
                    .foregroundColor(.secondary)
            } else if category == .aiGateway {
                AIGatewayASRConfigurationView(model: gatewayModelBinding)
            } else {
                List(options[category] ?? []) { model in
                    Button {
                        selection = model
                    } label: {
                        HStack(spacing: 16) {
                            SettingsOptionIcon(name: model.iconName)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(model.rawValue)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "checkmark")
                                .foregroundColor(.demoIndigo)
                                .opacity(selection == model ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == model ? [.isSelected] : [])
                }
                .listStyle(.insetGrouped)
            }
        }
        .onChange(of: category) { newCategory in
            if newCategory == .aiGateway {
                selection = .aiGateway(model: gatewayModel)
            }
        }
        .demoBackground(Color(.systemGroupedBackground))
        .navigationTitle("ASR")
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
            .onAppear { proxy.scrollTo(category, anchor: .center) }
            .onChange(of: category) { newCategory in
                proxy.scrollTo(newCategory, anchor: .center)
            }
        }
    }

    private var gatewayModelBinding: Binding<AIGatewayASRModel> {
        Binding(
            get: { gatewayModel },
            set: {
                gatewayModel = $0
                selection = .aiGateway(model: $0)
            }
        )
    }
}

/** AIGatewayASRConfigurationView edits session credentials and gateway JSON. */
private struct AIGatewayASRConfigurationView: View {
    @Binding var model: AIGatewayASRModel

    var body: some View {
        Form {
            Section {
                Text("Credentials are kept only for this session. Prefer wss:// on untrusted networks.")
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
            } footer: {
                Text("Gateway WebSocket URL and API Key are required.")
            }
            Section {
                SettingsValidatedTextField(
                    title: "ExtraData (JSON object, optional)",
                    text: $model.extraData,
                    error: model.isExtraDataValid ? nil : "Enter a valid JSON object, or leave ExtraData empty."
                )
                SettingsValidatedTextField(
                    title: "ExtraHeader (JSON object, optional)",
                    text: $model.extraHeader,
                    error: model.isExtraHeaderValid ? nil : "Enter a valid JSON object, or leave ExtraHeader empty."
                )
            } footer: {
                Text("ExtraData and ExtraHeader must be JSON objects or empty.")
            }
            .autocapitalization(.none)
            .disableAutocorrection(true)
        }
        .demoScrollDismissesKeyboard()
    }
}

#if DEBUG
private struct ASRSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        DemoNavigationView {
            ASRSettingsView(
                selection: .constant(.seedASR2(model: .seedASR2)),
                options: CharacterConfigurationOptions.standard.asr
            )
        }
    }
}
#endif
