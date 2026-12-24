// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** LLMSettingsView selects built-in models or edits a custom provider. */
struct LLMSettingsView: View {
    @Binding private var selection: LLMModel
    @State private var category: LLMCategory
    @State private var customModel: CustomLLMModel
    /** the language models available to the current character */
    let options: [LLMCategory: [LLMModel]]

    private var categories: [LLMCategory] {
        LLMCategory.allCases.filter { options[$0] != nil }
    }

    /**
     Initializes model selection with the available provider choices.
     */
    init(
        selection: Binding<LLMModel>,
        options: [LLMCategory: [LLMModel]]
    ) {
        _selection = selection
        self.options = options
        let categories = LLMCategory.allCases.filter { options[$0] != nil }
        let selectedCategory = selection.wrappedValue.category
        _category = State(
            initialValue: categories.contains(selectedCategory)
                ? selectedCategory : (categories.first ?? .modelArk)
        )
        if case .custom(let model) = selection.wrappedValue {
            _customModel = State(initialValue: model)
        } else {
            _customModel = State(initialValue: CustomLLMModel())
        }
    }

    /** the provider selector and built-in or custom model controls */
    var body: some View {
        VStack(spacing: 0) {
            Picker("LLM category", selection: $category) {
                ForEach(categories) { category in
                    Text(category.rawValue).tag(category)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            if categories.isEmpty {
                Text("No LLM options available for this character.")
                    .foregroundColor(.secondary)
            } else if category == .custom {
                CustomLLMConfigurationView(model: customModelBinding)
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
                                Text(model.subtitle)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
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
            if newCategory == .custom {
                selection = .custom(model: customModel)
            }
        }
        .demoBackground(Color(.systemGroupedBackground))
        .navigationTitle("LLM")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var customModelBinding: Binding<CustomLLMModel> {
        Binding(
            get: { customModel },
            set: {
                customModel = $0
                selection = .custom(model: $0)
            }
        )
    }
}

/**
 CustomLLMConfigurationView edits a model, HTTPS endpoint, and session API key.
 */
private struct CustomLLMConfigurationView: View {
    @Binding var model: CustomLLMModel

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Model Name")
                    SettingsValidatedTextField(
                        title: "Model Name",
                        text: $model.modelName,
                        error: model.isModelNameValid ? nil : "Enter a model name.",
                        placeholder: "Please enter the Model Name"
                    )
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Endpoint URL")
                    SettingsValidatedTextField(
                        title: "Endpoint URL",
                        text: $model.endpointURL,
                        error: model.isEndpointURLValid ? nil : "Enter a valid HTTPS endpoint URL.",
                        placeholder: "Please enter the Endpoint URL"
                    )
                    .keyboardType(.URL)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("API Key")
                    SettingsValidatedSecureField(
                        title: "API Key",
                        text: $model.apiKey,
                        error: model.isAPIKeyValid ? nil : "Enter an API key.",
                        placeholder: "Please enter the API Key"
                    )
                }
            } footer: {
                Text("Model Name, Endpoint URL, and API Key are required. Credentials are kept only for this session.")
            }
            .autocapitalization(.none)
            .disableAutocorrection(true)
        }
        .demoScrollDismissesKeyboard()
    }
}

#if DEBUG
private struct LLMSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        DemoNavigationView {
            LLMSettingsView(
                selection: .constant(.modelArk(model: .seed21Turbo)),
                options: CharacterConfigurationOptions.standard.llm
            )
        }
    }
}
#endif
