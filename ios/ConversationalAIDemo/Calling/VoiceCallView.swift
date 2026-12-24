// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import BytePlusRTC
import CoreImage
import CoreVideo
import SwiftUI
import VideoToolbox

/**
 VoiceCallView displays call state, transcripts, media previews, and controls.
 It forwards user actions and lifecycle events to the call controller.
 */
struct VoiceCallView: View {
    // MARK: - Constants

    private static let transcriptBottomID = "subtitle-bottom"
    private static let localPreviewHeight: CGFloat = 176

    // MARK: - View State

    @Environment(\.presentationMode) private var presentationMode
    @Environment(\.scenePhase) private var scenePhase
    /** the controller that owns the call and receives user actions */
    @ObservedObject var controller: VoiceCallController
    private let initialRequest: VoiceCallRequest
    private let onSettingsChange: ((AppSettings, AppSettings, AppSettings.Mode) -> Void)?
    @State private var request: VoiceCallRequest
    @State private var cascadeSettings: AppSettings
    @State private var endToEndSettings: AppSettings
    @State private var settingsMode: AppSettings.Mode
    @State private var showsSettings = false
    @State private var hasPreparedCall = false
    @State private var isClosing = false

    init(
        controller: VoiceCallController,
        request: VoiceCallRequest,
        cascadeSettings: AppSettings? = nil,
        endToEndSettings: AppSettings? = nil,
        onSettingsChange: ((AppSettings, AppSettings, AppSettings.Mode) -> Void)? = nil
    ) {
        self.controller = controller
        initialRequest = request
        self.onSettingsChange = onSettingsChange
        _request = State(initialValue: request)
        var cascade =
            cascadeSettings
            ?? (request.settings.mode == .cascade ? request.settings : CircleProfile.aiAssistant.defaultSettings)
        if cascade.selectedCharacterID == nil {
            cascade.selectedCharacterID = request.settings.mode == .cascade ? request.profile.id : CircleProfile.aiAssistant.id
        }
        _cascadeSettings = State(initialValue: cascade)
        _endToEndSettings = State(
            initialValue: request.settings.mode == .endToEnd
                ? request.settings : (endToEndSettings ?? CircleProfile.endToEnd.defaultSettings)
        )
        _settingsMode = State(initialValue: request.settings.mode)
    }

    private var isInCall: Bool {
        controller.settingsRestartID != nil
            || [.connecting, .ready, .listening, .speaking, .ending].contains(controller.phase)
    }

    private var canOpenSettings: Bool {
        !isClosing && !controller.isStartingAgent && !controller.isUpdatingAgent
            && [.ready, .listening, .speaking].contains(controller.phase)
    }

    private var settingsAvailabilityLabel: String {
        if canOpenSettings { return "Settings" }
        if controller.settingsRestartID != nil || controller.isUpdatingAgent { return "Updating..." }
        if isClosing || controller.phase == .ending { return "Ending..." }
        if controller.isStartingAgent || [.idle, .connecting].contains(controller.phase) { return "Setting up..." }
        return "Unavailable"
    }

    private var usesAvatarLayout: Bool {
        request.settings.avatarRole.category != .none && controller.avatarVideoEnabled
    }

    private var showsAvatarEndState: Bool {
        request.settings.avatarRole.category != .none
            && [.ending, .ended, .failed].contains(controller.phase)
    }

    private var profileImageName: String {
        request.profile.circleImage ?? request.profile.image
    }

    private var previewClearance: CGFloat {
        isInCall ? Self.localPreviewHeight + 16 : 0
    }

    private var showsPendingResponse: Bool {
        !controller.isStartingAgent && !controller.isUpdatingAgent
            && controller.phase == .ready && controller.subtitleLines.last?.speaker == .localUser
    }

    // MARK: - View

    /** the call interface and its lifecycle event handlers */
    var body: some View {
        VStack(spacing: 16) {
            topBar

            switch controller.phase {
            case .ended where controller.settingsRestartID != nil:
                callContent
            case .ended, .failed:
                endedContent
            case .idle, .connecting, .ready, .listening, .speaking, .ending:
                callContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .demoBackground { backgroundLayer }
        .foregroundColor(.white)
        .preferredColorScheme(.dark)
        .demoInteractiveDismissDisabled()
        .demoTask {
            guard !hasPreparedCall else { return }
            hasPreparedCall = true
            controller.prepare(initialRequest)
        }
        .sheet(isPresented: $showsSettings, onDismiss: resumeAfterSettings) {
            SettingsView(
                cascadeSettings: $cascadeSettings,
                endToEndSettings: $endToEndSettings,
                mode: $settingsMode,
                profileName: request.profile.name,
                profileID: cascadeSettings.selectedCharacterID ?? CircleProfile.aiAssistant.id,
                trialSecondsRemaining: controller.secondsRemaining,
                onConfirm: applyConfirmedSettings
            )
            .preferredColorScheme(.dark)
            .demoSheetPresentation()
        }
        .onChange(of: controller.phase) { phase in
            if phase == .failed || (phase == .ended && controller.settingsRestartID == nil) {
                showsSettings = false
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { controller.applicationDidBecomeActive() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            controller.applicationDidBecomeActive()
        }
        .onDisappear {
            if !showsSettings,
                controller.settingsRestartID != nil || ![.ended, .failed].contains(controller.phase)
            {
                controller.finish()
            }
        }
    }

    private var backgroundLayer: some View {
        GeometryReader { geometry in
            ZStack {
                if showsAvatarEndState {
                    Color.black
                } else if usesAvatarLayout, controller.remoteVideoStreamID != nil {
                    RemoteAvatarVideoView(controller: controller)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .onDisappear { controller.attachRemoteVideoView(nil) }
                } else {
                    Image(request.profile.image, bundle: DemoResources.bundle)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .scaleEffect(controller.subtitlesEnabled || usesAvatarLayout ? 1 : 1.06)
                        .blur(radius: controller.subtitlesEnabled || usesAvatarLayout ? 0 : 18)
                }

                if usesAvatarLayout && !showsAvatarEndState {
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.38), location: 0),
                            .init(color: .clear, location: 0.22),
                            .init(color: .clear, location: 0.7),
                            .init(color: .black.opacity(0.65), location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                } else if !showsAvatarEndState {
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.28), location: 0),
                            .init(
                                color: Color(red: 31 / 255, green: 13 / 255, blue: 67 / 255).opacity(0.42),
                                location: 0.48
                            ),
                            .init(
                                color: Color(red: 5 / 255, green: 8 / 255, blue: 24 / 255).opacity(0.94),
                                location: 0.84
                            ),
                            .init(color: .black, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Image(profileImageName, bundle: DemoResources.bundle)
                .resizable()
                .scaledToFill()
                .frame(width: 38, height: 38)
                .clipShape(Circle())
                .demoOverlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1) }
                .accessibilityHidden(true)

            Text(request.profile.name)
                .font(.system(size: 16, weight: .medium))
                .lineLimit(1)

            Spacer()

            Button {
                showsSettings = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white.opacity(canOpenSettings ? 1 : 0.3))
                        .frame(width: 38, height: 38)
                        .demoBackground(.black.opacity(0.16), in: Circle())
                        .demoOverlay(alignment: .bottomTrailing) {
                            if !canOpenSettings {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.8))
                                    .frame(width: 18, height: 18)
                                    .demoBackground(.black.opacity(0.75), in: Circle())
                                    .accessibilityHidden(true)
                            }
                        }
                    Text(settingsAvailabilityLabel)
                        .font(.caption2)
                        .foregroundColor(.white.opacity(canOpenSettings ? 0.8 : 0.55))
                }
                .frame(minWidth: 72)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Call settings")
            .accessibilityValue(canOpenSettings ? "Available" : settingsAvailabilityLabel)
            .accessibilityHint(
                canOpenSettings ? "Open call settings" : "Settings are unavailable until the call is ready."
            )
            .disabled(!canOpenSettings)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }

    private var localPreviewTile: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black.opacity(0.28)

                if controller.screenShareStopping {
                    VStack(spacing: 10) {
                        ProgressView()
                            .demoTint(.white)
                        Text("Stopping screen sharing...")
                            .font(.caption.weight(.medium))
                            .multilineTextAlignment(.center)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if controller.cameraEnabled || controller.screenShareEnabled || controller.isStartingScreenShare {
                    LocalVideoPreviewView(controller: controller)
                        .onDisappear { controller.attachLocalVideoView(nil) }
                    if controller.isStartingScreenShare {
                        VStack(spacing: 10) {
                            ProgressView()
                                .demoTint(.white)
                            Text("Waiting for screen frames")
                                .font(.caption.weight(.medium))
                                .multilineTextAlignment(.center)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .demoBackground(.black.opacity(0.85))
                    }
                } else if controller.requestedVideoSource == .camera {
                    VStack(spacing: 10) {
                        ProgressView()
                            .demoTint(.white)
                        Text("Starting camera")
                            .font(.caption.weight(.medium))
                            .multilineTextAlignment(.center)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "video.slash.fill")
                            .font(.system(size: 26, weight: .semibold))
                        Text("Camera off")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.white.opacity(0.78))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            HStack(spacing: 4) {
                Text(controller.screenShareEnabled ? "You - Sharing" : "You")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if controller.screenShareEnabled {
                    Image(systemName: "rectangle.on.rectangle.fill")
                        .foregroundColor(.blue)
                }
            }
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .demoBackground(.black.opacity(0.72))
        }
        .frame(width: 110, height: Self.localPreviewHeight)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .demoOverlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 18, y: 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            controller.screenShareStopping
                ? "Stopping screen sharing"
                : controller.screenShareEnabled
                    ? "Your shared screen preview"
                    : controller.cameraEnabled
                        ? "Your camera preview"
                        : controller.isStartingScreenShare || controller.requestedVideoSource == .camera
                            ? "Waiting for video capture"
                            : "Your video preview is off"
        )
    }

    private var callContent: some View {
        VStack(spacing: 0) {
            if showsAvatarEndState {
                Spacer(minLength: 0)
            } else if controller.subtitlesEnabled {
                subtitledContent
            } else if usesAvatarLayout {
                Spacer(minLength: 0)
            } else {
                focusedContent
            }

            callFooter
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .demoOverlay(alignment: .topTrailing) {
            if isInCall {
                localPreviewTile
                    .padding(.trailing, 20)
            }
        }
    }

    private var focusedContent: some View {
        GeometryReader { geometry in
            let availableHeight = max(0, geometry.size.height - previewClearance)
            let diameter = max(0, min(312, min(geometry.size.width - 48, availableHeight - 76)))

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: min(previewClearance, geometry.size.height))

                VStack(spacing: 20) {
                    ZStack {
                        HeroRingsView(isActive: controller.phase == .speaking)

                        Image(profileImageName, bundle: DemoResources.bundle)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 248, height: 248)
                            .clipShape(Circle())
                            .demoOverlay {
                                Circle().strokeBorder(.white.opacity(0.95), lineWidth: 3)
                            }
                    }
                    .frame(width: 312, height: 312)
                    .scaleEffect(diameter / 312)
                    .frame(width: diameter, height: diameter)
                    .accessibilityHidden(true)

                    statusBlock
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var subtitledContent: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 22) {
                    ForEach(controller.subtitleLines) { line in
                        SubtitleBubbleRow(
                            line: line,
                            profileImageName: profileImageName,
                            isOverVideo: usesAvatarLayout
                        )
                    }

                    if controller.subtitleLines.isEmpty || showsPendingResponse {
                        transcriptStatusRow
                    }

                    Color.clear
                        .frame(height: 1)
                        .id(Self.transcriptBottomID)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .onAppear {
                proxy.scrollTo(Self.transcriptBottomID, anchor: .bottom)
            }
            .onChange(of: controller.subtitleLines.last) { _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(Self.transcriptBottomID, anchor: .bottom)
                }
            }
            .onChange(of: showsPendingResponse) { _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(Self.transcriptBottomID, anchor: .bottom)
                }
            }
        }
        .padding(.top, previewClearance)
    }

    private var transcriptStatusRow: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(profileImageName, bundle: DemoResources.bundle)
                .resizable()
                .scaledToFill()
                .frame(width: 34, height: 34)
                .clipShape(Circle())
                .demoOverlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1) }
                .accessibilityHidden(true)

            Text(callStatus)
                .font(.system(size: 18))
                .padding(.top, 5)
                .padding(.horizontal, usesAvatarLayout ? 14 : 0)
                .padding(.vertical, usesAvatarLayout ? 10 : 0)
                .demoBackground(
                    .black.opacity(usesAvatarLayout ? 0.55 : 0),
                    in: RoundedRectangle(cornerRadius: 14)
                )
                .accessibilityAddTraits(.updatesFrequently)

            Spacer(minLength: 0)
        }
    }

    private var callFooter: some View {
        VStack(spacing: 20) {
            if showsAvatarEndState || usesAvatarLayout || controller.subtitlesEnabled {
                statusBlock
            }

            controlCluster
        }
        .padding(.top, 16)
        .padding(.bottom, 18)
    }

    private var endedContent: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: controller.phase == .ended ? "phone.down.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 38, weight: .semibold))
            Text(controller.phase == .ended ? "Call ended" : "Unable to complete the call")
                .font(.title2.bold())
            if let message = controller.failureMessage {
                Text(message)
                    .font(.callout)
                    .foregroundColor(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .accessibilityLabel("Error: \(message)")
            }
            if controller.hasReachedCallLimit {
                Text("The \(VoiceCallController.callDuration / 60)-minute call limit was reached.")
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }
            Button("Back to profiles", action: close)
                .buttonStyle(DemoCallButtonStyle())
                .demoTint(.white.opacity(0.18))
            Spacer()
        }
    }

    private var statusBlock: some View {
        HStack(spacing: 10) {
            if controller.phase == .connecting || controller.phase == .ending
                || controller.phase == .idle || controller.isStartingAgent
                || controller.isUpdatingAgent || controller.screenShareStopping
            {
                ProgressView().demoTint(.white)
            }

            if request.settings.mode == .cascade, !controller.screenShareStopping,
                controller.canInterrupt || controller.isInterrupting
            {
                Button(action: controller.interrupt) {
                    Label(
                        controller.isInterrupting ? "Interrupting..." : "Interrupt",
                        systemImage: "stop.circle.fill"
                    )
                    .font(.system(size: 16, weight: .medium))
                }
                .buttonStyle(DemoCallButtonStyle())
                .demoTint(.white)
                .disabled(!controller.canInterrupt)
                .accessibilityLabel("Interrupt AI response")
            } else {
                Text(callStatus)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }

    private var controlCluster: some View {
        VStack(spacing: 18) {
            HStack(spacing: 0) {
                circularButton(
                    systemName: controller.isMuted ? "mic.slash.fill" : "mic.fill",
                    background: .white.opacity(0.18),
                    foreground: controller.isMuted ? controlRed : .white,
                    action: { controller.toggleMute() }
                )
                .accessibilityLabel(controller.isMuted ? "Unmute microphone" : "Mute microphone")
                .disabled(controller.phase == .connecting || controller.phase == .ending)

                if request.settings.mode == .cascade {
                    Button(action: { controller.toggleScreenShare() }) {
                        Group {
                            if controller.screenShareStopping {
                                ProgressView()
                                    .demoTint(.white)
                            } else {
                                Image(systemName: "display")
                                    .font(.system(size: 25, weight: .medium))
                                    .demoOverlay {
                                        Image(systemName: "arrow.up")
                                            .font(.system(size: 11, weight: .bold))
                                            .offset(y: -3)
                                    }
                            }
                        }
                        .frame(width: 64, height: 64)
                        .demoBackground(
                            controller.screenShareEnabled || controller.screenShareStopping
                                ? Color.blue.opacity(0.5) : .white.opacity(0.18),
                            in: Circle()
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(screenShareActionLabel)
                    .disabled(!controller.canShareScreen)
                }

                circularButton(
                    systemName: controller.cameraEnabled ? "video.fill" : "video.slash.fill",
                    background: .white.opacity(0.18),
                    foreground: controller.cameraEnabled ? .white : controlRed,
                    action: { controller.toggleCamera() }
                )
                .accessibilityLabel(controller.cameraEnabled ? "Turn camera off" : "Turn camera on")
                .accessibilityHint(request.settings.mode == .endToEnd ? "Local preview only; footage is not sent to the AI." : "")
                .disabled(!controller.canToggleCamera)

                circularButton(
                    systemName: "phone.down.fill",
                    background: Color(red: 90 / 255, green: 32 / 255, blue: 47 / 255).opacity(0.72),
                    foreground: controlRed,
                    action: close
                )
                .accessibilityLabel("End call")
                .disabled(controller.phase == .ending || isClosing)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 430)

            if request.settings.webSearch {
                Text("Camera and screen sharing are unavailable while web search is enabled.")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            } else if request.settings.mode == .endToEnd {
                Text("Camera preview stays on this device and is not sent to the AI.")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 4) {
                Text("TRIAL LEFT")
                Image(systemName: "clock")
                    .font(.system(size: 10))
                Text(timeRemainingLabel)
                    .font(.system(size: 12).monospacedDigit())
            }
            .font(.system(size: 12))
            .foregroundColor(.white.opacity(0.48))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Trial time remaining: \(timeRemainingLabel)")
        }
        .padding(.horizontal, 20)
    }

    private var controlRed: Color {
        Color(red: 1, green: 93 / 255, blue: 101 / 255)
    }

    /** the screen-sharing action label for the current broadcast lifecycle */
    private var screenShareActionLabel: String {
        if controller.screenShareStopping { return "Stopping screen sharing..." }
        return controller.screenBroadcastStarted ? "Stop screen sharing" : "Start screen sharing"
    }

    /** Creates an icon control with the supplied colors and action. */
    private func circularButton(
        systemName: String,
        background: Color,
        foreground: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(foreground)
                .frame(width: 64, height: 64)
                .demoBackground(background, in: Circle())
        }
        .frame(maxWidth: .infinity)
    }

    private var callStatus: String {
        if controller.phase == .idle { return "Preparing call..." }
        if controller.phase == .ending {
            return controller.hasReachedCallLimit ? "Time limit reached. Ending..." : "Ending..."
        }
        if controller.screenShareStopping { return "Stopping screen sharing..." }
        if controller.settingsRestartID != nil { return "Updating call settings..." }
        if controller.isUpdatingAgent { return "Updating video understanding..." }
        if controller.isStartingAgent { return "Connecting..." }
        if controller.phase == .speaking { return "Speaking..." }
        switch controller.phase {
        case .connecting: return "Connecting..."
        case .ready: return showsPendingResponse ? "Thinking..." : "Ready to talk"
        case .listening: return "Listening..."
        case .failed: return "Unable to complete the call"
        case .ended: return "Call ended"
        case .idle, .speaking, .ending: return ""
        }
    }

    private var timeRemainingLabel: String {
        String(format: "%02d:%02d", controller.secondsRemaining / 60, controller.secondsRemaining % 60)
    }

    /** Applies one complete confirmed snapshot, stopping the old session only if needed. */
    private func applyConfirmedSettings() {
        var settings = settingsMode == .cascade ? cascadeSettings : endToEndSettings
        settings.mode = settingsMode
        let profile =
            settingsMode == .endToEnd
            ? CircleProfile.endToEnd
            : settings.selectedCharacterID.flatMap { CircleProfile.character(withID: $0) } ?? .aiAssistant
        settings.selectedCharacterID = profile.id
        let updatedRequest = VoiceCallRequest(profile: profile, settings: settings)
        controller.stageSettings(updatedRequest)
        request = updatedRequest
        onSettingsChange?(cascadeSettings, endToEndSettings, settingsMode)
    }

    /** A discarded sheet has no pending restart and leaves the current call untouched. */
    private func resumeAfterSettings() {
        let updatedRequest = request
        Task { await controller.resumeAfterSettings(updatedRequest) }
    }

    /** Waits for call cleanup before dismissing or showing stop failures. */
    private func close() {
        guard !isClosing else {
            return
        }
        let wasInCall = isInCall
        isClosing = true
        if wasInCall { controller.finish() }
        Task {
            await controller.close()
            isClosing = false
            // Keep stop failures visible before allowing the user to leave.
            if wasInCall && controller.phase == .failed { return }
            presentationMode.wrappedValue.dismiss()
        }
    }
}

/** HeroRingsView animates concentric rings while the agent is active. */
private struct HeroRingsView: View {
    let isActive: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            ring(size: 260, opacity: 0.92, lineWidth: 2.2, scaleOffset: 0.028)
            ring(size: 286, opacity: 0.42, lineWidth: 1.4, scaleOffset: 0.052)
            ring(size: 312, opacity: 0.26, lineWidth: 1.1, scaleOffset: 0.078)
        }
        .onAppear { pulse = isActive }
        .onChange(of: isActive) { active in
            pulse = active
        }
    }

    /** Creates a ring whose pulse follows the current activity state. */
    private func ring(size: CGFloat, opacity: Double, lineWidth: CGFloat, scaleOffset: CGFloat) -> some View {
        Circle()
            .strokeBorder(.white.opacity(isActive && pulse ? opacity * 0.78 : opacity), lineWidth: lineWidth)
            .frame(width: size, height: size)
            .scaleEffect(isActive && pulse ? 1 + scaleOffset : 1)
            .animation(
                isActive
                    ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
                    : .easeOut(duration: 0.2),
                value: pulse
            )
    }
}

/** SubtitleBubbleRow displays one transcript turn and its interrupt status. */
private struct SubtitleBubbleRow: View {
    let line: VoiceCallController.SubtitleLine
    let profileImageName: String
    let isOverVideo: Bool

    private var isAgent: Bool {
        line.speaker != .localUser
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if isAgent {
                Image(profileImageName, bundle: DemoResources.bundle)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 34, height: 34)
                    .clipShape(Circle())
                    .demoOverlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1) }
                    .accessibilityHidden(true)
            } else {
                Spacer(minLength: 54)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(line.text)
                    .font(.system(size: 18))
                    .lineSpacing(5)
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)
                if line.isInterrupted {
                    Text("Interrupted")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .demoBackground(
                .black.opacity(isOverVideo ? 0.55 : (isAgent ? 0.16 : 0.38)),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .layoutPriority(1)

            if isAgent {
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: isAgent ? .leading : .trailing)
        .accessibilityElement(children: .combine)
    }
}

/**
 RemoteAvatarVideoView hosts the RTC-owned avatar renderer.
 UIKit retains ownership of the renderer's backing layers during teardown.
 */
private struct RemoteAvatarVideoView: UIViewRepresentable {
    @ObservedObject var controller: VoiceCallController

    // MARK: - UIViewRepresentable

    /** Creates a transparent container and attaches the avatar renderer. */
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = UIColor.clear
        view.clipsToBounds = true
        controller.attachRemoteVideoView(view)
        return view
    }

    /** Reattaches the avatar container after a SwiftUI view update. */
    func updateUIView(_ uiView: UIView, context: Context) {
        controller.attachRemoteVideoView(uiView)
    }
}

/** LocalVideoPreviewView hosts the current camera or screen preview. */
private struct LocalVideoPreviewView: UIViewRepresentable {
    @ObservedObject var controller: VoiceCallController

    // MARK: - UIViewRepresentable

    /** Creates a transparent container and attaches the local preview. */
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = UIColor.clear
        view.clipsToBounds = true
        controller.attachLocalVideoView(view)
        return view
    }

    /** Reattaches the preview container after a SwiftUI view update. */
    func updateUIView(_ uiView: UIView, context: Context) {
        controller.attachLocalVideoView(uiView)
    }
}

/**
 ScreenSharePreviewRenderer decodes bounded H.264 packets for a local preview.
 It owns its image view, while RTC owns its renderers and backing layers.
 Decoder state is queue-confined, shared state is locked, and UIKit stays main.
 */
final class ScreenSharePreviewRenderer: NSObject, ByteRTCLocalEncodedVideoFrameObserver, @unchecked Sendable {
    @MainActor private let imageView: UIImageView
    @MainActor private var lifecycleObservers: [NSObjectProtocol] = []
    @MainActor private var lastDisplayedTimestamp: Int64 = .min
    private let queue = DispatchQueue(label: "screen-preview-frames", qos: .userInitiated)
    private let context = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false])
    private let lock = NSLock()
    /** the host callback confirming that the first frame is still relevant */
    private let onFirstFrame: @MainActor @Sendable () -> Bool
    // Lock shared display state; confine decoder state to the serial queue.
    private var isActive = true
    private var isForeground = false
    private var hasNotifiedFirstFrame = false
    private var generation: UInt64 = 0
    private var pendingPackets = 0
    private var displayPending = false
    private var lastFrameTime: TimeInterval = 0
    private var decoderGeneration: UInt64?
    private var decoder: VTDecompressionSession?
    private var formatDescription: CMVideoFormatDescription?
    private var sequenceParameterSet: Data?
    private var pictureParameterSet: Data?
    private var needsKeyframe = true

    /** DecodedFrame captures synchronous VideoToolbox output for one packet. */
    private final class DecodedFrame: @unchecked Sendable {
        var status: OSStatus = noErr
        var buffer: CVPixelBuffer?
    }

    #if DEBUG
        private var loggedDecoderIssueCount = 0
    #endif

    /** Adds the preview image view and observes foreground transitions. */
    @MainActor init(view: UIView, onFirstFrame: @escaping @MainActor @Sendable () -> Bool = { true }) {
        imageView = UIImageView(frame: view.bounds)
        self.onFirstFrame = onFirstFrame
        isForeground = UIApplication.shared.applicationState == .active
        super.init()
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = UIColor.black
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(imageView)
        lifecycleObservers = [
            (UIApplication.willResignActiveNotification, false),
            (UIApplication.didBecomeActiveNotification, true),
        ].map { name, active in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainQueueCompatibility.run {
                    self?.setForeground(active)
                }
            }
        }
    }

    /** Invalidates stale frames when the app's foreground state changes. */
    @MainActor private func setForeground(_ foreground: Bool) {
        lock.lock()
        guard isActive, isForeground != foreground else {
            lock.unlock()
            return
        }
        isForeground = foreground
        generation &+= 1
        lock.unlock()
        imageView.image = nil
        lastDisplayedTimestamp = .min
        if !foreground {
            queue.async { [self] in resetDecoder() }
        }
    }

    /** Stops admission, removes the image view, and releases decoder state. */
    @MainActor func stop() {
        lock.lock()
        isActive = false
        generation &+= 1
        lock.unlock()
        lifecycleObservers.forEach { NotificationCenter.default.removeObserver($0) }
        lifecycleObservers.removeAll()
        imageView.image = nil
        imageView.removeFromSuperview()
        queue.async { [self] in resetDecoder() }
    }

    // MARK: - ByteRTCLocalEncodedVideoFrameObserver

    /** Admits bounded H.264 frames without retaining SDK callback objects. */
    @objc(onLocalEncodedVideoFrame:Frame:)
    func onLocalEncodedVideoFrame(_ source: ByteRTCVideoSource?, frame: ByteRTCEncodedVideoFrame?) {
        guard let frame else {
            return
        }
        lock.lock()
        guard isActive else {
            lock.unlock()
            return
        }
        lock.unlock()

        // Retain immutable compressed data, not the SDK's callback frame
        // object.
        let data = frame.data
        let codec = frame.codecType.rawValue
        let rotation = frame.rotation.rawValue
        let timestamp = frame.timestampUs
        let decodeTimestamp = frame.timestampDtsUs
        guard codec == 1, !data.isEmpty, data.count <= 8 * 1024 * 1024,
            frame.width > 0, frame.width <= 4096, frame.height > 0, frame.height <= 4096
        else {
            lock.lock()
            generation &+= 1
            lock.unlock()
            logDecoderIssue("unsupported-frame codec=\(codec) bytes=\(data.count)")
            return
        }

        lock.lock()
        guard isActive else {
            lock.unlock()
            return
        }
        if !hasNotifiedFirstFrame {
            // Confirm capture even while background preview rendering is paused.
            hasNotifiedFirstFrame = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.lock.lock()
                let active = self.isActive
                self.lock.unlock()
                guard active else { return }
                let confirmed = self.onFirstFrame()
                if !confirmed {
                    // Capture state may lag the packet; retry on later frames.
                    self.lock.lock()
                    self.hasNotifiedFirstFrame = false
                    self.lock.unlock()
                }
            }
        }
        guard isForeground else {
            lock.unlock()
            return
        }
        guard pendingPackets < 3 else {
            // A dropped predicted frame invalidates the following reference
            // chain.
            generation &+= 1
            lock.unlock()
            logDecoderIssue("backpressure")
            return
        }
        let packetGeneration = generation
        pendingPackets += 1
        lock.unlock()

        queue.async { [self] in
            defer {
                lock.lock()
                pendingPackets -= 1
                lock.unlock()
            }
            guard accepts(packetGeneration) else {
                return
            }
            if decoderGeneration != packetGeneration {
                resetDecoder()
                decoderGeneration = packetGeneration
            }
            autoreleasepool {
                decode(
                    data,
                    timestamp: timestamp,
                    decodeTimestamp: decodeTimestamp,
                    rotation: rotation,
                    generation: packetGeneration
                )
            }
        }
    }

    // MARK: - Preview Decoding and Display

    /** Checks whether a packet belongs to the active foreground generation. */
    private func accepts(_ candidate: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return isActive && isForeground && generation == candidate
    }

    /** Invalidates the decoder and requires a keyframe before resuming. */
    private func resetDecoder() {
        if let decoder { VTDecompressionSessionInvalidate(decoder) }
        decoder = nil
        formatDescription = nil
        needsKeyframe = true
    }

    /** Decodes a bounded packet with the current H.264 parameter sets. */
    private func decode(
        _ data: Data,
        timestamp: Int64,
        decodeTimestamp: Int64,
        rotation: Int,
        generation: UInt64
    ) {
        guard let units = Self.h264NALUnits(in: data) else {
            logDecoderIssue("invalid-h264-framing bytes=\(data.count)")
            resetDecoder()
            return
        }
        var parameterSetsChanged = false
        var hasPicture = false
        var isKeyframe = false
        for unit in units {
            let type = unit[unit.startIndex] & 0x1f
            switch type {
            case 7:
                parameterSetsChanged = parameterSetsChanged || sequenceParameterSet != unit
                sequenceParameterSet = unit
            case 8:
                parameterSetsChanged = parameterSetsChanged || pictureParameterSet != unit
                pictureParameterSet = unit
            case 1...5:
                hasPicture = true
                isKeyframe = isKeyframe || type == 5
            default:
                break
            }
        }
        if parameterSetsChanged { resetDecoder() }
        guard hasPicture, !needsKeyframe || isKeyframe else {
            return
        }
        if decoder == nil, !createDecoder() { return }
        guard let decoder, let formatDescription else {
            return
        }

        // Use length-prefixed NAL units; store SPS/PPS in the format
        // description.
        var sampleData = Data()
        sampleData.reserveCapacity(data.count + units.count * 4)
        for unit in units where ![7, 8].contains(Int(unit[unit.startIndex] & 0x1f)) {
            var length = UInt32(unit.count).bigEndian
            withUnsafeBytes(of: &length) { sampleData.append(contentsOf: $0) }
            sampleData.append(unit)
        }
        guard
            let sample = makeSampleBuffer(
                sampleData,
                format: formatDescription,
                timestamp: timestamp,
                decodeTimestamp: decodeTimestamp
            )
        else {
            resetDecoder()
            return
        }
        guard accepts(generation) else {
            return
        }
        let output = DecodedFrame()
        let result = VTDecompressionSessionDecodeFrame(
            decoder,
            sampleBuffer: sample,
            flags: [],
            infoFlagsOut: nil,
            outputHandler: { status, _, buffer, _, _ in
                output.status = status
                output.buffer = buffer
            }
        )
        guard result == noErr, output.status == noErr, let buffer = output.buffer else {
            logDecoderIssue("decode submit=\(result) output=\(output.status) hasImage=\(output.buffer != nil)")
            resetDecoder()
            return
        }
        needsKeyframe = false
        display(buffer, timestamp: timestamp, rotation: rotation, generation: generation)
    }

    /** Creates a decoder from supported sequence and picture parameter sets. */
    private func createDecoder() -> Bool {
        guard let sps = sequenceParameterSet, let pps = pictureParameterSet else {
            return false
        }
        var format: CMFormatDescription?
        let formatResult = sps.withUnsafeBytes { spsBytes -> OSStatus in
            pps.withUnsafeBytes { ppsBytes -> OSStatus in
                guard let spsBase = spsBytes.bindMemory(to: UInt8.self).baseAddress,
                    let ppsBase = ppsBytes.bindMemory(to: UInt8.self).baseAddress
                else {
                    return kVTParameterErr
                }
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault,
                    parameterSetCount: 2,
                    parameterSetPointers: [spsBase, ppsBase],
                    parameterSetSizes: [sps.count, pps.count],
                    nalUnitHeaderLength: 4,
                    formatDescriptionOut: &format
                )
            }
        }
        guard formatResult == noErr, let format else {
            logDecoderIssue("format status=\(formatResult)")
            return false
        }
        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
        guard dimensions.width > 0, dimensions.width <= 4096,
            dimensions.height > 0, dimensions.height <= 4096
        else {
            logDecoderIssue("unsupported-dimensions width=\(dimensions.width) height=\(dimensions.height)")
            return false
        }
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
        var session: VTDecompressionSession?
        let result = VTDecompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            formatDescription: format,
            decoderSpecification: nil,
            imageBufferAttributes: attributes as CFDictionary,
            outputCallback: nil,
            decompressionSessionOut: &session
        )
        guard result == noErr, let session else {
            logDecoderIssue("create-session status=\(result)")
            return false
        }
        _ = VTSessionSetProperty(session, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        decoder = session
        formatDescription = format
        return true
    }

    /** Copies compressed data into a timed VideoToolbox sample buffer. */
    private func makeSampleBuffer(
        _ data: Data,
        format: CMVideoFormatDescription,
        timestamp: Int64,
        decodeTimestamp: Int64
    ) -> CMSampleBuffer? {
        var block: CMBlockBuffer?
        let allocationResult = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: data.count,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: data.count,
            flags: 0,
            blockBufferOut: &block
        )
        guard allocationResult == noErr, let block else {
            logDecoderIssue("allocate-sample status=\(allocationResult)")
            return nil
        }
        let copyResult = data.withUnsafeBytes { bytes -> OSStatus in
            guard let base = bytes.baseAddress else {
                return kVTParameterErr
            }
            return CMBlockBufferReplaceDataBytes(
                with: base,
                blockBuffer: block,
                offsetIntoDestination: 0,
                dataLength: data.count
            )
        }
        guard copyResult == noErr else {
            logDecoderIssue("copy-sample status=\(copyResult)")
            return nil
        }
        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: CMTime(value: timestamp, timescale: 1_000_000),
            decodeTimeStamp: CMTime(value: decodeTimestamp, timescale: 1_000_000)
        )
        var size = data.count
        var sample: CMSampleBuffer?
        let result = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: block,
            formatDescription: format,
            sampleCount: 1,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &size,
            sampleBufferOut: &sample
        )
        guard result == noErr else {
            logDecoderIssue("create-sample status=\(result)")
            return nil
        }
        return sample
    }

    /** Throttles image conversion and displays current frames on main. */
    private func display(_ buffer: CVPixelBuffer, timestamp: Int64, rotation: Int, generation: UInt64) {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        guard isActive, isForeground, self.generation == generation,
            !displayPending, now - lastFrameTime >= 0.1
        else {
            lock.unlock()
            return
        }
        displayPending = true
        lastFrameTime = now
        lock.unlock()
        let image = CIImage(cvPixelBuffer: buffer)
        let scale = min(1, 640 / max(image.extent.width, image.extent.height))
        let preview = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rendered = context.createCGImage(preview, from: preview.extent)
        if rendered == nil { logDecoderIssue("image-conversion") }
        DispatchQueue.main.async { [self] in
            defer {
                lock.lock()
                displayPending = false
                lock.unlock()
            }
            guard accepts(generation), UIApplication.shared.applicationState == .active,
                timestamp >= lastDisplayedTimestamp, let rendered
            else {
                return
            }
            let orientation: UIImage.Orientation
            switch rotation {
            case 90: orientation = .right
            case 180: orientation = .down
            case 270: orientation = .left
            default: orientation = .up
            }
            imageView.image = UIImage(cgImage: rendered, scale: 1, orientation: orientation)
            lastDisplayedTimestamp = timestamp
        }
    }

    /** Extracts bounded NAL units from AVC or Annex B H.264 framing. */
    private static func h264NALUnits(in data: Data) -> [Data]? {
        data.withUnsafeBytes { storage in
            let bytes = storage.bindMemory(to: UInt8.self)
            guard let base = bytes.baseAddress, bytes.count >= 4 else {
                return nil
            }
            // Accept AVC lengths and three- or four-byte Annex B start codes.
            var units: [Data] = []
            var offset = 0
            while offset + 4 <= bytes.count, units.count < 256 {
                let length =
                    Int(bytes[offset]) << 24 | Int(bytes[offset + 1]) << 16
                    | Int(bytes[offset + 2]) << 8 | Int(bytes[offset + 3])
                let start = offset + 4
                guard length > 0, length <= bytes.count - start else {
                    break
                }
                let type = bytes[start] & 0x1f
                guard bytes[start] & 0x80 == 0, (1...23).contains(type) else {
                    break
                }
                units.append(Data(bytes: base.advanced(by: start), count: length))
                offset = start + length
            }
            if offset == bytes.count, !units.isEmpty { return units }
            units.removeAll(keepingCapacity: true)
            var payloadStart: Int?
            offset = 0
            while offset + 2 < bytes.count {
                var prefixSize = 0
                if bytes[offset] == 0, bytes[offset + 1] == 0 {
                    if bytes[offset + 2] == 1 {
                        prefixSize = 3
                    } else if offset + 3 < bytes.count, bytes[offset + 2] == 0, bytes[offset + 3] == 1 {
                        prefixSize = 4
                    }
                }
                guard prefixSize > 0 else {
                    offset += 1
                    continue
                }
                if let start = payloadStart {
                    guard offset > start, units.count < 255 else {
                        return nil
                    }
                    units.append(Data(bytes: base.advanced(by: start), count: offset - start))
                } else if bytes[..<offset].contains(where: { $0 != 0 }) {
                    return nil
                }
                payloadStart = offset + prefixSize
                offset += prefixSize
            }
            guard let start = payloadStart, start < bytes.count else {
                return nil
            }
            units.append(Data(bytes: base.advanced(by: start), count: bytes.count - start))
            guard
                units.allSatisfy({
                    guard let header = $0.first else {
                        return false
                    }
                    return header & 0x80 == 0 && (1...23).contains(header & 0x1f)
                })
            else {
                return nil
            }
            return units
        }
    }

    /** Emits at most five metadata-only decoder diagnostics in debug builds. */
    private func logDecoderIssue(_ detail: String) {
        #if DEBUG
            lock.lock()
            let shouldLog = loggedDecoderIssueCount < 5
            loggedDecoderIssueCount += shouldLog ? 1 : 0
            lock.unlock()
            if shouldLog {
                print("[DEBUG] [ScreenPreview] \(detail)")
            }
        #endif
    }
}

#if DEBUG
    private struct VoiceCallView_Previews: PreviewProvider {
        static var previews: some View {
            VoiceCallView(controller: VoiceCallController(), request: VoiceCallRequest(profile: .aiAssistant, settings: .init()))
        }
    }
#endif
