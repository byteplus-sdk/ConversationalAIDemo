// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import CryptoKit
import Foundation

/** ConfigurationTestContext groups manual cases around one profile baseline. */
struct ConfigurationTestContext: Identifiable {
    /** the stable identity used to group cases and baseline edits */
    let id: String
    /** the catalog name displayed in the checklist */
    let name: String
    /** the profile supplying default settings and provider choices */
    let profile: CircleProfile

    /** the profile defaults with their selected character identity restored */
    var settings: AppSettings {
        var settings = profile.defaultSettings
        settings.selectedCharacterID = profile.id
        return settings
    }

    // MARK: - Constants

    /** the standard, language-helper, and realtime catalogs in display order */
    static let all: [Self] = [
        [Self(id: "standard", name: "Standard", profile: .aiAssistant)],
        CircleProfile.otherLanguageProfiles.map {
            Self(id: profileKey($0.id), name: $0.name, profile: $0)
        },
        [Self(id: "realtime", name: "End-to-end", profile: .endToEnd)],
    ].flatMap { $0 }

    /** Encodes a profile identity independently of its display name. */
    static func profileKey(_ id: CircleProfile.ID) -> String {
        switch id {
        case .cascade(let value): return "cascade:\(value)"
        case .endToEnd: return "realtime"
        case .customize: return "custom"
        }
    }
}

/** ConfigurationTestCase describes one manual check and its setting changes. */
struct ConfigurationTestCase: Identifiable {
    /** Section groups checks by baseline, profile, provider, or feature. */
    enum Section: String, CaseIterable, Identifiable {
        case baseline = "Baseline"
        case profiles = "Profile Defaults"
        case tts = "TTS / Voices"
        case llm = "LLM"
        case asr = "ASR"
        case avatar = "Avatar"
        case features = "Features"

        /** the section's stable display identifier */
        var id: String { rawValue }
    }

    /** the stable identity used for saved results and case-specific edits */
    let id: String
    /** the identity of the catalog supplying this case's baseline */
    let contextID: String
    /** the checklist section containing this case */
    let section: Section
    /** the setting or behavior displayed as the case title */
    let title: String
    /** the provider or component being checked */
    let provider: String
    /** the manual steps and evidence required to assess the case */
    let instructions: String
    /** the changes that select this case's target option */
    let apply: (inout AppSettings) -> Void
    /** the explicit profile used by a profile-default case */
    var profile: CircleProfile?

    /** Constrains the target option while leaving supporting settings editable. */
    func editorOptions(for settings: AppSettings) -> CharacterConfigurationOptions {
        var options = settings.characterOptions
        switch section {
        case .tts:
            options.tts = [
                settings.voiceType.category: settings.voiceType.category == .aiGateway
                    ? [] : [settings.voiceType]
            ]
        case .llm:
            options.llm = [
                settings.llmModel.category: settings.llmModel.category == .custom
                    ? [] : [settings.llmModel]
            ]
        case .asr:
            options.asr = [
                settings.asrModel.category: settings.asrModel.category == .aiGateway
                    ? [] : [settings.asrModel]
            ]
        case .avatar:
            options.avatar.categories = [settings.avatarRole.category]
            if let provider = settings.avatarRole.provider {
                options.avatar.providers = [provider]
            }
        case .baseline, .profiles, .features:
            break
        }
        return options
    }

    /** Builds individual checks from the profile's available provider choices. */
    static func catalogue(for context: ConfigurationTestContext) -> [Self] {
        let options = context.profile.configurationOptions
        var cases: [Self] = []
        /** Appends a case with a context-qualified, stable identity. */
        func add(
            _ section: Section,
            _ key: String,
            _ title: String,
            _ provider: String,
            _ instructions: String,
            apply: @escaping (inout AppSettings) -> Void
        ) {
            cases.append(
                Self(
                    id: "\(context.id)/\(section.rawValue)/\(key)",
                    contextID: context.id,
                    section: section,
                    title: title,
                    provider: provider,
                    instructions: instructions,
                    apply: apply
                )
            )
        }

        add(
            .baseline,
            "conversation",
            "Baseline conversation",
            context.name,
            """
            First verify the supporting configuration with two conversational turns. Edit this catalogue's baseline from the checklist to use working \
            components for all its cases. A pass here does not mark any alternative as passed.
            """
        ) { _ in }

        var profiles = context.id == "standard" ? CircleProfile.all : [context.profile]
        if context.id == "standard" {
            profiles.append(.customize)
        }
        for profile in profiles {
            var settings = profile.defaultSettings
            settings.selectedCharacterID = profile.id
            add(
                .profiles,
                ConfigurationTestContext.profileKey(profile.id),
                profile.name,
                "Default configuration",
                """
                Call with this profile's unmodified defaults. Check its greeting, two conversational turns, voice, and avatar. Record missing resources as \
                failures or leave untested with a blocking note.
                """
            ) { $0 = settings }
            cases[cases.count - 1].profile = profile
        }

        for category in VoiceCategory.allCases {
            guard let available = options.tts[category] else {
                continue
            }
            let voices = category == .aiGateway ? [.aiGateway(model: AIGatewayTTSModel())] : available
            for voice in voices {
                add(
                    .tts,
                    voice.id,
                    voice.rawValue,
                    category.rawValue,
                    """
                    Listen to the greeting and at least two generated replies. Check audible, complete speech in a language supported by this voice. \
                    \(voice.subtitle)\nA greeting alone does not verify the full conversation. Gateway voices require a Gateway WebSocket URL, \
                    session-only API key, and Voice.
                    """
                ) {
                    if category != .aiGateway || $0.voiceType.category != .aiGateway {
                        $0.voiceType = voice
                    }
                }
            }
        }
        for category in LLMCategory.allCases {
            guard let available = options.llm[category] else {
                continue
            }
            let models = category == .custom ? [.custom(model: CustomLLMModel())] : available
            for model in models {
                add(
                    .llm,
                    model.id,
                    model.rawValue,
                    category.rawValue,
                    """
                    Ask a new question and a follow-up that depends on the first answer. Confirm relevant answers, context retention, and no provider \
                    errors. Verify the actual model or per-model endpoint below. Custom models need an endpoint URL, model name, and session-only API key.
                    """
                ) {
                    if category != .custom || $0.llmModel.category != .custom {
                        $0.llmModel = model
                    }
                }
            }
        }
        for category in ASRCategory.allCases {
            guard let available = options.asr[category] else {
                continue
            }
            let models = category == .aiGateway ? [.aiGateway(model: AIGatewayASRModel())] : available
            let gatewayInstructions =
                category == .aiGateway
                ? "Configure a Gateway WebSocket URL and session-only API key. Prefer wss:// on untrusted networks."
                : ""
            for model in models {
                add(
                    .asr,
                    model.id,
                    model.rawValue,
                    category.rawValue,
                    """
                    Enable subtitles during the call. Speak two different sentences in the configured recognition language. Check the user transcript and \
                    that the agent responds to what you actually said. Record stream errors even if the agent joined.
                    \(gatewayInstructions)
                    """
                ) {
                    if category != .aiGateway || $0.asrModel.category != .aiGateway {
                        $0.asrModel = model
                    }
                }
            }
        }
        for category in options.avatar.categories {
            let providers: [AvatarRole.Provider?] =
                category == .custom
                ? options.avatar.providers.map { Optional($0) } : [nil]
            for provider in providers {
                add(
                    .avatar,
                    "\(category.id)/\(provider?.id ?? "preset")",
                    category.rawValue,
                    provider?.rawValue ?? category.rawValue,
                    category == .none
                        ? "Confirm no avatar video is displayed and conversation still works."
                        : """
                        Confirm the expected avatar appears, animates with generated speech, and can be hidden and shown during the call. Custom avatars \
                        need a provisioned ID and backend credentials.
                        """
                ) {
                    $0.avatarRole.category = category
                    $0.avatarRole.provider = provider
                    if category == .akool { $0.avatarRole.preset = .akool }
                }
            }
        }
        // Shared UI features need one case per mode, not a duplicate per language.
        if context.id == "standard" || context.settings.mode == .endToEnd {
            for enabled in [false, true] {
                let state = enabled ? "On" : "Off"
                add(
                    .features,
                    "noise-\(enabled)",
                    "Noise reduction: \(state)",
                    "RTC",
                    "Compare speech recognition with consistent background noise. Confirm the conversation remains intelligible."
                ) { $0.noiseReduction = enabled }
                add(
                    .features,
                    "subtitles-\(enabled)",
                    "Subtitles: \(state)",
                    "Call UI",
                    "Check the initial subtitle visibility, then toggle it during the call. Verify live text and retained transcript."
                ) { $0.subtitles = enabled }
                if context.settings.mode == .cascade {
                    add(
                        .features,
                        "interrupt-\(enabled)",
                        "Voice interruption: \(state)",
                        "Conversation",
                        "Speak while the agent is answering. Verify whether the agent stops to listen according to this setting."
                    ) { $0.voiceInterruption = enabled }
                    add(
                        .features,
                        "thinking-\(enabled)",
                        "Deep thinking: \(state)",
                        "ModelArk",
                        """
                        Choose a provisioned ModelArk model in the supporting configuration. Ask a reasoning question and inspect ThinkingType in the \
                        request. Do not infer support just from a successful connection.
                        """
                    ) { $0.deepThinking = enabled }
                    add(
                        .features,
                        "search-\(enabled)",
                        "Web search: \(state)",
                        "ModelArk / Custom",
                        """
                        Choose a tool-capable ModelArk or Custom model and toggle web search, without entering agent configuration or credentials. \
                        Ask a time-sensitive question and verify an actual search in backend/tool evidence when enabled; a plausible answer alone is \
                        not evidence. With search on, confirm camera and screen controls cannot start capture. With search off, confirm \
                        WebSearchAgentConfig is absent and capture is available again.
                        """
                    ) { $0.webSearch = enabled }
                }
            }
            add(
                .features,
                "mic-automatic",
                "Automatic microphone",
                "Microphone",
                """
                Grant microphone permission and confirm your speech is captured through the input chosen by iOS. Connect and disconnect a headset and check \
                that audio continues.
                """
            ) { $0.microphone = .automatic }
            add(
                .features,
                "mic-device",
                "Selected microphone",
                "Microphone",
                """
                Open microphone settings and select a connected input by name. Check capture with built-in, Bluetooth, and wired/USB inputs that you have \
                available. Disconnect and reconnect the selected device during a call; confirm the fallback notice and recovery. End the call and verify \
                the next call uses its own selection.
                """
            ) { _ in }
            add(
                .features,
                "mute",
                "Mute / unmute",
                "Call UI",
                "Mute during a conversation, confirm speech is not transmitted, then unmute and confirm recognition resumes."
            ) { _ in }
            add(
                .features,
                "camera",
                "Camera on / off",
                "Call UI",
                """
                With web search off, allow camera access, confirm the portrait preview appears, then turn it off. Check permission denial and capture \
                shutdown on hangup. This case checks capture, not model vision. In end-to-end mode, footage must remain local without RTC video \
                publication or an agent restart.
                """
            ) { $0.webSearch = false }
            if context.settings.mode == .cascade {
                add(
                    .features,
                    "screen",
                    "Screen share start / stop",
                    "ReplayKit",
                    """
                    With web search off on a signed physical device, start a broadcast, return to the app, and stop sharing. Check permission handling, \
                    the sharing indicator, camera/screen switching, and capture shutdown on hangup. This case checks capture, not model vision.
                    """
                ) { $0.webSearch = false }
            } else {
                add(
                    .features,
                    "screen-unavailable",
                    "Screen share unavailable",
                    "Call UI",
                    "Confirm end-to-end calls have no screen-sharing control, while the local camera preview still works."
                ) { $0.webSearch = false }
            }
            add(
                .features,
                "prompt",
                "Custom prompt and greeting",
                "Character",
                "Edit the prompt and welcome speech below with recognizable text. Check the greeting and that later replies follow the prompt."
            ) { _ in }
            if context.settings.mode == .cascade {
                add(
                    .features,
                    "vision-off",
                    "Video understanding: No capture",
                    "Vision",
                    "Leave camera and screen sharing off during the call. Confirm VisionConfig.Enable remains false without active capture."
                ) { $0.webSearch = false }
                for source in AppSettings.VisionSource.allCases {
                    add(
                        .features,
                        "vision-\(source.id)",
                        "Video understanding: \(source.displayName)",
                        "Vision",
                        """
                        Use a vision-capable model and start \(source.displayName) during the call. Confirm the agent relaunches, then ask about visible \
                        content that was not described aloud. Stop capture and confirm another relaunch disables vision. Switch camera/screen without \
                        preselecting a source in settings. MCP may remain enabled; verify configured tools still work after capture changes.
                        """
                    ) { $0.webSearch = false }
                }
                add(
                    .features,
                    "mcp",
                    "MCP service",
                    "ModelArk / Custom",
                    """
                    Configure a public HTTPS/SSE MCP service with a tool-capable ModelArk or Custom model. Describe its real capabilities in the prompt, \
                    request an operation requiring a tool, and verify execution from the service/backend evidence. Check the service name, URL, and \
                    fixed comfort speech in the request. Duplicate names, incomplete entries, and invalid URLs must not be saved or sent. \
                    With web search off and a vision-capable model, verify camera or screen content can be understood while MCP remains \
                    active. A plausible reply alone does not establish tool execution.
                    """
                ) { _ in }
            }
        }
        return cases
    }
}

/** ConfigurationTestStatus lists the results explicitly recorded by a tester. */
enum ConfigurationTestStatus: String, Codable, CaseIterable, Identifiable {
    case untested = "Untested"
    case passed = "Passed"
    case failed = "Failed"

    /** the result's stable display identifier */
    var id: String { rawValue }
    /** the system icon used for the recorded result */
    var symbol: String {
        switch self {
        case .untested: return "circle"
        case .passed: return "checkmark.circle.fill"
        case .failed: return "xmark.circle.fill"
        }
    }
}

/** ConfigurationTestRecord preserves a result and the configuration it tested. */
struct ConfigurationTestRecord: Codable {
    /** the last explicitly recorded result */
    var status: ConfigurationTestStatus = .untested
    /** the tester's observations and blocking conditions */
    var notes = ""
    /** the absolute time of the last local edit */
    var updatedAt = Date()
    /** the digest identifying the settings associated with this result */
    var fingerprint = ""
    /** the saved configuration snapshot associated with this result */
    var configuration = ""
    /** the verbatim legacy date, whose timezone cannot be recovered */
    var originalDateDescription: String?

    /** the preserved legacy date or localized timestamp for display */
    var dateDescription: String { originalDateDescription ?? updatedAt.formatted() }
}

/**
 ConfigurationTestSnapshot captures selections and resolved request settings.
 Display snapshots redact credentials; fingerprints detect configuration edits.
 */
@MainActor
enum ConfigurationTestSnapshot {
    /** Compares a saved display snapshot with the current resolved settings. */
    static func matches(_ savedConfiguration: String, settings: AppSettings) -> Bool {
        guard let saved = try? JSONSerialization.jsonObject(with: Data(savedConfiguration.utf8)) as? NSDictionary,
            let current = try? JSONSerialization.jsonObject(with: Data(configuration(settings).utf8)) as? NSDictionary
        else {
            return false
        }
        return saved.isEqual(current)
    }

    /** Hashes selections and resolved providers without emitting their values. */
    static func fingerprint(_ settings: AppSettings) -> String {
        let resolved = VoiceAgentConfigurationResolver().resolvedConfiguration(for: settings)
        let object: [String: Any] = [
            "selection": selections(settings),
            "resolvedLLM": resolved.llmConfiguration ?? [:],
            "resolvedASR": resolved.asrConfiguration ?? [:],
            "resolvedTTS": resolved.ttsConfiguration ?? [:],
        ]
        return SHA256.hash(data: Data(json(object).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /** Builds a redacted audio-only request snapshot or validation feedback. */
    static func configuration(_ settings: AppSettings) -> String {
        let resolved = VoiceAgentConfigurationResolver().resolvedConfiguration(for: settings)
        let builder = VoiceAgentConfigurationBuilder(resolvedConfiguration: resolved)
        var object: [String: Any] = ["Selection": selections(settings)]
        do {
            // Capture changes are excluded from the initial audio-only snapshot.
            let config = try builder.build(settings).withVideoInputEnabled(false)
            var request: [String: Any] = [
                "Action": settings.mode == .cascade ? "StartVoiceChat" : "StartVoiceChatWithRealtimeAPI",
                "AgentConfig": ["WelcomeMessage": config.welcomeMessage],
                settings.mode == .cascade ? "Config" : "LLMConfig": config.configuration,
            ]
            if let avatar = config.avatarConfiguration { request["AvatarConfig"] = avatar }
            object["RequestConfiguration"] = request
        } catch {
            object["ValidationError"] = error.localizedDescription
            object["ResolvedProviders"] = [
                "LLM": resolved.llmConfiguration ?? [:],
                "ASR": resolved.asrConfiguration ?? [:],
                "TTS": resolved.ttsConfiguration ?? [:],
            ]
        }
        return json(redacted(object) as? [String: Any] ?? [:])
    }

    /** Collects editable selections before hashing or display redaction. */
    private static func selections(_ settings: AppSettings) -> [String: Any] {
        var voice: [String: Any] = ["category": settings.voiceType.category.rawValue, "name": settings.voiceType.rawValue]
        if case .aiGateway(let gateway) = settings.voiceType {
            voice["gateway"] = [
                "url": gateway.gatewayURL, "APIKey": gateway.apiKey,
                "voice": gateway.voice, "pitch": gateway.pitch, "speed": gateway.speed,
                "volume": gateway.volume, "extraData": gateway.extraData, "extraHeader": gateway.extraHeader,
            ]
        }
        var llm: [String: Any] = ["category": settings.llmModel.category.rawValue, "name": settings.llmModel.rawValue]
        llm["requestName"] = ModelEndpointConfiguration().modelIdentifier(for: settings.llmModel)
        if case .custom(let custom) = settings.llmModel {
            llm["url"] = custom.endpointURL
            llm["APIKey"] = custom.apiKey
        }
        var asr: [String: Any] = [
            "category": settings.asrModel.category.rawValue,
            "name": settings.asrModel.rawValue, "language": settings.asrLanguage,
        ]
        if case .aiGateway(let gateway) = settings.asrModel {
            asr["url"] = gateway.gatewayURL
            asr["APIKey"] = gateway.apiKey
            asr["extraData"] = gateway.extraData
            asr["extraHeader"] = gateway.extraHeader
        }
        var selection: [String: Any] = [
            "backend": VoiceCallBackendConfiguration.agentURL.absoluteString,
            "mode": settings.mode.rawValue,
            "profile": settings.selectedCharacterID.map(ConfigurationTestContext.profileKey) ?? "",
            "voice": voice, "llm": llm, "asr": asr,
            "avatar": [
                "category": settings.avatarRole.category.rawValue, "id": settings.avatarRole.requestID,
                "provider": settings.avatarRole.provider?.rawValue ?? "",
            ],
            "prompt": settings.prompt, "welcomeSpeech": settings.welcomeSpeech,
            "noiseReduction": settings.noiseReduction, "voiceInterruption": settings.voiceInterruption,
            "deepThinking": settings.deepThinking, "webSearch": settings.webSearch,
            "subtitles": settings.subtitlesEnabled, "microphone": settings.microphone.rawValue,
            "microphoneID": settings.microphone.id,
            "mcp": settings.mcpItems.map { ["name": $0.name, "url": $0.url] },
        ]
        if settings.webSearch && settings.supportsTools {
            selection["webSearchAgentID"] = Bundle.main.object(forInfoDictionaryKey: "CONVAI_WEB_SEARCH_BOT_ID") as? String ?? ""
        }
        if settings.mode == .endToEnd {
            selection["rtcRouting"] = VoiceCallBackendConfiguration.Routing.realtimeTest.rawValue
            selection["realtimeModel"] = "gpt-realtime-2.1"
        }
        return selection
    }

    /** Encodes a stable, readable JSON object without logging its contents. */
    private static func json(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
            let text = String(data: data, encoding: .utf8)
        else {
            return "Could not serialize configuration."
        }
        return text
    }

    /** Masks credential fields and URL authentication for display snapshots. */
    private static func redacted(_ value: Any) -> Any {
        ModelEndpointConfiguration.redactingSecrets(in: value)
    }
}
