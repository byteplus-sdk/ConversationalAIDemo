// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 VoiceCallRequest carries a selected profile and settings for one call.
 */
struct VoiceCallRequest: Identifiable {
    /** the unique identity of this call presentation */
    let id = UUID()
    /** the character whose artwork and defaults appear during the call */
    let profile: CircleProfile
    /** the settings captured when the call is requested */
    let settings: AppSettings
}
