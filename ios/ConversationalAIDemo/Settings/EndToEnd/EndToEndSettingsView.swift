// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** EndToEndSettingsView edits realtime voice, prompts, and audio settings. */
struct EndToEndSettingsView: View {
    /** the end-to-end settings edited by these form sections */
    @Binding var settings: AppSettings

    private var isVoiceValid: Bool {
        settings.voiceType.realtimeValidationMessage == nil
    }

    /** the realtime provider, prompt, feature, and general settings sections */
    var body: some View {
        Group {
            Section {
                NavigationLink {
                    VoiceTypeSettingsView(
                        selection: $settings.voiceType,
                        options: CircleProfile.endToEnd.configurationOptions.tts
                    )
                } label: {
                    selectionRow("VoiceType", value: settings.voiceType.rawValue, isInvalid: !isVoiceValid)
                }

                NavigationLink {
                    AvatarRoleSettingsView(
                        selection: $settings.avatarRole,
                        options: CircleProfile.endToEnd.configurationOptions.avatar
                    )
                } label: {
                    selectionRow(
                        "Avatar Role",
                        value: settings.avatarRole.displayName,
                        isInvalid: !settings.avatarRole.isValid
                    )
                }

                if let message = settings.voiceType.realtimeValidationMessage {
                    SettingsValidationMessage(message: message)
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

            Section(header: Text("AI Features")) {
                HStack {
                    VStack(alignment: .leading) {
                        HStack(spacing: 0) {
                            Text("AI noise reduction")
                                .padding(.trailing)
                        }

                        Text("Reduce background noise")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Toggle("AI noise reduction", isOn: $settings.noiseReduction)
                        .labelsHidden()
                        .accessibilityHint("Reduce background noise")
                }

            }

            Section(header: Text("General")) {
                Toggle("Subtitles", isOn: $settings.subtitlesEnabled)
                    .disabled(!settings.supportsSubtitles)

                NavigationLink {
                    MicrophoneSettingsView(selection: $settings.microphone)
                } label: {
                    DemoLabeledContent("Microphone settings", value: settings.microphone.name)
                }
            }
        }
    }

    /** Creates an accessible menu label for a selected realtime value. */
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

    /** Creates a selection row with optional validation feedback. */
    private func selectionRow(_ title: String, value: String, isInvalid: Bool = false) -> some View {
        HStack {
            SettingsValidationLabel(title: title, isInvalid: isInvalid)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}
