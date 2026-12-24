// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** A value snapshot keeps settings edits isolated until the user confirms them. */
struct SettingsDraft: Equatable {
    var cascade: AppSettings
    var endToEnd: AppSettings
    var mode: AppSettings.Mode

    init(cascade: AppSettings, endToEnd: AppSettings, mode: AppSettings.Mode, profileID: CircleProfile.ID) {
        self.cascade = cascade
        self.cascade.mode = .cascade
        if self.cascade.selectedCharacterID == nil { self.cascade.selectedCharacterID = profileID }
        self.endToEnd = endToEnd
        self.endToEnd.mode = .endToEnd
        self.endToEnd.selectedCharacterID = .endToEnd
        self.mode = mode
    }

    var activeSettings: AppSettings { mode == .cascade ? cascade : endToEnd }

    func hasChanges(comparedTo original: SettingsDraft) -> Bool {
        var candidate = self
        // Browsing another language tab is navigation, not a profile or settings edit.
        candidate.cascade.characterLanguage = original.cascade.characterLanguage
        return candidate != original
    }
}

/** SettingsView edits a private draft and commits only through Confirm. */
struct SettingsView: View {
    @Environment(\.presentationMode) private var presentationMode
    private let profileName: String?
    @Binding private var cascadeSettings: AppSettings
    @Binding private var endToEndSettings: AppSettings
    @Binding private var mode: AppSettings.Mode
    private let trialSecondsRemaining: Int
    private let onConfirm: (() -> Void)?
    @State private var draft: SettingsDraft
    @State private var initialDraft: SettingsDraft
    @State private var hasInvalidDraft = false
    @State private var hasUnsavedNestedDraft = false
    @State private var showsDiscardConfirmation = false
    @State private var hasConfirmed = false

    private var canConfirm: Bool { draft.activeSettings.isValid && !hasInvalidDraft }

    private var hasUnsavedChanges: Bool {
        !hasConfirmed
            && (draft.hasChanges(comparedTo: initialDraft) || hasInvalidDraft || hasUnsavedNestedDraft)
    }

    private var navigationTitle: String {
        if draft.mode == .endToEnd {
            return "\(CircleProfile.endToEnd.name) Settings"
        }
        let name = draft.cascade.selectedCharacterID.flatMap { CircleProfile.character(withID: $0)?.name } ?? profileName
        return name.map { "\($0) Settings" } ?? "Settings"
    }

    /** Takes one snapshot for the entire sheet, including nested editors and both modes. */
    init(
        cascadeSettings: Binding<AppSettings>,
        endToEndSettings: Binding<AppSettings>,
        mode: Binding<AppSettings.Mode>,
        profileName: String? = nil,
        profileID: CircleProfile.ID = CircleProfile.aiAssistant.id,
        trialSecondsRemaining: Int = VoiceCallController.callDuration,
        onConfirm: (() -> Void)? = nil
    ) {
        self.profileName = profileName
        self.trialSecondsRemaining = trialSecondsRemaining
        self.onConfirm = onConfirm
        _cascadeSettings = cascadeSettings
        _endToEndSettings = endToEndSettings
        _mode = mode
        let snapshot = SettingsDraft(
            cascade: cascadeSettings.wrappedValue,
            endToEnd: endToEndSettings.wrappedValue,
            mode: mode.wrappedValue,
            profileID: profileID
        )
        _draft = State(initialValue: snapshot)
        _initialDraft = State(initialValue: snapshot)
    }

    /** the mode selector, configuration sections, and validation feedback */
    var body: some View {
        DemoNavigationView {
            Form {
                Section {
                    Picker("Current mode", selection: $draft.mode) {
                        ForEach(AppSettings.Mode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                    .disabled(!canConfirm)
                }
                if let message = draft.activeSettings.validationMessage {
                    Section {
                        SettingsValidationMessage(message: "\(message) Resolve the marked settings before confirming.")
                    }
                }

                switch draft.mode {
                case .cascade:
                    CascadeSettingsView(settings: $draft.cascade)
                case .endToEnd:
                    EndToEndSettingsView(settings: $draft.endToEnd)
                }
            }
            .demoScrollDismissesKeyboard()
            .demoSafeAreaInset(edge: .bottom, spacing: 0) {
                trialBanner
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: requestDismissal) {
                        Image(systemName: "chevron.left")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Close settings")
                    .accessibilityHint("Close without applying unconfirmed settings.")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Confirm", action: confirm)
                        .disabled(!canConfirm || hasConfirmed)
                }
            }
        }
        .environment(\.invalidSettingsDraft, $hasInvalidDraft)
        .environment(\.unsavedSettingsDraft, $hasUnsavedNestedDraft)
        .demoInteractiveDismissDisabled(hasUnsavedChanges, onAttempt: requestDismissal)
        .alert(isPresented: $showsDiscardConfirmation) {
            Alert(
                title: Text("Discard changes?"),
                message: Text("Your settings have not been confirmed. Closing will discard all changes."),
                primaryButton: .destructive(Text("Discard Changes")) { presentationMode.wrappedValue.dismiss() },
                secondaryButton: .cancel(Text("Keep Editing"))
            )
        }
        .foregroundColor(.primary)
        .demoTint(.demoIndigo)
    }

    private func requestDismissal() {
        if hasUnsavedChanges {
            showsDiscardConfirmation = true
        } else {
            presentationMode.wrappedValue.dismiss()
        }
    }

    private func confirm() {
        guard canConfirm, !hasConfirmed else { return }
        hasConfirmed = true
        cascadeSettings = draft.cascade
        endToEndSettings = draft.endToEnd
        mode = draft.mode
        onConfirm?()
        presentationMode.wrappedValue.dismiss()
    }

    private var trialBanner: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Free trial duration")
                    .font(.subheadline)
                    .foregroundColor(Color.white.opacity(0.8))
                Text(String(format: "%02d:%02d", max(0, trialSecondsRemaining) / 60, max(0, trialSecondsRemaining) % 60))
                    .font(.system(.title2, design: .monospaced).bold())
                    .foregroundColor(.white)
                    .accessibilityLabel("Trial time remaining")
                    .accessibilityValue("\(max(0, trialSecondsRemaining)) seconds")
            }

            Spacer(minLength: 0)

            if let documentationURL = URL(string: "https://docs.byteplus.com/en/docs/byteplus-rtc/docs-1310537") {
                Link(destination: documentationURL) {
                    Text("Learn more")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .demoBackground {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0x16 / 255.0, green: 0x64 / 255.0, blue: 0xFF / 255.0),
                                            Color(red: 0x80 / 255.0, green: 0x40 / 255.0, blue: 0xFF / 255.0),
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .demoBackground(alignment: .center) {
            Color(white: 0.0).ignoresSafeArea(edges: .bottom)
        }
    }

}

#if DEBUG
private struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView(
            cascadeSettings: .constant(AppSettings()),
            endToEndSettings: .constant(CircleProfile.endToEnd.defaultSettings),
            mode: .constant(.cascade)
        )
    }
}
#endif
