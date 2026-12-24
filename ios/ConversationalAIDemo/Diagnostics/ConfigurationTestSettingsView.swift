// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/**
 ConfigurationTestSettingsView edits isolated baseline or case settings.
 Provider choices keep the target option fixed while supporting fields vary.
 */
struct ConfigurationTestSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    /** the session-only settings edited by these form sections */
    @Binding var settings: AppSettings
    @State private var hasInvalidDraft = false
    /** the provider choices permitted for the current baseline or case */
    let options: CharacterConfigurationOptions
    /** the navigation title describing the settings being edited */
    let title: String

    private var supportsTools: Bool {
        settings.supportsTools
    }

    private var canClose: Bool { settings.isValid && !hasInvalidDraft }

    /** the resolved speech output locale, independent of recognition input */
    private var ttsLocale: String? {
        let resolved = VoiceAgentConfigurationResolver().resolvedConfiguration(for: settings)
        let parameters = resolved.ttsConfiguration?["ProviderParams"] as? [String: Any]
        return parameters?["Language"] as? String
    }

    private var isVoiceValid: Bool {
        if settings.mode == .cascade { return settings.voiceType.isValid }
        return settings.voiceType.realtimeValidationMessage == nil
    }

    /** the provider, feature, prompt, and tool fields with validation feedback */
    var body: some View {
        Form {
            Section {
                Text(
                    """
                    These settings are isolated from normal calls. Baselines set the supporting configuration; individual cases keep their named option \
                    fixed. Custom model IDs, URLs, and gateway parameters must be tested with your actual values. Recognition follows the selected profile.
                    """
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            if let message = settings.validationMessage {
                Section {
                    SettingsValidationMessage(message: "\(message) Resolve the marked settings before closing.")
                }
            }
            Section("Providers") {
                NavigationLink {
                    TTSSettingsView(selection: $settings.voiceType, options: options.tts)
                } label: {
                    SettingsValidationSelectionRow(
                        title: "Voice",
                        value: "\(settings.voiceType.category.rawValue) / \(settings.voiceType.rawValue)",
                        isInvalid: !isVoiceValid
                    )
                }
                if settings.mode == .cascade {
                    NavigationLink {
                        LLMSettingsView(
                            selection: $settings.llmModel,
                            options: options.llm
                        )
                    } label: {
                        SettingsValidationSelectionRow(
                            title: "LLM",
                            value: settings.llmModel.rawValue,
                            isInvalid: settings.characterConfiguration.llmValidationMessage != nil
                        )
                    }
                    NavigationLink {
                        ASRSettingsView(selection: $settings.asrModel, options: options.asr)
                    } label: {
                        SettingsValidationSelectionRow(title: "ASR", value: settings.asrModel.rawValue, isInvalid: !settings.asrModel.isValid)
                    }
                    LabeledContent("Recognition locale (ASR input)", value: settings.asrLanguage)
                    if let ttsLocale {
                        LabeledContent("Speech locale (TTS output)", value: ttsLocale)
                        Text("The voice's speech locale is separate from recognition. Changing the voice does not change the input language.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                NavigationLink {
                    AvatarRoleSettingsView(selection: $settings.avatarRole, options: options.avatar)
                } label: {
                    SettingsValidationSelectionRow(
                        title: "Avatar",
                        value: settings.avatarRole.displayName,
                        isInvalid: !settings.avatarRole.isValid
                    )
                }
            }
            Section("Call Settings") {
                Toggle("Noise reduction", isOn: $settings.noiseReduction)
                Toggle("Subtitles", isOn: $settings.subtitlesEnabled)
                    .disabled(!settings.supportsSubtitles)
                NavigationLink {
                    MicrophoneSettingsView(selection: $settings.microphone)
                } label: {
                    LabeledContent("Microphone", value: settings.microphone.name)
                }
                if settings.mode == .cascade {
                    Toggle("Voice interruption", isOn: $settings.voiceInterruption)
                    Toggle("Deep thinking", isOn: $settings.deepThinking)
                        .disabled(settings.llmModel.category != .modelArk)
                    Toggle("Web search", isOn: $settings.webSearch)
                        .disabled(!supportsTools && !settings.webSearch)
                    Text("Camera and screen sharing are controlled during the call. MCP can be used with vision; web search disables vision and capture.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let message = settings.toolsValidationMessage {
                        SettingsValidationMessage(message: message)
                    }
                } else {
                    Text("Camera is local preview only. End-to-end calls do not offer screen sharing or tools.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section("Prompt") {
                TextEditor(text: $settings.prompt)
                    .frame(minHeight: 120)
                    .accessibilityLabel("Test prompt")
            }
            Section("Welcome Speech") {
                TextEditor(text: $settings.welcomeSpeech)
                    .frame(minHeight: 80)
                    .accessibilityLabel("Test welcome speech")
            }
            if settings.mode == .cascade {
                Section("MCP Services") {
                    ForEach(settings.mcpItems) { item in
                        NavigationLink {
                            MCPConfigurationEditor(
                                items: $settings.mcpItems,
                                itemID: item.id,
                                webSearchEnabled: settings.webSearch
                            )
                        } label: {
                            SettingsValidationLabel(
                                title: item.name.isEmpty ? "Unnamed service" : item.name,
                                isInvalid: supportsTools
                                    && item.validationMessage(in: settings.mcpItems, webSearchEnabled: settings.webSearch) != nil
                            )
                        }
                    }
                    .onDelete { settings.mcpItems.remove(atOffsets: $0) }
                    NavigationLink("Add service") {
                        MCPConfigurationEditor(items: $settings.mcpItems, webSearchEnabled: settings.webSearch)
                    }
                }
                .disabled(!supportsTools)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .environment(\.invalidSettingsDraft, $hasInvalidDraft)
        .interactiveDismissDisabled(!canClose)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    guard canClose else {
                        return
                    }
                    dismiss()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .disabled(!canClose)
                .accessibilityHint(canClose ? "Close settings" : "Resolve the marked settings before closing.")
            }
        }
        .onChange(of: settings.llmModel.category) { _, _ in
            if !supportsTools { settings.webSearch = false }
        }
    }
}
