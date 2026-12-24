// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/**
 CascadeSettingsView edits cascade characters, features, and tool services.
 */
struct CascadeSettingsView: View {
    /** the cascade settings edited by these form sections */
    @Binding var settings: AppSettings
    @State private var help: FeatureHelp?

    private var characters: [CircleProfile] {
        CircleProfile.characters(for: settings.characterLanguage)
    }

    private var includesCustomize: Bool { settings.characterLanguage == .chineseEnglish }

    /** the character, feature, general, and MCP configuration sections */
    var body: some View {
        Group {
            Section(header: Text("AI character selection")) {
                CharacterLanguagePicker(
                    selection: Binding(
                        get: { settings.characterLanguage },
                        set: { settings.selectCharacterLanguage($0) }
                    )
                )

                if !characters.isEmpty || includesCustomize {
                    characterPicker
                    NavigationLink {
                        CharacterConfigurationView(
                            settings: $settings.characterConfiguration,
                            options: settings.characterOptions
                        )
                        .id(settings.selectedCharacterID)
                    } label: {
                        HStack {
                            SettingsValidationLabel(title: "Character configuration", isInvalid: !settings.characterConfiguration.isValid)
                            Spacer()
                            Text("Edit")
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }

            Section(header: Text("AI features")) {
                if settings.llmModel.category == .modelArk {
                    featureRow(
                        "Deep thinking",
                        subtitle: "Reason through complex questions",
                        isOn: $settings.deepThinking,
                        help: .deepThinking
                    )
                }
                featureRow(
                    "AI noise reduction",
                    subtitle: "Reduce background noise",
                    isOn: $settings.noiseReduction
                )
                featureRow(
                    "Voice interruption",
                    subtitle: "Interrupt AI while it speaks",
                    isOn: $settings.voiceInterruption,
                    help: .voiceInterruption
                )
                featureRow(
                    "Web search",
                    subtitle: "Let AI search the web",
                    isOn: $settings.webSearch
                )
                .disabled(!supportsTools && !settings.webSearch)
                if settings.webSearch {
                    Text("Camera, screen sharing, and video understanding are unavailable while web search is enabled.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                if !supportsTools {
                    Text("Web search and MCP require a ModelArk or Custom LLM. Saved MCP settings are inactive for this model.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                if let message = settings.toolsValidationMessage {
                    SettingsValidationMessage(message: message)
                }
            }

            Section(header: Text("General")) {
                featureRow(
                    "Subtitle",
                    subtitle: "Show live conversation text",
                    isOn: $settings.subtitlesEnabled
                )
                .disabled(!settings.supportsSubtitles)

                NavigationLink {
                    MicrophoneSettingsView(selection: $settings.microphone)
                } label: {
                    DemoLabeledContent("Microphone settings", value: settings.microphone.name)
                }
            }

            Section {
                ForEach(settings.mcpItems) { item in
                    NavigationLink {
                        MCPConfigurationEditor(
                            items: $settings.mcpItems,
                            itemID: item.id,
                            webSearchEnabled: settings.webSearch
                        )
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                SettingsValidationLabel(
                                    title: item.name.isEmpty ? "Unnamed configuration" : item.name,
                                    isInvalid: supportsTools
                                        && item.validationMessage(in: settings.mcpItems, webSearchEnabled: settings.webSearch) != nil
                                )
                                .foregroundColor(.primary)
                                Text(item.url.isEmpty ? "Enter URL" : item.url)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text("Edit")
                        }
                    }
                }
                .onDelete { settings.mcpItems.remove(atOffsets: $0) }
            } header: {
                HStack {
                    Text("MCP configuration")
                    Spacer()
                    NavigationLink {
                        MCPConfigurationEditor(items: $settings.mcpItems, webSearchEnabled: settings.webSearch)
                    } label: {
                        HStack(spacing: 6) {
                            Text("Add")
                            Image(systemName: "chevron.right")
                                .font(.caption)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.demoIndigo)
                    .textCase(nil)
                    .accessibilityLabel("Add MCP configuration")
                }
            } footer: {
                Text("Public HTTPS/SSE services only. Saved services register when using a ModelArk or Custom LLM and can be used with video understanding.")
            }
            .disabled(!supportsTools)
            .alert(item: $help) { feature in
                Alert(
                    title: Text(feature.title),
                    message: Text(feature.message),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
        .onChange(of: settings.llmModel.category) { _ in
            if !supportsTools { settings.webSearch = false }
        }
    }

    private var supportsTools: Bool {
        settings.supportsTools
    }

    private var characterPicker: some View {
        GeometryReader { geometry in
            let itemCount = CGFloat(max(6, characters.count + (includesCustomize ? 1 : 0)))
            let itemWidth = max(72, (geometry.size.width - 8 - (itemCount - 1) * 12) / itemCount)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    if includesCustomize {
                        characterButton(id: .customize, name: "Customize", image: nil)
                            .frame(width: itemWidth)
                    }
                    ForEach(characters) { profile in
                        characterButton(id: profile.id, name: profile.name, image: profile.circleImage ?? profile.image)
                            .frame(width: itemWidth)
                    }
                }
                .padding(4)
                .frame(minWidth: geometry.size.width, alignment: .leading)
            }
        }
        .frame(height: 132)
    }

    /** Creates a character selector with artwork and selection feedback. */
    private func characterButton(id: CircleProfile.ID, name: String, image: String?) -> some View {
        Button {
            settings.selectCharacter(id)
        } label: {
            VStack(spacing: 8) {
                Group {
                    if let image {
                        Image(image, bundle: DemoResources.bundle)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 64 * 1.3, alignment: .top)
                            .frame(width: 64, height: 64, alignment: .top)
                    } else {
                        Circle()
                            .fill(Color.secondary.opacity(0.15))
                            .frame(width: 64, height: 64)
                            .demoOverlay {
                                Image(systemName: "plus")
                                    .font(.title2)
                            }
                    }
                }
                .clipShape(Circle())
                .demoOverlay {
                    Circle().strokeBorder(
                        settings.selectedCharacterID == id ? Color.purple : Color.white,
                        lineWidth: settings.selectedCharacterID == id ? 3 : 1
                    )
                }
                Text(name)
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minWidth: 72, maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(settings.selectedCharacterID == id ? [.isSelected] : [])
    }

    /** Creates a feature toggle with a summary and optional help action. */
    private func featureRow(
        _ title: String,
        subtitle: String,
        isOn: Binding<Bool>,
        help feature: FeatureHelp? = nil
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(title)
                    if let feature {
                        Button {
                            help = feature
                        } label: {
                            Image(systemName: "questionmark.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("About \(title)")
                    }
                }
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .accessibilityHint(subtitle)
        }
    }

    /** Creates an accessible menu label for a selected configuration value. */
    private func menuRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundColor(.primary)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Text(value)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: 88, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
            }
            .foregroundColor(.demoIndigo)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }

    /** FeatureHelp lists the feature explanations available in settings. */
    private enum FeatureHelp: String, Identifiable {
        case deepThinking
        case voiceInterruption

        var id: String { rawValue }
        var title: String {
            self == .deepThinking ? "Deep thinking" : "Voice interruption"
        }
        var message: String {
            switch self {
            case .deepThinking:
                return "We recommend disabling deep thinking mode for Conversational AI. Toggling deep thinking mode will restart the conversation."
            case .voiceInterruption:
                return "Once enabled, users can interrupt the agent by voice. Switching the interruption mode will restart the conversation."
            }
        }
    }
}

/** CharacterConfigurationView edits one character's providers and prompts. */
private struct CharacterConfigurationView: View {
    @Binding var settings: AppSettings.CharacterConfiguration
    let options: CharacterConfigurationOptions

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    TTSSettingsView(selection: $settings.voiceType, options: options.tts)
                } label: {
                    SettingsValidationSelectionRow(title: "TTS", value: settings.voiceType.rawValue, isInvalid: !settings.voiceType.isValid)
                }
                if !settings.voiceType.isValid {
                    SettingsValidationMessage(message: "TTS requires a Voice, valid JSON objects, and finite optional audio settings.")
                }
                NavigationLink {
                    LLMSettingsView(
                        selection: $settings.llmModel,
                        options: options.llm
                    )
                } label: {
                    SettingsValidationSelectionRow(title: "LLM", value: settings.llmModel.rawValue, isInvalid: settings.llmValidationMessage != nil)
                }
                if let message = settings.llmValidationMessage {
                    SettingsValidationMessage(message: message)
                }
                NavigationLink {
                    ASRSettingsView(selection: $settings.asrModel, options: options.asr)
                } label: {
                    SettingsValidationSelectionRow(title: "ASR", value: settings.asrModel.rawValue, isInvalid: !settings.asrModel.isValid)
                }
                if let message = settings.asrModel.validationMessage {
                    SettingsValidationMessage(message: message)
                }
                NavigationLink {
                    AvatarRoleSettingsView(selection: $settings.avatarRole, options: options.avatar)
                } label: {
                    SettingsValidationSelectionRow(
                        title: "Avatar Role",
                        value: settings.avatarRole.displayName,
                        isInvalid: !settings.avatarRole.isValid
                    )
                }
                if !settings.avatarRole.isValid {
                    SettingsValidationMessage(message: "Avatar Role requires a provider and a Digital Avatar ID.")
                }
            }
            Section(header: Text("Prompt")) {
                TextEditor(text: $settings.prompt)
                    .frame(minHeight: 140)
                    .accessibilityLabel("Prompt")
            }
            Section(header: Text("Welcome speech")) {
                TextEditor(text: $settings.welcomeSpeech)
                    .frame(minHeight: 120)
                    .accessibilityLabel("Welcome speech")
            }
        }
        .demoScrollDismissesKeyboard()
        .navigationTitle("Character configuration")
        .navigationBarTitleDisplayMode(.inline)
    }
}
