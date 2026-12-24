import Foundation
import Testing
@testable import ConversationalAIDemo

/** Backend routing keeps room naming, HTTP headers, and engine parameters consistent. */
@Suite("VoiceCallBackendConfiguration contracts")
struct VoiceCallBackendConfigurationTests {
    @Suite("Routing")
    struct RoutingTests {
        @Test("Call mode determines the backend route")
        func routesCascadeToProductionAndRealtimeToTest() {
            #expect(VoiceCallBackendConfiguration.Routing(mode: .cascade) == .production)
            #expect(VoiceCallBackendConfiguration.Routing(mode: .endToEnd) == .realtimeTest)
        }

        @Test("Realtime uses the test prefix while cascade uses the production demo prefix")
        func roomPrefixIsModeSpecific() {
            #expect(VoiceCallBackendConfiguration.Routing.production.roomIDPrefix == "videoone-voicechat-ios-demo-")
            #expect(VoiceCallBackendConfiguration.Routing.realtimeTest.roomIDPrefix == "livekit-test-")
        }

        @Test("PPE HTTP headers and test hosts are exclusive to realtime")
        func ppeHeadersAndTestHostsAppearOnlyForRealtime() {
            let production = VoiceCallBackendConfiguration.Routing.production
            let realtime = VoiceCallBackendConfiguration.Routing.realtimeTest
            #expect(production.requestHeaders == [:])
            #expect(realtime.requestHeaders == ["x-tt-env": "ppe_test_bp_voicechat", "x-use-ppe": "1"])
            #expect(production.engineParameters["rtc.env"] == nil)
            #expect(production.engineParameters["config_hosts"] == nil)
            #expect(production.engineParameters["access_hosts"] == nil)
            #expect(realtime.engineParameters["rtc.env"] as? Int == 2)
            #expect(realtime.engineParameters["config_hosts"] as? String == "rtc-test.bytedance.com")
            #expect(
                realtime.engineParameters["access_hosts"] as? [String] == [
                    "rtc-access-test.bytedance.com", "rtc-access-va-test.bytedance.com",
                ]
            )
        }

        @Test("Every route retains the required media engine configuration")
        func bothRoutesUseRequiredMediaEngineConfiguration() {
            for route in [VoiceCallBackendConfiguration.Routing.production, .realtimeTest] {
                #expect(route.engineParameters["rtc.fg_config"] as? String == "aigc_media_360=true")
            }
        }

        @Test("The agent path belongs to the configured HTTPS backend")
        func agentURLAppendsExpectedPathToHTTPSBackend() {
            let base = VoiceCallBackendConfiguration.baseURL
            #expect(base.scheme == "https")
            #expect(base.host == "demo.volcvideo.com")
            #expect(base.path == "/proxy/demo/aigc")
            #expect(VoiceCallBackendConfiguration.agentURL == base.appendingPathComponent("aigcProxy"))
            #expect(VoiceCallBackendConfiguration.environment == "online")
            #expect(VoiceCallBackendConfiguration.area == "oversea")
        }
    }
}
