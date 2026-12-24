// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/**
 MCPConfigurationEditor edits one service draft and saves valid registrations.
 Discarding a draft clears unsaved errors without creating an unused entry.
 */
struct MCPConfigurationEditor: View {
    @Environment(\.presentationMode) private var presentationMode
    @Environment(\.invalidSettingsDraft) private var invalidSettingsDraft
    @Environment(\.unsavedSettingsDraft) private var unsavedSettingsDraft
    @Binding private var items: [AppSettings.MCPItem]
    @State private var draft: AppSettings.MCPItem
    @State private var initialDraft: AppSettings.MCPItem
    /** whether service name validation must reserve the web search name */
    let webSearchEnabled: Bool

    /** Creates a draft for an existing service or a new registration. */
    init(
        items: Binding<[AppSettings.MCPItem]>,
        itemID: UUID? = nil,
        webSearchEnabled: Bool = false
    ) {
        _items = items
        let item = items.wrappedValue.first(where: { $0.id == itemID }) ?? AppSettings.MCPItem()
        _draft = State(initialValue: item)
        _initialDraft = State(initialValue: item)
        self.webSearchEnabled = webSearchEnabled
    }

    private var validationMessage: String? {
        draft.validationMessage(in: items, webSearchEnabled: webSearchEnabled)
    }

    /** the service draft fields, validation feedback, and save controls */
    var body: some View {
        Form {
            Section {
                SettingsValidatedTextField(
                    title: "Service name",
                    text: $draft.name,
                    error: draft.nameValidationMessage(in: items, webSearchEnabled: webSearchEnabled)
                )
                SettingsValidatedTextField(title: "HTTPS SSE URL", text: $draft.url, error: draft.urlValidationMessage)
                    .keyboardType(.URL)
            } footer: {
                Text("Name and URL are required. The RTC backend must be able to reach this public HTTPS endpoint, which must support SSE.")
            }
            Section {
                Text("Describe the service's real capabilities in the character prompt. MCP services can be used with video understanding.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                if let validationMessage {
                    SettingsValidationMessage(message: "\(validationMessage) Fix the marked fields or discard this draft.")
                }
            }
        }
        .navigationTitle("MCP configuration")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .demoInteractiveDismissDisabled(validationMessage != nil)
        .demoScrollDismissesKeyboard()
        .onAppear {
            invalidSettingsDraft?.wrappedValue = validationMessage != nil
            unsavedSettingsDraft?.wrappedValue = draft != initialDraft
        }
        .onChange(of: validationMessage) { message in
            invalidSettingsDraft?.wrappedValue = message != nil
        }
        .onChange(of: draft) { value in
            unsavedSettingsDraft?.wrappedValue = value != initialDraft
        }
        .onDisappear {
            invalidSettingsDraft?.wrappedValue = false
            unsavedSettingsDraft?.wrappedValue = false
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Discard") {
                    invalidSettingsDraft?.wrappedValue = false
                    unsavedSettingsDraft?.wrappedValue = false
                    presentationMode.wrappedValue.dismiss()
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Save") { save() }
                    .disabled(validationMessage != nil)
            }
        }
    }

    /** Saves a valid, trimmed registration and dismisses the draft editor. */
    private func save() {
        guard validationMessage == nil else {
            return
        }
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.url = draft.url.trimmingCharacters(in: .whitespacesAndNewlines)
        if let index = items.firstIndex(where: { $0.id == draft.id }) {
            items[index] = draft
        } else {
            items.append(draft)
        }
        invalidSettingsDraft?.wrappedValue = false
        unsavedSettingsDraft?.wrappedValue = false
        presentationMode.wrappedValue.dismiss()
    }
}
