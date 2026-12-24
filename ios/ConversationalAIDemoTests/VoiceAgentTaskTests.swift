import Foundation
import Testing
@testable import ConversationalAIDemo

/** A task preserves its RTC identity and exposes only the identifiers needed for backend lifecycle operations. */
@Suite("VoiceAgentTask contracts")
struct VoiceAgentTaskTests {
    @Suite("Actions and identity")
    struct ActionsAndIdentityTests {
        @Test(
            "Actions follow the task mode",
            arguments: [
                (AppSettings.Mode.cascade, "StartVoiceChat", "StopVoiceChat"),
                (.endToEnd, "StartVoiceChatWithRealtimeAPI", "StopVoiceChatWithRealtimeAPI"),
            ]
        )
        func usesModeSpecificStartAndStopActions(mode: AppSettings.Mode, start: String, stop: String) {
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: mode)
            #expect(task.startAction == start)
            #expect(task.stopAction == stop)
        }

        @Test("Cleanup body refers to this exact task and contains no credentials")
        func stopBodyContainsExactTaskAndRTCIdentifiers() {
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)
            ConfigurationTestFixtures.expectJSONEqual(
                task.stopBody,
                [
                    "AppId": "test-app", "RoomId": "test-room", "TaskId": task.taskID,
                ]
            )
            #expect(task.stopBody["Token"] == nil)
            #expect(task.stopBody["UserId"] == nil)
        }

        @Test("Tasks and agent users receive distinct valid identifiers")
        func generatesDistinctValidTaskAndAgentIDs() {
            let tasks = (0..<32).map { _ in VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade) }
            #expect(Set(tasks.map(\.taskID)).count == tasks.count)
            #expect(Set(tasks.map(\.agentUserID)).count == tasks.count)
            for task in tasks {
                #expect(UUID(uuidString: task.taskID) != nil)
                #expect(task.agentUserID.hasPrefix("agent_"))
                #expect(UUID(uuidString: String(task.agentUserID.dropFirst("agent_".count))) != nil)
                #expect(task.agentUserID != task.identity.userID)
            }
        }

        @Test("Construction preserves every supplied RTC identity field", arguments: [AppSettings.Mode.cascade, .endToEnd])
        func preservesSuppliedRTCIdentity(mode: AppSettings.Mode) {
            let identity = RTCIdentity(appID: "test-app", roomID: "livekit-test-room", userID: "test-user", routing: .realtimeTest)
            let task = VoiceAgentTask(identity: identity, mode: mode)
            #expect(task.identity == identity)
            #expect(task.mode == mode)
        }
    }
}
