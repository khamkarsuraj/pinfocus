import AppKit
import Combine
import SwiftUI

/// The onboarding window: 620×440, centred, closable but not resizable, with a transparent title bar so
/// the cobalt backdrop runs up to the traffic lights. Closing it with the red button
/// counts as Skip, so a user who dismisses it still gets a pin and is never asked again.
@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    let flow: OnboardingFlow
    /// Called after the window has closed, however it closed.
    var onClose: (() -> Void)?
    private var cancellables = Set<AnyCancellable>()

    init(flow: OnboardingFlow, settings: SettingsStore) {
        self.flow = flow
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: OnboardingView.size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = OnboardingCopy.welcomeTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // Cobalt is dark in both appearances.
        window.appearance = NSAppearance(named: .darkAqua)
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        window.contentView = NSHostingView(rootView: OnboardingView(flow: flow, settings: settings))
        window.center()
        super.init(window: window)
        window.delegate = self

        // The content swaps in place, so VoiceOver would not notice a new step on its own: announce
        // the step's title and position ("How many times an hour…, Step 2 of 5").
        flow.$step
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] step in self?.announce(step) }
            .store(in: &cancellables)
    }

    /// What VoiceOver says when a step appears.
    static func announcement(for step: OnboardingStep) -> String {
        let title: String = switch step {
        case .welcome: OnboardingCopy.welcomeTitle
        case .phoneCheck: OnboardingCopy.phoneCheckTitle
        case .phoneTime: OnboardingCopy.phoneTimeTitle
        case .result: OnboardingCopy.resultLead
        case .placePin: OnboardingCopy.placePinTitle
        }
        return "\(title), \(step.progressText)"
    }

    private func announce(_ step: OnboardingStep) {
        guard let window else { return }
        NSAccessibility.post(
            element: window,
            notification: .announcementRequested,
            userInfo: [.announcement: Self.announcement(for: step), .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Brings the window to the front, activating the app for it (the one other intentional activation
    /// besides Settings; `ActivationHelper` hands focus back when the window closes).
    func show() {
        ActivationHelper.shared.activate()
        window?.center()
        showWindow(nil)
        window.map(ActivationHelper.bringForward)
    }

    nonisolated func windowWillClose(_ notification: Notification) {
        MainActor.assumeIsolated {
            flow.windowDidClose()
            onClose?()
        }
    }
}

/// Presents the flow on first launch and again from Settings › General "Run again…" (FR-30).
///
/// Owned by `AppDelegate`, which supplies what the flow needs from the rest of the app: showing the
/// pins, highlighting the chip and starting the timer.
@MainActor
final class OnboardingController: ObservableObject {
    private let settings: SettingsStore
    private let actions: OnboardingFlow.Actions
    private(set) var windowController: OnboardingWindowController?

    init(settings: SettingsStore, actions: OnboardingFlow.Actions) {
        self.settings = settings
        self.actions = actions
    }

    /// True while the window is on screen.
    var isPresented: Bool {
        windowController?.window?.isVisible == true
    }

    /// Shows the flow on first launch. Returns false when onboarding was already completed, in which
    /// case the caller places the pins itself.
    @discardableResult
    func presentIfNeeded() -> Bool {
        guard !settings.hasCompletedOnboarding else { return false }
        present()
        return true
    }

    /// Opens the window, or brings the open one forward. A re-run starts from the stored answers.
    func present() {
        if let existing = windowController, existing.window?.isVisible == true {
            existing.show()
            return
        }
        var actions = self.actions
        actions.dismiss = { [weak self] in self?.windowController?.close() }
        let flow = OnboardingFlow(settings: settings, actions: actions)
        let controller = OnboardingWindowController(flow: flow, settings: settings)
        controller.onClose = { [weak self] in self?.windowController = nil }
        windowController = controller
        controller.show()
    }
}
