// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 AppSettings stores editable call, character, provider, and tool selections.
 */
struct AppSettings: Equatable {
    /** Mode lists the supported cascade and end-to-end call modes. */
    enum Mode: String, CaseIterable, Identifiable {
        case cascade = "Cascade"
        case endToEnd = "End-to-end"

        /** the mode's stable display identifier */
        var id: String { rawValue }
    }

    /** Microphone identifies a recording input or the automatic iOS route. */
    struct Microphone: Hashable, Identifiable {
        /** the selected audio port identity, or nil for automatic routing */
        let portUID: String?
        /** the input name displayed in settings and call feedback */
        let name: String

        // MARK: - Constants

        /** the automatic input choice managed by iOS */
        static let automatic = Self(portUID: nil, name: "Automatic (iOS)")

        // MARK: - Device Identity

        /** the stable selection identity derived from the port */
        var id: String { portUID.map { "input:\($0)" } ?? "automatic" }
        /** the microphone name used as a display value */
        var rawValue: String { name }
    }

    /** VisionSource lists the camera and screen capture choices. */
    enum VisionSource: Int, CaseIterable, Identifiable {
        case camera = 0
        case screen = 1

        /** the stable numeric source identifier */
        var id: Int { rawValue }
        /** the video source name shown in call controls */
        var displayName: String { self == .camera ? "Camera" : "Screen share" }
    }

    /** the selected conversation pipeline */
    var mode: Mode = .cascade
    /** the selected speech synthesis voice and provider settings */
    var voiceType: VoiceType = .seedTTS2(voice: .pearl)
    /** the selected language model and provider settings */
    var llmModel: LLMModel = .modelArk(model: .seed21Turbo)
    /** the selected speech recognition model and provider settings */
    var asrModel: ASRModel = .seedASR2(model: .seedASR2)
    /** the selected avatar configuration */
    var avatarRole = AvatarRole()
    /** the recognition locale fixed by the selected character */
    var asrLanguage: String {
        ProfileLanguage(profileID: selectedCharacterID)?.recognitionLocale ?? "en-US"
    }
    /** the character's system instructions */
    var prompt = ""
    /** the agent's initial greeting */
    var welcomeSpeech = ""
    /** whether RTC noise reduction is enabled */
    var noiseReduction = true
    /** whether microphone speech can interrupt the agent */
    var voiceInterruption = true
    /** whether the selected ModelArk model uses deep thinking */
    var deepThinking = false
    /** whether the compatible model can invoke web search */
    var webSearch = false
    /** the character language group currently shown in settings */
    var characterLanguage: CharacterLanguage = .chineseEnglish
    /** the stable identity of the selected character */
    var selectedCharacterID: CircleProfile.ID?
    /** the last selected character in each language group */
    var selectedCharactersByLanguage: [CharacterLanguage: CircleProfile.ID] = [:]
    /** the saved provider and prompt edits keyed by character identity */
    var characterConfigurations: [CircleProfile.ID: CharacterConfiguration] = [:]
    /** the saved public MCP service registrations */
    var mcpItems: [MCPItem] = []
    /** whether the transcript is initially visible during calls */
    var subtitles = false
    /** the preferred recording input for the next call */
    var microphone: Microphone = .automatic

    /** All supported synthesis providers offer standard or fast subtitles. */
    var supportsSubtitles: Bool { true }

    /** the supported subtitle state, preserving preferences while unavailable */
    var subtitlesEnabled: Bool {
        get { supportsSubtitles && subtitles }
        set {
            guard supportsSubtitles else { return }
            subtitles = newValue
        }
    }

    /** Excludes local controls and saved, inactive character edits from restart decisions. */
    func requiresCallRestart(comparedTo previous: AppSettings) -> Bool {
        mode != previous.mode
            || selectedCharacterID != previous.selectedCharacterID
            || characterConfiguration != previous.characterConfiguration
            || voiceInterruption != previous.voiceInterruption
            || deepThinking != previous.deepThinking
            || webSearch != previous.webSearch
            || mcpItems != previous.mcpItems
    }

    /** whether the selected mode and its active settings are valid */
    var isValid: Bool { validationMessage == nil }

    /** the first error preventing a call with the active settings */
    var validationMessage: String? {
        if mode == .cascade {
            return characterConfiguration.validationMessage ?? toolsValidationMessage
        }
        if let message = voiceType.realtimeValidationMessage {
            return message
        }
        if !avatarRole.isValid {
            return "Choose an avatar provider and enter a Digital Avatar ID."
        }
        return nil
    }

    /** Returns the first missing or invalid language model field. */
    static func llmValidationMessage(model: LLMModel) -> String? {
        if case .custom(let custom) = model {
            if !custom.isModelNameValid { return "Enter the Custom LLM model name." }
            if !custom.isEndpointURLValid { return "Enter a valid HTTPS endpoint URL for the Custom LLM." }
            if !custom.isAPIKeyValid { return "Enter the Custom LLM API key." }
            return nil
        }
        return nil
    }

    /** whether the active mode and language model support tools */
    var supportsTools: Bool {
        mode == .cascade && llmModel.category.supportsTools
    }

    /** whether saved MCP services are enabled for the selected model */
    var hasActiveMCP: Bool {
        supportsTools && !mcpItems.isEmpty
    }

    /** the first incompatible or invalid active tool configuration */
    var toolsValidationMessage: String? {
        guard mode == .cascade else {
            return nil
        }
        if webSearch && !supportsTools {
            return "Web search requires a ModelArk or Custom LLM."
        }
        guard supportsTools else {
            return nil
        }
        for item in mcpItems {
            if let message = item.validationMessage(in: mcpItems, webSearchEnabled: webSearch) {
                return message
            }
        }
        return nil
    }

    /** CharacterLanguage lists the character selection language groups. */
    enum CharacterLanguage: String, CaseIterable, Identifiable {
        case chineseEnglish = "Chinese / English"
        case other = "Other Languages / Dialects"

        /** the language group's stable display identifier */
        var id: String { rawValue }
    }

    /**
     CharacterConfiguration stores the edits associated with one character.
     */
    struct CharacterConfiguration: Equatable {
        /** the character's system instructions */
        var prompt: String
        /** the agent's initial greeting */
        var welcomeSpeech: String
        /** the selected speech synthesis voice */
        var voiceType: VoiceType
        /** the selected language model */
        var llmModel: LLMModel = .modelArk(model: .seed21Turbo)
        /** the selected speech recognition model */
        var asrModel: ASRModel = .seedASR2(model: .seedASR2)
        /** the selected avatar configuration */
        var avatarRole: AvatarRole
        /** whether all editable character settings are valid */
        var isValid: Bool { validationMessage == nil }

        /** the selected language model's first validation error */
        var llmValidationMessage: String? {
            AppSettings.llmValidationMessage(model: llmModel)
        }

        /** the first invalid voice, model, recognition, or avatar setting */
        var validationMessage: String? {
            if let message = voiceType.cascadeValidationMessage {
                return message
            }
            if let message = llmValidationMessage { return message }
            if let message = asrModel.validationMessage {
                return message
            }
            if !avatarRole.isValid {
                return "Choose an avatar provider and enter a Digital Avatar ID."
            }
            return nil
        }
    }

    /**
     MCPItem registers a public HTTPS/SSE service by name and URL.
     Credentials and arbitrary headers are not part of the client contract.
     */
    struct MCPItem: Identifiable, Equatable {
        /**
         the stable identity used to edit and compare service registrations
         */
        let id: UUID
        /** the unique service name included in agent configuration */
        var name: String
        /** the public HTTPS endpoint supporting server-sent events */
        var url: String
        /** Creates an editable service registration with a stable identity. */
        init(
            id: UUID = UUID(),
            name: String = "",
            url: String = ""
        ) {
            self.id = id
            self.name = name
            self.url = url
        }

        /** Rejects empty, duplicate, or reserved MCP service names. */
        func nameValidationMessage(in items: [MCPItem], webSearchEnabled: Bool) -> String? {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                return "Enter a name for each MCP service, or delete the unused entry."
            }
            if webSearchEnabled && name == "web_search" {
                return "web_search is reserved while web search is enabled."
            }
            if items.contains(where: {
                $0.id != id && $0.name.trimmingCharacters(in: .whitespacesAndNewlines) == name
            }) {
                return "An MCP service named \(name) already exists."
            }
            return nil
        }

        /** the endpoint validation error, if any */
        var urlValidationMessage: String? {
            SettingsFieldValidation.isHTTPSURL(url)
                ? nil : "Enter a valid public HTTPS/SSE URL without embedded credentials or a fragment."
        }

        /**
         Returns the registration's first invalid field or naming conflict.
         */
        func validationMessage(in items: [MCPItem], webSearchEnabled: Bool) -> String? {
            nameValidationMessage(in: items, webSearchEnabled: webSearchEnabled)
                ?? urlValidationMessage
        }
    }

    /** the current character's editable provider and prompt settings */
    var characterConfiguration: CharacterConfiguration {
        get {
            CharacterConfiguration(
                prompt: prompt,
                welcomeSpeech: welcomeSpeech,
                voiceType: voiceType,
                llmModel: llmModel,
                asrModel: asrModel,
                avatarRole: avatarRole
            )
        }
        set {
            prompt = newValue.prompt
            welcomeSpeech = newValue.welcomeSpeech
            voiceType = newValue.voiceType
            llmModel = newValue.llmModel
            asrModel = newValue.asrModel
            avatarRole = newValue.avatarRole
        }
    }

    /** the provider choices allowed by the currently selected character */
    var characterOptions: CharacterConfigurationOptions {
        guard let id = selectedCharacterID else {
            return .standard
        }
        if id == .endToEnd {
            return CircleProfile.endToEnd.configurationOptions
        }
        if id == .customize {
            return .standard
        }
        return CircleProfile.character(withID: id)?.configurationOptions ?? .standard
    }

    /** Browses a language group without changing the selected character or its edits. */
    mutating func selectCharacterLanguage(_ language: CharacterLanguage) {
        characterLanguage = language
    }

    /** Saves the outgoing character's edits and restores the selected one. */
    mutating func selectCharacter(_ id: CircleProfile.ID) {
        guard selectedCharacterID != id else {
            return
        }
        if let previousID = selectedCharacterID {
            characterConfigurations[previousID] = characterConfiguration
        }
        characterConfiguration = configuration(for: id)
        selectedCharacterID = id
        characterLanguage = CircleProfile.character(withID: id)?.characterLanguage ?? .chineseEnglish
        selectedCharactersByLanguage[characterLanguage] = id
    }

    /** Returns saved character edits or the corresponding preset defaults. */
    private func configuration(for id: CircleProfile.ID) -> CharacterConfiguration {
        if let saved = characterConfigurations[id] {
            return saved
        }
        if id == .endToEnd {
            return CircleProfile.endToEnd.defaultSettings.characterConfiguration
        }
        if id == .customize {
            return .customDefaults
        }
        if let profile = CircleProfile.character(withID: id) {
            return profile.defaultSettings.characterConfiguration
        }
        return CharacterConfiguration(
            prompt: "",
            welcomeSpeech: "",
            voiceType: .seedTTS2(voice: .pearl),
            avatarRole: AvatarRole()
        )
    }
}
