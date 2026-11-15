import AppKit
import Combine
import Foundation
import IOKit
import PinfocusCore

/// Wires Sync into the Mac app (#104, #106): follows `SettingsStore.syncEnabled`, publishes this Mac's
/// timer whenever it changes and this Mac controls it, and hands a timer another Mac controls to
/// `TimerEngine.follow(_:)` when this Mac is one of its targets and chooses to follow.
///
/// The engine never waits on anything here. Publishing watches `TimerEngine.objectWillChange` and writes
/// only when the fields other devices care about change, so the once-a-second tick costs no store call.
@MainActor
final class SyncController: ObservableObject {
    let sync: SyncEngine
    /// "Registered", or why iCloud's silent push cannot reach this Mac. Nil until the system answers.
    @Published private(set) var pushStatus: String?
    /// A fallback for a push that never arrives: the store is re-read this often while Sync is on.
    static let pollInterval: TimeInterval = 60
    private let engine: TimerEngine
    private let settings: SettingsStore
    private let now: @MainActor () -> Date
    private var lastPublished: TimerSnapshot?
    private var cancellables = Set<AnyCancellable>()

    /// `transport` is only called when Sync is first turned on. The default is CloudKit when this build is
    /// signed for it, else a transport that explains why Sync cannot run.
    init(
        engine: TimerEngine,
        settings: SettingsStore,
        cache: any SyncCache = UserDefaultsSyncCache(),
        transport: @escaping @Sendable () -> any SyncTransport = SyncController.defaultTransport,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.engine = engine
        self.settings = settings
        self.now = now
        sync = SyncEngine(transport: transport, cache: cache, device: Self.thisMac(id: cache.deviceID, at: now()), now: now)
        sync.pollInterval = Self.pollInterval
    }

    static let defaultTransport: @Sendable () -> any SyncTransport = {
        CloudKitSyncTransport.isEntitled ? CloudKitSyncTransport() : UnavailableSyncTransport()
    }

    /// This Mac as other devices will list it.
    static func thisMac(id: String, at date: Date) -> SyncDevice {
        SyncDevice(
            id: id,
            name: Host.current().localizedName ?? "Mac",
            kind: .mac,
            model: hardwareModel(),
            lastSeen: date,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        )
    }

    /// "MacBook Pro (14-inch, Nov 2023)" where the system knows it (Apple silicon), else "Mac15,6".
    private static func hardwareModel() -> String {
        if let name = productName(), !name.isEmpty { return name }
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "" }
        var buffer = [UInt8](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return DeviceModel.name(for: String(bytes: buffer.prefix { $0 != 0 }, encoding: .utf8) ?? "")
    }

    /// The marketing name from the platform expert's `product-name`, which Apple silicon Macs carry.
    private static func productName() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let value = IORegistryEntryCreateCFProperty(service, "product-name" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Data else { return nil }
        return String(bytes: value.prefix { $0 != 0 }, encoding: .utf8)
    }

    // MARK: - Lifecycle

    func start() {
        // `@Published` fires before the property changes; every reaction reads the settled store.
        settings.$syncEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in self?.setEnabled(enabled) }
            .store(in: &cancellables)

        // `objectWillChange` fires before the engine's properties change; read them on the next turn.
        engine.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.publishIfChanged() }
            .store(in: &cancellables)

        // A new device list or reminder choice travels in the next snapshot.
        settings.$syncEnabledDevices
            .combineLatest(settings.$syncReminderFrequency)
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in self?.publishIfChanged() }
            .store(in: &cancellables)

        // A new ring colour (Settings › Appearance, or the system accent) recolours the other devices too.
        settings.accentColorPublisher
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.publishIfChanged() }
            .store(in: &cancellables)

        settings.$syncFollowsOtherMacs
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.followIfOffered() }
            .store(in: &cancellables)

        sync.$snapshot
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.followIfOffered() }
            .store(in: &cancellables)

        // The store may have moved while the Mac slept.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.sync.refresh() }
            .store(in: &cancellables)
    }

    func stop() {
        cancellables.removeAll()
    }

    /// A silent push from iCloud: something changed.
    func didReceiveRemoteNotification() {
        sync.refresh()
    }

    func didRegisterForRemoteNotifications() {
        pushStatus = "Registered"
    }

    func didFailToRegisterForRemoteNotifications(_ error: Error) {
        pushStatus = "Not available: \(error.localizedDescription)"
    }

    private func setEnabled(_ enabled: Bool) {
        if enabled {
            sync.start()
            lastPublished = nil
            publishIfChanged()
        } else {
            sync.stop()
            lastPublished = nil
            if engine.isFollowing {
                engine.stopFollowing()
            }
        }
    }

    // MARK: - Publishing

    /// This Mac's timer, as the other devices should see it.
    func makeSnapshot() -> TimerSnapshot {
        TimerSnapshot(
            phase: engine.phase,
            state: engine.state,
            round: engine.round,
            roundsPerSet: engine.roundsPerSet,
            phaseDuration: engine.currentPhaseDuration,
            endDate: engine.endDate,
            pausedRemaining: engine.pausedRemaining,
            controllerID: sync.thisDevice.id,
            controllerName: sync.thisDevice.name,
            updatedAt: now(),
            targetDeviceIDs: settings.syncEnabledDevices,
            reminderFrequency: settings.syncReminderFrequency,
            accentHex: settings.accentColor.hexString
        )
    }

    private func publishIfChanged() {
        guard settings.syncEnabled, !engine.isFollowing else { return }
        let snapshot = makeSnapshot()
        if let lastPublished, lastPublished.describesSameTimer(as: snapshot) { return }
        lastPublished = snapshot
        sync.publish(snapshot)
    }

    // MARK: - Following

    /// Mirrors a timer another Mac aimed at this one, or lets go of one that is no longer offered.
    private func followIfOffered() {
        guard settings.syncEnabled else { return }
        if let offered = sync.followedSnapshot, settings.syncFollowsOtherMacs {
            engine.follow(offered)
            lastPublished = nil
        } else if engine.isFollowing {
            engine.stopFollowing()
        }
    }
}
