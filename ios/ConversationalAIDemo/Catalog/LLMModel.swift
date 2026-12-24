// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/** LLMCategory lists the supported language model provider categories. */
enum LLMCategory: String, CaseIterable, Identifiable {
    case modelArk = "ModelArk"
    case openAI = "OpenAI"
    case google = "Google"
    case custom = "Custom"

    /** the category's stable display identifier */
    var id: String { rawValue }

    /** whether the RTC demo contract supports tools for this provider */
    var supportsTools: Bool { self == .modelArk || self == .custom }
}

/** ModelArkLLMModel lists the built-in ModelArk model selections. */
enum ModelArkLLMModel: String, CaseIterable {
    case seed21Turbo = "Dola-Seed-2.1-turbo｜260628"
    case seed20Pro = "Dola-Seed-2.0-pro｜260328"
    case seed20Mini = "Dola-Seed-2.0-mini｜260215"

    /** the capability summary displayed below the model name */
    var subtitle: String {
        return "Multimodal Model, Deep Thinking"
    }
}

/** OpenAILLMModel lists the built-in OpenAI model selections. */
enum OpenAILLMModel: String, CaseIterable {
    case gpt4o = "GPT-4o"
    case gpt51 = "GPT-5.1"

    /** the versioned model identifier sent to OpenAI */
    var requestName: String {
        switch self {
        case .gpt4o: return "gpt-4o-2024-11-20"
        case .gpt51: return "gpt-5.1-2025-11-13"
        }
    }

    /** the capability summary displayed below the model name */
    var subtitle: String { "Multimodal Model" }
}

/** GoogleLLMModel lists the built-in Gemini model selections. */
enum GoogleLLMModel: String, CaseIterable {
    case gemini35FlashLite = "Gemini-3.5-flash-lite"

    /** the model identifier sent to the Google provider */
    var requestName: String {
        switch self {
        case .gemini35FlashLite: return "gemini-3.5-flash-lite"
        }
    }

    /** the capability summary displayed below the model name */
    var subtitle: String { "Multimodal Model, Deep Thinking" }
}

/** CustomLLMModel stores a model name, HTTPS endpoint, and session credential. */
struct CustomLLMModel: Hashable {
    /** the model identifier sent to the custom provider */
    var modelName = ""
    /** the custom provider's HTTPS endpoint */
    var endpointURL = ""
    /** the provider credential retained only for the current session */
    var apiKey = ""

    /** whether the model name contains nonwhitespace text */
    var isModelNameValid: Bool { !modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /** whether the endpoint is a valid HTTPS URL */
    var isEndpointURLValid: Bool { SettingsFieldValidation.isHTTPSURL(endpointURL) }
    /** whether the required API key contains nonwhitespace text */
    var isAPIKeyValid: Bool { !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /** whether all required custom provider fields are valid */
    var isValid: Bool { isModelNameValid && isEndpointURLValid && isAPIKeyValid }
}

/** LLMModel represents a selected language model and its provider settings. */
enum LLMModel: Hashable, Identifiable {
    case modelArk(model: ModelArkLLMModel)
    case openAI(model: OpenAILLMModel)
    case google(model: GoogleLLMModel)
    case custom(model: CustomLLMModel)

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
        case .modelArk: return "arkLogo"
        case .openAI: return "openaiLogo"
        case .google: return "googleLogo"
        case .custom: return "customLogo"
        }
    }

    /** the stable category-qualified identifier used for saved settings */
    var id: String {
        if case .custom = self { return LLMCategory.custom.rawValue }
        return "\(category.rawValue):\(rawValue)"
    }

    /** the model's display name or the custom provider's entered name */
    var rawValue: String {
        switch self {
        case .modelArk(let model): return model.rawValue
        case .openAI(let model): return model.rawValue
        case .google(let model): return model.rawValue
        case .custom(let model):
            let name = model.modelName.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? "Custom" : name
        }
    }

    /** the provider category associated with the selected model */
    var category: LLMCategory {
        switch self {
        case .modelArk: return .modelArk
        case .openAI: return .openAI
        case .google: return .google
        case .custom: return .custom
        }
    }

    /** the model summary or custom endpoint displayed in settings */
    var subtitle: String {
        switch self {
        case .modelArk(let model): return model.subtitle
        case .openAI(let model): return model.subtitle
        case .google(let model): return model.subtitle
        case .custom(let model): return model.endpointURL
        }
    }

    /** whether the selected model's editable configuration is valid */
    var isValid: Bool {
        switch self {
        case .custom(let model): return model.isValid
        case .modelArk, .openAI, .google: return true
        }
    }
}
