import Testing
@testable import ConversationalAIDemo

/** RTC identity equality includes routing; credentials preserve the supplied identity and token exactly. */
@Suite("RTCCredentials contracts")
struct RTCCredentialsTests {
    @Suite("Identity")
    struct IdentityTests {
        @Test("Changing any identity field produces a different participant identity")
        func identityEqualityIncludesEveryField() {
            let identity = RTCIdentity(appID: "app", roomID: "room", userID: "user", routing: .production)
            #expect(identity == RTCIdentity(appID: "app", roomID: "room", userID: "user", routing: .production))
            #expect(identity != RTCIdentity(appID: "other", roomID: "room", userID: "user"))
            #expect(identity != RTCIdentity(appID: "app", roomID: "other", userID: "user"))
            #expect(identity != RTCIdentity(appID: "app", roomID: "room", userID: "other"))
            #expect(identity != RTCIdentity(appID: "app", roomID: "room", userID: "user", routing: .realtimeTest))
        }

        @Test("Join credentials preserve identity and token without substitution")
        func joinCredentialsPreserveIdentityAndToken() {
            let identity = RTCIdentity(appID: "app", roomID: "livekit-test-room", userID: "user", routing: .realtimeTest)
            let credentials = RTCJoinCredentials(identity: identity, token: "synthetic-token")
            #expect(credentials.identity == identity)
            #expect(credentials.token == "synthetic-token")
        }
    }
}
