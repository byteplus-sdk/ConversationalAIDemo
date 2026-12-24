// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/** Reads shared provider settings without adding keys to the host Info.plist. */
enum DemoConfiguration {
    /** The source named in setup guidance for the current build. */
    static var sourceDescription: String {
        #if VIDEOONE_EMBEDDED
        return "ConversationalAIDemo-Info.plist"
        #else
        return "the app Info dictionary"
        #endif
    }

    /** Explicit bundles retain the standalone configuration contract. */
    static func object(forKey key: String, bundle: Bundle = .main) -> Any? {
        #if VIDEOONE_EMBEDDED
        if bundle.bundleURL == Bundle.main.bundleURL {
            return embeddedValues[key]
        }
        #endif
        return bundle.object(forInfoDictionaryKey: key)
    }

    #if VIDEOONE_EMBEDDED
    /** The demo pod bundles the standalone plist as ordinary configuration data. */
    private static let embeddedValues: [String: Any] = {
        guard let fileURL = DemoResources.bundle.url(forResource: "ConversationalAIDemo-Info", withExtension: "plist"),
            let data = try? Data(contentsOf: fileURL),
            let contents = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
            let values = contents as? [String: Any]
        else {
            NSLog("[ConversationalAI] Cannot load ConversationalAI.bundle/ConversationalAIDemo-Info.plist. Check the demo pod resources.")
            return [:]
        }
        return values
    }()
    #endif
}
