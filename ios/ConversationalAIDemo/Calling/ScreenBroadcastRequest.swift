// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Dispatch
import Foundation
import notify

/**
 ScreenBroadcastRequest coordinates one broadcast between the app and ReplayKit.
 An App Group file identifies the request; notifications carry lifecycle state.
 */
struct ScreenBroadcastRequest: Sendable {
    /** State lists the broadcast lifecycle signals shared with the host app. */
    enum State: UInt64, Sendable {
        case waiting
        case started
        case finished
        case failedBeforeCapture
    }

    /** the selection identity shared by the host and broadcast extension */
    let id: UUID
    private let requestURL: URL
    private let notificationName: String

    /** Resolves the shared request file and selection-specific notification. */
    init?(appGroupID: String, id: UUID) {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }
        self.id = id
        requestURL = container.appendingPathComponent("screen-broadcast-request")
        notificationName = "\(appGroupID).screen-broadcast.\(id.uuidString)"
    }

    // MARK: - Shared Request

    /** Reads the pending host request without treating absence as a failure. */
    static func pending(appGroupID: String) -> Self? {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID),
            let data = try? Data(contentsOf: container.appendingPathComponent("screen-broadcast-request")),
            let value = String(data: data, encoding: .utf8),
            let id = UUID(uuidString: value)
        else {
            return nil
        }
        return Self(appGroupID: appGroupID, id: id)
    }

    /** Atomically publishes this selection for the broadcast extension. */
    func prepare() throws {
        try Data(id.uuidString.utf8).write(to: requestURL, options: .atomic)
    }

    /** Removes this selection without invalidating a newer host request. */
    func invalidate() {
        guard let data = try? Data(contentsOf: requestURL),
            String(data: data, encoding: .utf8) == id.uuidString
        else {
            return
        }
        do {
            try FileManager.default.removeItem(at: requestURL)
        } catch {
            NSLog("[WARN] [ScreenShare] Could not invalidate the broadcast request (code: \((error as NSError).code)).")
        }
    }

    // MARK: - Lifecycle Notifications

    /** Delivers broadcast lifecycle changes to the host's main actor. */
    func observe(_ handler: @escaping @MainActor @Sendable (State) -> Void) -> Int32? {
        var token: Int32 = -1
        let result = notify_register_dispatch(notificationName, &token, .main) { token in
            guard let state = Self.state(for: token) else { return }
            MainQueueCompatibility.run { handler(state) }
        }
        if result != NOTIFY_STATUS_OK {
            NSLog("[ERROR] [ScreenShare] Could not observe broadcast state (\(result)).")
        }
        return result == NOTIFY_STATUS_OK ? token : nil
    }

    /** Reads the latest lifecycle state, including coalesced notifications. */
    static func state(for token: Int32) -> State? {
        var value: UInt64 = 0
        guard notify_get_state(token, &value) == NOTIFY_STATUS_OK else { return nil }
        return State(rawValue: value)
    }

    /** Cancels a lifecycle or stop-request notification registration. */
    static func stopObserving(_ token: Int32) {
        notify_cancel(token)
    }

    /** Delivers host stop requests on the extension's capture queue. */
    func observeStopRequests(on queue: DispatchQueue, handler: @escaping @Sendable () -> Void) -> Int32? {
        var token: Int32 = -1
        let result = notify_register_dispatch("\(notificationName).stop", &token, queue) { _ in
            handler()
        }
        if result != NOTIFY_STATUS_OK {
            NSLog("[ERROR] [ScreenShare] Could not observe broadcast stop requests (\(result)).")
        }
        return result == NOTIFY_STATUS_OK ? token : nil
    }

    /** Posts a stop request without waiting for extension shutdown. */
    func requestStop() -> Bool {
        notify_post("\(notificationName).stop") == NOTIFY_STATUS_OK
    }

    /** Stores the lifecycle state before notifying the host app. */
    func signal(_ state: State) {
        var token: Int32 = -1
        let registrationResult = notify_register_check(notificationName, &token)
        guard registrationResult == NOTIFY_STATUS_OK else {
            NSLog("[ERROR] [ScreenShare] Could not register broadcast state (\(registrationResult)).")
            return
        }
        defer { notify_cancel(token) }
        // Preserve the latest state even when notifications are coalesced.
        let stateResult = notify_set_state(token, state.rawValue)
        guard stateResult == NOTIFY_STATUS_OK else {
            NSLog("[ERROR] [ScreenShare] Could not store broadcast state (\(stateResult)).")
            return
        }
        let postResult = notify_post(notificationName)
        if postResult != NOTIFY_STATUS_OK {
            NSLog("[ERROR] [ScreenShare] Could not post broadcast state (\(postResult)).")
        }
    }
}
