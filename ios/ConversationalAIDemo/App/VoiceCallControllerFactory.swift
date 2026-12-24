// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 VoiceCallControllerFactory assembles the demo's hosted call dependencies.
 */
enum VoiceCallControllerFactory {
    /**
     Creates a controller with hosted credentials and resolved agent settings.
     */
    @MainActor
    static func make(
        screenShareConfiguration: VoiceCallController.ScreenShareConfiguration? = nil
    ) -> VoiceCallController {
        let resolver = VoiceAgentConfigurationResolver()
        let agentService = HTTPVoiceAgentService(
            resolvedConfiguration: { settings in
                resolver.resolvedConfiguration(for: settings)
            }
        )
        return VoiceCallController(
            credentialsProvider: HTTPRTCCredentialsProvider(),
            agentService: agentService,
            screenShareConfiguration: screenShareConfiguration
        )
    }
}
