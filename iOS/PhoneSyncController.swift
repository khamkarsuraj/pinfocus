import Combine
import Foundation
import os
import PinfocusCore
import UIKit

/// Drives the phone's side of Sync (#107): keeps this device registered so the Mac can list it, and turns
/// each snapshot aimed at it into a Live Activity and a set of reminders. Everything is read-only.
@MainActor
final class PhoneSyncController: ObservableObject {
    let sync: SyncEngine
    /// What the screen shows: the Mac's timer when there is one for this device.
    @Published private(set) var shown: TimerSnapshot?
    /// "Registered", or why iCloud's silent push cannot reach this device. Nil until the system answers.
    @Published private(set) var pushStatus: String?
    /// While the app is on screen the store is re-read this often, so a missed push costs seconds, not a relaunch.
    static let foregroundPollInterval: TimeInterval = 10

    private let activity: LiveActivityController
    private let reminders: ReminderScheduler
    private var cancellables = Set<AnyCancellable>()
    private let logger = Logger(subsystem: "app.pinfocus.ios", category: "Sync")

    init(
        cache: any SyncCache = UserDefaultsSyncCache(),
        transport: @escaping @Sendable () -> any SyncTransport = { CloudKitSyncTransport() },
        activity: LiveActivityController = LiveActivityController(),
        reminders: ReminderScheduler = ReminderScheduler()
    ) {
        sync = SyncEngine(transport: transport, cache: cache, device: Self.thisDevice(id: cache.deviceID))
        self.activity = activity
        self.reminders = reminders
    }

    /// This iPhone or iPad as the Mac will list it.
    static func thisDevice(id: String) -> SyncDevice {
        let device = UIDevice.current
        return SyncDevice(
            id: id,
            name: device.name,
            kind: device.userInterfaceIdiom == .pad ? .iPad : .iPhone,
            model: hardwareModel(),
            lastSeen: Date(),
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        )
    }

    /// "iPhone16,1": the machine identifier, since the marketing name is not available to apps.
    private static func hardwareModel() -> String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { buffer in
            String(bytes: buffer.prefix { $0 != 0 }, encoding: .utf8) ?? ""
        }
    }

    // MARK: - Lifecycle

    /// Always on: the phone has no Sync switch of its own. Registering is what makes it appear on the Mac.
    func start() {
        sync.$snapshot
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.apply() }
            .store(in: &cancellables)
        sync.start()
        apply()
    }

    func becameActive() {
        sync.pollInterval = Self.foregroundPollInterval
        sync.refresh()
        reminders.refreshAuthorization()
    }

    /// In the background only the push and the hourly heartbeat read the store.
    func becameInactive() {
        sync.pollInterval = nil
    }

    /// Reads the store and updates the activity and reminders. True when something changed.
    func didReceiveRemoteNotification() async -> Bool {
        let before = sync.snapshot
        sync.refresh()
        await sync.flush()
        apply()
        return before != sync.snapshot
    }

    func pushRegistered() {
        pushStatus = "Registered"
    }

    func pushRegistrationFailed(_ error: Error) {
        pushStatus = "Not available: \(error.localizedDescription)"
        logger.error("Push registration failed: \(error, privacy: .public)")
    }

    var notificationsDenied: Bool { reminders.denied }

    // MARK: - Applying a snapshot

    private func apply() {
        let offered = sync.followedSnapshot
        shown = offered
        guard let offered, offered.isActive else {
            activity.end()
            reminders.cancel()
            return
        }
        activity.show(offered)
        reminders.schedule(for: offered)
    }
}
