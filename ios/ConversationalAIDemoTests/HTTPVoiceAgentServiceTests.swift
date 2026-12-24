import Foundation
import Testing
@testable import ConversationalAIDemo

/** Agent HTTP contracts are verified through the real service with fully intercepted requests and synthetic replies. */
@Suite("HTTPVoiceAgentService contracts", .timeLimit(.minutes(1)))
struct HTTPVoiceAgentServiceTests {
    @Suite("Requests")
    @MainActor
    struct RequestTests {
        @Test("Every supported action determines its request brief and call type", arguments: AgentHTTPContract.all)
        func mapsEverySupportedActionToBriefAndCallType(contract: AgentHTTPContract) throws {
            let request = try makeRequest(action: contract.action)
            let requestURL = try #require(request.url)
            let components = try #require(URLComponents(url: requestURL, resolvingAgainstBaseURL: false))
            #expect(components.queryItems?.first { $0.name == "Brief" }?.value == contract.brief)
            let body = try HTTPTestSession.body(of: request)
            #expect(body["CallType"] as? String == contract.callType)
        }

        @Test("Unknown actions cannot construct a backend request")
        func rejectsUnsupportedAction() {
            #expect(throws: CallError.self) { try makeRequest(action: "UnknownAction") }
        }

        @Test("Agent requests use POST JSON, timeout, environment, and pinned API version")
        func setsPOSTJSONTimeoutEnvironmentAndAPIVersion() throws {
            let request = try makeRequest(action: "StartVoiceChat")
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval == 30)
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            let requestURL = try #require(request.url)
            let components = try #require(URLComponents(url: requestURL, resolvingAgainstBaseURL: false))
            #expect(components.path == "/agent")
            #expect(
                components.queryItems == [
                    URLQueryItem(name: "Env", value: "test-environment"),
                    URLQueryItem(name: "Brief", value: "start"),
                    URLQueryItem(name: "Version", value: "2025-05-01"),
                ]
            )
        }

        @Test("Realtime adds test routing without leaking it into production", arguments: AgentHTTPContract.all)
        func addsRealtimeQueryAndPPEHeadersOnlyForRealtime(contract: AgentHTTPContract) throws {
            let request = try makeRequest(action: contract.action)
            let requestURL = try #require(request.url)
            let url = try #require(URLComponents(url: requestURL, resolvingAgainstBaseURL: false))
            let realtime = contract.callType == "realtime"
            #expect(url.queryItems?.first { $0.name == "RtcEnv" }?.value == (realtime ? "test" : nil))
            #expect(url.queryItems?.first { $0.name == "CallType" }?.value == (realtime ? "realtime" : nil))
            #expect(request.value(forHTTPHeaderField: "x-use-ppe") == (realtime ? "1" : nil))
            #expect(request.value(forHTTPHeaderField: "x-tt-env") == (realtime ? "ppe_test_bp_voicechat" : nil))
        }

        @Test("Caller payload cannot override the action's routing", arguments: AgentHTTPContract.all)
        func overwritesConflictingPayloadCallType(contract: AgentHTTPContract) throws {
            let input: [String: Any] = ["CallType": "conflicting", "AppId": "test-app"]
            let request = try makeRequest(action: contract.action, body: input)
            #expect(try HTTPTestSession.body(of: request)["CallType"] as? String == contract.callType)
            #expect(input["CallType"] as? String == "conflicting")
        }

        @Test("JSON serialization preserves task identifiers and nested configuration")
        func preservesTaskFieldsWhileSerializingJSON() throws {
            let request = try makeRequest(
                action: "StartVoiceChat",
                body: [
                    "AppId": "test-app", "RoomId": "test-room", "TaskId": "test-task", "Config": ["enabled": true],
                ]
            )
            ConfigurationTestFixtures.expectJSONEqual(
                try HTTPTestSession.body(of: request),
                [
                    "AppId": "test-app", "RoomId": "test-room", "TaskId": "test-task", "Config": ["enabled": true], "CallType": "voicechat",
                ]
            )
        }

        @Test("Nonfinite JSON values cannot produce a request body")
        func rejectsUnserializablePayload() {
            #expect(throws: (any Error).self) { try makeRequest(action: "StartVoiceChat", body: ["invalid": Double.infinity]) }
        }

        private func makeRequest(action: String, body: [String: Any] = [:]) throws -> URLRequest {
            let url = try #require(URL(string: "https://agent.example.com/agent"))
            return try HTTPVoiceAgentService.makeRequest(action: action, body: body, baseURL: url, environment: "test-environment")
        }
    }

    @Suite("Diagnostics")
    @MainActor
    struct DiagnosticTests {
        @Test("Diagnostic context preserves synthesis settings and excludes credentials and conversation content")
        func diagnosticsUseAllowlistedRequestFields() throws {
            let fields = HTTPVoiceAgentService.diagnosticRequestFields([
                "RoomId": "test-room", "TaskId": "test-task",
                "AgentConfig": ["WelcomeMessage": "sensitive-greeting"],
                "Config": [
                    "TTSConfig": [
                        "Provider": "amazon",
                        "ProviderParams": [
                            "VoiceID": "Matthew", "Region": "us-east-1", "Language": "en-US",
                            "APIKey": "sensitive-key", "SecretAccessKey": "sensitive-secret",
                        ],
                    ],
                    "LLMConfig": [
                        "SystemMessages": ["sensitive-prompt"], "APIKey": "sensitive-llm-key",
                        "VisionConfig": ["Enable": true],
                        "MCP": [["Name": "calendar", "URL": "https://tools.example.com/sensitive-token"]],
                    ],
                    "SubtitleConfig": ["SubtitleMode": 1], "InterruptMode": 0,
                ],
            ])
            ConfigurationTestFixtures.expectJSONEqual(
                fields,
                [
                    "roomID": "test-room", "taskID": "test-task",
                    "ttsProvider": "amazon", "ttsVoice": "Matthew", "ttsRegion": "us-east-1", "ttsLanguage": "en-US",
                    "subtitleMode": 1, "interruptMode": 0, "visionEnabled": true, "mcpCount": 1,
                ]
            )
            let json = try JSONSerialization.data(withJSONObject: fields)
            #expect(!String(decoding: json, as: UTF8.self).contains("sensitive-"))
        }

        @Test(
            "Diagnostic reasons redact common credential formats",
            arguments: [
                ("Authorization: Bearer synthetic-secret", "synthetic-secret"),
                (#"{"api_key":"synthetic-secret"}"#, "synthetic-secret"),
                ("SecretAccessKey='synthetic-secret'", "synthetic-secret"),
                ("password=synthetic-secret", "synthetic-secret"),
                ("failed https://user:synthetic-secret@example.com/path?token=private", "synthetic-secret"),
                ("token=\"synthetic-secret with spaces\"", "synthetic-secret"),
            ]
        )
        func redactsCredentialBearingErrorText(text: String, secret: String) {
            let redacted = HTTPVoiceAgentService.diagnosticText(text)
            #expect(!redacted.contains(secret))
            #expect(redacted.contains("[redacted"))
        }

        @Test("HTTP2 GOAWAY evidence is preserved and oversized errors are bounded")
        func preservesProtocolEvidenceAndBoundsText() {
            let reason = """
                tts:request amazon TTS error. message: http2: server sent GOAWAY and closed the connection. \
                ErrCode: PROTOCOL_ERROR, debug="stream 3 does not exist for inbound frame DATA, endOfStream=true"
                """
            #expect(HTTPVoiceAgentService.diagnosticText(reason) == reason)
            #expect(HTTPVoiceAgentService.diagnosticText(String(repeating: "x", count: 4096)).count == 2048)
        }
    }

    @Suite("Response validation")
    @MainActor
    struct ResponseValidationTests {
        @Test("Both confirmed success values are accepted", arguments: AgentHTTPContract.all)
        func acceptsSuccessAndOKForSupportedActions(contract: AgentHTTPContract) throws {
            for result in ["success", "ok"] {
                let data = try JSONSerialization.data(withJSONObject: ["ResponseMetadata": [:], "Result": result])
                try HTTPVoiceAgentService.validateResponse(data, statusCode: 200, action: contract.action)
            }
        }

        @Test("Metadata-only success is exclusive to realtime stop")
        func acceptsMetadataOnlyForRealtimeStop() throws {
            let data = try JSONSerialization.data(withJSONObject: ["ResponseMetadata": [:]])
            try HTTPVoiceAgentService.validateResponse(data, statusCode: 204, action: "StopVoiceChatWithRealtimeAPI")
            for action in ["StartVoiceChat", "StopVoiceChat", "StartVoiceChatWithRealtimeAPI"] {
                #expect(throws: CallError.self) { try HTTPVoiceAgentService.validateResponse(data, statusCode: 200, action: action) }
            }
        }

        @Test(
            "Malformed envelopes and missing metadata are rejected",
            arguments: [
                "not JSON", "[]", "{\"Result\":\"success\"}", "{\"ResponseMetadata\":null,\"Result\":\"success\"}",
            ]
        )
        func rejectsMalformedEnvelopeOrMissingMetadata(text: String) {
            #expect(throws: CallError.self) {
                try HTTPVoiceAgentService.validateResponse(Data(text.utf8), statusCode: 200, action: "StartVoiceChat")
            }
        }

        @Test("A success string cannot override an HTTP failure", arguments: [199, 300, 400, 401, 500])
        func rejectsNon2xxEvenWithSuccessResult(status: Int) throws {
            let data = try JSONSerialization.data(withJSONObject: ["ResponseMetadata": [:], "Result": "success"])
            #expect(throws: CallError.self) { try HTTPVoiceAgentService.validateResponse(data, statusCode: status, action: "StartVoiceChat") }
        }

        @Test("Backend error context is preserved even with a successful HTTP status")
        func reportsMetadataErrorCodeStatusAndRequestID() throws {
            let data = try JSONSerialization.data(withJSONObject: [
                "ResponseMetadata": ["Error": ["Code": "SyntheticFailure"], "RequestId": "test-request"], "Result": "success",
            ])
            do {
                try HTTPVoiceAgentService.validateResponse(data, statusCode: 200, action: "StartVoiceChat")
                Issue.record("Backend error must not be treated as success.")
            } catch {
                #expect(error.localizedDescription == "StartVoiceChat: SyntheticFailure (HTTP 200, request test-request).")
            }
        }

        @Test("Incomplete error metadata has explicit fallbacks")
        func usesFallbackErrorCodeAndRequestIDWhenMissing() throws {
            let data = try JSONSerialization.data(withJSONObject: ["ResponseMetadata": ["Error": [:]]])
            do {
                try HTTPVoiceAgentService.validateResponse(data, statusCode: 503, action: "StopVoiceChat")
                Issue.record("An empty backend error object still means failure.")
            } catch {
                #expect(error.localizedDescription == "StopVoiceChat: UnknownError (HTTP 503, request unavailable).")
            }
        }

        @Test("Unrecognized or wrong-typed results cannot confirm success")
        func rejectsUnexpectedOrWrongTypedResult() throws {
            for result: Any in ["failed", "Success", NSNull(), 123, [:] as [String: Any]] {
                let data = try JSONSerialization.data(withJSONObject: ["ResponseMetadata": [:], "Result": result])
                #expect(throws: CallError.self) {
                    try HTTPVoiceAgentService.validateResponse(data, statusCode: 200, action: "StartVoiceChat")
                }
            }
        }
    }

    @Suite("Async service")
    @MainActor
    struct AsyncServiceTests {
        @Test("Prepare resolves the exact supplied settings without networking")
        func preparePassesSettingsToResolverAndBuildsConfiguration() async throws {
            let transport = try HTTPTestSession(replies: [])
            var received: [AppSettings] = []
            let service = HTTPVoiceAgentService(
                session: transport.session,
                resolvedConfiguration: {
                    received.append($0)
                    return ConfigurationTestFixtures.resolved()
                },
                baseURL: transport.baseURL
            )
            let settings = ConfigurationTestFixtures.cascade()
            let built = try await service.prepare(settings: settings)
            #expect(received == [settings])
            #expect(built.mode == .cascade)
            #expect(built.welcomeMessage == settings.welcomeSpeech)
            #expect(built.configuration["LLMConfig"] is [String: Any])
            #expect(transport.requests.isEmpty)
        }

        @Test("Resolver failure and cancellation cannot produce a prepared configuration")
        func preparePropagatesResolverFailureAndCancellation() async throws {
            let transport = try HTTPTestSession(replies: [])
            let failed = HTTPVoiceAgentService(
                session: transport.session,
                resolvedConfiguration: { _ in
                    throw CallError(message: "Synthetic resolver failure.")
                },
                baseURL: transport.baseURL
            )
            do {
                _ = try await failed.prepare(settings: ConfigurationTestFixtures.cascade())
                Issue.record("Resolver error must reach the caller.")
            } catch {
                #expect(error.localizedDescription == "Synthetic resolver failure.")
            }
            let cancelled = HTTPVoiceAgentService(
                session: transport.session,
                resolvedConfiguration: { _ in
                    withUnsafeCurrentTask { $0?.cancel() }
                    return ConfigurationTestFixtures.resolved()
                },
                baseURL: transport.baseURL
            )
            let operation = Task { try await cancelled.prepare(settings: ConfigurationTestFixtures.cascade()) }
            await #expect(throws: CancellationError.self) { try await operation.value }
            #expect(transport.requests.isEmpty)
        }

        @Test("Start and stop refer to the same exact task", arguments: [AppSettings.Mode.cascade, .endToEnd])
        func startAndStopUseExactTaskEnvelope(mode: AppSettings.Mode) async throws {
            let transport = try HTTPTestSession(replies: [
                .json(["ResponseMetadata": [:], "Result": "success"]), .json(["ResponseMetadata": [:], "Result": "ok"]),
            ])
            let service = HTTPVoiceAgentService(session: transport.session, baseURL: transport.baseURL, environment: "test-environment")
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: mode)
            let config = VoiceAgentConfiguration(mode: mode, configuration: ["test": true], welcomeMessage: "Test greeting")
            try await service.start(task: task, configuration: config)
            try await service.stop(task: task)
            let requests = transport.requests
            #expect(requests.count == 2)
            let start = try HTTPTestSession.body(of: try #require(requests.first))
            let stop = try HTTPTestSession.body(of: try #require(requests.last))
            for body in [start, stop] {
                #expect(body["AppId"] as? String == task.identity.appID)
                #expect(body["RoomId"] as? String == task.identity.roomID)
                #expect(body["TaskId"] as? String == task.taskID)
            }
            let agent = try #require(start["AgentConfig"] as? [String: Any])
            #expect(agent["UserID"] as? String == task.agentUserID)
            #expect(agent["UserId"] == nil)
            #expect(agent["TargetUserID"] as? [String] == [task.identity.userID])
            #expect(agent["WelcomeMessage"] as? String == "Test greeting")
            #expect(agent["EnableConversationStateCallback"] as? Bool == true)
            #expect(start["UserId"] as? String == (mode == .endToEnd ? task.identity.userID : nil))
            #expect(stop["AgentConfig"] == nil)
            #expect(stop["UserId"] == nil)
        }

        @Test("Realtime prepare and start preserve the hosted proxy contract for every voice", arguments: ConfigurationTestFixtures.realtimeVoices)
        func realtimeStartUsesHostedProxyContract(voice: RealtimeVoice, requestID: String) async throws {
            let transport = try HTTPTestSession(replies: [
                .json(["ResponseMetadata": [:], "Result": "ok"])
            ])
            let service = HTTPVoiceAgentService(session: transport.session, baseURL: transport.baseURL)
            var settings = CircleProfile.endToEnd.defaultSettings
            settings.voiceType = .realtime(voice: voice)
            let config = try await service.prepare(settings: settings)
            let identity = RTCIdentity(
                appID: "test-app",
                roomID: "livekit-test-test",
                userID: "test-user",
                routing: .realtimeTest
            )
            let task = VoiceAgentTask(identity: identity, mode: .endToEnd)
            try await service.start(task: task, configuration: config)

            #expect(transport.requests.count == 1)
            let request = try #require(transport.requests.first)
            let body = try HTTPTestSession.body(of: request)
            ConfigurationTestFixtures.expectJSONEqual(
                body,
                [
                    "AppId": identity.appID, "RoomId": identity.roomID, "TaskId": task.taskID,
                    "UserId": identity.userID, "CallType": "realtime",
                    "AgentConfig": [
                        "UserID": task.agentUserID, "TargetUserID": [identity.userID],
                        "WelcomeMessage": settings.welcomeSpeech, "EnableConversationStateCallback": true,
                    ],
                    "LLMConfig": [
                        "Provider": "gpt-openai", "Voice": requestID, "Instructions": settings.prompt, "Url": "",
                    ],
                ]
            )
            #expect(!settings.welcomeSpeech.isEmpty)
            #expect(request.value(forHTTPHeaderField: "x-tt-env") == "ppe_test_bp_voicechat")
            #expect(request.value(forHTTPHeaderField: "x-use-ppe") == "1")
        }

        @Test("Polly sends fast subtitles with either visibility and capture state", arguments: AmazonPollyVoice.allCases)
        func pollyStartAlwaysSendsFastSubtitles(voice: AmazonPollyVoice) async throws {
            let reply = try HTTPStubReply.json(["ResponseMetadata": ["RequestId": "test-request"], "Result": "success"])
            let transport = try HTTPTestSession(replies: Array(repeating: reply, count: 4))
            let service = HTTPVoiceAgentService(
                session: transport.session,
                resolvedConfiguration: { _ in
                    var resolved = ConfigurationTestFixtures.resolved()
                    resolved.ttsConfiguration = ["Provider": "amazon", "ProviderParams": ["VoiceID": voice.requestID]]
                    return resolved
                },
                baseURL: transport.baseURL
            )
            for subtitlesVisible in [false, true] {
                var settings = ConfigurationTestFixtures.cascade()
                settings.voiceType = .amazonPolly(voice: voice)
                settings.subtitlesEnabled = subtitlesVisible
                let prepared = try await service.prepare(settings: settings)
                for videoEnabled in [false, true] {
                    let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)
                    try await service.start(task: task, configuration: prepared.withVideoInputEnabled(videoEnabled))
                }
            }
            #expect(transport.requests.count == 4)
            for request in transport.requests {
                let body = try HTTPTestSession.body(of: request)
                let config = try #require(body["Config"] as? [String: Any])
                let subtitles = try #require(config["SubtitleConfig"] as? [String: Any])
                #expect(subtitles["SubtitleMode"] as? Int == 1)
                #expect(subtitles["DisableRTSSubtitle"] as? Bool == false)
                let tts = try #require(config["TTSConfig"] as? [String: Any])
                #expect(tts["Provider"] as? String == "amazon")
                let params = try #require(tts["ProviderParams"] as? [String: Any])
                #expect(params["VoiceID"] as? String == voice.requestID)
                let fields = HTTPVoiceAgentService.diagnosticRequestFields(body)
                #expect(fields["subtitleMode"] as? Int == 1)
                #expect(fields["ttsVoice"] as? String == voice.requestID)
            }
        }

        @Test("Mode mismatch fails before the HTTP transport is used")
        func startRejectsModeMismatchBeforeNetworking() async throws {
            let transport = try HTTPTestSession(replies: [])
            let service = HTTPVoiceAgentService(session: transport.session, baseURL: transport.baseURL)
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)
            let config = VoiceAgentConfiguration(mode: .endToEnd, configuration: [:], welcomeMessage: "")
            await #expect(throws: CallError.self) { try await service.start(task: task, configuration: config) }
            #expect(transport.requests.isEmpty)
        }

        @Test("Transport must return an HTTP response")
        func rejectsNonHTTPResponse() async throws {
            let transport = try HTTPTestSession(replies: [.nonHTTP(Data("{\"ResponseMetadata\":{},\"Result\":\"success\"}".utf8))])
            let service = HTTPVoiceAgentService(session: transport.session, baseURL: transport.baseURL)
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)
            do {
                try await service.stop(task: task)
                Issue.record("Non-HTTP response must not confirm success.")
            } catch {
                #expect(error.localizedDescription.contains("missing HTTP response"))
            }
            #expect(transport.requests.count == 1)
        }

        @Test("Transport errors and cancellation are propagated without retry")
        func propagatesTransportFailureAndCancellation() async throws {
            let failed = try HTTPTestSession(replies: [.failure(.timedOut)])
            let failedService = HTTPVoiceAgentService(session: failed.session, baseURL: failed.baseURL)
            let task = VoiceAgentTask(identity: ConfigurationTestFixtures.identity(), mode: .cascade)
            do {
                try await failedService.stop(task: task)
                Issue.record("Transport failure must reach the caller.")
            } catch {
                #expect((error as? URLError)?.code == .timedOut)
            }
            #expect(failed.requests.count == 1)
            let pending = try HTTPTestSession(replies: [.pending])
            let service = HTTPVoiceAgentService(session: pending.session, baseURL: pending.baseURL)
            let operation = Task { try await service.stop(task: task) }
            defer { operation.cancel() }
            _ = try await pending.nextRequest()
            operation.cancel()
            do {
                try await operation.value
                Issue.record("Cancelled transport must not return success.")
            } catch {
                #expect(error is CancellationError || (error as? URLError)?.code == .cancelled)
            }
            #expect(pending.requests.count == 1)
        }
    }
}

/** Explicit action contract used by request tests, rather than deriving expectations from makeRequest. */
struct AgentHTTPContract {
    let action: String
    let brief: String
    let callType: String

    static let all: [Self] = [
        Self(action: "StartVoiceChat", brief: "start", callType: "voicechat"),
        Self(action: "StopVoiceChat", brief: "stop", callType: "voicechat"),
        Self(action: "StartVoiceChatWithRealtimeAPI", brief: "start", callType: "realtime"),
        Self(action: "StopVoiceChatWithRealtimeAPI", brief: "stop", callType: "realtime"),
    ]
}
