// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Combine
import Foundation

/**
 ConfigurationTestStore keeps manual results separate from editable settings.
 Unreadable saved records remain untouched until the user resets the checklist.
 */
@MainActor
final class ConfigurationTestStore: ObservableObject {
    // MARK: - Constants

    private static let storageKey = "diagnostics.configuration-tests.v1"
    private static let bundledReportKey = "diagnostics.configuration-tests.bundled-report.v1"

    // MARK: - Checklist State

    /** the available profile baselines in display order */
    let contexts = ConfigurationTestContext.all
    /** the manual cases generated from all available catalogs */
    let cases: [ConfigurationTestCase]
    /** the last recorded results keyed by stable case identity */
    @Published private(set) var records: [String: ConfigurationTestRecord] = [:]
    /** the session-only supporting settings for each catalog */
    @Published private(set) var baselines: [String: AppSettings] = [:]
    /** the session-only settings overriding individual cases */
    @Published private(set) var overrides: [String: AppSettings] = [:]
    /** the current settings digests used to detect stale results */
    @Published private(set) var fingerprints: [String: String] = [:]
    /** the user-facing failure from persistence or bundled report import */
    @Published private(set) var persistenceError: String?
    private let defaults: UserDefaults
    private var bundledReportDigest: String?
    private var canSave = true

    /** Restores saved results and imports a changed bundled report once. */
    init(defaults: UserDefaults = .standard, bundle: Bundle = .main) {
        self.defaults = defaults
        cases = ConfigurationTestContext.all.flatMap { ConfigurationTestCase.catalogue(for: $0) }
        if let data = defaults.data(forKey: Self.storageKey) {
            do {
                records = try JSONDecoder().decode([String: ConfigurationTestRecord].self, from: data)
            } catch {
                print("[ERROR] [ConfigurationTests] Could not decode saved results; preserving stored data.")
                canSave = false
                persistenceError = "Saved results could not be read. They have not been overwritten. Reset results to start a new checklist."
            }
        }
        restoreBundledReport(from: bundle)
        for context in contexts { refreshFingerprints(contextID: context.id) }
    }

    // MARK: - Configuration Selection

    /** Returns session baseline edits or the context's profile defaults. */
    func baseline(for context: ConfigurationTestContext) -> AppSettings {
        baselines[context.id] ?? context.settings
    }

    /** Resolves a case override or applies its option to the current baseline. */
    func settings(for test: ConfigurationTestCase) -> AppSettings {
        if let override = overrides[test.id] { return override }
        guard let context = contexts.first(where: { $0.id == test.contextID }) else {
            preconditionFailure("A configuration test must belong to a catalogue context.")
        }
        var settings = baseline(for: context)
        test.apply(&settings)
        return settings
    }

    /** Updates supporting settings and refreshes the catalog's fingerprints. */
    func updateBaseline(_ settings: AppSettings, for context: ConfigurationTestContext) {
        baselines[context.id] = settings
        refreshFingerprints(contextID: context.id)
    }

    /** Saves case edits while retaining the feature under test. */
    func updateSettings(_ settings: AppSettings, for test: ConfigurationTestCase) {
        if test.section == .baseline,
            let context = contexts.first(where: { $0.id == test.contextID })
        {
            updateBaseline(settings, for: context)
            return
        }
        var settings = settings
        // Supporting edits must not change the feature named by the case.
        if test.section == .features { test.apply(&settings) }
        overrides[test.id] = settings
        fingerprints[test.id] = ConfigurationTestSnapshot.fingerprint(settings)
    }

    /** Discards a case override and restores its current baseline selection. */
    func useBaseline(for test: ConfigurationTestCase) {
        overrides[test.id] = nil
        fingerprints[test.id] = ConfigurationTestSnapshot.fingerprint(settings(for: test))
    }

    // MARK: - Recorded Results

    /** Returns the last recorded status without inferring provider health. */
    func status(for test: ConfigurationTestCase) -> ConfigurationTestStatus {
        records[test.id]?.status ?? .untested
    }

    /** Checks whether the recorded result refers to different settings. */
    func hasChangedConfiguration(_ test: ConfigurationTestCase) -> Bool {
        guard let record = records[test.id] else {
            return false
        }
        return record.fingerprint != fingerprints[test.id]
    }

    /** Records an explicit result with the supplied configuration snapshot. */
    func save(
        _ status: ConfigurationTestStatus,
        notes: String,
        configuration: String,
        for test: ConfigurationTestCase
    ) {
        guard canSave else {
            return
        }
        records[test.id] = ConfigurationTestRecord(
            status: status,
            notes: notes,
            updatedAt: Date(),
            fingerprint: fingerprints[test.id] ?? "",
            configuration: configuration
        )
        persist()
    }

    /** Saves notes without attaching an old result to newly edited settings. */
    func updateNotes(_ notes: String, configuration: String, for test: ConfigurationTestCase) {
        guard canSave else {
            return
        }
        guard var record = records[test.id] else {
            save(.untested, notes: notes, configuration: configuration, for: test)
            return
        }
        // Editing a note must not attach an old pass/fail to a new configuration.
        record.notes = notes
        record.updatedAt = Date()
        record.originalDateDescription = nil
        records[test.id] = record
        persist()
    }

    /** Clears local results while retaining the bundled report import marker. */
    func resetResults() {
        records = [:]
        defaults.removeObject(forKey: Self.storageKey)
        // Keep the imported report digest so this reset survives relaunch.
        if let bundledReportDigest { defaults.set(bundledReportDigest, forKey: Self.bundledReportKey) }
        canSave = true
        persistenceError = nil
        print("[INFO] [ConfigurationTests] Recorded results reset.")
    }

    // MARK: - Report Import and Persistence

    /** Encodes recorded results for sharing without changing their status. */
    func exportReport() throws -> String {
        try ConfigurationTestReport.encode(records: records, cases: cases, contexts: contexts)
    }

    /** Merges an imported report and requires successful local persistence. */
    func importReport(_ text: String) throws {
        guard canSave else {
            throw ConfigurationTestReport.ImportError(
                message: persistenceError ?? "Reset unreadable local results before importing."
            )
        }
        let incoming = try ConfigurationTestReport.decode(text, cases: cases, contexts: contexts)
        merge(incoming)
        guard persist() else {
            throw ConfigurationTestReport.ImportError(message: persistenceError ?? "Could not save imported results.")
        }
        print("[INFO] [ConfigurationTests] Report import completed (\(incoming.count) records).")
    }

    /** Imports a changed bundled report without replaying an earlier reset. */
    private func restoreBundledReport(from bundle: Bundle) {
        guard let url = bundle.url(forResource: ConfigurationTestReport.filename, withExtension: "txt") else {
            print("[WARN] [ConfigurationTests] The bundled report is missing.")
            if canSave { persistenceError = "The bundled test report is missing. Local results are still available." }
            return
        }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let digest = ConfigurationTestReport.digest(text)
            bundledReportDigest = digest
            guard canSave, defaults.string(forKey: Self.bundledReportKey) != digest else {
                return
            }
            try importReport(text)
            defaults.set(digest, forKey: Self.bundledReportKey)
        } catch {
            print("[ERROR] [ConfigurationTests] Could not restore the bundled report.")
            if canSave { persistenceError = "Could not restore the bundled report: \(error.localizedDescription)" }
        }
    }

    /** Merges results by date and resolves missing legacy fingerprints. */
    private func merge(_ incoming: [String: ConfigurationTestRecord]) {
        for (id, imported) in incoming {
            if let local = records[id] {
                // Dated local edits take precedence over undated legacy results.
                if local.updatedAt > imported.updatedAt { continue }
                if local.updatedAt == imported.updatedAt, local.originalDateDescription == nil { continue }
            }
            var imported = imported
            if imported.fingerprint.isEmpty, let test = cases.first(where: { $0.id == id }) {
                let settings = settings(for: test)
                imported.fingerprint =
                    ConfigurationTestSnapshot.matches(imported.configuration, settings: settings)
                    ? ConfigurationTestSnapshot.fingerprint(settings)
                    : "report:\(ConfigurationTestReport.digest(imported.configuration))"
            }
            records[id] = imported
        }
    }

    /** Refreshes current settings digests for all cases in one catalog. */
    private func refreshFingerprints(contextID: String) {
        for test in cases where test.contextID == contextID {
            fingerprints[test.id] = ConfigurationTestSnapshot.fingerprint(settings(for: test))
        }
    }

    /** Saves records and reports encoding failures without logging content. */
    @discardableResult
    private func persist() -> Bool {
        do {
            defaults.set(try JSONEncoder().encode(records), forKey: Self.storageKey)
            persistenceError = nil
            return true
        } catch {
            print("[ERROR] [ConfigurationTests] Could not encode results for local storage.")
            persistenceError = "Could not save results: \(error.localizedDescription)"
            return false
        }
    }
}
