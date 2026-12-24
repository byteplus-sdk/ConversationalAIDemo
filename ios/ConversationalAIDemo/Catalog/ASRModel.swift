// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/** ASRCategory lists the supported speech recognition provider categories. */
enum ASRCategory: String, CaseIterable, Identifiable {
    case seedASR2 = "Seed ASR 2.0"
    case seedASR1 = "Seed ASR 1.0"
    case awsTranscribe = "AWS Transcribe"
    case googleV1 = "Google Speech-to-Text v1"
    case googleV2 = "Google Speech-to-Text v2"
    case aiGateway = "AI Gateway"

    /** the category's stable display identifier */
    var id: String { rawValue }
}

/** Seed2ASRModel lists the available Seed ASR 2.0 models. */
enum Seed2ASRModel: String, CaseIterable {
    case seedASR2 = "Seed ASR 2.0"
}

/** Seed1ASRModel lists the available Seed ASR 1.0 models. */
enum Seed1ASRModel: String, CaseIterable {
    case seedASR1 = "Seed ASR 1.0"
}

/** AWSASRModel lists the available Amazon recognition models. */
enum AWSASRModel: String, CaseIterable {
    case awsTranscribe = "AWS Transcribe"
}

/** GoogleASRModel lists the supported Google speech recognition API versions. */
enum GoogleASRModel: String, CaseIterable {
    case speechToTextV1 = "Google Speech-to-Text v1"
    case speechToTextV2 = "Google Speech-to-Text v2"
}

/** AIGatewayASRModel stores gateway credentials and recognition parameters. */
struct AIGatewayASRModel: Hashable {
    /** the gateway's required WebSocket endpoint */
    var gatewayURL = ""
    /** the gateway credential retained only for the current session */
    var apiKey = ""
    /** the optional provider data encoded as a JSON object */
    var extraData = ""
    /** the optional provider headers encoded as a JSON object */
    var extraHeader = ""

    /** whether the gateway endpoint is a valid WebSocket URL */
    var isGatewayURLValid: Bool { SettingsFieldValidation.isWebSocketURL(gatewayURL) }
    /** whether the required API key contains nonwhitespace text */
    var isAPIKeyValid: Bool { !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /** whether extra data is empty or a JSON object */
    var isExtraDataValid: Bool { SettingsFieldValidation.isOptionalJSONObject(extraData) }
    /** whether extra headers are empty or a JSON object */
    var isExtraHeaderValid: Bool { SettingsFieldValidation.isOptionalJSONObject(extraHeader) }
    /** whether the gateway configuration has no validation errors */
    var isValid: Bool { validationMessage == nil }

    /** the first gateway validation error, if any */
    var validationMessage: String? {
        if !isGatewayURLValid { return "Enter a valid ws:// or wss:// ASR Gateway WebSocket URL." }
        if !isAPIKeyValid { return "Enter the ASR Gateway API key." }
        if !isExtraDataValid { return "ASR ExtraData must be a JSON object or empty." }
        if !isExtraHeaderValid { return "ASR ExtraHeader must be a JSON object or empty." }
        return nil
    }
}

/**
 ASRModel represents a selected recognition model and its provider settings.
 */
enum ASRModel: Hashable, Identifiable {
    case seedASR2(model: Seed2ASRModel)
    case seedASR1(model: Seed1ASRModel)
    case awsTranscribe(model: AWSASRModel)
    case google(model: GoogleASRModel)
    case aiGateway(model: AIGatewayASRModel)

    // MARK: - Constants

    // optional per-model icons, falling back to the category logo
    private static let iconNames: [Self: String] = [:]

    // MARK: - Model Properties

    /** the model icon asset, falling back to the provider icon */
    var iconName: String? {
        if let icon = Self.iconNames[self] {
            return icon
        }
        switch self {
        case .awsTranscribe: return "awsLogo"
        case .google: return "googleLogo"
        case .aiGateway: return "customLogo"
        case .seedASR2, .seedASR1: return nil
        }
    }

    /** the category-qualified identifier that distinguishes model names */
    var id: String { "\(category.rawValue):\(rawValue)" }

    /** the selected model's display name */
    var rawValue: String {
        switch self {
        case .seedASR2(let model): return model.rawValue
        case .seedASR1(let model): return model.rawValue
        case .awsTranscribe(let model): return model.rawValue
        case .google(let model): return model.rawValue
        case .aiGateway: return "AI Gateway"
        }
    }

    /** the provider category associated with the selected model */
    var category: ASRCategory {
        switch self {
        case .seedASR2: return .seedASR2
        case .seedASR1: return .seedASR1
        case .awsTranscribe: return .awsTranscribe
        case .google(let model):
            switch model {
            case .speechToTextV1: return .googleV1
            case .speechToTextV2: return .googleV2
            }
        case .aiGateway: return .aiGateway
        }
    }

    /** whether the selected model's configuration is valid */
    var isValid: Bool { validationMessage == nil }

    /** the selected model's first validation error, if any */
    var validationMessage: String? {
        switch self {
        case .aiGateway(let model): return model.validationMessage
        case .seedASR2, .seedASR1, .awsTranscribe, .google: return nil
        }
    }
}
