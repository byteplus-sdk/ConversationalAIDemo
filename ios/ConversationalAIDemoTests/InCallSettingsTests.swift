import Foundation
import Testing
@testable import ConversationalAIDemo

@Suite("In-call settings and trial lifecycle")
@MainActor
struct InCallSettingsTests {
    @Test("Local controls and inactive character edits do not restart the agent")
    func localSettingsDoNotRestart() {
        let original = CircleProfile.aiAssistant.defaultSettings
        var updated = original
        updated.subtitles.toggle()
        updated.noiseReduction.toggle()
        updated.microphone = .init(portUID: "headset", name: "Headset")
        updated.characterConfigurations[.customize] = CircleProfile.customize.defaultSettings.characterConfiguration
        #expect(!updated.requiresCallRestart(comparedTo: original))
    }

    @Test("Failed microphone changes preserve the applied input and allow retry")
    func failedMicrophoneSelectionCanRetry() async {
        let controller = makeController()
        // An unreserved call ID rejects routing without touching the device's audio session.
        controller.microphoneSessionID = UUID().uuidString
        var settings = CircleProfile.aiAssistant.defaultSettings
        let originalMicrophone = settings.microphone
        settings.selectedCharacterID = CircleProfile.aiAssistant.id
        settings.microphone = .init(portUID: "unavailable", name: "Unavailable microphone")
        settings.subtitles = true
        let updated = VoiceCallRequest(profile: .aiAssistant, settings: settings)

        controller.stageSettings(updated)
        #expect(controller.microphoneSelection != nil)
        #expect(controller.request?.settings.microphone == originalMicrophone)
        await controller.microphoneSelection?.value
        #expect(controller.microphoneSelection == nil)
        #expect(controller.failureMessage == nil)
        #expect(controller.terminalError == nil)
        #expect(controller.request?.settings.microphone == originalMicrophone)
        #expect(controller.request?.settings.subtitles == true)
        #expect(controller.phase == .ready)

        controller.stageSettings(updated)
        #expect(controller.microphoneSelection != nil)
        await controller.microphoneSelection?.value
        #expect(controller.failureMessage == nil)
        #expect(controller.phase == .ready)
        #expect(controller.request?.settings.microphone == originalMicrophone)
        await controller.close()
    }

    @Test("Hangup cancels pending microphone changes without publishing a late error")
    func hangupCancelsMicrophoneSelection() async {
        let controller = makeController()
        controller.microphoneSessionID = UUID().uuidString
        var settings = CircleProfile.aiAssistant.defaultSettings
        settings.selectedCharacterID = CircleProfile.aiAssistant.id
        settings.microphone = .init(portUID: "headset", name: "Headset")
        controller.stageSettings(VoiceCallRequest(profile: .aiAssistant, settings: settings))
        let pendingSelection = controller.microphoneSelection
        #expect(pendingSelection != nil)

        controller.finish()
        await pendingSelection?.value
        await controller.cleanup?.value
        #expect(controller.microphoneSelection == nil)
        #expect(controller.microphoneSessionID == nil)
        #expect(controller.failureMessage == nil)
        #expect(controller.phase == .ended)
    }

    @Test("Recoverable errors leave the call active without displaying failure text")
    func recoverableErrorsStayInLogs() async {
        let controller = makeController()
        controller.reportRecoverableError("Camera unavailable.")
        controller.handleConversationEvent(
            #"{"ErrorInfo":{"ErrorCode":1004001,"Reason":"Temporary provider failure"},"Stage":{"Code":1},"RoundID":1}"#
        )
        #expect(controller.phase == .listening)
        #expect(controller.cleanup == nil)
        #expect(controller.terminalError == nil)
        #expect(controller.failureMessage == nil)
        await controller.close()
        #expect(controller.phase == .ended)
        #expect(controller.failureMessage == nil)
    }

    @Test("Terminal provider errors are displayed only after teardown")
    func terminalErrorsAppearAfterCleanup() async {
        let controller = makeController()
        controller.handleConversationEvent(
            #"{"ErrorInfo":{"ErrorCode":1000002,"Reason":"Invalid provider configuration"}}"#
        )
        #expect(controller.phase == .ending)
        #expect(controller.failureMessage == nil)
        await controller.cleanup?.value
        #expect(controller.phase == .failed)
        #expect(controller.failureMessage == "Agent error 1000002: Invalid provider configuration")
    }

    @Test("A call that cannot start displays its terminal failure after cleanup")
    func startupFailureIsDisplayed() async {
        let service = StubAgentService()
        service.shouldFailPrepare = true
        let controller = VoiceCallController(agentService: service)
        controller.prepare(VoiceCallRequest(profile: .endToEnd, settings: CircleProfile.endToEnd.defaultSettings))
        await controller.operation?.value
        await controller.cleanup?.value
        #expect(controller.phase == .failed)
        #expect(controller.failureMessage == "Test preparation failure")
    }

    @Test("Each agent-affecting setting requires a restart")
    func agentSettingsRequireRestart() {
        let original = CircleProfile.aiAssistant.defaultSettings
        let changes: [(inout AppSettings) -> Void] = [
            { $0.mode = .endToEnd },
            { $0.selectedCharacterID = .customize },
            { $0.prompt += "Updated instructions." },
            { $0.welcomeSpeech += "Updated greeting." },
            { $0.voiceType = .amazonPolly(voice: .matthew) },
            { $0.voiceInterruption.toggle() },
            { $0.deepThinking.toggle() },
            { $0.webSearch.toggle() },
            { $0.mcpItems.append(.init()) },
        ]
        for change in changes {
            var updated = original
            change(&updated)
            #expect(updated.requiresCallRestart(comparedTo: original))
        }
    }

    @Test("Restart edits use normal hangup and immediately reset subtitles and trial time")
    func restartEndsOldCall() async {
        let controller = makeController()
        controller.callDeadline = CallClock.now + 120
        controller.secondsRemaining = 120
        controller.isMuted = true
        controller.subtitlePlaybackPositions = ["1": 12]
        controller.interruptedRoundIDs = ["1"]
        controller.conversationRoundID = "1"
        controller.hasConversationState = true
        controller.handleSubtitleEvent(
            #"{"data":[{"userId":"local","text":"Old session","definite":true,"paragraph":true,"roundId":1}]}"#
        )
        #expect(!controller.subtitleLines.isEmpty)

        controller.stageSettings(changedRequest())
        #expect(controller.phase == .ending)
        #expect(controller.settingsRestartID != nil)
        #expect(controller.subtitleLines.isEmpty)
        #expect(controller.subtitleTurns.isEmpty)
        #expect(controller.subtitlePlaybackPositions.isEmpty)
        #expect(controller.interruptedRoundIDs.isEmpty)
        #expect(controller.conversationRoundID == nil)
        #expect(!controller.hasConversationState)
        #expect(controller.callDeadline == nil)
        #expect(controller.countdown == nil)
        #expect(controller.secondsRemaining == VoiceCallController.callDuration)

        await controller.cleanup?.value
        #expect(controller.phase == .ended)
        #expect(controller.request == nil)
        #expect(controller.identity == nil)
        #expect(controller.agentTask == nil)
        #expect(controller.operation == nil)
        #expect(controller.settingsRestartID != nil)
        await controller.close()
    }

    @Test("Closing settings starts a normal new call with the latest settings and a fresh trial")
    func settingsStartFreshCall() async {
        let service = StubAgentService()
        let controller = makeController(agentService: service)
        let oldTask = VoiceAgentTask(
            identity: RTCIdentity(appID: "test", roomID: "old", userID: "local"),
            mode: .cascade
        )
        controller.agentTask = oldTask
        controller.agentStartAttempted = true
        controller.isMuted = true
        controller.callDeadline = CallClock.now + 30
        controller.secondsRemaining = 30
        controller.stageSettings(changedRequest())

        let latest = VoiceCallRequest(profile: .endToEnd, settings: CircleProfile.endToEnd.defaultSettings)
        #expect(latest.settings.isValid)
        await controller.resumeAfterSettings(latest)
        #expect(service.stoppedTaskIDs == [oldTask.taskID])
        #expect(controller.phase == .connecting)
        #expect(controller.settingsRestartID == nil)
        #expect(controller.request?.settings == latest.settings)
        #expect(!controller.isMuted)
        #expect(!controller.cameraEnabled)
        #expect(!controller.screenShareEnabled)
        #expect(!controller.hasReachedCallLimit)
        #expect(controller.callDeadline == nil)
        #expect(controller.secondsRemaining == VoiceCallController.callDuration)
        #expect(controller.subtitleLines.isEmpty)
        await controller.close()
    }

    @Test("Hangup cancels a pending settings restart and resets the per-call trial")
    func hangupPreventsLateRestart() async {
        let controller = makeController()
        controller.callDeadline = CallClock.now + 60
        controller.secondsRemaining = 60
        controller.stageSettings(changedRequest())
        controller.finish()
        await controller.cleanup?.value
        await controller.resumeAfterSettings(changedRequest())
        #expect(controller.settingsRestartID == nil)
        #expect(controller.phase == .ended)
        #expect(controller.operation == nil)
        #expect(controller.callDeadline == nil)
        #expect(controller.secondsRemaining == VoiceCallController.callDuration)
    }

    @Test("Leaving after settings cleanup prevents a queued new call")
    func closePreventsRestartAfterCleanup() async {
        let controller = makeController()
        controller.stageSettings(changedRequest())
        await controller.cleanup?.value
        #expect(controller.phase == .ended)
        await controller.close()
        await controller.resumeAfterSettings(changedRequest())
        #expect(controller.settingsRestartID == nil)
        #expect(controller.operation == nil)
        #expect(controller.phase == .ended)
    }

    @Test("A failed stop prevents launching a second agent")
    func failedStopPreventsRestart() async {
        let service = StubAgentService()
        service.shouldFailStop = true
        let controller = makeController(agentService: service)
        controller.agentTask = VoiceAgentTask(
            identity: RTCIdentity(appID: "test", roomID: "old", userID: "local"),
            mode: .cascade
        )
        controller.agentStartAttempted = true
        controller.stageSettings(changedRequest())
        await controller.resumeAfterSettings(changedRequest())
        #expect(controller.phase == .failed)
        #expect(controller.settingsRestartID == nil)
        #expect(controller.operation == nil)
        #expect(controller.terminalError != nil)
        #expect(controller.failureMessage == controller.terminalError)
        await controller.close()
    }

    @Test("The active trial ticks down and ends the call at its deadline")
    func trialCountsDownAndExpires() async {
        let controller = makeController()
        controller.callDeadline = CallClock.now + 90
        controller.updateCallLimit()
        #expect((89...90).contains(controller.secondsRemaining))
        controller.callDeadline = CallClock.now - 1
        controller.updateCallLimit()
        #expect(controller.hasReachedCallLimit)
        #expect(controller.settingsRestartID == nil)
        await controller.cleanup?.value
        #expect(controller.phase == .ended)
        #expect(controller.operation == nil)
        #expect(controller.secondsRemaining == VoiceCallController.callDuration)
    }

    @Test("Repeated ready callbacks do not extend the new call deadline")
    func repeatedReadyKeepsDeadline() async {
        let controller = makeController()
        controller.agentTask = VoiceAgentTask(
            identity: RTCIdentity(appID: "test", roomID: "test", userID: "local"),
            mode: .cascade
        )
        controller.agentReady()
        let deadline = controller.callDeadline
        #expect(deadline != nil)
        #expect(controller.countdown != nil)
        controller.agentReady()
        #expect(controller.callDeadline == deadline)
        await controller.close()
    }

    private func makeController(agentService: StubAgentService? = nil) -> VoiceCallController {
        let controller = VoiceCallController(agentService: agentService ?? StubAgentService())
        controller.request = VoiceCallRequest(profile: .aiAssistant, settings: CircleProfile.aiAssistant.defaultSettings)
        controller.identity = RTCIdentity(appID: "test", roomID: "test", userID: "local")
        controller.phase = .ready
        return controller
    }

    private func changedRequest() -> VoiceCallRequest {
        var settings = CircleProfile.aiAssistant.defaultSettings
        settings.selectedCharacterID = CircleProfile.aiAssistant.id
        settings.prompt += "Updated instructions."
        return VoiceCallRequest(profile: .aiAssistant, settings: settings)
    }

    @MainActor
    private final class StubAgentService: VoiceAgentServing {
        var stoppedTaskIDs: [String] = []
        var shouldFailStop = false
        var shouldFailPrepare = false

        func prepare(settings: AppSettings) async throws -> VoiceAgentConfiguration {
            if shouldFailPrepare { throw CallError(message: "Test preparation failure") }
            // Let startup be inspected without prompting for permission or joining RTC.
            // Normal close cancels this wait immediately.
            try await Task.sleep(nanoseconds: 60 * 1_000_000_000)
            throw CancellationError()
        }

        func start(task: VoiceAgentTask, configuration: VoiceAgentConfiguration) async throws {}

        func stop(task: VoiceAgentTask) async throws {
            stoppedTaskIDs.append(task.taskID)
            if shouldFailStop { throw CallError(message: "Test stop failure") }
        }
    }
}
