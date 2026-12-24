// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/**
 SettingsFieldValidation shares local checks for editable configuration fields.
 These checks do not establish backend authorization or provider availability.
 */
enum SettingsFieldValidation {
    /** Checks for an HTTPS endpoint without credentials or a fragment. */
    static func isHTTPSURL(_ text: String) -> Bool {
        isURL(text, schemes: ["https"])
    }

    /** Checks for a WebSocket endpoint without credentials or a fragment. */
    static func isWebSocketURL(_ text: String) -> Bool {
        isURL(text, schemes: ["ws", "wss"])
    }

    /** Validates the URL's scheme, host, whitespace, and credential fields. */
    private static func isURL(_ text: String, schemes: Set<String>) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
            let components = URLComponents(string: text), components.url != nil,
            let scheme = components.scheme?.lowercased(), schemes.contains(scheme),
            let host = components.host, !host.isEmpty,
            components.user == nil, components.password == nil, components.fragment == nil
        else {
            return false
        }
        return true
    }

    /** Accepts empty text or a valid JSON object. */
    static func isOptionalJSONObject(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || (try? JSONSerialization.jsonObject(with: Data(text.utf8))) is [String: Any]
    }

    /** Accepts empty text or a finite floating-point number. */
    static func isOptionalFiniteNumber(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || Double(text)?.isFinite == true
    }
}

/** SettingsValidationMarker identifies a setting requiring correction. */
struct SettingsValidationMarker: View {
    /** the accessible red validation indicator */
    var body: some View {
        Text("*")
            .foregroundColor(.red)
            .accessibilityLabel("Invalid setting")
    }
}

/**
 SettingsValidationLabel pairs a setting name with an optional error marker.
 */
struct SettingsValidationLabel: View {
    /** the setting name displayed beside the marker */
    let title: String
    /** whether the validation marker is visible */
    var isInvalid = false

    /** the labeled validation indicator */
    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            if isInvalid { SettingsValidationMarker() }
        }
        .accessibilityElement(children: .combine)
    }
}

/** SettingsValidationMessage presents a field's validation feedback. */
struct SettingsValidationMessage: View {
    /** the user-facing validation feedback */
    let message: String

    /** the validation marker and error message */
    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            SettingsValidationMarker()
            Text(message)
                .foregroundColor(.red)
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }
}

/**
 SettingsValidationSelectionRow shows a selection and its validation state.
 */
struct SettingsValidationSelectionRow: View {
    /** the setting name displayed in the row */
    let title: String
    /** the selected value displayed opposite the setting name */
    let value: String
    /** whether the selection is invalid */
    var isInvalid = false

    /** the labeled selection value and optional error marker */
    var body: some View {
        DemoLabeledContent {
            Text(value)
        } label: {
            SettingsValidationLabel(title: title, isInvalid: isInvalid)
        }
    }
}

/** SettingsValidatedTextField edits text with inline validation feedback. */
struct SettingsValidatedTextField: View {
    /** the field's visible or accessible title */
    let title: String
    /** the editable field value */
    @Binding var text: String
    /** the current validation error, if any */
    var error: String?
    /** the optional prompt shown while the field is empty */
    var placeholder: String? = nil

    /** the editable field and its current validation feedback */
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Group {
                    if #available(iOS 16, *) {
                        TextField(placeholder ?? title, text: $text, axis: .vertical)
                    } else {
                        TextField(placeholder ?? title, text: $text)
                    }
                }
                .accessibilityLabel(title)
                .accessibilityHint(error ?? "")
                if error != nil { SettingsValidationMarker() }
            }
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundColor(.red)
            }
        }
        .autocapitalization(.none)
        .disableAutocorrection(true)
    }
}

/** SettingsValidatedSecureField edits private text with validation feedback. */
struct SettingsValidatedSecureField: View {
    /** the field's visible and accessible title */
    let title: String
    /** the editable private field value */
    @Binding var text: String
    /** the current validation error, if any */
    var error: String?
    /** the optional prompt shown while the field is empty */
    var placeholder: String? = nil

    /** the private text field and its current validation feedback */
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                SecureField(placeholder ?? title, text: $text)
                    .textContentType(nil)
                    .accessibilityLabel(title)
                    .accessibilityHint(error ?? "")
                if error != nil { SettingsValidationMarker() }
            }
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundColor(.red)
            }
        }
        .autocapitalization(.none)
        .disableAutocorrection(true)
        .demoPrivacySensitive()
    }
}

/** InvalidSettingsDraftKey propagates an unsaved draft's validation state. */
private struct InvalidSettingsDraftKey: EnvironmentKey {
    static var defaultValue: Binding<Bool>? { nil }
}

/** Includes edits still held by a nested editor in the sheet's discard warning. */
private struct UnsavedSettingsDraftKey: EnvironmentKey {
    static var defaultValue: Binding<Bool>? { nil }
}

/** Adds the shared validation state used by nested settings drafts. */
extension EnvironmentValues {
    /** the draft validity binding that can block settings confirmation */
    var invalidSettingsDraft: Binding<Bool>? {
        get { self[InvalidSettingsDraftKey.self] }
        set { self[InvalidSettingsDraftKey.self] = newValue }
    }

    var unsavedSettingsDraft: Binding<Bool>? {
        get { self[UnsavedSettingsDraftKey.self] }
        set { self[UnsavedSettingsDraftKey.self] = newValue }
    }
}
