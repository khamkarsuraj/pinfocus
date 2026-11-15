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
    private var applying: Task<Void, Never>?
    private let logger = Logger(subsystem: "app.pinfocus.ios", category: "Sync")

    /// `-demoActivity` on the command line: a sample focus as a Live Activity and no iCloud, for checking the
    /// banner and the Dynamic Island in the simulator, whose unsigned build has no iCloud entitlement.
    nonisolated static let isDemo = ProcessInfo.processInfo.arguments.contains("-demoActivity")

    init(
        cache: any SyncCache = UserDefaultsSyncCache(),
        transport: @escaping @Sendable () -> any SyncTransport = {
            PhoneSyncController.isDemo ? UnavailableSyncTransport() : CloudKitSyncTransport()
        },
        activity: LiveActivityController = LiveActivityController(),
        reminders: ReminderScheduler = ReminderScheduler()
    ) {
        sync = SyncEngine(transport: transport, cache: cache, device: Self.thisDevice(id: cache.deviceID))
        self.activity = activity
        self.reminders = reminders
    }

    /// This iPhone or iPad as the Mac will list it. iOS hands an app the name the user gave the device
    /// ("Suraj's iPhone") only with Apple's user-assigned-device-name entitlement; until then it says just
    /// "iPhone", and the model name stands in.
    static func thisDevice(id: String) -> SyncDevice {
        let device = UIDevice.current
        let model = hardwareModel()
        let generic = ["iPhone", "iPad", "iPod touch"]
        let name = generic.contains(device.name) ? model : device.name
        return SyncDevice(
            id: id,
            name: name,
            kind: device.userInterfaceIdiom == .pad ? .iPad : .iPhone,
            model: model,
            lastSeen: Date(),
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        )
    }

    /// "iPhone 14 Pro", from the machine identifier, since the marketing name is not available to apps.
    private static func hardwareModel() -> String {
        var system = utsname()
        uname(&system)
        let identifier = withUnsafeBytes(of: &system.machine) { buffer in
            String(bytes: buffer.prefix { $0 != 0 }, encoding: .utf8) ?? ""
        }
        return DeviceModel.name(for: identifier)
    }

    // MARK: - Lifecycle

    func showDemoActivityIfAsked() {
        guard Self.isDemo else { return }
        let now = Date()
        let demo = TimerSnapshot(
            phase: .focus,
            state: .running,
            round: 2,
            roundsPerSet: 4,
            phaseDuration: 25 * 60,
            endDate: now.addingTimeInterval(17 * 60),
            pausedRemaining: nil,
            controllerID: "demo",
            controllerName: "Studio Mac",
            updatedAt: now,
            targetDeviceIDs: [sync.thisDevice.id],
            reminderFrequency: .once,
            accentHex: "#007AFF"
        )
        shown = demo
        Task { await activity.show(demo) }
    }

    /// True when this iOS app runs on a Mac as "Designed for iPad". It would register as an iPad named after a
    /// model the user never owned (`iPad8,6`); the Mac app covers that Mac, so Sync stays off here.
    nonisolated static var isRunningOnMac: Bool { ProcessInfo.processInfo.isiOSAppOnMac }

    /// Always on: the phone has no Sync switch of its own. Registering is what makes it appear on the Mac.
    func start() {
        sync.$snapshot
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.apply() }
            .store(in: &cancellables)
        if Self.isDemo {
            showDemoActivityIfAsked()
            return
        }
        guard !Self.isRunningOnMac else { return }
        sync.start()
        apply()
    }

    /// In front again: the one time a Live Activity can be started, so a phase that began while the phone
    /// was locked gets its banner now.
    func becameActive() {
        sync.pollInterval = Self.foregroundPollInterval
        sync.refresh()
        reminders.refreshAuthorization()
        apply()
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
        await applying?.value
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
    /// The user turned Live Activities off for the app in Settings, so there is no banner and no Dynamic Island.
    var liveActivitiesOff: Bool { !activity.isAllowed }

    // MARK: - Applying a snapshot

    /// Runs after any apply still in flight, so a quick pair of changes lands in order.
    private func apply() {
        let previous = applying
        applying = Task { [weak self] in
            _ = await previous?.value
            await self?.applyNow()
        }
    }

    /// The Live Activity stays up for as long as the Mac offers this device a timer, idle included: iOS lets
    /// an app start an activity only while it is in front, but update one from the background, so a standby
    /// banner is what lets a phase that starts while the phone is locked appear on its own. iOS ends every
    /// activity after 8 hours; the next time the app is opened it starts a fresh one.
    private func applyNow() async {
        let offered = sync.followedSnapshot
        let summary = offered.map { "\($0.phase.rawValue) \($0.state.rawValue)" } ?? "none"
        logger.info("apply: \(summary, privacy: .public) live=\(self.activity.isLive)")
        shown = offered
        guard let offered else {
            activity.end()
            reminders.cancel()
            return
        }
        // An activity this launch has not shown yet may have had its banner swiped away, which leaves it in
        // the Dynamic Island only. Starting over brings the banner back; that is why opening the app is the fix.
        if !activity.isLive {
            await activity.endNow()
        }
        await activity.show(offered)
        // The banner is the reminder; notifications are only the nudges the user asked for.
        reminders.schedule(for: offered, includeStart: false)
    }
}
