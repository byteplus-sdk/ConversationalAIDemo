// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 VoiceCallBackendConfiguration defines hosted endpoints and engine routing.
 It keeps room naming and request routing aligned.
 */
enum VoiceCallBackendConfiguration {
    // MARK: - Constants

    /** the hosted service root for credentials and agent requests */
    nonisolated static let baseURL: URL = {
        guard let url = URL(string: "https://demo.volcvideo.com/proxy/demo/aigc") else {
            preconditionFailure("The source-controlled backend URL must be valid.")
        }
        return url
    }()
    /** the proxy endpoint used to start and stop voice agents */
    nonisolated static let agentURL = baseURL.appendingPathComponent("aigcProxy")
    /** the environment selected by hosted service requests */
    nonisolated static let environment = "online"
    /** the account area used for configuration and token requests */
    nonisolated static let area = "oversea"

    /** Routing lists the engine routes for supported call modes. */
    enum Routing: String, Sendable {
        case production
        case realtimeTest

        /** Selects engine routing for the requested call mode. */
        init(mode: AppSettings.Mode) {
            self = mode == .endToEnd ? .realtimeTest : .production
        }

        /** the room prefix required by the selected backend deployment */
        var roomIDPrefix: String {
            self == .realtimeTest ? "livekit-test-" : "videoone-voicechat-ios-demo-"
        }

        /** the headers selecting the matching hosted backend deployment */
        var requestHeaders: [String: String] {
            self == .realtimeTest
                ? ["x-tt-env": "ppe_test_bp_voicechat", "x-use-ppe": "1"]
                : [:]
        }

        /** the RTC engine parameters required by this route */
        var engineParameters: [String: Any] {
            var parameters: [String: Any] = ["rtc.fg_config": "aigc_media_360=true"]
            if self == .realtimeTest {
                parameters["rtc.env"] = 2
                parameters["config_hosts"] = "rtc-test.bytedance.com"
                parameters["access_hosts"] = [
                    "rtc-access-test.bytedance.com", "rtc-access-va-test.bytedance.com",
                ]
            }
            return parameters
        }
    }
}
