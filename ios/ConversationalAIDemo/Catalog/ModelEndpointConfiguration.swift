// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 ModelEndpointConfiguration reads ModelArk endpoints and GPT proxy settings.
 */
struct ModelEndpointConfiguration {
    /** the endpoint identifiers keyed by exact model display names */
    let modelArkEndpoints: [String: String]
    private let gptProxyURL: String
    private let gptAuthKey: String

    // MARK: - Endpoint Configuration

    /**
     Loads endpoint selections and proxy credentials for the current host.
     */
    init(bundle: Bundle = .main) {
        modelArkEndpoints = Self.dictionaryValue(
            ["CONVAI_MODELARK_ENDPOINTS", "ModelArkEndpoints"],
            bundle: bundle
        )
        gptProxyURL = Self.value(["CONVAI_GPT_5_1_PROXY_URL"], bundle: bundle)
        gptAuthKey = Self.value(["CONVAI_GPT_5_1_AUTH_KEY"], bundle: bundle)
    }

    /**
     the shared HTTPS gateway URL with configured query authentication
     Existing query parameters are preserved except for the replaced key.
     */
    var gptGatewayURL: String? {
        guard Self.isConfigured(gptProxyURL), Self.isConfigured(gptAuthKey),
            var url = URLComponents(string: gptProxyURL),
            url.scheme == "https", let host = url.host, !host.isEmpty,
            !host.lowercased().contains("replace_with"),
            url.user == nil, url.password == nil, url.fragment == nil
        else {
            return nil
        }
        // Preserve the gateway's existing ak query authentication contract.
        var query = url.queryItems?.filter { $0.name.lowercased() != "ak" } ?? []
        query.append(URLQueryItem(name: "ak", value: gptAuthKey))
        url.queryItems = query
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return url.url?.absoluteString
    }

    /** Describes the missing proxy setup without selecting another model. */
    static func gptSetupMessage(for model: OpenAILLMModel) -> String {
        """
        Configure \(model.rawValue) using CONVAI_GPT_5_1_PROXY_URL and CONVAI_GPT_5_1_AUTH_KEY in \(DemoConfiguration.sourceDescription). \
        No alternative model has been selected.
        """
    }

    /** Rejects empty credentials and unresolved configuration placeholders. */
    private static func isConfigured(_ value: String) -> Bool {
        !value.isEmpty
            && !value.uppercased().contains("REPLACE_WITH_") && !value.contains("$(")
    }

    /** Masks credential fields and URL authentication before display or export. */
    static func redactingSecrets(in value: Any) -> Any {
        /** Recognizes supported credential names independent of punctuation. */
        func isSecret(_ name: String) -> Bool {
            let normalized = name.lowercased().filter { $0.isLetter || $0.isNumber }
            return [
                "ak", "apikey", "appkey", "token", "accesstoken", "accesskey",
                "authorization", "extraheader", "password",
            ].contains(normalized)
        }
        if let dictionary = value as? [String: Any] {
            return dictionary.mapValues { redactingSecrets(in: $0) }.merging(
                dictionary.filter { isSecret($0.key) }.mapValues { _ in "[redacted]" as Any },
                uniquingKeysWith: { _, replacement in replacement }
            )
        }
        if let array = value as? [Any] { return array.map { redactingSecrets(in: $0) } }
        if let string = value as? String,
            var url = URLComponents(string: string),
            ["https", "http", "wss", "ws"].contains(url.scheme?.lowercased() ?? "")
        {
            url.queryItems = url.queryItems?.map {
                isSecret($0.name) ? URLQueryItem(name: $0.name, value: "[redacted]") : $0
            }
            if url.user != nil { url.user = "[redacted]" }
            if url.password != nil { url.password = "[redacted]" }
            return url.string ?? "[redacted URL]"
        }
        return value
    }

    /** Resolves the selected model's configured endpoint or request name. */
    func modelIdentifier(for model: LLMModel) -> String {
        switch model {
        case .modelArk(let selected):
            return modelArkEndpoints[selected.rawValue]?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        case .openAI(let selected): return selected.requestName
        case .google(let selected): return selected.requestName
        case .custom(let selected): return selected.modelName
        }
    }

    /** Reads the first endpoint map supplied as a dictionary or JSON text. */
    private static func dictionaryValue(_ keys: [String], bundle: Bundle) -> [String: String] {
        for key in keys {
            if let values = DemoConfiguration.object(forKey: key, bundle: bundle) as? [String: String] {
                return values
            }
            if let text = DemoConfiguration.object(forKey: key, bundle: bundle) as? String,
                let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)),
                let values = object as? [String: String]
            {
                return values
            }
        }
        return [:]
    }

    /** Reads the first nonempty string with surrounding whitespace removed. */
    private static func value(_ keys: [String], default defaultValue: String = "", bundle: Bundle) -> String {
        for key in keys {
            if let value = DemoConfiguration.object(forKey: key, bundle: bundle) as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return defaultValue
    }
}
