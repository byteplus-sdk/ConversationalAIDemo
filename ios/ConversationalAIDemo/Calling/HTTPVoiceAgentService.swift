// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 HTTPVoiceAgentService prepares settings and calls the hosted agent proxy.
 The backend supplies credentials; RTC transports the conversation media.
 */
@MainActor
struct HTTPVoiceAgentService: VoiceAgentServing {
    /**
     ResolvedConfigurationProvider supplies provider values for app settings.
     */
    typealias ResolvedConfigurationProvider = (AppSettings) async throws -> VoiceAgentResolvedConfiguration

    private let session: URLSession
    private let resolvedConfiguration: ResolvedConfigurationProvider
    private let baseURL: URL
    private let environment: String

    /**
     Creates a service with injectable transport, resolution, and routing.
     */
    init(
        session: URLSession = .shared,
        resolvedConfiguration: @escaping ResolvedConfigurationProvider = { _ in VoiceAgentResolvedConfiguration() },
        baseURL: URL = VoiceCallBackendConfiguration.agentURL,
        environment: String = VoiceCallBackendConfiguration.environment
    ) {
        self.session = session
        self.resolvedConfiguration = resolvedConfiguration
        self.baseURL = baseURL
        self.environment = environment
    }

    // MARK: - VoiceAgentServing

    /** Validates settings and resolves the selected providers' parameters. */
    func prepare(settings: AppSettings) async throws -> VoiceAgentConfiguration {
        let resolved = try await resolvedConfiguration(settings)
        try Task.checkCancellation()
        return try VoiceAgentConfigurationBuilder(resolvedConfiguration: resolved).build(settings)
    }

    /** Sends a hosted start request for the configured agent task. */
    func start(task: VoiceAgentTask, configuration: VoiceAgentConfiguration) async throws {
        try await send(action: task.startAction, body: configuration.startBody(for: task))
    }

    /** Sends a stop request and requires confirmation from the backend. */
    func stop(task: VoiceAgentTask) async throws {
        try await send(action: task.stopAction, body: task.stopBody)
    }

    /** Sends a proxy request and validates its HTTP and action results. */
    private func send(action: String, body: [String: Any]) async throws {
        let started = ProcessInfo.processInfo.systemUptime
        var diagnostics = Self.diagnosticRequestFields(body)
        diagnostics["operationID"] = UUID().uuidString
        diagnostics["action"] = action
        Self.logDiagnostic("agent_request_started", location: "HTTPVoiceAgentService.send", data: diagnostics)
        do {
            let request = try Self.makeRequest(
                action: action,
                body: body,
                baseURL: baseURL,
                environment: environment
            )

            let (data, response) = try await session.demoData(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw CallError(message: "\(action): missing HTTP response.")
            }
            let envelope = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let metadata = envelope?["ResponseMetadata"] as? [String: Any]
            diagnostics["httpStatus"] = http.statusCode
            diagnostics["backendRequestID"] =
                metadata?["RequestId"] as? String
                ?? http.value(forHTTPHeaderField: "X-Tt-Logid") ?? "unavailable"
            diagnostics["backendErrorCode"] = (metadata?["Error"] as? [String: Any])?["Code"] as? String
            try Self.validateResponse(data, statusCode: http.statusCode, action: action)
            diagnostics["elapsedMs"] = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
            Self.logDiagnostic("agent_request_completed", location: "HTTPVoiceAgentService.send", data: diagnostics)
        } catch {
            diagnostics["elapsedMs"] = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
            diagnostics["errorDomain"] = (error as NSError).domain
            diagnostics["errorCode"] = (error as NSError).code
            diagnostics["error"] = error.localizedDescription
            diagnostics["cancelled"] = Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled
            Self.logDiagnostic("agent_request_failed", location: "HTTPVoiceAgentService.send", data: diagnostics, level: "ERROR")
            throw error
        }
    }

    /** Copies only non-secret routing and synthesis fields, never the request body or headers. */
    static func diagnosticRequestFields(_ body: [String: Any]) -> [String: Any] {
        let config = body["Config"] as? [String: Any] ?? [:]
        let tts = config["TTSConfig"] as? [String: Any] ?? [:]
        let params = tts["ProviderParams"] as? [String: Any] ?? [:]
        let audio = params["audio"] as? [String: Any] ?? [:]
        let llm = config["LLMConfig"] as? [String: Any] ?? [:]
        var fields: [String: Any] = [:]
        fields["roomID"] = body["RoomId"] as? String
        fields["taskID"] = body["TaskId"] as? String
        fields["ttsProvider"] = tts["Provider"] as? String
        fields["ttsVoice"] = params["VoiceID"] as? String ?? params["Voice"] as? String ?? audio["voice_type"] as? String
        fields["ttsModel"] = params["Model"] as? String
        fields["ttsRegion"] = params["Region"] as? String
        fields["ttsLanguage"] = params["Language"] as? String
        fields["subtitleMode"] = (config["SubtitleConfig"] as? [String: Any])?["SubtitleMode"] as? Int
        fields["interruptMode"] = config["InterruptMode"] as? Int
        fields["visionEnabled"] = (llm["VisionConfig"] as? [String: Any])?["Enable"] as? Bool
        fields["mcpCount"] = (llm["MCP"] as? [[String: Any]])?.count ?? 0
        return fields
    }

    /** Bounds provider errors and removes common credential forms and credential-bearing URLs. */
    static func diagnosticText(_ text: String) -> String {
        var result = text
        for (pattern, replacement) in [
            (#"(?i)\b(?:https?|wss?)://[^\s"'<>]+"#, "[redacted-url]"),
            (#"(?i)\bBearer\s+[^\s,;"']+"#, "Bearer [redacted]"),
            (
                #"(?i)(\b(?:api[-_]?key|access[-_]?key(?:[-_]?id)?|secret(?:[-_]?access[-_]?key)?|authorization|token|password)\b["']?\s*[:=]\s*)(?:"[^"]*"|'[^']*'|[^\s,;}]+)"#,
                "$1[redacted]"
            ),
        ] {
            result = result.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return String(result.prefix(2048))
    }

    /** Emits bounded JSON on the app's existing Xcode console logging path. */
    static func logDiagnostic(_ event: String, location: String, data: [String: Any], level: String = "INFO") {
        var fields: [String: Any] = [:]
        for (key, value) in data {
            if let text = value as? String {
                fields[key] = diagnosticText(text)
            } else if let number = value as? NSNumber {
                fields[key] = number
            }
        }
        let record: [String: Any] = [
            "ts": Int64(Date().timeIntervalSince1970 * 1000),
            "location": location, "msg": "[VoiceCall] \(event)", "data": fields,
        ]
        guard let json = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]),
            let line = String(data: json, encoding: .utf8)
        else { return }
        print("[\(level)] [VoiceCall] \(line)")
    }

    /** Builds a JSON request with the action's proxy routing and headers. */
    static func makeRequest(
        action: String,
        body: [String: Any],
        baseURL: URL,
        environment: String
    ) throws -> URLRequest {
        let brief: String
        let callType: String
        switch action {
        case "StartVoiceChat":
            brief = "start"
            callType = "voicechat"
        case "StopVoiceChat":
            brief = "stop"
            callType = "voicechat"
        case "StartVoiceChatWithRealtimeAPI":
            brief = "start"
            callType = "realtime"
        case "StopVoiceChatWithRealtimeAPI":
            brief = "stop"
            callType = "realtime"
        default:
            throw CallError(message: "Unsupported voice agent action.")
        }

        guard var url = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw CallError(message: "Could not parse the voice agent URL.")
        }
        url.queryItems = [
            URLQueryItem(name: "Env", value: environment),
            URLQueryItem(name: "Brief", value: brief),
            URLQueryItem(name: "Version", value: "2025-05-01"),
        ]
        let routing: VoiceCallBackendConfiguration.Routing =
            callType == "realtime"
            ? .realtimeTest : .production
        if routing == .realtimeTest {
            url.queryItems?.append(contentsOf: [
                URLQueryItem(name: "RtcEnv", value: "test"),
                URLQueryItem(name: "CallType", value: "realtime"),
            ])
        }

        var payload = body
        payload["CallType"] = callType

        // Invalid JSON objects can raise an Objective-C exception instead of a Swift error.
        guard JSONSerialization.isValidJSONObject(payload) else {
            throw CallError(message: "\(action): request body contains values that cannot be encoded as JSON.")
        }

        guard let requestURL = url.url else {
            throw CallError(message: "Could not construct the voice agent request URL.")
        }
        var request = URLRequest(url: requestURL, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in routing.requestHeaders {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        return request
    }

    /** Requires a successful HTTP status and the action's success envelope. */
    static func validateResponse(_ data: Data, statusCode: Int, action: String) throws {
        guard let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let metadata = envelope["ResponseMetadata"] as? [String: Any]
        else {
            throw CallError(message: "\(action): HTTP \(statusCode), invalid response envelope.")
        }
        if let error = metadata["Error"] as? [String: Any] {
            let code = error["Code"] as? String ?? "UnknownError"
            let requestID = metadata["RequestId"] as? String ?? "unavailable"
            throw CallError(message: "\(action): \(code) (HTTP \(statusCode), request \(requestID)).")
        }
        guard (200..<300).contains(statusCode) else {
            throw CallError(message: "\(action): HTTP \(statusCode).")
        }
        let result = envelope["Result"] as? String
        // Accept both success values; realtime stop can return only
        // ResponseMetadata.
        guard
            result == "success" || result == "ok"
                || (action == "StopVoiceChatWithRealtimeAPI" && envelope["Result"] == nil)
        else {
            throw CallError(message: "\(action): proxy did not confirm success.")
        }
    }
}
