import AppKit
import Combine
import ServiceManagement

/// The part of `SMAppService` the app uses, so tests can stand in a fake.
@MainActor
protocol LoginItemService: AnyObject {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
    /// Opens System Settings › General › Login Items.
    func openLoginItemsSettings()
}

/// `SMAppService.mainApp`: the app itself as a login item (macOS 13+, works in the sandbox).
@MainActor
final class MainAppLoginItem: LoginItemService {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
    func openLoginItemsSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// Settings › General "Launch at login" (#23). The system is the source of truth: `isEnabled` is read
/// back from `SMAppService.status` on every refresh, so a change made in System Settings › Login Items
/// shows up here; `SettingsStore.launchAtLogin` only caches the last known answer.
@MainActor
final class LaunchAtLoginController: ObservableObject {
    /// What the toggle shows. Enabled only when the system reports `.enabled`.
    @Published private(set) var isEnabled = false
    /// Shown under the toggle: the system still needs the user's approval, or a register/unregister failed.
    @Published private(set) var message: Message?

    enum Message: Equatable {
        /// macOS added the item but the user has to allow it in Login Items.
        case requiresApproval
        case failed(String)

        var text: String {
            switch self {
            case .requiresApproval:
                "macOS needs you to allow Pinfocus in Login Items before it can start at login."
            case .failed(let reason):
                "Couldn't change the login item: \(reason)"
            }
        }
    }

    private let service: any LoginItemService
    private let settings: SettingsStore
    private var cancellables = Set<AnyCancellable>()

    init(settings: SettingsStore, service: any LoginItemService = MainAppLoginItem()) {
        self.settings = settings
        self.service = service
        refresh()
    }

    /// Re-reads the status now and whenever the app comes to the front (the user may have been in
    /// System Settings › Login Items in between).
    func start() {
        refresh()
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
    }

    func refresh() {
        let status = service.status
        isEnabled = status == .enabled
        if settings.launchAtLogin != isEnabled {
            settings.launchAtLogin = isEnabled
        }
        message = status == .requiresApproval ? .requiresApproval : messageIfFailed
    }

    /// The toggle's action. Registers or unregisters, then reads the real status back.
    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            lastFailure = nil
        } catch {
            lastFailure = error.localizedDescription
        }
        refresh()
    }

    func openLoginItemsSettings() {
        service.openLoginItemsSettings()
    }

    private var lastFailure: String?

    private var messageIfFailed: Message? {
        lastFailure.map { .failed($0) }
    }
}
