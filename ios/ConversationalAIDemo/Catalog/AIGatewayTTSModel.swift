// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 AIGatewayTTSModel stores session credentials, a voice, and synthesis parameters.
 */
struct AIGatewayTTSModel: Hashable {
    // MARK: - Constants

    /** the setup guidance displayed below the gateway provider heading */
    static let subtitle = "Credentials are kept only for this session. Prefer wss:// on untrusted networks."

    // MARK: - Configuration

    /** the gateway's required WebSocket endpoint */
    var gatewayURL = ""
    /** the gateway credential retained only for the current session */
    var apiKey = ""
    /** the required gateway voice identifier */
    var voice = ""
    /** the optional output pitch rate as editable text */
    var pitch = ""
    /** the optional output speed rate as editable text */
    var speed = ""
    /** the optional output volume as editable text */
    var volume = ""
    /** the optional provider data encoded as a JSON object */
    var extraData = ""
    /** the optional provider headers encoded as a JSON object */
    var extraHeader = ""

    /** whether the gateway endpoint is a valid WebSocket URL */
    var isGatewayURLValid: Bool { SettingsFieldValidation.isWebSocketURL(gatewayURL) }
    /** whether the required API key contains nonwhitespace text */
    var isAPIKeyValid: Bool { !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /** whether the required voice identifier contains nonwhitespace text */
    var isVoiceValid: Bool { !voice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /** whether the required endpoint, API key, and voice are valid */
    var hasRequiredFields: Bool { isGatewayURLValid && isAPIKeyValid && isVoiceValid }
    /** whether extra data is empty or a JSON object */
    var isExtraDataValid: Bool { SettingsFieldValidation.isOptionalJSONObject(extraData) }
    /** whether extra headers are empty or a JSON object */
    var isExtraHeaderValid: Bool { SettingsFieldValidation.isOptionalJSONObject(extraHeader) }
    /** whether pitch is empty or a finite number */
    var isPitchValid: Bool { SettingsFieldValidation.isOptionalFiniteNumber(pitch) }
    /** whether speed is empty or a finite number */
    var isSpeedValid: Bool { SettingsFieldValidation.isOptionalFiniteNumber(speed) }
    /** whether volume is empty or a finite number */
    var isVolumeValid: Bool { SettingsFieldValidation.isOptionalFiniteNumber(volume) }

    /** whether all required and optional gateway fields are valid */
    var isValid: Bool { validationMessage == nil }

    /** the first gateway validation error, if any */
    var validationMessage: String? {
        if !isGatewayURLValid { return "Enter a valid ws:// or wss:// TTS Gateway WebSocket URL." }
        if !isAPIKeyValid { return "Enter the TTS Gateway API key." }
        if !isVoiceValid { return "Enter the TTS Gateway voice." }
        if !isPitchValid { return "TTS Pitch must be a finite number or empty." }
        if !isSpeedValid { return "TTS Speed must be a finite number or empty." }
        if !isVolumeValid { return "TTS Volume must be a finite number or empty." }
        if !isExtraDataValid { return "TTS ExtraData must be a JSON object or empty." }
        if !isExtraHeaderValid { return "TTS ExtraHeader must be a JSON object or empty." }
        return nil
    }
}
