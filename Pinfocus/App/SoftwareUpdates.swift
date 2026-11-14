import AppKit
import Combine

/// Settings › General "Software updates" (#94): the same row in both builds, with a different action behind it.
///
/// The App Store build cannot check for or install updates itself (Apple does both, and App Review rejects
/// apps that try), so "Check for Updates…" opens the App Store's Updates page and there is no toggle. The
/// direct-download build runs Sparkle's check and can turn the daily background check off; see
/// `UpdateController`.
@MainActor
final class SoftwareUpdates: ObservableObject {
    enum Channel: Equatable {
        /// Updates come from the Mac App Store.
        case appStore
        /// Updates come from the appcast on the website, through Sparkle.
        case direct
    }

    let channel: Channel
    /// The daily background check. Only the direct build shows the toggle; the App Store build keeps `false`.
    @Published var checksAutomatically: Bool {
        didSet {
            if checksAutomatically != oldValue {
                setAutomaticChecks(checksAutomatically)
            }
        }
    }
    /// When the last check ran, for the row's subtitle in the direct build. `nil` until the first check.
    @Published private(set) var lastChecked: Date?

    private let runCheck: @MainActor () -> Void
    private let setAutomaticChecks: @MainActor (Bool) -> Void
    private let readLastChecked: @MainActor () -> Date?
    private var cancellables = Set<AnyCancellable>()

    init(
        channel: Channel,
        checksAutomatically: Bool = false,
        lastChecked: @escaping @MainActor () -> Date? = { nil },
        setAutomaticChecks: @escaping @MainActor (Bool) -> Void = { _ in },
        check: @escaping @MainActor () -> Void
    ) {
        self.channel = channel
        self.checksAutomatically = checksAutomatically
        readLastChecked = lastChecked
        self.setAutomaticChecks = setAutomaticChecks
        runCheck = check
        self.lastChecked = lastChecked()
    }

    /// Re-reads the last check date now and whenever the app comes to the front: Sparkle records a check
    /// as it starts, and its result window brings the app forward.
    func start() {
        refresh()
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
    }

    /// "Check for Updates…" in Settings and, in the direct build, the chip's menu.
    func check() {
        runCheck()
        refresh()
    }

    func refresh() {
        lastChecked = readLastChecked()
    }

    /// Where "Check for Updates…" goes in the App Store build: the App Store app, on its Updates page.
    static let appStoreUpdatesPage = URL(string: "macappstore://showUpdatesPage")!

    /// The App Store build: no check of its own, no toggle, no network.
    static func appStore(open: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }) -> SoftwareUpdates {
        SoftwareUpdates(channel: .appStore) { open(appStoreUpdatesPage) }
    }
}
