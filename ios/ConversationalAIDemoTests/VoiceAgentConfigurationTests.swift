import Foundation
import Testing
@testable import ConversationalAIDemo

/** Prepared payloads preserve identity and unrelated fields while enforcing mode and capture capability contracts. */
@Suite("VoiceAgentConfiguration contracts")
struct VoiceAgentConfigurationTests {
    @Suite("Start envelope")
    struct StartEnvelopeTests {
        @Test("Cascade envelope uses exact API casing and enables state callbacks")
        func cascadeUsesConfigAndUppercaseUserID() throws {
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)
            let config = VoiceAgentConfiguration(mode: .cascade, configuration: ["marker": "cascade"], welcomeMessage: "Hello")
            let body = try config.startBody(for: task)
            ConfigurationTestFixtures.expectJSONEqual(
                body,
                [
                    "AppId": "test-app", "RoomId": "test-room", "TaskId": task.taskID,
                    "Config": ["marker": "cascade"],
                    "AgentConfig": [
                        "UserID": task.agentUserID, "TargetUserID": ["test-user"], "WelcomeMessage": "Hello",
                        "EnableConversationStateCallback": true,
                    ],
                ]
            )
        }

        @Test("Realtime envelope uses the hosted proxy identities and callbacks")
        func realtimeUsesProxyCallerAndAgentUserIDs() throws {
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .endToEnd)
            let config = VoiceAgentConfiguration(mode: .endToEnd, configuration: ["Provider": "gpt-openai"], welcomeMessage: "Hello")
            let body = try config.startBody(for: task)
            ConfigurationTestFixtures.expectJSONEqual(
                body,
                [
                    "AppId": "test-app", "RoomId": "test-room", "TaskId": task.taskID, "UserId": "test-user",
                    "LLMConfig": ["Provider": "gpt-openai"],
                    "AgentConfig": [
                        "UserID": task.agentUserID, "TargetUserID": ["test-user"], "WelcomeMessage": "Hello",
                        "EnableConversationStateCallback": true,
                    ],
                ]
            )
        }

        @Test("A task and configuration must use the same mode", arguments: [AppSettings.Mode.cascade, .endToEnd])
        func rejectsTaskModeMismatch(mode: AppSettings.Mode) {
            let other: AppSettings.Mode = mode == .cascade ? .endToEnd : .cascade
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: other)
            let config = VoiceAgentConfiguration(mode: mode, configuration: [:], welcomeMessage: "")
            #expect(throws: CallError.self) { try config.startBody(for: task) }
        }

        @Test("Only realtime attaches a separate top-level avatar")
        func attachesTopLevelAvatarOnlyToRealtime() throws {
            let avatar: [String: Any] = ["Enabled": true, "Provider": "Akool"]
            let realtime = VoiceAgentConfiguration(mode: .endToEnd, configuration: [:], welcomeMessage: "", avatarConfiguration: avatar)
            let realtimeTask = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .endToEnd)
            let realtimeBody = try realtime.startBody(for: realtimeTask)
            ConfigurationTestFixtures.expectJSONEqual(try #require(realtimeBody["AvatarConfig"] as? [String: Any]), avatar)
            let cascade = VoiceAgentConfiguration(
                mode: .cascade,
                configuration: ["AvatarConfig": avatar],
                welcomeMessage: "",
                avatarConfiguration: avatar
            )
            let cascadeTask = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)
            let cascadeBody = try cascade.startBody(for: cascadeTask)
            #expect(cascadeBody["AvatarConfig"] == nil)
            let config = try #require(cascadeBody["Config"] as? [String: Any])
            ConfigurationTestFixtures.expectJSONEqual(try #require(config["AvatarConfig"] as? [String: Any]), avatar)
        }
    }

    @Suite("Vision policy")
    struct VisionPolicyTests {
        @Test("Only a valid enabled cascade capability admits model vision")
        func allowsVisionOnlyForEnabledCascadeCapability() {
            let enabled: [String: Any] = ["LLMConfig": ["VisionConfig": ["Enable": true]]]
            #expect(VoiceAgentConfiguration(mode: .cascade, configuration: enabled, welcomeMessage: "").allowsVideoUnderstanding)
            #expect(!VoiceAgentConfiguration(mode: .endToEnd, configuration: enabled, welcomeMessage: "").allowsVideoUnderstanding)
            for configuration: [String: Any] in [
                [:], ["LLMConfig": "invalid"], ["LLMConfig": [:]], ["LLMConfig": ["VisionConfig": "invalid"]],
                ["LLMConfig": ["VisionConfig": [:]]], ["LLMConfig": ["VisionConfig": ["Enable": false]]],
                ["LLMConfig": ["VisionConfig": ["Enable": "true"]]],
            ] {
                #expect(!VoiceAgentConfiguration(mode: .cascade, configuration: configuration, welcomeMessage: "").allowsVideoUnderstanding)
            }
        }

        @Test("Disabling input creates an audio-only value without mutating the original")
        func disablingInputProducesAudioOnlyCopy() {
            let original = VoiceAgentConfiguration(
                mode: .cascade,
                configuration: ["LLMConfig": ["VisionConfig": ["Enable": true]]],
                welcomeMessage: ""
            )
            let changed = original.withVideoInputEnabled(false)
            #expect(!changed.allowsVideoUnderstanding)
            #expect(original.allowsVideoUnderstanding)
            ConfigurationTestFixtures.expectJSONEqual(changed.configuration, ["LLMConfig": ["VisionConfig": ["Enable": false]]])
        }

        @Test("Capture enablement cannot grant disabled or absent capability")
        func enablingInputCannotOverrideDisabledCapability() {
            for configuration: [String: Any] in [
                [:], ["LLMConfig": ["VisionConfig": ["Enable": false]]],
            ] {
                let original = VoiceAgentConfiguration(mode: .cascade, configuration: configuration, welcomeMessage: "")
                let changed = original.withVideoInputEnabled(true)
                #expect(!changed.allowsVideoUnderstanding)
                ConfigurationTestFixtures.expectJSONEqual(changed.configuration, configuration)
            }
        }

        @Test("Capture adjustment changes only vision enablement and is idempotent")
        func captureAdjustmentPreservesOtherConfiguration() throws {
            let payload: [String: Any] = [
                "LLMConfig": ["SystemMessages": ["Prompt"], "VisionConfig": ["Enable": true, "SnapshotConfig": ["StreamType": 0]]],
                "ASRConfig": ["Provider": "test"], "other": "preserved",
            ]
            let original = VoiceAgentConfiguration(
                mode: .cascade,
                configuration: payload,
                welcomeMessage: "Hello",
                avatarConfiguration: ["Enabled": true]
            )
            let changed = original.withVideoInputEnabled(false)
            var expected = payload
            expected["LLMConfig"] = ["SystemMessages": ["Prompt"], "VisionConfig": ["Enable": false, "SnapshotConfig": ["StreamType": 0]]]
            ConfigurationTestFixtures.expectJSONEqual(changed.configuration, expected)
            ConfigurationTestFixtures.expectJSONEqual(changed.withVideoInputEnabled(false).configuration, expected)
            #expect(changed.welcomeMessage == "Hello")
            ConfigurationTestFixtures.expectJSONEqual(try #require(changed.avatarConfiguration), ["Enabled": true])
            #expect(changed.mode == .cascade)
            let realtime = VoiceAgentConfiguration(mode: .endToEnd, configuration: payload, welcomeMessage: "Hello")
            ConfigurationTestFixtures.expectJSONEqual(realtime.withVideoInputEnabled(true).configuration, payload)
        }
    }
}
