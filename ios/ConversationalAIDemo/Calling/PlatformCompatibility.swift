// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import AVFoundation
import Darwin
import Foundation

enum MicrophonePermission {
    static func request() async -> Bool {
        #if compiler(>=5.9)
            if #available(iOS 17, *) {
                return await AVAudioApplication.requestRecordPermission()
            }
        #endif
        return await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission {
                continuation.resume(returning: $0)
            }
        }
    }
}

enum CallClock {
    private static let secondsPerTick: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom) / 1_000_000_000
    }()

    // Unlike wall time, this clock cannot jump, and it includes device sleep.
    static var now: TimeInterval {
        Double(mach_continuous_time()) * secondsPerTick
    }
}

extension URLSession {
    func demoData(for request: URLRequest) async throws -> (Data, URLResponse) {
        if #available(iOS 15, *) {
            return try await data(for: request)
        }
        let cancellation = RequestCancellation()
        return try await withTaskCancellationHandler(operation: {
            try Task.checkCancellation()
            let result: (Data, URLResponse) = try await withCheckedThrowingContinuation { continuation in
                let task = dataTask(with: request) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let data, let response {
                        continuation.resume(returning: (data, response))
                    } else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                    }
                }
                cancellation.start(task)
            }
            try Task.checkCancellation()
            return result
        }, onCancel: {
            cancellation.cancel()
        })
    }
}

private final class RequestCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionDataTask?
    private var isCancelled = false

    func start(_ task: URLSessionDataTask) {
        lock.lock()
        self.task = task
        let shouldCancel = isCancelled
        lock.unlock()
        if shouldCancel { task.cancel() }
        task.resume()
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let current = task
        lock.unlock()
        current?.cancel()
    }
}
