import Foundation
import Testing
@testable import ConversationalAIDemo

/** Credential transport tests preserve RTC identity and reject invalid responses without real accounts or requests. */
@Suite("HTTPRTCCredentialsProvider contracts", .timeLimit(.minutes(1)))
struct HTTPRTCCredentialsProviderTests {
    @Suite("Request flow")
    @MainActor
    struct RequestFlowTests {
        @Test("Configuration is GET and token issuance is POST")
        func configurationUsesGETAndTokenUsesPOST() async throws {
            let fixture = try CredentialHTTPFixture.success()
            _ = try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID)
            let requests = fixture.transport.requests
            #expect(requests.count == 2)
            #expect(requests.first?.httpMethod == "GET")
            #expect(requests.first?.url?.path == "/service/getAIGCConfig")
            #expect(requests.last?.httpMethod == "POST")
            #expect(requests.last?.url?.path == "/service/proxyRTCToken")
        }

        @Test("Configuration lookup carries environment and area")
        func configurationIncludesEnvironmentAndArea() async throws {
            let fixture = try CredentialHTTPFixture(replies: [.json(["Result": ["AppId": "test-app"]])])
            #expect(try await fixture.provider.appID() == "test-app")
            let request = try #require(fixture.transport.requests.first)
            let requestURL = try #require(request.url)
            let url = try #require(URLComponents(url: requestURL, resolvingAgainstBaseURL: false))
            #expect(url.queryItems == [URLQueryItem(name: "Env", value: "online"), URLQueryItem(name: "Area", value: "oversea")])
            #expect(request.httpBody == nil)
        }

        @Test("Token request uses the exact room and user without account credentials")
        func tokenBodyUsesRoomUserAndAreaWithoutAccountSecrets() async throws {
            let fixture = try CredentialHTTPFixture.success()
            let result = try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID)
            let request = try #require(fixture.transport.requests.last)
            ConfigurationTestFixtures.expectJSONEqual(
                try HTTPTestSession.body(of: request),
                [
                    "room_id": CredentialHTTPFixture.productionRoomID, "user_id": result.identity.userID, "Area": "oversea",
                ]
            )
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            #expect(request.timeoutInterval == 15)
        }

        @Test("Credentials bind the returned token to the exact generated RTC identity")
        func credentialsCarryReturnedAppIDRoomUserRoutingAndToken() async throws {
            let fixture = try CredentialHTTPFixture.success()
            let credentials = try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID)
            #expect(credentials.identity.appID == "test-app")
            #expect(credentials.identity.roomID == CredentialHTTPFixture.productionRoomID)
            #expect(credentials.identity.routing == .production)
            #expect(UUID(uuidString: credentials.identity.userID) != nil)
            #expect(credentials.token == "synthetic-token")
            let body = try HTTPTestSession.body(of: try #require(fixture.transport.requests.last))
            #expect(body["user_id"] as? String == credentials.identity.userID)
        }

        @Test("Realtime rejects non-test prefixes before transport", arguments: ["wrong-prefix-room", "videoone-voicechat-ios-demo-test"])
        func rejectsWrongRealtimeRoomPrefixBeforeNetworking(roomID: String) async throws {
            let fixture = try CredentialHTTPFixture(replies: [])
            do {
                _ = try await fixture.provider.credentials(roomID: roomID, mode: .endToEnd)
                Issue.record("Realtime room naming must be validated before requesting credentials.")
            } catch {
                #expect(error.localizedDescription.contains("\"livekit-test-\""))
            }
            #expect(fixture.transport.requests.isEmpty)
        }

        @Test("Realtime preserves the test room prefix through credential issuance")
        func realtimeCredentialsPreserveTestRoomID() async throws {
            let fixture = try CredentialHTTPFixture.success()
            let roomID = VoiceCallBackendConfiguration.Routing.realtimeTest.roomIDPrefix + UUID().uuidString
            #expect(roomID.hasPrefix("livekit-test-"))
            let credentials = try await fixture.provider.credentials(roomID: roomID, mode: .endToEnd)
            #expect(credentials.identity.roomID == roomID)
            #expect(credentials.identity.routing == .realtimeTest)
            #expect(fixture.transport.requests.count == 2)
            let body = try HTTPTestSession.body(of: try #require(fixture.transport.requests.last))
            #expect(body["room_id"] as? String == roomID)
            #expect(body["user_id"] as? String == credentials.identity.userID)
            for request in fixture.transport.requests {
                #expect(request.value(forHTTPHeaderField: "x-use-ppe") == "1")
                #expect(request.value(forHTTPHeaderField: "x-tt-env") == "ppe_test_bp_voicechat")
            }
        }

        @Test("Invalid service schemes cannot reach the transport")
        func rejectsNonHTTPSServiceURL() async throws {
            let fixture = try CredentialHTTPFixture(replies: [])
            var components = try #require(URLComponents(url: fixture.transport.baseURL, resolvingAgainstBaseURL: false))
            components.scheme = "http"
            let provider = HTTPRTCCredentialsProvider(
                baseURL: try #require(components.url),
                urlSession: fixture.transport.session
            )
            await #expect(throws: CallError.self) { try await provider.appID() }
            #expect(fixture.transport.requests.isEmpty)
        }

        @Test("Production credential requests omit PPE headers")
        func productionRequestsOmitPPEHeaders() async throws {
            let fixture = try CredentialHTTPFixture.success()
            _ = try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID, mode: .cascade)
            #expect(fixture.transport.requests.count == 2)
            for request in fixture.transport.requests {
                #expect(request.timeoutInterval == 15)
                #expect(request.value(forHTTPHeaderField: "x-use-ppe") == nil)
                #expect(request.value(forHTTPHeaderField: "x-tt-env") == nil)
            }
        }
    }

    @Suite("Response and errors")
    @MainActor
    struct ResponseAndErrorTests {
        @Test("Non-HTTP, malformed, and missing-Result responses are rejected at either request stage")
        func rejectsNonHTTPMalformedOrMissingResultResponses() async throws {
            for invalid in [
                HTTPStubReply.nonHTTP(Data("{\"Result\":{}}".utf8)),
                .http(Data("not JSON".utf8), status: 200),
                .http(Data("[]".utf8), status: 200),
                try .json(["ResponseMetadata": [:]]),
            ] {
                for tokenStage in [false, true] {
                    let replies: [HTTPStubReply] =
                        tokenStage
                        ? [try .json(["Result": ["AppId": "test-app"]]), invalid] : [invalid]
                    let fixture = try CredentialHTTPFixture(replies: replies)
                    await #expect(throws: CallError.self) { try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID) }
                    #expect(fixture.transport.requests.count == (tokenStage ? 2 : 1))
                }
            }
        }

        @Test("Backend errors identify endpoint, status, code, and request ID")
        func reportsMetadataErrorCodeStatusAndRequestID() async throws {
            let error = try HTTPStubReply.json(
                [
                    "ResponseMetadata": ["Error": ["Code": "SyntheticFailure"], "RequestId": "test-request"]
                ],
                status: 403
            )
            for tokenStage in [false, true] {
                let replies: [HTTPStubReply] = tokenStage ? [try .json(["Result": ["AppId": "test-app"]]), error] : [error]
                let fixture = try CredentialHTTPFixture(replies: replies)
                do {
                    _ = try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID)
                    Issue.record("Backend errors must not become credentials.")
                } catch {
                    let endpoint = tokenStage ? "proxyRTCToken" : "getAIGCConfig"
                    let message = error.localizedDescription
                    #expect(message.contains("\(endpoint):"))
                    #expect(message.contains("SyntheticFailure"))
                    #expect(message.contains("HTTP 403"))
                    #expect(message.contains("request test-request"))
                }
            }
        }

        @Test("Non-2xx responses cannot provide credentials", arguments: [199, 300, 401, 500])
        func rejectsNon2xxResponses(status: Int) async throws {
            for tokenStage in [false, true] {
                let response = try HTTPStubReply.json(["Result": ["AppId": "test-app", "Token": "synthetic-token"]], status: status)
                let replies: [HTTPStubReply] = tokenStage ? [try .json(["Result": ["AppId": "test-app"]]), response] : [response]
                let fixture = try CredentialHTTPFixture(replies: replies)
                await #expect(throws: CallError.self) { try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID) }
                #expect(fixture.transport.requests.count == (tokenStage ? 2 : 1))
            }
        }

        @Test("App IDs and tokens must be nonblank strings")
        func requiresNonemptyStringAppIDAndToken() async throws {
            for key in ["AppId", "Token"] {
                for value: Any in [NSNull(), 123, "", " \t\n"] {
                    let invalid = try HTTPStubReply.json(["Result": [key: value]])
                    let replies: [HTTPStubReply] = key == "Token" ? [try .json(["Result": ["AppId": "test-app"]]), invalid] : [invalid]
                    let fixture = try CredentialHTTPFixture(replies: replies)
                    await #expect(throws: CallError.self) { try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID) }
                }
                let missing = try HTTPStubReply.json(["Result": [:]])
                let replies: [HTTPStubReply] = key == "Token" ? [try .json(["Result": ["AppId": "test-app"]]), missing] : [missing]
                let fixture = try CredentialHTTPFixture(replies: replies)
                await #expect(throws: CallError.self) { try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID) }
            }
        }

        @Test("Credential envelopes do not require agent-service metadata")
        func acceptsValidResultWithoutResponseMetadata() async throws {
            let fixture = try CredentialHTTPFixture.success()
            let credentials = try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID)
            #expect(credentials.identity.appID == "test-app")
            #expect(credentials.token == "synthetic-token")
        }

        @Test("Configuration failure prevents token issuance")
        func doesNotRequestTokenAfterConfigurationFailure() async throws {
            let fixture = try CredentialHTTPFixture(replies: [.failure(.notConnectedToInternet)])
            do {
                _ = try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID)
                Issue.record("Transport failure must reach the caller.")
            } catch {
                #expect((error as? URLError)?.code == .notConnectedToInternet)
            }
            #expect(fixture.transport.requests.count == 1)
            #expect(fixture.transport.requests.first?.url?.lastPathComponent == "getAIGCConfig")
        }

        @Test("Cancellation before transport or during either request cannot return partial credentials")
        func propagatesCancellationBeforeAndAfterTransport() async throws {
            let before = try CredentialHTTPFixture(replies: [])
            let cancelled = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                return try await before.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID)
            }
            await #expect(throws: CancellationError.self) { try await cancelled.value }
            #expect(before.transport.requests.isEmpty)
            for tokenStage in [false, true] {
                let replies: [HTTPStubReply] = tokenStage ? [try .json(["Result": ["AppId": "test-app"]]), .pending] : [.pending]
                let fixture = try CredentialHTTPFixture(replies: replies)
                let operation = Task { try await fixture.provider.credentials(roomID: CredentialHTTPFixture.productionRoomID) }
                defer { operation.cancel() }
                _ = try await fixture.transport.nextRequest()
                if tokenStage { _ = try await fixture.transport.nextRequest() }
                operation.cancel()
                do {
                    _ = try await operation.value
                    Issue.record("Cancelled credential fetch must not return an identity/token pair.")
                } catch {
                    #expect(error is CancellationError || (error as? URLError)?.code == .cancelled)
                }
                #expect(fixture.transport.requests.count == (tokenStage ? 2 : 1))
            }
        }
    }

    @Suite("Refresh identity")
    @MainActor
    struct RefreshIdentityTests {
        @Test("Production refresh preserves the existing room, user, and routing")
        func refreshKeepsRoomUserAndRouting() async throws {
            let fixture = try CredentialHTTPFixture.success()
            let identity = RTCIdentity(appID: "test-app", roomID: "test-room", userID: "existing-user", routing: .production)
            #expect(try await fixture.provider.refreshToken(for: identity) == "synthetic-token")
            let request = try #require(fixture.transport.requests.last)
            ConfigurationTestFixtures.expectJSONEqual(
                try HTTPTestSession.body(of: request),
                [
                    "room_id": "test-room", "user_id": "existing-user", "Area": "oversea",
                ]
            )
            #expect(request.value(forHTTPHeaderField: "x-use-ppe") == nil)
            #expect(request.value(forHTTPHeaderField: "x-tt-env") == nil)
            #expect(identity.appID == "test-app")
        }

        @Test("Account changes cannot issue a token for the old identity")
        func rejectsChangedAppIDBeforeRequestingToken() async throws {
            let fixture = try CredentialHTTPFixture(replies: [.json(["Result": ["AppId": "different-app"]])])
            await #expect(throws: CallError.self) { try await fixture.provider.refreshToken(for: ConfigurationTestFixtures.identity()) }
            #expect(fixture.transport.requests.count == 1)
        }
    }
}

/** Owns the mocked transport for credential tests that do not require a configured realtime account. */
@MainActor
final class CredentialHTTPFixture {
    static let productionRoomID = "videoone-voicechat-ios-demo-test"

    let transport: HTTPTestSession
    let provider: HTTPRTCCredentialsProvider

    init(replies: [HTTPStubReply]) throws {
        let transport = try HTTPTestSession(replies: replies)
        self.transport = transport
        provider = HTTPRTCCredentialsProvider(baseURL: transport.baseURL, urlSession: transport.session)
    }

    static func success() throws -> CredentialHTTPFixture {
        try CredentialHTTPFixture(
            replies: [
                .json(["Result": ["AppId": "test-app"]]), .json(["Result": ["Token": "synthetic-token"]]),
            ]
        )
    }
}
