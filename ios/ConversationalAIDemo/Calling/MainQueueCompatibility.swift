// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Dispatch

/** Runs main-queue callbacks synchronously without changing their ordering. */
enum MainQueueCompatibility {
    static func run(_ operation: @MainActor () -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        #if compiler(>=5.9)
            MainActor.assumeIsolated(operation)
        #else
            // Swift 5.7 needs a nonisolated entry point, including from defer.
            // Erase isolation only after the queue check, without escaping.
            withoutActuallyEscaping(operation) { isolatedOperation in
                let uncheckedOperation = unsafeBitCast(isolatedOperation, to: (() -> Void).self)
                uncheckedOperation()
            }
        #endif
    }
}
