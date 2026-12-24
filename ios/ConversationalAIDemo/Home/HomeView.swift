// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import UIKit

/** HomeView presents character selection, settings, and call entry points. */
struct HomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    private let onClose: (() -> Void)?
    @State private var isClosingScene = false
    @State private var isApplicationActive = UIApplication.shared.applicationState == .active
    // Keep this in memory so the hint can replay on each app launch.
    @State private var hasSeenSwipeHintThisLaunch = false
    @StateObject private var callController: VoiceCallController
    @State private var callRequest: VoiceCallRequest?
    @State private var settingsProfile: CircleProfile?
    @State private var showsCharacterSelection = false
    @State private var showsConfigurationTests = false
    @State private var mode: AppSettings.Mode = .cascade
    @State private var profileCarousel = ProfileCarousel()
    @State private var departingProfile: ProfileCarousel.TemporaryProfile?
    @State private var settingsByProfile: [CircleProfile.ID: AppSettings] = [:]
    @State private var profileDrag: ProfileDrag?
    @State private var profileStripGeometry = ProfileStripGeometry()
    @State private var carouselTransitionID = UUID()
    @State private var swipeHintProgress: CGFloat = 0
    @State private var swipeHintOpacity: Double = 0
    @GestureState private var isProfileDragging = false

    /**
     ProfileDrag preserves gesture direction and normalized swipe progress.
     */
    private struct ProfileDrag {
        let id = UUID()
        let isHorizontal: Bool
        let translationWidth: CGFloat
        var progress: CGFloat
        var velocity: CGFloat = 0
        var sampleTranslation: CGFloat = 0
        var sampleTime: Date
    }

    private var dragProgress: CGFloat {
        profileDrag?.progress ?? -(swipeHintProgress * ProfileSwipeHintView.dragFraction)
    }

    private var shouldPlaySwipeHint: Bool {
        !hasSeenSwipeHintThisLaunch
            && (onClose == nil ? scenePhase == .active : isApplicationActive)
            && mode == .cascade
            && settingsProfile == nil
            && !showsCharacterSelection
            && !showsConfigurationTests
            && callRequest == nil
            && !isClosingScene
            && profileCarousel.regularProfiles.count > 1
    }

    private var cascadeProfile: CircleProfile {
        profileCarousel.selectedProfile
    }

    private var selectedProfile: CircleProfile {
        mode == .endToEnd ? .endToEnd : cascadeProfile
    }

    private var callSettings: AppSettings {
        let profile = selectedProfile
        var settings = settingsByProfile[profile.id] ?? profile.defaultSettings
        settings.mode = mode
        if settings.selectedCharacterID == nil { settings.selectedCharacterID = profile.id }
        return settings
    }

    /** Creates the shared call controller used by home-screen presentations. */
    init(
        onClose: (() -> Void)? = nil,
        screenShareConfiguration: VoiceCallController.ScreenShareConfiguration? = nil
    ) {
        self.onClose = onClose
        _callController = StateObject(wrappedValue: VoiceCallControllerFactory.make(screenShareConfiguration: screenShareConfiguration))
    }

    /** the character carousel and its settings and call presentations */
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 12) {
                    Text("BytePlus RTC Conversational AI")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    ProfileCirclesView(
                        carousel: profileCarousel,
                        dragProgress: dragProgress,
                        singleProfile: mode == .endToEnd ? .endToEnd : nil,
                        selectPosition: moveCarousel,
                        showAll: {
                            finishSwipeHint()
                            profileDrag = nil
                            departingProfile = nil
                            showsCharacterSelection = true
                        }
                    )
                    .frame(width: 300)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading) {
                        Text(selectedProfile.name)
                            .font(.title.bold())
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: 480)
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 8)
                .frame(
                    maxWidth: .infinity,
                    minHeight: geometry.size.height,
                    alignment: .bottom
                )
            }
            .demoScrollBounce()
            .contentShape(Rectangle())
            .simultaneousGesture(
                profileSwipe(width: geometry.size.width),
                including: mode == .cascade ? .all : .subviews
            )
        }
        .coordinateSpace(name: "ProfileSwipeSpace")
        .onPreferenceChange(ProfileStripGeometryKey.self) { profileStripGeometry = $0 }
        .demoSafeAreaInset(edge: .top, spacing: 0) {
            HStack {
                if let onClose {
                    Button {
                        finishSwipeHint()
                        isClosingScene = true
                        Task {
                            await callController.shutdown()
                            onClose()
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.title2)
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back to VideoOne")
                    .disabled(isClosingScene)
                }
                Spacer()

                // TODO: uncomment this to use it for RD self-test
                //  Button {
                //      finishSwipeHint()
                //      showsConfigurationTests = true
                //  } label: {
                //      Image(systemName: "checklist")
                //          .font(.title2)
                //          .frame(width: 44, height: 44)
                //          .foregroundColor(.white)
                //  }

                Button {
                    finishSwipeHint()
                    settingsProfile = cascadeProfile
                } label: {
                    Image(systemName: "gearshape")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                        .foregroundColor(.white)
                        .demoOverlay(alignment: .topTrailing) {
                            if !callSettings.isValid { SettingsValidationMarker() }
                        }
                }
                .accessibilityLabel("Settings")
                .accessibilityHint(callSettings.isValid ? "Edit call settings" : "Resolve the marked settings before calling.")
                .disabled(isClosingScene)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .demoSafeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                let settings = callSettings
                guard settings.isValid else {
                    return
                }
                finishSwipeHint()
                let profile = selectedProfile
                callRequest = VoiceCallRequest(profile: profile, settings: settings)
            } label: {
                Text("Call Now")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .demoBackground {
                        GeometryReader { _ in
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0x85 / 255.0, green: 0x58 / 255.0, blue: 0xFC / 255.0),
                                            Color(red: 0x58 / 255.0, green: 0x36 / 255.0, blue: 0xFF / 255.0),
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        }
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!callSettings.isValid || isClosingScene)
            .opacity(callSettings.isValid ? 1 : 0.5)
            .accessibilityHint(callSettings.isValid ? "Start a call" : "Resolve the marked settings before calling.")
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .frame(maxWidth: .infinity)
        }
        .demoBackground(alignment: .center) {
            profileBackground
        }
        .demoOverlay {
            ProfileSwipeHintView(progress: swipeHintProgress)
                .opacity(swipeHintOpacity)
                .accessibilityHidden(swipeHintOpacity == 0)
        }
        .sheet(item: $settingsProfile) { profile in
            SettingsView(
                cascadeSettings: cascadeSettingsBinding,
                endToEndSettings: settingsBinding(for: .endToEnd),
                mode: $mode,
                profileName: profile.name,
                profileID: profile.id
            )
            .id(profile.id)
            .preferredColorScheme(.dark)
            .demoSheetPresentation()
        }
        .sheet(isPresented: $showsCharacterSelection) {
            CharacterSelectionView(selectedProfile: cascadeProfile, select: selectProfile)
                .preferredColorScheme(.dark)
                .demoSheetPresentation()
        }
        .fullScreenCover(item: $callRequest) { request in
            VoiceCallView(
                controller: callController,
                request: request,
                cascadeSettings: cascadeSettingsBinding.wrappedValue,
                endToEndSettings: settingsBinding(for: .endToEnd).wrappedValue
            ) { cascade, endToEnd, selectedMode in
                cascadeSettingsBinding.wrappedValue = cascade
                settingsByProfile[.endToEnd] = endToEnd
                mode = selectedMode
            }
        }
        #if !VIDEOONE_EMBEDDED
        .fullScreenCover(isPresented: $showsConfigurationTests) {
            ConfigurationTestView(controller: callController)
        }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            isApplicationActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            isApplicationActive = false
        }
        .onChange(of: mode) { _ in
            finishSwipeHint()
            profileDrag = nil
            departingProfile = nil
        }
        .onChange(of: profileCarousel.position) { _ in
            finishSwipeHint()
        }
        .onChange(of: reduceMotion) { _ in
            finishSwipeHint()
        }
        .simultaneousGesture(
            TapGesture().onEnded { finishSwipeHint() }
        )
        .demoTask(id: shouldPlaySwipeHint) {
            guard shouldPlaySwipeHint else {
                return
            }
            await playSwipeHint()
        }
        .onChange(of: isProfileDragging) { isDragging in
            // Let onEnded commit first; only settle here for a cancelled gesture.
            if !isDragging, let cancelledID = profileDrag?.id {
                DispatchQueue.main.async {
                    guard !isProfileDragging, profileDrag?.id == cancelledID else { return }
                    settleCarousel(to: profileCarousel.position, velocity: 0)
                }
            }
        }
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
    }

    /** Plays a noncommitting swipe hint while the home screen is eligible. */
    @MainActor
    private func playSwipeHint() async {
        defer { resetSwipeHint() }
        do {
            try await Task.sleep(nanoseconds: 700 * 1_000_000)
            withAnimation(.easeOut(duration: 0.2)) {
                swipeHintOpacity = 1
            }
            if reduceMotion {
                try await Task.sleep(nanoseconds: 4 * 1_000_000_000)
            } else {
                try await Task.sleep(nanoseconds: 350 * 1_000_000)
                // Preview a small drag without ever committing a new profile.
                for _ in 0..<3 {
                    try Task.checkCancellation()
                    withAnimation(.easeInOut(duration: 0.8)) {
                        swipeHintProgress = 1
                    }
                    try await Task.sleep(nanoseconds: 800 * 1_000_000)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) {
                        swipeHintProgress = 0
                    }
                    try await Task.sleep(nanoseconds: 700 * 1_000_000)
                }
            }
            withAnimation(.easeOut(duration: 0.2)) {
                swipeHintOpacity = 0
            }
            try await Task.sleep(nanoseconds: 200 * 1_000_000)
            hasSeenSwipeHintThisLaunch = true
        } catch {
            // Cancel on interaction, dismissal, or backgrounding.
        }
    }

    /** Marks the swipe hint seen and clears its transient display state. */
    private func finishSwipeHint() {
        guard !hasSeenSwipeHintThisLaunch || swipeHintOpacity != 0 || swipeHintProgress != 0 else {
            return
        }
        hasSeenSwipeHintThisLaunch = true
        resetSwipeHint()
    }

    /** Clears hint progress and opacity without starting an animation. */
    private func resetSwipeHint() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            swipeHintProgress = 0
            swipeHintOpacity = 0
        }
    }

    private var profileBackground: some View {
        let carousel = profileCarousel
        let departing = departingProfile
        let isEndToEnd = mode == .endToEnd
        return SlidingBackground(
            position: isEndToEnd ? 0 : CGFloat(carousel.position) - dragProgress
        ) { position in
            let profile =
                isEndToEnd
                ? CircleProfile.endToEnd
                : carousel.profile(at: position, departingProfile: departing)
            Image(profile.image, bundle: DemoResources.bundle)
                .resizable()
                .aspectRatio(contentMode: profile.id == .customize || profile.characterLanguage == .other ? .fit : .fill)
                .id(profile.id)
                .transition(.identity)
        }
        .demoBackground(.black)
        .demoOverlay {
            GeometryReader { geometry in
                LinearGradient(
                    stops: [
                        .init(
                            color: Color(red: 83 / 255.0, green: 60 / 255.0, blue: 138 / 255.0).opacity(0),
                            location: 0.0433
                        ),
                        .init(
                            color: Color(red: 0, green: 5 / 255.0, blue: 40 / 255.0).opacity(0.66),
                            location: 0.4605
                        ),
                        .init(
                            color: Color(red: 0, green: 11 / 255.0, blue: 35 / 255.0).opacity(0.94),
                            location: 0.7452
                        ),
                        .init(color: .black, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: geometry.size.height * 0.7)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }

    /** Selects a picker character immediately and switches to cascade mode. */
    private func selectProfile(_ profile: CircleProfile) {
        finishSwipeHint()
        // A picker selection jumps directly; only swipes animate between
        // neighbors.
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            profileDrag = nil
            departingProfile = nil
            profileCarousel.select(profile)
            mode = .cascade
        }
    }

    /**
     Animates a carousel selection while retaining outgoing custom artwork.
     */
    private func moveCarousel(to position: Int) {
        guard position != profileCarousel.position else {
            if profileCarousel.temporaryProfile != nil {
                selectProfile(CircleProfile.at(position: position, in: profileCarousel.regularProfiles))
            }
            return
        }
        settleCarousel(to: position, velocity: 0)
    }

    private func settleCarousel(to position: Int, velocity: CGFloat) {
        finishSwipeHint()
        let start = CGFloat(profileCarousel.position) - dragProgress
        let displacement = CGFloat(position) - start
        let initialVelocity = abs(displacement) > 0.001 ? -velocity / displacement : 0
        let animation = Animation.interpolatingSpring(
            mass: 1, stiffness: 240, damping: 30,
            initialVelocity: Double(max(-12, min(12, initialVelocity)))
        )
        let outgoing = profileCarousel.temporaryProfile
        let transitionID = UUID()
        carouselTransitionID = transitionID
        if position != profileCarousel.position { departingProfile = outgoing }
        withAnimation(reduceMotion ? nil : animation) {
            if position != profileCarousel.position { profileCarousel.move(to: position) }
            profileDrag = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.7)) {
            if carouselTransitionID == transitionID {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    departingProfile = nil
                }
            }
        }
    }

    /** Binds saved settings to the character being edited. */
    private func settingsBinding(for profile: CircleProfile) -> Binding<AppSettings> {
        // Keep the edited character independent of carousel wraparound.
        Binding(
            get: { settingsByProfile[profile.id] ?? profile.defaultSettings },
            set: { settingsByProfile[profile.id] = $0 }
        )
    }

    private var cascadeSettingsBinding: Binding<AppSettings> {
        Binding(
            get: {
                let profile = cascadeProfile
                var settings = settingsByProfile[profile.id] ?? profile.defaultSettings
                settings.selectedCharacterID = profile.id
                // Settings and the home picker must restore the same edits.
                for (id, savedSettings) in settingsByProfile where id != .endToEnd {
                    settings.characterConfigurations[id] = savedSettings.characterConfiguration
                }
                return settings
            },
            set: { settings in
                // One confirmation saves all edited characters, not just the final selection.
                for (id, configuration) in settings.characterConfigurations {
                    guard let profile = CircleProfile.character(withID: id) else { continue }
                    var saved = settingsByProfile[id] ?? profile.defaultSettings
                    saved.characterConfiguration = configuration
                    settingsByProfile[id] = saved
                }
                let profile = settings.selectedCharacterID.flatMap { CircleProfile.character(withID: $0) } ?? cascadeProfile
                settingsByProfile[profile.id] = settings
                if profile.id != cascadeProfile.id {
                    selectProfile(profile)
                }
            }
        )
    }

    /** Creates a direction-locked gesture that previews and commits swipes. */
    private func profileSwipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .named("ProfileSwipeSpace"))
            .updating($isProfileDragging) { _, isDragging, _ in
                isDragging = true
            }
            .onChanged { value in
                finishSwipeHint()
                guard !isClosingScene, mode == .cascade, profileCarousel.regularProfiles.count > 1 else {
                    return
                }
                if profileDrag == nil {
                    departingProfile = nil
                }
                // Lock direction so vertical scrolling cannot become a swipe.
                var drag =
                    profileDrag
                    ?? ProfileDrag(
                        isHorizontal: abs(value.translation.width) > abs(value.translation.height),
                        translationWidth: profileStripGeometry.frame.contains(value.startLocation)
                            ? max(1, profileStripGeometry.step) : max(1, width),
                        progress: 0,
                        sampleTime: value.time
                    )
                if drag.isHorizontal {
                    let elapsed = value.time.timeIntervalSince(drag.sampleTime)
                    if elapsed > 0 {
                        drag.velocity = (value.translation.width - drag.sampleTranslation) / CGFloat(elapsed) / drag.translationWidth
                    }
                    drag.progress = min(1, max(-1, value.translation.width / drag.translationWidth))
                    drag.sampleTranslation = value.translation.width
                    drag.sampleTime = value.time
                }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    profileDrag = drag
                }
            }
            .onEnded { value in
                guard !isClosingScene, mode == .cascade, profileCarousel.regularProfiles.count > 1 else {
                    profileDrag = nil
                    return
                }
                let isHorizontal =
                    profileDrag?.isHorizontal
                    ?? (abs(value.translation.width) > abs(value.translation.height))
                let translationWidth = profileDrag?.translationWidth ?? max(1, width)
                var nextPosition = profileCarousel.position
                if isHorizontal {
                    let actual = value.translation.width / translationWidth
                    let projected = value.predictedEndTranslation.width / translationWidth
                    let travel = abs(actual) >= 0.25 ? actual : projected
                    if abs(travel) >= 0.25 {
                        nextPosition += travel < 0 ? 1 : -1
                    }
                }
                let velocity: CGFloat
                if let drag = profileDrag, value.time.timeIntervalSince(drag.sampleTime) < 0.1 {
                    velocity = drag.velocity
                } else {
                    velocity = 0
                }
                settleCarousel(to: nextPosition, velocity: isHorizontal ? velocity : 0)
            }
    }

}

#if DEBUG
private struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
    }
}
#endif
