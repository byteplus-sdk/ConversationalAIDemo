// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 HTTPRTCCredentialsProvider fetches credentials from the hosted backend.
 It validates route-specific room names and uses the backend-provided App ID.
 Tokens stay tied to the original RTC identity during renewal.
 */
@MainActor
final class HTTPRTCCredentialsProvider: RTCCredentialsProviding {
    private let baseURL: URL
    private let urlSession: URLSession

    /** Creates a credential provider with injectable transport and endpoint. */
    init(
        baseURL: URL = VoiceCallBackendConfiguration.baseURL,
        urlSession: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.urlSession = urlSession
    }

    /** Fetches the route's nonempty RTC App ID from the backend. */
    func appID(routing: VoiceCallBackendConfiguration.Routing = .production) async throws -> String {
        let response = try await send(
            "getAIGCConfig",
            query: [
                URLQueryItem(name: "Env", value: VoiceCallBackendConfiguration.environment),
                URLQueryItem(name: "Area", value: VoiceCallBackendConfiguration.area),
            ],
            routing: routing
        )
        return try string("AppId", in: response)
    }

    // MARK: - RTCCredentialsProviding

    /** Provides a participant identity and token for the requested room. */
    func credentials(roomID: String, mode: AppSettings.Mode = .cascade) async throws -> RTCJoinCredentials {
        let routing = VoiceCallBackendConfiguration.Routing(mode: mode)
        guard roomID.hasPrefix(routing.roomIDPrefix) else {
            throw CallError(message: "Room IDs for the selected backend must begin with \"\(routing.roomIDPrefix)\".")
        }
        let identity = RTCIdentity(
            appID: try await appID(routing: routing),
            roomID: roomID,
            userID: UUID().uuidString,
            routing: routing
        )
        let rtcToken = try await token(for: identity)
        return RTCJoinCredentials(identity: identity, token: rtcToken)
    }

    /** Renews a token while ensuring the active session's RTC App ID is unchanged. */
    func refreshToken(for identity: RTCIdentity) async throws -> String {
        guard try await appID(routing: identity.routing) == identity.appID else {
            throw CallError(message: "The RTC App ID changed. Please start a new call.")
        }
        return try await token(for: identity)
    }

    // MARK: - Credential Requests

    /** Requests a token for the existing room and local participant. */
    private func token(for identity: RTCIdentity) async throws -> String {
        // The token endpoint selects the account by Area rather than AppId.
        let response = try await send(
            "proxyRTCToken",
            body: [
                "room_id": identity.roomID,
                "user_id": identity.userID,
                "Area": VoiceCallBackendConfiguration.area,
            ],
            routing: identity.routing
        )
        return try string("Token", in: response)
    }

    /** Sends a routed HTTPS request without logging credentials or payloads. */
    private func send(
        _ path: String,
        query: [URLQueryItem] = [],
        body: [String: String]? = nil,
        routing: VoiceCallBackendConfiguration.Routing
    ) async throws -> [String: Any] {
        try Task.checkCancellation()
        guard baseURL.scheme == "https", baseURL.host != nil,
            var components = URLComponents(
                url: baseURL.appendingPathComponent(path),
                resolvingAgainstBaseURL: false
            )
        else {
            throw CallError(message: "RTC credentials require a valid HTTPS service URL.")
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else {
            throw CallError(message: "Invalid RTC credential service URL.")
        }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = body == nil ? "GET" : "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in routing.requestHeaders {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await urlSession.demoData(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else {
            throw CallError(message: "\(path): missing HTTP response.")
        }
        guard let envelope = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw CallError(message: "\(path): HTTP \(http.statusCode), invalid credential service response.")
        }
        let metadata = envelope["ResponseMetadata"] as? [String: Any] ?? [:]
        if let error = metadata["Error"] as? [String: Any] {
            let code = error["Code"] as? String ?? "UnknownError"
            let requestID = metadata["RequestId"] as? String ?? "unavailable"
            throw CallError(
                message: "\(path): \(code) (HTTP \(http.statusCode), request \(requestID))."
            )
        }
        guard (200..<300).contains(http.statusCode) else {
            throw CallError(message: "\(path): HTTP \(http.statusCode).")
        }
        guard let result = envelope["Result"] as? [String: Any] else {
            throw CallError(message: "\(path): missing credential service response.")
        }
        return result
    }

    /** Requires a nonempty credential field in the validated response. */
    private func string(_ key: String, in response: [String: Any]) throws -> String {
        guard let value = response[key] as? String,
            !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw CallError(message: "Credential service response is missing \(key).")
        }
        return value
    }
}
