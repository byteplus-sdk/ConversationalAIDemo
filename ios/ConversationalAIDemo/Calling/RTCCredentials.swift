// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 RTCIdentity identifies a participant and room within an app and backend route.
 It preserves the account and routing context used for token renewal.
 */
struct RTCIdentity: Equatable, Sendable {
    /** the RTC application identifier */
    let appID: String
    /** the room identifier used for joins and agent requests */
    let roomID: String
    /** the local participant identifier */
    let userID: String
    /** the engine routing mode used for this identity */
    let routing: VoiceCallBackendConfiguration.Routing

    /** Creates a participant identity with the requested engine routing. */
    init(
        appID: String,
        roomID: String,
        userID: String,
        routing: VoiceCallBackendConfiguration.Routing = .production
    ) {
        self.appID = appID
        self.roomID = roomID
        self.userID = userID
        self.routing = routing
    }
}

/**
 RTCJoinCredentials pairs an RTC identity with its room-join token.
 */
struct RTCJoinCredentials: Sendable {
    /** the participant and room covered by the token */
    let identity: RTCIdentity
    /** the signed token authorizing the room join */
    let token: String
}

/**
 RTCCredentialsProviding defines room-join credentials and token renewal.
 */
@MainActor
protocol RTCCredentialsProviding {
    /** Provides a participant identity and token for the requested room. */
    func credentials(roomID: String, mode: AppSettings.Mode) async throws -> RTCJoinCredentials
    /** Renews the token for an existing participant identity. */
    func refreshToken(for identity: RTCIdentity) async throws -> String
}
