// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import UIKit

struct DemoNavigationView<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        NavigationView(content: content)
            .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct DemoLabeledContent<Label: View, Value: View>: View {
    private let label: Label
    private let value: Value

    init(@ViewBuilder content: () -> Value, @ViewBuilder label: () -> Label) {
        self.label = label()
        value = content()
    }

    init(_ title: String, value: String) where Label == Text, Value == Text {
        label = Text(title)
        self.value = Text(value)
    }

    var body: some View {
        HStack {
            label
            Spacer()
            value.foregroundColor(.secondary).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

enum DemoVerticalEdge {
    case top
    case bottom
}

extension Color {
    static var demoIndigo: Color { Color(UIColor.systemIndigo) }
}

extension View {
    func demoBackground<Background: View>(
        alignment: Alignment = .center,
        @ViewBuilder content: () -> Background
    ) -> some View {
        background(content(), alignment: alignment)
    }

    func demoBackground(_ color: Color) -> some View {
        background(color)
    }

    func demoBackground<S: Shape>(_ color: Color, in shape: S) -> some View {
        background(shape.fill(color))
    }

    func demoOverlay<Overlay: View>(
        alignment: Alignment = .center,
        @ViewBuilder content: () -> Overlay
    ) -> some View {
        overlay(content(), alignment: alignment)
    }

    @ViewBuilder
    func demoSafeAreaInset<Inset: View>(
        edge: DemoVerticalEdge, spacing: CGFloat = 0,
        @ViewBuilder content: () -> Inset
    ) -> some View {
        if #available(iOS 15, *) {
            safeAreaInset(edge: edge == .top ? .top : .bottom, spacing: spacing, content: content)
        } else {
            VStack(spacing: spacing) {
                if edge == .top { content() }
                self
                if edge == .bottom { content() }
            }
        }
    }

    @ViewBuilder
    func demoSheetPresentation() -> some View {
        #if compiler(>=5.8)
            if #available(iOS 16.4, *) {
                presentationDetents([.fraction(0.8)]).presentationDragIndicator(.visible).presentationCornerRadius(28)
            } else if #available(iOS 16, *) {
                presentationDetents([.fraction(0.8)]).presentationDragIndicator(.visible)
            } else {
                self
            }
        #else
            if #available(iOS 16, *) {
                presentationDetents([.fraction(0.8)]).presentationDragIndicator(.visible)
            } else {
                self
            }
        #endif
    }

    @ViewBuilder
    func demoScrollBounce() -> some View {
        #if compiler(>=5.8)
            if #available(iOS 16.4, *) { scrollBounceBehavior(.basedOnSize) } else { self }
        #else
            self
        #endif
    }

    @ViewBuilder
    func demoScrollDismissesKeyboard() -> some View {
        if #available(iOS 16, *) {
            scrollDismissesKeyboard(.interactively)
        } else {
            simultaneousGesture(DragGesture().onChanged { _ in
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            })
        }
    }

    @ViewBuilder
    func demoPrivacySensitive() -> some View {
        if #available(iOS 15, *) { privacySensitive() } else { self }
    }

    @ViewBuilder
    func demoTextSelection() -> some View {
        if #available(iOS 15, *) { textSelection(.enabled) } else { self }
    }

    @ViewBuilder
    func demoTint(_ color: Color) -> some View {
        if #available(iOS 15, *) { tint(color) } else { accentColor(color) }
    }

    func demoInteractiveDismissDisabled(_ disabled: Bool = true, onAttempt: (() -> Void)? = nil) -> some View {
        background(DemoDismissGuard(disabled: disabled, onAttempt: onAttempt).frame(width: 0, height: 0))
    }

    func demoTask<ID: Equatable>(id: ID, action: @escaping @MainActor () async -> Void) -> some View {
        modifier(DemoTaskModifier(id: id, action: action))
    }

    func demoTask(action: @escaping @MainActor () async -> Void) -> some View {
        demoTask(id: true, action: action)
    }
}

private struct DemoTaskModifier<ID: Equatable>: ViewModifier {
    let id: ID
    let action: @MainActor () async -> Void
    @State private var task: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .onAppear { restart() }
            .onChange(of: id) { _ in restart() }
            .onDisappear {
                task?.cancel()
                task = nil
            }
    }

    private func restart() {
        task?.cancel()
        task = Task { @MainActor in
            guard !Task.isCancelled else { return }
            await action()
        }
    }
}

private struct DemoDismissGuard: UIViewControllerRepresentable {
    let disabled: Bool
    let onAttempt: (() -> Void)?

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.disabled = disabled
        controller.onAttempt = onAttempt
        controller.updateRegistration()
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.removeRegistration()
    }

    final class Controller: UIViewController {
        private struct Request {
            let disabled: Bool
            let onAttempt: (() -> Void)?
        }

        private final class Registration: NSObject, UIAdaptivePresentationControllerDelegate {
            let original: Bool
            var requests: [UUID: Request] = [:]
            private weak var presentationController: UIPresentationController?
            private weak var previousDelegate: (any UIAdaptivePresentationControllerDelegate)?

            var disabled: Bool { original || requests.values.contains(where: \.disabled) }

            init(original: Bool) { self.original = original }

            func updateDelegate(for target: UIViewController) {
                guard requests.values.contains(where: { $0.onAttempt != nil }),
                    let presentation = target.presentationController
                else {
                    restoreDelegate()
                    return
                }
                if presentationController !== presentation {
                    restoreDelegate()
                    presentationController = presentation
                }
                if presentation.delegate !== self {
                    previousDelegate = presentation.delegate
                    presentation.delegate = self
                }
            }

            func restoreDelegate() {
                if let presentationController, presentationController.delegate === self {
                    presentationController.delegate = previousDelegate
                }
                presentationController = nil
                previousDelegate = nil
            }

            func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
                !disabled && (previousDelegate?.presentationControllerShouldDismiss?(presentationController) ?? true)
            }

            func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
                if let onAttempt = requests.values.compactMap(\.onAttempt).first {
                    onAttempt()
                } else {
                    previousDelegate?.presentationControllerDidAttemptToDismiss?(presentationController)
                }
            }

            // SwiftUI still needs its delegate notifications to update sheet bindings.
            func presentationControllerWillDismiss(_ presentationController: UIPresentationController) {
                previousDelegate?.presentationControllerWillDismiss?(presentationController)
            }

            func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
                previousDelegate?.presentationControllerDidDismiss?(presentationController)
            }
        }

        // Nested editors share a modal: one valid editor must not unlock another.
        private static let registrations = NSMapTable<UIViewController, Registration>.weakToStrongObjects()
        private let identifier = UUID()
        private weak var registeredParent: UIViewController?
        var disabled = false
        var onAttempt: (() -> Void)?

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            updateRegistration()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            updateRegistration()
        }

        func updateRegistration() {
            guard var target = parent else {
                removeRegistration()
                return
            }
            while let ancestor = target.parent { target = ancestor }
            if registeredParent !== target {
                removeRegistration()
                registeredParent = target
            }
            let registration = Self.registrations.object(forKey: target) ?? Registration(original: target.isModalInPresentation)
            registration.requests[identifier] = Request(disabled: disabled, onAttempt: onAttempt)
            Self.registrations.setObject(registration, forKey: target)
            target.isModalInPresentation = registration.disabled
            registration.updateDelegate(for: target)
        }

        func removeRegistration() {
            guard let target = registeredParent, let registration = Self.registrations.object(forKey: target) else { return }
            registration.requests.removeValue(forKey: identifier)
            target.isModalInPresentation = registration.disabled
            if registration.requests.isEmpty {
                registration.restoreDelegate()
                Self.registrations.removeObject(forKey: target)
            } else {
                registration.updateDelegate(for: target)
            }
            registeredParent = nil
        }
    }
}

struct DemoCallButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white.opacity(configuration.isPressed ? 0.25 : 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
