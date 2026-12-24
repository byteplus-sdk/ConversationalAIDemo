// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import AVFoundation
import Combine
import UIKit

/**
 MicrophoneDeviceManager discovers inputs and routes the selected microphone.
 Discovery owns a temporary audio session; RTC owns call-session activation.
 */
@MainActor
final class MicrophoneDeviceManager: ObservableObject {
    // MARK: - Constants

    /** the shared microphone discovery and routing manager */
    static let shared = MicrophoneDeviceManager()

    // MARK: - Device and Session State

    /** the currently available recording inputs */
    @Published private(set) var microphones: [AppSettings.Microphone] = []
    /** the input port reported by the live audio route, not the saved preference */
    @Published private(set) var currentInput: AppSettings.Microphone?
    /** the display name of the active recording input */
    var currentInputName: String? { currentInput?.name }
    /** whether recording permission was denied during discovery */
    @Published private(set) var permissionDenied = false
    /** whether a microphone discovery request is in progress */
    @Published private(set) var isDiscovering = false
    /** whether a confirmed preference is waiting for the active route to change */
    @Published private(set) var isSelectingInput = false
    /** the user-facing failure from the latest discovery request */
    @Published private(set) var discoveryError: String?

    /** SessionConfiguration preserves the audio session before discovery. */
    private struct SessionConfiguration {
        let category: AVAudioSession.Category
        let mode: AVAudioSession.Mode
        let options: AVAudioSession.CategoryOptions
    }

    /** InputReadinessWaiter ties route notifications to one pending call. */
    private struct InputReadinessWaiter {
        let id: UUID
        let continuation: AsyncStream<Void>.Continuation
    }

    private let session = AVAudioSession.sharedInstance()
    private var observers: [NSObjectProtocol] = []
    private var inputAvailabilityObserver: NSKeyValueObservation?
    private var inputReadinessWaiter: InputReadinessWaiter?
    private var discoveryOwner: UUID?
    private var discoveryGeneration = UUID()
    private var previousConfiguration: SessionConfiguration?
    private var discoverySessionActive = false
    private var callID: String?
    private var callMicrophone: AppSettings.Microphone = .automatic
    private var callRoutingEnabled = false
    private var onCallNotice: ((String?) -> Void)?
    private var isInterrupted = false

    /** Observes audio routes, interruptions, and app activation. */
    private init() {
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: session,
                queue: .main
            ) { [weak self] notification in
                let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                Task { @MainActor [weak self] in
                    guard let self else {
                        return
                    }
                    self.refreshDevices()
                    self.inputReadinessWaiter?.continuation.yield(())
                    switch reason.flatMap(AVAudioSession.RouteChangeReason.init(rawValue:)) {
                    case .newDeviceAvailable, .oldDeviceUnavailable, .categoryChange, .wakeFromSleep:
                        self.reconcileCallInput()
                    default:
                        // Preference changes emit route events; avoid routing
                        // in a loop.
                        self.publishCallNotice()
                    }
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: session,
                queue: .main
            ) { [weak self] notification in
                let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                Task { @MainActor [weak self] in
                    guard let self else {
                        return
                    }
                    self.isInterrupted = type == AVAudioSession.InterruptionType.began.rawValue
                    self.refreshDevices()
                    self.inputReadinessWaiter?.continuation.yield(())
                    // RTC owns interruption recovery and session activation during calls.
                    if !self.isInterrupted { self.reconcileCallInput() }
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: AVAudioSession.mediaServicesWereResetNotification,
                object: session,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else {
                        return
                    }
                    self.isInterrupted = false
                    self.refreshDevices()
                    self.inputReadinessWaiter?.continuation.yield(())
                    if self.discoveryOwner != nil {
                        self.discoveryError = "Audio services restarted. Tap Refresh to reload microphone devices."
                    }
                    self.reconcileCallInput()
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshDevices()
                    self?.inputReadinessWaiter?.continuation.yield(())
                    self?.reconcileCallInput()
                }
            }
        )
        // Input availability can change independently of the selected route.
        inputAvailabilityObserver = session.observe(\.isInputAvailable, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.refreshDevices()
                self?.inputReadinessWaiter?.continuation.yield(())
                self?.reconcileCallInput()
            }
        }
    }

    // MARK: - Settings Discovery

    /**
     Discovers recording inputs for the current settings owner.
     The generation rejects permission results after dismissal or replacement.
     */
    func beginDiscovery(owner: UUID) async {
        if let previousOwner = discoveryOwner { endDiscovery(owner: previousOwner) }
        discoveryOwner = owner
        let generation = UUID()
        discoveryGeneration = generation
        discoveryError = nil
        if callID != nil {
            // RTC already owns the audio session; inspect it without reactivating it.
            permissionDenied = false
            isDiscovering = false
            refreshDevices()
            return
        }
        isDiscovering = true
        let granted = await MicrophonePermission.request()
        guard !Task.isCancelled, discoveryOwner == owner, discoveryGeneration == generation else {
            return
        }
        permissionDenied = !granted
        guard granted else {
            microphones = []
            currentInput = nil
            isDiscovering = false
            return
        }
        previousConfiguration = SessionConfiguration(
            category: session.category,
            mode: session.mode,
            options: session.categoryOptions
        )
        do {
            // Discovery needs an active input session but starts no recording.
            try session.setCategory(
                .playAndRecord,
                mode: .voiceChat,
                options: [.allowBluetooth, .defaultToSpeaker]
            )
            try session.setActive(true)
            discoverySessionActive = true
            refreshDevices()
        } catch {
            discoveryError = "Could not load microphones. \(error.localizedDescription)"
            releaseDiscoverySession()
        }
        isDiscovering = false
    }

    /** Keeps the visible route current without changing the audio session. */
    func observeCurrentInput(owner: UUID) async {
        let generation = discoveryGeneration
        while !Task.isCancelled, discoveryOwner == owner, discoveryGeneration == generation,
            !permissionDenied, callID != nil || discoverySessionActive
        {
            // Keep the displayed port fresh even without another route notification.
            refreshDevices()
            do {
                try await Task.sleep(nanoseconds: 250_000_000)
            } catch {
                return
            }
        }
    }

    /** Applies a confirmed preference and waits for iOS to activate that input. */
    func selectForCall(_ microphone: AppSettings.Microphone, id: String) async throws {
        try Task.checkCancellation()
        guard callID == id, callRoutingEnabled, !isSelectingInput
        else {
            throw CallError(message: "The call microphone is not ready. Please try again.")
        }
        let previousMicrophone = callMicrophone
        callMicrophone = microphone
        discoveryError = nil
        isSelectingInput = true
        onCallNotice?("Switching microphone to \(microphone.name)...")
        defer {
            isSelectingInput = false
            refreshDevices()
            publishCallNotice()
        }
        do {
            try await applyForCall(id: id)
        } catch {
            if callID == id, callRoutingEnabled {
                callMicrophone = previousMicrophone
                do {
                    try setPreferredMicrophone(previousMicrophone, force: true)
                } catch {
                    print("[WARN] [Microphone] Could not restore the previous input (code: \((error as NSError).code)).")
                }
                if !(error is CancellationError) { discoveryError = error.localizedDescription }
            }
            throw error
        }
    }

    /** Ends the owner's discovery and restores the previous audio session. */
    func endDiscovery(owner: UUID) {
        guard discoveryOwner == owner else {
            return
        }
        discoveryOwner = nil
        discoveryGeneration = UUID()
        isDiscovering = false
        releaseDiscoverySession()
        refreshDevices()
    }

    // MARK: - Call Routing

    /** Reserves microphone routing and feedback for one RTC call. */
    func reserveForCall(
        id: String,
        microphone: AppSettings.Microphone,
        onNotice: @escaping (String?) -> Void
    ) throws {
        guard callID == nil else {
            throw CallError(message: "Another call is already using the microphone.")
        }
        if let owner = discoveryOwner { endDiscovery(owner: owner) }
        callID = id
        callMicrophone = microphone
        callRoutingEnabled = false
        onCallNotice = onNotice
        onNotice(nil)
    }

    /** Confirms the requested input after RTC activates its audio session. */
    func applyForCall(id: String) async throws {
        try Task.checkCancellation()
        guard callID == id else {
            throw CancellationError()
        }
        guard inputReadinessWaiter == nil else {
            throw CallError(message: "Microphone selection is already in progress.")
        }
        // RTC activates asynchronously; preserve its session category and mode.
        let waiterID = UUID()
        // Buffer notifications before checking so route changes are not lost.
        var streamContinuation: AsyncStream<Void>.Continuation?
        let changes = AsyncStream<Void>(bufferingPolicy: .bufferingNewest(1)) {
            streamContinuation = $0
        }
        guard let continuation = streamContinuation else {
            throw CallError(message: "Could not observe microphone readiness.")
        }
        inputReadinessWaiter = InputReadinessWaiter(id: waiterID, continuation: continuation)
        let timeout = Task {
            // Refresh while the route settles, even if no further notification arrives.
            for _ in 0..<30 {
                do { try await Task.sleep(nanoseconds: 100_000_000) } catch { return }
                continuation.yield(())
            }
            continuation.finish()
        }
        defer {
            timeout.cancel()
            continuation.finish()
            if inputReadinessWaiter?.id == waiterID { inputReadinessWaiter = nil }
        }
        // Reapply once even if iOS retained the preference but did not activate its port.
        var didRequestInput = false
        continuation.yield(())
        for await _ in changes {
            try Task.checkCancellation()
            guard callID == id, inputReadinessWaiter?.id == waiterID else {
                throw CancellationError()
            }
            refreshDevices()
            guard inputSessionReady else {
                continue
            }
            guard
                callMicrophone.portUID == nil
                    || session.availableInputs?.contains(where: { $0.uid == callMicrophone.portUID }) == true
            else {
                continue
            }
            try setPreferredMicrophone(callMicrophone, force: !didRequestInput)
            didRequestInput = true
            refreshDevices()
            guard
                callMicrophone.portUID == nil
                    || session.currentRoute.inputs.contains(where: { $0.uid == callMicrophone.portUID })
            else {
                continue
            }
            callRoutingEnabled = true
            publishCallNotice()
            return
        }
        try Task.checkCancellation()
        guard callID == id, inputReadinessWaiter?.id == waiterID else {
            throw CancellationError()
        }
        if callMicrophone.portUID != nil {
            throw CallError(
                message: "iOS could not activate \(callMicrophone.name). Connect it or choose another microphone in Settings."
            )
        }
        throw CallError(message: "No microphone input is available for this call.")
    }

    /** Suspends route changes and feedback while the matching call ends. */
    func suspendCall(id: String) {
        guard callID == id else {
            return
        }
        callRoutingEnabled = false
        onCallNotice = nil
        inputReadinessWaiter?.continuation.finish()
        inputReadinessWaiter = nil
    }

    /** Releases the matching call's microphone preference and routing state. */
    func endCall(id: String) {
        guard callID == id else {
            return
        }
        suspendCall(id: id)
        callID = nil
        callMicrophone = .automatic
        if session.preferredInput != nil {
            do {
                try session.setPreferredInput(nil)
            } catch {
                print("[WARN] [Microphone] Could not clear the call input preference (code: \((error as NSError).code)).")
            }
        }
        // RTC owns deactivation; do not disrupt retained engines here.
        refreshDevices()
    }

    private var inputSessionReady: Bool {
        !isInterrupted && session.isInputAvailable
            && !session.currentRoute.inputs.isEmpty
            && !(session.availableInputs ?? []).isEmpty
    }

    /** Applies an available input preference without activating the session. */
    private func setPreferredMicrophone(_ microphone: AppSettings.Microphone, force: Bool = false) throws {
        let port: AVAudioSessionPortDescription?
        if let uid = microphone.portUID {
            guard let available = session.availableInputs?.first(where: { $0.uid == uid }) else {
                throw CallError(message: "\(microphone.name) is no longer connected.")
            }
            port = available
        } else {
            port = nil
        }
        if force || session.preferredInput?.uid != port?.uid {
            try session.setPreferredInput(port)
        }
    }

    /** Refreshes available inputs and the active port from the current session route. */
    private func refreshDevices() {
        let available = (session.availableInputs ?? [])
            .sorted {
                if ($0.portType == .builtInMic) != ($1.portType == .builtInMic) {
                    return $0.portType == .builtInMic
                }
                return $0.portName.localizedStandardCompare($1.portName) == .orderedAscending
            }
            .map { AppSettings.Microphone(portUID: $0.uid, name: $0.portName) }
        if microphones != available { microphones = available }
        let hasActiveSession = callID != nil || discoverySessionActive
        let input =
            hasActiveSession && !isInterrupted
            ? session.currentRoute.inputs.first.map { AppSettings.Microphone(portUID: $0.uid, name: $0.portName) }
            : nil
        if currentInput != input { currentInput = input }
    }

    /** Restores the preferred input or falls back after route changes. */
    private func reconcileCallInput() {
        guard callID != nil, callRoutingEnabled, !isSelectingInput else {
            return
        }
        guard inputSessionReady else {
            publishCallNotice()
            return
        }
        let isAvailable =
            callMicrophone.portUID == nil
            || microphones.contains(where: { $0.id == callMicrophone.id })
        do {
            // Clear disconnected preferences; restore them after reconnection.
            try setPreferredMicrophone(isAvailable ? callMicrophone : .automatic)
            refreshDevices()
            publishCallNotice()
        } catch {
            onCallNotice?("Could not select \(callMicrophone.name). \(error.localizedDescription)")
        }
    }

    /** Publishes user-facing input availability and route mismatch notices. */
    private func publishCallNotice() {
        guard callID != nil, callRoutingEnabled, !isInterrupted, !isSelectingInput else {
            return
        }
        guard !session.currentRoute.inputs.isEmpty else {
            onCallNotice?("No microphone input is currently active.")
            return
        }
        guard let uid = callMicrophone.portUID else {
            onCallNotice?(nil)
            return
        }
        if !microphones.contains(where: { $0.portUID == uid }) {
            onCallNotice?("\(callMicrophone.name) is disconnected. iOS will use another available microphone.")
        } else if !session.currentRoute.inputs.contains(where: { $0.uid == uid }) {
            onCallNotice?("Requested \(callMicrophone.name). Current input: \(currentInputName ?? "none").")
        } else {
            onCallNotice?(nil)
        }
    }

    /** Deactivates discovery and restores the saved audio session settings. */
    private func releaseDiscoverySession() {
        guard let previous = previousConfiguration else {
            return
        }
        previousConfiguration = nil
        if discoverySessionActive {
            do {
                try session.setPreferredInput(nil)
            } catch {
                print("[WARN] [Microphone] Could not clear the discovery input (code: \((error as NSError).code)).")
            }
            do {
                try session.setActive(false, options: .notifyOthersOnDeactivation)
            } catch {
                print("[WARN] [Microphone] Could not deactivate discovery (code: \((error as NSError).code)).")
            }
        }
        discoverySessionActive = false
        do {
            try session.setCategory(previous.category, mode: previous.mode, options: previous.options)
        } catch {
            print("[WARN] [Microphone] Could not restore the audio session (code: \((error as NSError).code)).")
        }
    }
}
