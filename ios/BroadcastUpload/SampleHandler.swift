import CoreMedia
import Dispatch
import Foundation
import ReplayKit

/** SampleHandler forwards ReplayKit samples to the RTC screen capturer. */
final class SampleHandler: RPBroadcastSampleHandler, ByteRtcScreenCapturerExtDelegate, @unchecked Sendable {
    // MARK: - Configuration

    private static var appGroupID: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "RTC_SCREEN_SHARE_APP_GROUP") as? String else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("group."), !trimmed.contains("$("), !trimmed.contains("${") else {
            return nil
        }
        return trimmed
    }

    // MARK: - Broadcast State

    private let screenCapturer = ByteRtcScreenCapturerExt.shared
    // Capture state, SDK calls, and sample forwarding share this serial queue.
    private let captureQueue = DispatchQueue(label: "broadcast-capture", qos: .userInitiated)
    private let captureQueueKey = DispatchSpecificKey<Bool>()
    private var stopMessage = "stopShare"
    private var broadcastRequest: ScreenBroadcastRequest?
    private var stopRequestToken: Int32?
    private var captureStarted = false
    private var didFinish = false

    /** Initializes the broadcast sample handler. */
    override init() {
        super.init()
        captureQueue.setSpecific(key: captureQueueKey, value: true)
    }

    // MARK: - RPBroadcastSampleHandler

    /** Starts screen capture after validating the shared App Group. */
    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        guard let appGroupID = Self.appGroupID,
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil
        else {
            NSLog("[ERROR] [ScreenShare] The configured App Group is unavailable.")
            finishBroadcastWithError(
                NSError(
                    domain: "BroadcastUpload.Configuration",
                    code: 1,
                    userInfo: [
                        NSLocalizedDescriptionKey:
                            "Screen sharing requires a configured App Group enabled for both the app and BroadcastUpload signing targets."
                    ]
                )
            )
            return
        }
        guard let request = ScreenBroadcastRequest.pending(appGroupID: appGroupID) else {
            NSLog("[WARN] [ScreenShare] Broadcast rejected without an active call request.")
            finishBroadcastWithError(
                NSError(
                    domain: RPRecordingErrorDomain,
                    code: RPRecordingErrorCode.userDeclined.rawValue,
                    userInfo: [NSLocalizedDescriptionKey: "Start screen sharing from an active call."]
                )
            )
            return
        }
        withCaptureQueue {
            broadcastRequest = request
            guard let token = request.observeStopRequests(on: captureQueue, handler: { [weak self] in
                self?.finishCapture(notifyReplayKit: true)
            }) else {
                stopMessage = "Could not observe broadcast stop requests."
                finishCapture(notifyReplayKit: true)
                return
            }
            stopRequestToken = token
            // The picker may have been abandoned while this extension launched.
            guard ScreenBroadcastRequest.pending(appGroupID: appGroupID)?.id == request.id else {
                NSLog("[INFO] [ScreenShare] Broadcast request was cancelled before capture.")
                finishCapture(notifyReplayKit: true)
                return
            }
            request.signal(.started)
            captureStarted = true
            screenCapturer.start(with: self, groupId: appGroupID)
            NSLog("[INFO] [ScreenShare] Broadcast started.")
        }
    }

    /** Records that ReplayKit paused the broadcast. */
    override func broadcastPaused() {
        NSLog("[INFO] [ScreenShare] Broadcast paused.")
    }

    /** Records that ReplayKit resumed the broadcast. */
    override func broadcastResumed() {
        NSLog("[INFO] [ScreenShare] Broadcast resumed.")
    }

    /** Stops screen capture when ReplayKit finishes the broadcast. */
    override func broadcastFinished() {
        NSLog("[INFO] [ScreenShare] Broadcast finished.")
        withCaptureQueue {
            finishCapture(notifyReplayKit: false)
        }
    }

    /** Forwards each media sample to the RTC screen capturer. */
    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        // Forward synchronously so frames cannot accumulate behind shutdown.
        withCaptureQueue {
            guard captureStarted, !didFinish else { return }
            screenCapturer.processSampleBuffer(sampleBuffer, with: sampleBufferType)
        }
    }

    // MARK: - ByteRtcScreenCapturerExtDelegate

    /** Finishes the broadcast with the stop reason supplied by the app. */
    func onQuitFromApp() {
        captureQueue.async { [self] in finishCapture(notifyReplayKit: true) }
    }

    /** Updates the stop reason without logging the app's message payload. */
    func onReceiveMessage(fromApp message: Data) {
        captureQueue.async { [self] in
            if let decoded = String(data: message, encoding: .utf8), !decoded.isEmpty {
                stopMessage = decoded
            }
        }
    }

    /** Stops the broadcast when its connection to the app closes. */
    func onSocketDisconnect() {
        NSLog("[INFO] [ScreenShare] App connection closed.")
        captureQueue.async { [self] in finishCapture(notifyReplayKit: true) }
    }

    /** Records the app connection for debug diagnostics. */
    func onSocketConnect() {
        #if DEBUG
            NSLog("[DEBUG] [ScreenShare] App connection established.")
        #endif
    }

    /** Accepts app heartbeat notifications without emitting repetitive logs. */
    func onNotifyAppRunning() {}

    /** Executes capture work synchronously without reentering the queue. */
    private func withCaptureQueue(_ body: () -> Void) {
        if DispatchQueue.getSpecific(key: captureQueueKey) == true {
            body()
        } else {
            captureQueue.sync(execute: body)
        }
    }

    /** Stops capture once and signals its terminal state to the host app. */
    private func finishCapture(notifyReplayKit: Bool) {
        guard !didFinish else { return }
        didFinish = true
        let request = broadcastRequest
        broadcastRequest = nil
        if let token = stopRequestToken {
            ScreenBroadcastRequest.stopObserving(token)
            stopRequestToken = nil
        }
        let hadStartedCapture = captureStarted
        if captureStarted {
            captureStarted = false
            screenCapturer.stop()
        }
        if notifyReplayKit {
            finishBroadcastWithError(
                NSError(
                    domain: RPRecordingErrorDomain,
                    code: RPRecordingErrorCode.userDeclined.rawValue,
                    userInfo: [NSLocalizedFailureReasonErrorKey: stopMessage]
                )
            )
        }
        // The host also waits for RTC shutdown before selecting another source.
        request?.signal(hadStartedCapture ? .finished : .failedBeforeCapture)
    }
}
