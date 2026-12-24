// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 VoiceAgentResolvedConfiguration carries optional provider-specific values.
 */
struct VoiceAgentResolvedConfiguration {
    /** the resolved language model provider parameters */
    var llmConfiguration: [String: Any]?
    /** the resolved speech recognition provider parameters */
    var asrConfiguration: [String: Any]?
    /** the resolved speech synthesis provider parameters */
    var ttsConfiguration: [String: Any]?
}

/**
 VoiceAgentTask identifies one backend task and its RTC participants.
 It supplies mode-specific actions and the identifiers required for cleanup.
 */
struct VoiceAgentTask {
    /** the local RTC participant and room */
    let identity: RTCIdentity
    /** the call mode used to select backend actions */
    let mode: AppSettings.Mode
    /** the generated identifier used to start and stop this task */
    let taskID: String
    /** the generated RTC participant identifier for the agent */
    let agentUserID: String

    /** Creates unique task and agent identities for the requested call mode. */
    init(identity: RTCIdentity, mode: AppSettings.Mode) {
        self.identity = identity
        self.mode = mode
        taskID = UUID().uuidString
        agentUserID = "agent_\(UUID().uuidString)"
    }

    /** the OpenAPI action used to start this task */
    var startAction: String {
        mode == .cascade ? "StartVoiceChat" : "StartVoiceChatWithRealtimeAPI"
    }

    /** the OpenAPI action used to stop this task */
    var stopAction: String {
        mode == .cascade ? "StopVoiceChat" : "StopVoiceChatWithRealtimeAPI"
    }

    /** the application, room, and task fields required for a stop request */
    var stopBody: [String: Any] {
        ["AppId": identity.appID, "RoomId": identity.roomID, "TaskId": taskID]
    }
}

/**
 VoiceAgentConfiguration stores prepared settings and builds start payloads.
 It adjusts vision to capture state without overriding web-search restrictions.
 */
struct VoiceAgentConfiguration {
    /** the call mode associated with these prepared settings */
    let mode: AppSettings.Mode
    /** the validated provider and media configuration */
    let configuration: [String: Any]
    /** the agent's initial greeting */
    let welcomeMessage: String
    /** the optional avatar parameters sent separately in realtime requests */
    var avatarConfiguration: [String: Any]? = nil

    /** whether the configured cascade model permits video understanding */
    var allowsVideoUnderstanding: Bool {
        guard mode == .cascade,
            let llm = configuration["LLMConfig"] as? [String: Any],
            let vision = llm["VisionConfig"] as? [String: Any]
        else {
            return false
        }
        return vision["Enable"] as? Bool == true
    }

    /** Applies capture availability without overriding vision restrictions. */
    func withVideoInputEnabled(_ enabled: Bool) -> VoiceAgentConfiguration {
        guard mode == .cascade,
            var llm = configuration["LLMConfig"] as? [String: Any],
            var vision = llm["VisionConfig"] as? [String: Any]
        else {
            return self
        }
        // Capture state must not override web-search restrictions.
        vision["Enable"] = allowsVideoUnderstanding && enabled
        llm["VisionConfig"] = vision
        var config = configuration
        config["LLMConfig"] = llm
        return VoiceAgentConfiguration(
            mode: mode,
            configuration: config,
            welcomeMessage: welcomeMessage,
            avatarConfiguration: avatarConfiguration
        )
    }

    /** Builds the start request after checking that the task mode matches. */
    func startBody(for task: VoiceAgentTask) throws -> [String: Any] {
        guard task.mode == mode else {
            throw CallError(message: "Agent configuration does not match the call mode.")
        }
        var body = task.stopBody
        // Both modes use the same hosted proxy agent identity fields.
        let agentConfig: [String: Any] = [
            "UserID": task.agentUserID,
            "TargetUserID": [task.identity.userID],
            "WelcomeMessage": welcomeMessage,
            "EnableConversationStateCallback": true,
        ]
        body["AgentConfig"] = agentConfig
        body[mode == .cascade ? "Config" : "LLMConfig"] = configuration
        if mode == .endToEnd {
            // The caller identity is separate from the agent's RTC UserID.
            body["UserId"] = task.identity.userID
            if let avatarConfiguration {
                body["AvatarConfig"] = avatarConfiguration
            }
        }
        return body
    }
}

/**
 VoiceAgentConfigurationBuilder validates and assembles agent settings.
 It combines resolved providers with the selected media and tool options.
 */
struct VoiceAgentConfigurationBuilder {
    /** the provider parameters available to the configuration builder */
    let resolvedConfiguration: VoiceAgentResolvedConfiguration

    /** Validates app settings and builds the selected mode's configuration. */
    func build(_ settings: AppSettings) throws -> VoiceAgentConfiguration {
        // Keep a defensive guard for callers outside the validated settings UI.
        if let message = settings.validationMessage {
            throw CallError(message: message)
        }
        let config = try settings.mode == .cascade ? cascade(settings) : realtime(settings)
        let avatar: [String: Any]?
        if settings.mode == .endToEnd && settings.avatarRole.category != .none {
            avatar = try avatarConfiguration(settings.avatarRole)
        } else {
            avatar = nil
        }
        return VoiceAgentConfiguration(
            mode: settings.mode,
            configuration: config,
            welcomeMessage: settings.welcomeSpeech,
            avatarConfiguration: avatar
        )
    }

    /**
     Builds cascade provider, subtitle, avatar, and optional search settings.
     */
    private func cascade(_ settings: AppSettings) throws -> [String: Any] {
        var config: [String: Any] = [
            "ASRConfig": try asrConfiguration(settings.asrModel),
            "LLMConfig": try llmConfiguration(settings),
            "TTSConfig": try ttsConfiguration(settings.voiceType),
            "AvatarConfig": try avatarConfiguration(settings.avatarRole),
            "InterruptMode": settings.voiceInterruption ? 0 : 1,
            "SubtitleConfig": [
                "DisableRTSSubtitle": false,
                "SubtitleMode": subtitleMode(for: settings),
            ],
        ]
        if settings.webSearch && settings.supportsTools {
            let botID = (DemoConfiguration.object(forKey: "CONVAI_WEB_SEARCH_BOT_ID") as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let botConfigured =
                !botID.isEmpty && !botID.contains("$(") && !botID.contains("${")
                && !botID.uppercased().hasPrefix("REPLACE_WITH_")
                && !["TODO", "YOUR_BOT_ID"].contains(botID.uppercased())
            guard botConfigured else {
                throw CallError(
                    message: "Configure CONVAI_WEB_SEARCH_BOT_ID in \(DemoConfiguration.sourceDescription). Its value is missing or still a placeholder."
                )
            }
            let params = try JSONSerialization.data(
                withJSONObject: [
                    "bot_id": botID,
                    "stream": true,
                ],
                options: [.sortedKeys]
            )
            guard let paramsString = String(data: params, encoding: .utf8) else {
                throw CallError(message: "Could not encode the web search agent parameters.")
            }
            // Search is toggle-only; parameters follow the hosted demo contract.
            config["WebSearchAgentConfig"] = [
                "Enable": true,
                "ParamsString": paramsString,
                // The proxy supplies the AskEcho credential; never bundle it.
                "APIKey": "",
                "FunctionName": "web_search",
                "FunctionDescription": "Used to query time-sensitive information, such as today's weather or the latest news events.",
                "ComfortWords": "Searching online for you, please wait a moment.",
            ]
        }
        return config
    }

    /** Builds realtime settings for a supported OpenAI voice. */
    func realtime(_ settings: AppSettings) throws -> [String: Any] {
        if let message = settings.voiceType.realtimeValidationMessage {
            throw CallError(message: message)
        }
        // This provider key lets the proxy supply the realtime URL and credentials.
        return [
            "Provider": "gpt-openai",
            "Voice": settings.voiceType.rawValue.lowercased(),
            "Instructions": settings.prompt,
            "Url": "",
        ]
    }

    /** Builds disabled or validated Akool avatar parameters. */
    func avatarConfiguration(_ role: AvatarRole) throws -> [String: Any] {
        switch role.category {
        case .none:
            return ["Enabled": false]
        case .akool, .custom:
            guard role.isValid else {
                throw CallError(message: "Choose a valid Akool avatar.")
            }
            return [
                "Enabled": true,
                "Provider": "Akool",
                "AvatarUserID": role.requestID,
                "ProviderParams": ["ApiKey": "", "AvatarId": role.requestID],
            ]
        }
    }

    /** Uses fast captions for every synthesis provider except Seed TTS 1.0. */
    private func subtitleMode(for settings: AppSettings) -> Int {
        settings.voiceType.category == .seedTTS1 ? 0 : 1
    }

    /** Builds LLM parameters with compatible tools and vision restrictions. */
    func llmConfiguration(_ settings: AppSettings, validate: Bool = true) throws -> [String: Any] {
        if validate, let message = settings.toolsValidationMessage {
            throw CallError(message: message)
        }
        var config: [String: Any]
        if case .custom(let model) = settings.llmModel {
            let url = model.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = model.modelName.trimmingCharacters(in: .whitespacesAndNewlines)
            let apiKey = model.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if validate {
                try requireURL(url, schemes: ["https"], field: "LLMConfig.Url")
                try require(name, field: "LLMConfig.ModelName")
                try require(apiKey, field: "LLMConfig.APIKey")
            }
            config = [
                "Mode": "CustomLLM",
                "Url": url,
                "ModelName": name,
                "APIKey": apiKey,
            ]
        } else if let resolved = resolvedConfiguration.llmConfiguration {
            config = resolved
        } else {
            throw missingResolvedConfiguration("LLMConfig", selection: settings.llmModel.rawValue)
        }
        switch settings.llmModel.category {
        case .modelArk:
            if validate {
                guard !(config["EndPointId"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw CallError(
                        message:
                            """
                            Configure the bundled endpoint ID for \(settings.llmModel.rawValue) in CONVAI_MODELARK_ENDPOINTS. \
                            API keys are supplied by the backend.
                            """
                    )
                }
            }
            config["ThinkingType"] = settings.deepThinking ? "enabled" : "disabled"
        case .openAI, .google:
            if validate {
                try requireFields(config, ["ModelName"], context: "LLMConfig")
                let url = config["Url"] as? String ?? ""
                if case .openAI(let selected) = settings.llmModel, url.isEmpty {
                    throw CallError(message: ModelEndpointConfiguration.gptSetupMessage(for: selected))
                }
                try requireURL(url, schemes: ["https"], field: "LLMConfig.Url")
            }
        case .custom:
            break
        }
        config["SystemMessages"] = [settings.prompt]
        // Resolved provider values must not carry tools into unsupported
        // routes.
        config.removeValue(forKey: "MCP")
        if settings.hasActiveMCP {
            config["MCP"] = settings.mcpItems.map { item in
                [
                    "Name": item.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    "URL": item.url.trimmingCharacters(in: .whitespacesAndNewlines),
                    "ComfortWords": "Processing your request",
                ]
            }
        }
        config["VisionConfig"] = [
            "Enable": !(settings.webSearch && settings.supportsTools),
            "SnapshotConfig": [
                // Native SDK 3.60 publishes both capture sources on the main
                // stream.
                "StreamType": 0,
                "Height": 480, "Interval": 1000, "ImagesLimit": 1,
            ],
        ]
        return config
    }

    /**
     Validates and builds parameters for the selected recognition provider.
     */
    func asrConfiguration(_ model: ASRModel) throws -> [String: Any] {
        if case .aiGateway(let gateway) = model {
            if let message = gateway.validationMessage {
                throw CallError(message: message)
            }
            let params: [String: Any] = [
                "URL": gateway.gatewayURL.trimmingCharacters(in: .whitespacesAndNewlines),
                "APIKey": gateway.apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                "ExtraData": try optionalJSONObject(gateway.extraData, field: "ASR ExtraData"),
                "ExtraHeader": try optionalJSONObject(gateway.extraHeader, field: "ASR ExtraHeader"),
            ]
            return ["Provider": "ai_gateway", "ProviderParams": params]
        }
        guard let config = resolvedConfiguration.asrConfiguration else {
            throw missingResolvedConfiguration("ASRConfig", selection: model.rawValue)
        }
        let providerParams = config["ProviderParams"] as? [String: Any] ?? [:]
        switch config["Provider"] as? String {
        case "BytePlus":
            try require(providerParams["Language"] as? String ?? "", field: "ASRConfig.ProviderParams.Language")
            try require(
                providerParams["ApiResourceId"] as? String ?? "",
                field: "ASRConfig.ProviderParams.ApiResourceId"
            )
        case "amazon", "Amazon":
            try requireFields(providerParams, ["Language"], context: "ASRConfig.ProviderParams")
        case "Google":
            try requireFields(providerParams, ["Language", "Model"], context: "ASRConfig.ProviderParams")
        case "GoogleV2":
            guard let languages = providerParams["LanguageCodes"] as? [String], !languages.isEmpty else {
                throw CallError(message: "Missing ASRConfig.ProviderParams.LanguageCodes.")
            }
            for language in languages {
                try require(language, field: "ASRConfig.ProviderParams.LanguageCodes")
            }
            try requireFields(providerParams, ["Model"], context: "ASRConfig.ProviderParams")
        default:
            break
        }
        return config
    }

    /** Validates and builds parameters for the selected synthesis provider. */
    func ttsConfiguration(_ voice: VoiceType) throws -> [String: Any] {
        if let message = voice.cascadeValidationMessage {
            throw CallError(message: message)
        }
        if case .aiGateway(let gateway) = voice {
            var params: [String: Any] = [
                "URL": gateway.gatewayURL.trimmingCharacters(in: .whitespacesAndNewlines),
                "APIKey": gateway.apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                "Voice": gateway.voice.trimmingCharacters(in: .whitespacesAndNewlines),
                "ExtraData": try optionalJSONObject(gateway.extraData, field: "TTS ExtraData"),
                "ExtraHeader": try optionalJSONObject(gateway.extraHeader, field: "TTS ExtraHeader"),
            ]
            for (key, text) in [
                ("OutputAudioPitchRate", gateway.pitch),
                ("OutputAudioSpeedRate", gateway.speed),
                ("OutputAudioVolume", gateway.volume),
            ] where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                guard let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)), value.isFinite else {
                    throw CallError(message: "\(key) must be a finite number.")
                }
                params[key] = value
            }
            return ["Provider": "ai_gateway", "ProviderParams": params]
        }
        guard let config = resolvedConfiguration.ttsConfiguration else {
            throw missingResolvedConfiguration(
                "TTSConfig",
                selection: "\(voice.category.rawValue) / \(voice.rawValue)"
            )
        }
        let providerParams = config["ProviderParams"] as? [String: Any] ?? [:]
        if let audio = providerParams["audio"] as? [String: Any] {
            try require(
                audio["voice_type"] as? String ?? "",
                field: "TTSConfig.ProviderParams.audio.voice_type"
            )
        } else if let voiceID = providerParams["VoiceID"] as? String, !voiceID.isEmpty {
            _ = voiceID
        } else if let selection = providerParams["VoiceSelection"] as? [String: Any] {
            try require(
                selection["Name"] as? String ?? "",
                field: "TTSConfig.ProviderParams.VoiceSelection.Name"
            )
        }
        return config
    }

    /** Describes a missing provider field for the selected model or voice. */
    private func missingResolvedConfiguration(_ field: String, selection: String) -> CallError {
        CallError(message: "Missing resolved \(field) for the selected \(selection).")
    }

    /** Rejects a required field whose trimmed value is empty. */
    private func require(_ value: String, field: String) throws {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CallError(message: "Missing \(field).")
        }
    }

    /** Validates required string fields within a provider parameter object. */
    private func requireFields(_ object: [String: Any], _ fields: [String], context: String) throws {
        for field in fields { try require(object[field] as? String ?? "", field: "\(context).\(field)") }
    }

    /** Requires an allowed URL scheme, host, and no embedded credentials. */
    private func requireURL(_ value: String, schemes: Set<String>, field: String) throws {
        guard let url = URL(string: value), let scheme = url.scheme,
            schemes.contains(scheme.lowercased()), url.host != nil,
            url.user == nil, url.password == nil
        else {
            throw CallError(message: "\(field) requires a valid \(schemes.sorted().joined(separator: " or ")) URL.")
        }
    }

    /** Decodes a required JSON object or reports the invalid field. */
    private func jsonObject(_ text: String, field: String) throws -> [String: Any] {
        guard let data = text.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw CallError(message: "\(field) must be a JSON object.")
        }
        return object
    }

    /**
     Decodes an optional JSON object, treating empty text as an empty object.
     */
    private func optionalJSONObject(_ text: String, field: String) throws -> [String: Any] {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [:] }
        return try jsonObject(text, field: field)
    }
}
