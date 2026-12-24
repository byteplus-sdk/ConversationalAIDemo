// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import CryptoKit
import Foundation
import SwiftUI
import UIKit

/**
 ConfigurationTestReport encodes readable results and an authoritative archive.
 Imports accept the versioned archive or supported legacy text reports.
 */
enum ConfigurationTestReport {
    // MARK: - Constants

    /** the shared base filename used for bundled and exported reports */
    static let filename = "test_results"
    private static let archiveMarker = "\n--- Configuration Test Archive v1 ---\n"

    // MARK: - Report Encoding and Import

    /** Archive preserves stable result identities, dates, and fingerprints. */
    private struct Archive: Codable {
        let version: Int
        let records: [String: ConfigurationTestRecord]
    }

    /** ImportError describes a report that cannot be identified or restored. */
    struct ImportError: LocalizedError {
        /** the user-facing report failure */
        let message: String
        /** the failure message returned by LocalizedError */
        var errorDescription: String? { message }
    }

    /** Computes a stable digest without logging report contents. */
    static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /** Encodes readable current cases and an archive of all saved records. */
    static func encode(
        records: [String: ConfigurationTestRecord],
        cases: [ConfigurationTestCase],
        contexts: [ConfigurationTestContext]
    ) throws -> String {
        let rows = cases.compactMap { test -> String? in
            guard let record = records[test.id] else {
                return nil
            }
            return """
                \(heading(for: test, contexts: contexts))
                \(record.status.rawValue) - \(record.dateDescription)
                \(record.notes)
                \(record.configuration)
                """
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let archive = try encoder.encode(Archive(version: 1, records: records))
        return """
            Manual configuration test results
            Last explicitly recorded results. A configuration change requires retesting.
            Keep the archive below with this report; it is authoritative when importing.

            \(rows.joined(separator: "\n\n"))
            """
                + archiveMarker + String(decoding: archive, as: UTF8.self) + "\n"
    }

    /** Prefers the authoritative archive and otherwise imports legacy text. */
    static func decode(
        _ text: String,
        cases: [ConfigurationTestCase],
        contexts: [ConfigurationTestContext]
    ) throws -> [String: ConfigurationTestRecord] {
        let text = text.replacingOccurrences(of: "\r\n", with: "\n")
        // Archives preserve identities, dates, and fingerprints across locales.
        if let marker = text.range(of: archiveMarker, options: .backwards) {
            let archive = try JSONDecoder().decode(
                Archive.self,
                from: Data(text[marker.upperBound...].utf8)
            )
            guard archive.version == 1 else {
                throw ImportError(message: "Unsupported configuration test archive version.")
            }
            return archive.records
        }
        return try decodeLegacy(text, cases: cases, contexts: contexts)
    }

    /** Matches legacy headings and preserves retired results and date text. */
    private static func decodeLegacy(
        _ text: String,
        cases: [ConfigurationTestCase],
        contexts: [ConfigurationTestContext]
    ) throws -> [String: ConfigurationTestRecord] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        let headings = Dictionary(grouping: cases) { heading(for: $0, contexts: contexts) }
        let starts = lines.indices.filter {
            $0 + 1 < lines.count && lines[$0].contains(" / ") && statusLine(lines[$0 + 1]) != nil
        }
        guard !starts.isEmpty else {
            throw ImportError(message: "No configuration test results were found in this file.")
        }
        var records: [String: ConfigurationTestRecord] = [:]
        for (position, start) in starts.enumerated() {
            let heading = lines[start]
            let matches = headings[heading] ?? []
            let isRetiredCase =
                matches.isEmpty
                && [
                    " / TTS / Voices / Seed TTS 2.0 / Bonnie",
                    " / TTS / Voices / Seed TTS 2.0 / Sweety",
                    " / TTS / Voices / Seed TTS 2.0 / Enzo",
                    " / TTS / Voices / Seed TTS 2.0 / Martins",
                    " / TTS / Voices / Seed TTS 2.0 / Usseau",
                    " / TTS / Voices / Seed TTS 2.0 / Simone",
                ].contains(where: { heading.hasSuffix($0) })
            guard matches.count == 1 || isRetiredCase,
                let result = statusLine(lines[start + 1])
            else {
                throw ImportError(message: "Cannot identify report case: \(lines[start])")
            }
            let test = matches.first
            let end = position + 1 < starts.count ? starts[position + 1] : lines.count
            var parsed: (notes: String, configuration: String)?
            for index in (start + 2)..<end where lines[index] == "{" {
                let configuration = lines[index..<end].joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard let object = try? JSONSerialization.jsonObject(with: Data(configuration.utf8)),
                    let snapshot = object as? [String: Any],
                    snapshot["Selection"] is [String: Any]
                else {
                    continue
                }
                parsed = (
                    lines[(start + 2)..<index].joined(separator: "\n").trimmingCharacters(in: .newlines),
                    configuration
                )
                break
            }
            guard let parsed else {
                throw ImportError(message: "Missing or invalid configuration for \(test?.title ?? heading).")
            }
            // Preserve retired results without restoring them to the catalog.
            let id = test?.id ?? "retired/\(digest(heading))"
            records[id] = ConfigurationTestRecord(
                status: result.status,
                notes: parsed.notes,
                updatedAt: .distantPast,
                fingerprint: "",
                configuration: parsed.configuration,
                originalDateDescription: result.date
            )
        }
        return records
    }

    /** Parses a legacy result label while preserving its original date. */
    private static func statusLine(_ line: String) -> (status: ConfigurationTestStatus, date: String)? {
        guard let separator = line.range(of: " - ") else {
            return nil
        }
        let label = String(line[..<separator.lowerBound])
        guard
            let status = ConfigurationTestStatus.allCases.first(where: {
                label == $0.rawValue || label == "\($0.rawValue) (different from current configuration)"
            })
        else {
            return nil
        }
        return (status, String(line[separator.upperBound...]))
    }

    /** Builds the human-readable context, provider, and case heading. */
    private static func heading(
        for test: ConfigurationTestCase,
        contexts: [ConfigurationTestContext]
    ) -> String {
        let context = contexts.first { $0.id == test.contextID }?.name ?? test.contextID
        return "\(context) / \(test.section.rawValue) / \(test.provider) / \(test.title)"
    }
}

/** ConfigurationTestReportFile creates an isolated file for one share request. */
struct ConfigurationTestReportFile: Identifiable {
    /** the unique identity of this report share presentation */
    let id: UUID
    /** the cached text file supplied to the system share sheet */
    let url: URL

    /** Writes a new snapshot without replacing a file already being shared. */
    init(text: String) throws {
        let id = UUID()
        let cache = try FileManager.default.url(
            for: .cachesDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        // Separate snapshots keep later exports from changing an active share.
        let directory = cache.appendingPathComponent("ConfigurationTestReports", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(ConfigurationTestReport.filename + ".txt")
        try text.write(to: url, atomically: true, encoding: .utf8)
        self.id = id
        self.url = url
    }
}

/** ConfigurationTestReportShareSheet presents the system report-sharing UI. */
struct ConfigurationTestReportShareSheet: UIViewControllerRepresentable {
    /** the report snapshot shared by this presentation */
    let report: ConfigurationTestReportFile

    // MARK: - UIViewControllerRepresentable

    /** Creates the system share sheet for the report file. */
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [report.url], applicationActivities: nil)
    }

    /** Leaves the share sheet bound to its original report snapshot. */
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
