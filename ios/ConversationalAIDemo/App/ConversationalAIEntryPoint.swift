// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import UIKit

@objc(ConversationalAIEntryPoint)
@MainActor
public final class ConversationalAIEntryPoint: NSObject {
    @objc(makeViewControllerWithAppGroupID:extensionBundleID:)
    public static func makeViewController(appGroupID: String, extensionBundleID: String) -> UIViewController {
        let controller = EmbeddedHomeViewController(
            screenShareConfiguration: .init(appGroupID: appGroupID, extensionBundleID: extensionBundleID)
        )
        controller.modalPresentationStyle = .fullScreen
        return controller
    }
}

private final class EmbeddedHomeViewController: UIViewController {
    private let screenShareConfiguration: VoiceCallController.ScreenShareConfiguration

    init(screenShareConfiguration: VoiceCallController.ScreenShareConfiguration) {
        self.screenShareConfiguration = screenShareConfiguration
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(screenShareConfiguration:).")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let host = UIHostingController(
            rootView: EmbeddedHomeRoot(
                onClose: { [weak self] in self?.dismiss(animated: true) },
                screenShareConfiguration: screenShareConfiguration
            )
        )
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
    }
}

private struct EmbeddedHomeRoot: View {
    let onClose: () -> Void
    let screenShareConfiguration: VoiceCallController.ScreenShareConfiguration
    @State private var phase = EmbeddedHomeRoot.currentPhase

    // A UIKit host does not provide the SwiftUI App lifecycle environment.
    var body: some View {
        HomeView(onClose: onClose, screenShareConfiguration: screenShareConfiguration)
            .environment(\.scenePhase, phase)
            .onAppear { phase = Self.currentPhase }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                phase = .active
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                phase = .inactive
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                phase = .background
            }
    }

    private static var currentPhase: ScenePhase {
        switch UIApplication.shared.applicationState {
        case .active: return .active
        case .inactive: return .inactive
        case .background: return .background
        @unknown default: return .inactive
        }
    }
}

enum DemoResources {
    private final class Locator: NSObject {}

    static let bundle: Bundle = {
        let containingBundle = Bundle(for: Locator.self)
        guard let url = containingBundle.url(forResource: "ConversationalAI", withExtension: "bundle"),
            let resources = Bundle(url: url)
        else { return containingBundle }
        return resources
    }()
}
