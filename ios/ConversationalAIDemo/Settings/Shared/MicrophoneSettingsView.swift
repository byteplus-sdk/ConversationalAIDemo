// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import UIKit

/** MicrophoneSettingsView discovers inputs and edits a preference without routing audio. */
@MainActor
struct MicrophoneSettingsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    /** the preferred recording input for the current or next call */
    @Binding var selection: AppSettings.Microphone
    @ObservedObject private var devices = MicrophoneDeviceManager.shared
    @State private var owner = UUID()
    @State private var refreshID = UUID()

    private var selectedDeviceUnavailable: Bool {
        selection.portUID != nil && !devices.microphones.contains(where: { $0.id == selection.id })
    }

    /** the input choices, permission guidance, and discovery feedback */
    var body: some View {
        List {
            Section {
                microphoneRow(.automatic)
                ForEach(devices.microphones) { microphone in
                    microphoneRow(microphone)
                }
            } header: {
                Text("Available microphones")
            } footer: {
                Text(
                    """
                    Only inputs currently available to iOS are listed. Connect Bluetooth microphones in iOS Settings first. Choosing a headset microphone \
                    may also route playback to that headset.
                    """
                )
            }
            .disabled(devices.isDiscovering || devices.permissionDenied)

            if selectedDeviceUnavailable && !devices.isDiscovering {
                Section(header: Text("Selected device unavailable")) {
                    Label(selection.name, systemImage: "mic.slash")
                    Text("Reconnect this microphone or select another input before starting a call.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            if devices.isDiscovering {
                ProgressView("Finding microphones...")
            }
            if devices.isSelectingInput {
                ProgressView("Switching microphone...")
            }
            Section {
                DemoLabeledContent("Current input", value: devices.currentInputName ?? "No active input")
            } footer: {
                Text(
                    """
                    Current input is the microphone reported by iOS. The checkmark is your preference, which applies after you confirm settings or \
                    when the next call starts. This page does not start recording.
                    """
                )
            }
            if devices.permissionDenied {
                Section {
                    Text("Microphone access is disabled. Allow it in iOS Settings to discover and use inputs.")
                    Button("Open iOS Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            if let error = devices.discoveryError {
                Text(error)
                    .foregroundColor(.red)
                    .accessibilityLabel("Microphone error: \(error)")
            }
        }
        .navigationTitle("Microphone")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    refreshID = UUID()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(devices.isDiscovering)
            }
        }
        .demoTask(id: "\(refreshID)-\(scenePhase)") {
            guard scenePhase == .active else {
                devices.endDiscovery(owner: owner)
                return
            }
            await devices.beginDiscovery(owner: owner)
            await devices.observeCurrentInput(owner: owner)
        }
        .onDisappear { devices.endDiscovery(owner: owner) }
    }

    /** Updates only the enclosing settings draft; Confirm applies the preference. */
    private func microphoneRow(_ microphone: AppSettings.Microphone) -> some View {
        Button {
            selection = microphone
        } label: {
            HStack {
                Text(microphone.name)
                    .foregroundColor(.primary)
                Spacer()
                if devices.currentInput?.id == microphone.id {
                    Text("In use")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if selection.id == microphone.id {
                    Image(systemName: "checkmark")
                        .foregroundColor(.demoIndigo)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selection.id == microphone.id ? [.isSelected] : [])
    }
}
