// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import Combine
import Foundation
import UIKit

/**
 VoiceCallController coordinates RTC media and backend agent tasks.
 It exposes call state and owns setup, controls, subtitles, and cleanup.
 Retained engines outlive rooms; agent replacements start a fresh call trial.
 Responsibility-specific extensions share the implementation state below.
 Views should change state through call controls, not published setters.
 */
@MainActor
final class VoiceCallController: NSObject, ObservableObject {
    // MARK: - Call Phase

    /** Phase lists the states of call setup, conversation, and teardown. */
    enum Phase: Equatable {
        case idle, connecting, ready, listening, speaking, ending, ended, failed
    }

    // MARK: - Constants

    /** the maximum call duration in seconds */
    static let callDuration = 30 * 60

    // MARK: - Published State

    /** the current call lifecycle phase */
    @Published var phase: Phase = .idle

    /** Only terminal failures are presented, after call teardown completes. */
    var failureMessage: String? { phase == .failed ? terminalError : nil }

    /** whether local microphone publication is muted */
    @Published var isMuted = false

    /** the seconds remaining before the call deadline */
    @Published var secondsRemaining = VoiceCallController.callDuration

    /** whether the call ended because its duration limit was reached */
    @Published var hasReachedCallLimit = false

    /** whether the selected voice supports transcript visibility controls */
    @Published var canToggleSubtitles = false

    /** whether the transcript is visible */
    @Published var subtitlesEnabled = false

    /** the transcript bubbles currently available for display */
    @Published var subtitleLines: [SubtitleLine] = []

    /** the remote video stream selected for avatar rendering */
    @Published var remoteVideoStreamID: String?

    /** whether remote avatar video is enabled */
    @Published var avatarVideoEnabled = true

    /** whether camera capture is active */
    @Published var cameraEnabled = false

    /** whether screen capture is active */
    @Published var screenShareEnabled = false

    /** whether ReplayKit confirmed the current broadcast request */
    @Published var screenBroadcastStarted = false

    /** whether extension and RTC capture shutdown are still pending */
    @Published var screenShareStopping = false

    /** the video source requested by the user */
    @Published var requestedVideoSource: AppSettings.VisionSource?

    /** whether an agent start request is awaiting its backend response */
    @Published var isStartingAgent = false

    /** whether the agent is being replaced to change its video input */
    @Published var isUpdatingAgent = false

    /** identifies settings cleanup that may start a replacement call after the sheet closes */
    @Published var settingsRestartID: UUID?

    /** the interrupt command awaiting its RTC delivery result */
    @Published var pendingInterrupt: PendingInterrupt?

    // MARK: - Shared Dependencies

    // Cross-file controller extensions require module-internal state access.

    let credentialsProvider: any RTCCredentialsProviding

    let agentService: any VoiceAgentServing

    let screenShareConfiguration: ScreenShareConfiguration

    let microphoneDevices = MicrophoneDeviceManager.shared

    var microphoneSessionID: String?

    var microphoneSelection: Task<Void, Never>?

    var microphoneSelectionID = UUID()

    var request: VoiceCallRequest?

    // MARK: - RTC State

    // Each backend route retains its engine across calls and mode switches.
    // A single engine can be reused once both modes share App ID and routing.
    var retainedEngines: [RTCEngineKey: RetainedRTCEngine] = [:]

    var engine: ByteRTCEngineEx?

    var room: ByteRTCRoomEx?

    var identity: RTCIdentity?

    var remoteAudioStreamIDs: Set<String> = []

    var retiredAudioStreamIDs: Set<String> = []

    // MARK: - Agent State

    var agentTask: VoiceAgentTask?

    var preparedAgentConfiguration: VoiceAgentConfiguration?

    var agentVideoInputEnabled = false

    var agentReplacement: Task<Void, Never>?

    var agentJoined = false

    var retiredAgentUserIDs: Set<String> = []

    var avatarVideoUserID: String?

    var agentStartAttempted = false

    // MARK: - Lifecycle State

    var operation: Task<Void, Never>?

    var cleanup: Task<Void, Never>?

    var cleanupBackgroundTask: UIBackgroundTaskIdentifier = .invalid

    var readyTimeout: Task<Void, Never>?

    var countdown: Task<Void, Never>?

    var tokenRefresh: Task<Void, Never>?

    var leaveWaiter: CheckedContinuation<Void, Never>?

    var leaveTimeout: Task<Void, Never>?

    var callDeadline: TimeInterval?

    var readyDate: Date?

    var lastSpeechDate: Date?

    var hasLocalSpeech = false

    var terminalError: String?

    // MARK: - Transcript State

    var subtitleTurns: [SubtitleTurn] = []

    var previousAgentSubtitleLines: [SubtitleLine] = []

    var agentSubtitleUsesDeltas = false

    var agentSubtitleUsesAudioAlignment = false

    var subtitlePlaybackPositions: [String: Int] = [:]

    var interruptedRoundIDs: Set<String> = []

    var conversationRoundID: String?

    var hasConversationState = false

    var subtitleAudioObserver: SubtitleAudioFrameObserver?

    // MARK: - Video State

    weak var localVideoView: UIView?

    weak var boundLocalVideoView: UIView?

    var boundLocalVideoSource: AppSettings.VisionSource?

    var boundLocalVideoSize: CGSize = .zero

    var screenPreviewRenderer: ScreenSharePreviewRenderer?

    weak var remoteVideoView: UIView?

    var screenShareRequested = false

    var screenCaptureStarted = false

    var screenCaptureStopReceived = false

    var screenBroadcastStopReceived = false

    var screenBroadcastRequest: ScreenBroadcastRequest?

    var screenBroadcastToken: Int32?

    var screenShareStopTimeout: Task<Void, Never>?

    var publishedVideoSource: AppSettings.VisionSource?

    var cameraCaptureRequested = false

    var cameraStartTask: Task<Void, Never>?

    var videoSelectionID = UUID()

    var screenShareConfigured = false

    /** Correlates low-frequency lifecycle and provider events without logging conversation payloads. */
    func logCallDiagnostic(_ event: String, data: [String: Any] = [:], level: String = "INFO") {
        var fields = HTTPVoiceAgentService.diagnosticRequestFields([
            "RoomId": identity?.roomID ?? "unavailable",
            "TaskId": agentTask?.taskID ?? "unavailable",
            "Config": preparedAgentConfiguration?.configuration ?? [:],
        ])
        fields["agentUserID"] = agentTask?.agentUserID
        fields["mode"] = request?.settings.mode.rawValue
        fields["phase"] = String(describing: phase)
        fields["roundID"] = conversationRoundID
        fields["agentJoined"] = agentJoined
        fields["startPending"] = isStartingAgent
        fields["replacementPending"] = agentReplacement != nil
        fields["settingsRestartPending"] = settingsRestartID != nil
        fields["interruptPending"] = pendingInterrupt != nil
        fields["visionEnabled"] = agentVideoInputEnabled
        fields["cameraEnabled"] = cameraEnabled
        fields["screenShareEnabled"] = screenShareEnabled
        if let readyDate {
            fields["msSinceAgentReady"] = Int(Date().timeIntervalSince(readyDate) * 1000)
        }
        fields.merge(data) { _, new in new }
        HTTPVoiceAgentService.logDiagnostic(event, location: "VoiceCallController.\(event)", data: fields, level: level)
    }

    /** Recoverable failures are diagnostic events, never user-facing banners. */
    func reportRecoverableError(_ reason: String) {
        logCallDiagnostic("recoverable_error", data: ["reason": reason], level: "WARN")
    }

    // MARK: - Initialization

    /** Creates a controller with injectable RTC and voice agent services. */
    init(
        credentialsProvider: (any RTCCredentialsProviding)? = nil,
        agentService: (any VoiceAgentServing)? = nil,
        screenShareConfiguration: ScreenShareConfiguration? = nil
    ) {
        self.credentialsProvider = credentialsProvider ?? HTTPRTCCredentialsProvider()
        self.agentService = agentService ?? HTTPVoiceAgentService()
        self.screenShareConfiguration = screenShareConfiguration ?? ScreenShareConfiguration()
        super.init()
    }
}
