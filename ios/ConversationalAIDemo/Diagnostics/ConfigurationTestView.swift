// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import UniformTypeIdentifiers

/** ConfigurationTestView presents the manual checklist and report actions. */
struct ConfigurationTestView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store = ConfigurationTestStore()
    /** the shared controller used for explicitly requested manual calls */
    let controller: VoiceCallController
    @State private var contextID = "standard"
    @State private var statusFilter: ConfigurationTestStatus?
    @State private var search = ""
    @State private var path: [String] = []
    @State private var showsResetConfirmation = false
    @State private var showsReportImporter = false
    @State private var sharedReport: ConfigurationTestReportFile?
    @State private var reportError: String?

    private var visibleCases: [ConfigurationTestCase] {
        store.cases.filter { test in
            (contextID.isEmpty || test.contextID == contextID)
                && (statusFilter == nil || store.status(for: test) == statusFilter)
                && (search.isEmpty
                    || "\(test.title) \(test.provider) \(test.section.rawValue)"
                        .localizedCaseInsensitiveContains(search))
        }
    }

    /** the filtered checklist, baseline navigation, and report controls */
    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    let passed = store.cases.filter { store.status(for: $0) == .passed }.count
                    let failed = store.cases.filter { store.status(for: $0) == .failed }.count
                    Text("Recorded: \(passed) passed  /  \(failed) failed  /  \(store.cases.count - passed - failed) untested")
                        .font(.headline)
                    ProgressView(value: Double(passed + failed), total: Double(max(store.cases.count, 1)))
                    Text(
                        """
                        One option at a time, not every combination. Standard covers the shared catalogue; profile defaults and language-specific cases are \
                        separate. Validate your baseline before testing alternatives.
                        """
                    )
                    .font(.footnote)
                    Text(
                        """
                        Recorded results survive rebuilds. Changed configurations keep their last result with a retest warning. Baseline and case edits are \
                        session-only; the saved test snapshot is retained.
                        """
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    Text(
                        """
                        Use Share results file in the menu to AirDrop test_results.txt. Including the updated report in the project restores its \
                        results on launch after the next build.
                        """
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    NavigationLink("Edit baselines") {
                        baselineList
                    }
                    if let error = store.persistenceError {
                        Text(error).foregroundStyle(.red)
                    }
                } header: {
                    Text("Manual Configuration Tests")
                }

                Section {
                    Picker("Catalogue", selection: $contextID) {
                        Text("All catalogues").tag("")
                        ForEach(store.contexts) { Text($0.name).tag($0.id) }
                    }
                    Picker("Result", selection: $statusFilter) {
                        Text("All results").tag(Optional<ConfigurationTestStatus>.none)
                        ForEach(ConfigurationTestStatus.allCases) {
                            Text($0.rawValue).tag(Optional($0))
                        }
                    }
                    Text("\(visibleCases.count) matching cases")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(ConfigurationTestCase.Section.allCases) { section in
                    let tests = visibleCases.filter { $0.section == section }
                    if !tests.isEmpty {
                        Section(section.rawValue) {
                            ForEach(tests) { test in
                                NavigationLink(value: test.id) {
                                    testRow(test)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button("Failed") { record(.failed, for: test) }
                                        .tint(.red)
                                    Button("Passed") { record(.passed, for: test) }
                                        .tint(.green)
                                }
                            }
                        }
                    }
                }
                if visibleCases.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .navigationTitle("Config Checklist")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Provider, model, voice, or feature")
            .navigationDestination(for: String.self) { id in
                if let test = store.cases.first(where: { $0.id == id }) {
                    ConfigurationTestDetailView(store: store, controller: controller, test: test)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Share results file", systemImage: "square.and.arrow.up") {
                            do {
                                sharedReport = try ConfigurationTestReportFile(text: store.exportReport())
                            } catch {
                                print("[ERROR] [ConfigurationTests] Could not prepare the report for sharing.")
                                reportError = error.localizedDescription
                            }
                        }
                        Button("Import results file") { showsReportImporter = true }
                        Button("Reset all results", role: .destructive) { showsResetConfirmation = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Checklist actions")
                }
            }
            .confirmationDialog("Delete all recorded results and notes?", isPresented: $showsResetConfirmation) {
                Button("Reset all results", role: .destructive) { store.resetResults() }
            } message: {
                Text(
                    """
                    This clears results on this device, not the report in the project. A newly updated bundled report or a manual import can restore \
                    results again.
                    """
                )
            }
            .sheet(item: $sharedReport) { report in
                ConfigurationTestReportShareSheet(report: report)
            }
            .fileImporter(isPresented: $showsReportImporter, allowedContentTypes: [.plainText]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    try store.importReport(String(contentsOf: url, encoding: .utf8))
                } catch {
                    print("[WARN] [ConfigurationTests] Report import did not complete.")
                    reportError = error.localizedDescription
                }
            }
            .alert(
                "Report File Error",
                isPresented: Binding(
                    get: { reportError != nil },
                    set: { if !$0 { reportError = nil } }
                )
            ) {
                Button("OK", role: .cancel) { reportError = nil }
            } message: {
                Text(reportError ?? "")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var baselineList: some View {
        List {
            Section {
                Text(
                    """
                    Baselines start with each catalogue's profile defaults. Choose a working LLM, ASR, and voice before testing individual options. \
                    Existing case-specific edits stay independent of later baseline changes.
                    """
                )
                .font(.footnote)
                ForEach(store.contexts) { context in
                    NavigationLink(context.name) {
                        ConfigurationTestSettingsView(
                            settings: Binding(
                                get: { store.baseline(for: context) },
                                set: { store.updateBaseline($0, for: context) }
                            ),
                            options: context.profile.configurationOptions,
                            title: "\(context.name) Baseline"
                        )
                    }
                }
            }
        }
        .navigationTitle("Test Baselines")
        .navigationBarTitleDisplayMode(.inline)
    }

    /** Creates a case row with its recorded status and retest warning. */
    private func testRow(_ test: ConfigurationTestCase) -> some View {
        let status = store.status(for: test)
        return HStack(spacing: 12) {
            Image(systemName: status.symbol)
                .foregroundStyle(status.color)
                .accessibilityLabel(status.rawValue)
            VStack(alignment: .leading, spacing: 4) {
                Text(test.title)
                    .foregroundStyle(.primary)
                Text(test.provider)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if contextID.isEmpty {
                    Text(store.contexts.first { $0.id == test.contextID }?.name ?? test.contextID)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if store.hasChangedConfiguration(test) {
                    Text("Configuration changed; retest needed")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    /** Records a manual result against the case's current configuration. */
    private func record(_ status: ConfigurationTestStatus, for test: ConfigurationTestCase) {
        store.save(
            status,
            notes: store.records[test.id]?.notes ?? "",
            configuration: ConfigurationTestSnapshot.configuration(store.settings(for: test)),
            for: test
        )
    }
}

/**
 ConfigurationTestDetailView presents one manual case and its saved evidence.
 Calls use isolated settings; results change only through explicit user actions.
 */
private struct ConfigurationTestDetailView: View {
    @ObservedObject var store: ConfigurationTestStore
    let controller: VoiceCallController
    let test: ConfigurationTestCase
    @State private var configuration = ""
    @State private var callRequest: VoiceCallRequest?
    @State private var lastCallSummary: String?

    private var settings: AppSettings { store.settings(for: test) }
    private var ttsLocale: String? {
        let resolved = VoiceAgentConfigurationResolver().resolvedConfiguration(for: settings)
        let parameters = resolved.ttsConfiguration?["ProviderParams"] as? [String: Any]
        return parameters?["Language"] as? String
    }

    private var profile: CircleProfile {
        if let profile = test.profile { return profile }
        guard let context = store.contexts.first(where: { $0.id == test.contextID }) else {
            preconditionFailure("A configuration test must belong to a catalogue context.")
        }
        return context.profile
    }

    private var setupWarning: String? {
        if let message = settings.validationMessage {
            return message
        }
        guard test.section == .features else {
            return nil
        }
        if test.id.hasSuffix("/mic-device"), settings.microphone.portUID == nil {
            return "Select a connected microphone by name in this case's settings."
        }
        let supportsTools = settings.supportsTools
        if test.id.contains("/thinking-"), settings.llmModel.category != .modelArk {
            return "Select a ModelArk model to exercise deep thinking. This setting has no effect on the current model."
        }
        if test.id.contains("/search-") || test.id.hasSuffix("/mcp") {
            if !supportsTools { return "Select a ModelArk or Custom LLM to exercise tools." }
            if test.id.hasSuffix("/mcp"),
                settings.mcpItems.isEmpty
            {
                return "Add a real public HTTPS/SSE MCP service before testing this case."
            }
        }
        if test.id.contains("/vision-"), !test.id.hasSuffix("/vision-off"),
            settings.webSearch && supportsTools
        {
            return "Web search currently disables vision. Turn it off before testing video understanding."
        }
        return nil
    }

    /** the case instructions, call controls, result editor, and snapshots */
    var body: some View {
        List {
            Section("What to Test") {
                Text(test.provider).font(.headline)
                Text(test.instructions)
                Text(
                    """
                    Confirm at least two conversational turns. HTTP success, agent joining, or a greeting alone is not a pass. Note partial failures and \
                    relevant console errors.
                    """
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            Section("Configuration to Call") {
                LabeledContent("Profile", value: profile.name)
                LabeledContent("Mode", value: settings.mode.rawValue)
                LabeledContent("Voice", value: "\(settings.voiceType.category.rawValue) / \(settings.voiceType.rawValue)")
                if settings.mode == .cascade {
                    LabeledContent("LLM", value: settings.llmModel.rawValue)
                    LabeledContent("ASR", value: settings.asrModel.rawValue)
                    LabeledContent("Recognition locale (ASR input)", value: settings.asrLanguage)
                    if let ttsLocale {
                        LabeledContent("Speech locale (TTS output)", value: ttsLocale)
                        Text("The voice's speech locale is separate from recognition. Changing the voice does not change the input language.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("OpenAI Realtime uses one integrated provider. No separate LLM model or ASR selection is exposed.")
                        .font(.footnote)
                }
                LabeledContent("Avatar", value: settings.avatarRole.displayName)
                if test.section != .profiles {
                    NavigationLink(test.section == .baseline ? "Edit catalogue baseline" : "Edit test configuration") {
                        ConfigurationTestSettingsView(
                            settings: Binding(
                                get: { settings },
                                set: { store.updateSettings($0, for: test) }
                            ),
                            options: test.editorOptions(for: settings),
                            title: "Test Configuration"
                        )
                    }
                    if store.overrides[test.id] != nil {
                        Button("Use baseline again") { store.useBaseline(for: test) }
                    }
                } else {
                    Text("Profile-default cases intentionally ignore baseline edits.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let setupWarning {
                    Text(setupWarning)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                Button {
                    configuration = ConfigurationTestSnapshot.configuration(settings)
                    callRequest = VoiceCallRequest(profile: profile, settings: settings)
                } label: {
                    Label("Start test call", systemImage: "phone.fill")
                }
                .disabled(!settings.isValid)
                Text("Starts a real call using the existing backend and normal permission prompts. Calls consume the available trial/provider quota.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let lastCallSummary {
                    Text(lastCallSummary)
                        .font(.footnote)
                        .textSelection(.enabled)
                }
            }
            Section("Recorded Result") {
                if store.hasChangedConfiguration(test) {
                    Text("This is the last recorded result, not verification of the current configuration. Retest before marking a new result.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                HStack {
                    ForEach(ConfigurationTestStatus.allCases) { status in
                        Button {
                            save(status, notes: currentNotes)
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: status.symbol)
                                Text(status.rawValue).font(.caption)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(status.color)
                            .background(
                                store.status(for: test) == status ? status.color.opacity(0.15) : .clear,
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Mark \(status.rawValue)")
                    }
                }
                TextEditor(
                    text: Binding(
                        get: { currentNotes },
                        set: { store.updateNotes($0, configuration: configuration, for: test) }
                    )
                )
                .frame(minHeight: 110)
                .accessibilityLabel("Test notes and errors")
                Text(
                    """
                    Notes save automatically. Include language spoken, observed behavior, errors, and any runtime toggles. Leave untested with a note if \
                    another component blocks the test.
                    """
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                if let record = store.records[test.id] {
                    Text("Last saved: \(record.dateDescription)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let error = store.persistenceError {
                    Text(error).foregroundStyle(.red)
                }
            }
            if store.hasChangedConfiguration(test), let previous = store.records[test.id] {
                Section("Recorded Configuration") {
                    Text("\(previous.status.rawValue) on \(previous.dateDescription)")
                    Text("The recorded result applies to this saved configuration. Editing notes does not change which configuration was tested.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    DisclosureGroup("Saved configuration") {
                        configurationText(previous.configuration)
                    }
                }
            }
            Section("Resolved Configuration") {
                Text(
                    """
                    Local selection and request configuration before backend credential injection. Session IDs and RTC tokens are omitted; \
                    credential/header fields are redacted. Review notes and configuration before sharing. A validation error is not a provider health \
                    result.
                    """
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                DisclosureGroup("Show configuration JSON") {
                    configurationText(configuration)
                }
            }
        }
        .navigationTitle(test.title)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .onAppear { configuration = ConfigurationTestSnapshot.configuration(settings) }
        .onChange(of: store.fingerprints[test.id]) { _, _ in
            configuration = ConfigurationTestSnapshot.configuration(settings)
            lastCallSummary = nil
        }
        .fullScreenCover(
            item: $callRequest,
            onDismiss: {
                lastCallSummary =
                    "Last call: \(String(describing: controller.phase)). "
                    + (controller.failureMessage ?? "Check the console for any nonterminal provider errors.")
            }
        ) { request in
            VoiceCallView(controller: controller, request: request)
        }
    }

    private var currentNotes: String {
        store.records[test.id]?.notes ?? ""
    }

    /** Saves the explicit result with a snapshot of the current settings. */
    private func save(_ status: ConfigurationTestStatus, notes: String) {
        if configuration.isEmpty {
            configuration = ConfigurationTestSnapshot.configuration(settings)
        }
        store.save(status, notes: notes, configuration: configuration, for: test)
    }

    /** Presents selectable configuration text without emitting it to logs. */
    private func configurationText(_ text: String) -> some View {
        Text(text)
            .font(.system(.caption, design: .monospaced))
            .textSelection(.enabled)
    }
}

/** Adds the presentation color used by manual result controls. */
private extension ConfigurationTestStatus {
    /** the semantic color associated with the recorded result */
    var color: Color {
        switch self {
        case .untested: return .secondary
        case .passed: return .green
        case .failed: return .red
        }
    }
}
