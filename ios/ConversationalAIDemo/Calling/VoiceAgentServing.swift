// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 VoiceAgentServing defines preparation and lifecycle operations for agents.
 It separates call coordination from concrete request transport.
 */
@MainActor
protocol VoiceAgentServing {
    /** Validates settings and prepares the selected agent configuration. */
    func prepare(settings: AppSettings) async throws -> VoiceAgentConfiguration
    /** Starts the configured agent task in its RTC room. */
    func start(task: VoiceAgentTask, configuration: VoiceAgentConfiguration) async throws
    /** Stops the matching backend agent task. */
    func stop(task: VoiceAgentTask) async throws
}
