// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation

/**
 CallError exposes a call failure message for presentation in the UI.
 */
struct CallError: LocalizedError {
    /** the user-facing failure message */
    let message: String
    /** the failure message returned by LocalizedError */
    var errorDescription: String? { message }
}
