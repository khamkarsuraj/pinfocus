import Combine
import Foundation
import os
import PinfocusCore
import UIKit

/// Drives the phone's side of Sync (#107): keeps this device registered so the Mac can list it, and turns
/// each snapshot aimed at it into the focus shield (#117). Everything is read-only.
@MainActor
final class PhoneSyncController: ObservableObject {
    let sync: SyncEngine
    let access: ScreenTimeAccess
    /// What the screen shows: the Mac's timer when there is one for this device.
    @Published private(set) var shown: TimerSnapshot?
    /// "Registered", or why iCloud's silent push cannot reach this device. Nil until the system answers.
    @Published private(set) var pushStatus: String?
    /// While the app is on screen the store is re-read this often, so a missed push costs seconds, not a relaunch.
    static let foregroundPollInterval: TimeInterval = 10

    private let shield: FocusShieldController
    private var cancellables = Set<AnyCancellable>()
    private var applying: Task<Void, Never>?
    private let logger = Logger(subsystem: "app.pinfocus.ios", category: "Sync")

    /// `-demoTimer` on the command line: a sample focus on the screen and no iCloud, for checking the screen
    /// in the simulator, whose unsigned build has no iCloud entitlement.
    nonisolated static let isDemo = ProcessInfo.processInfo.arguments.contains("-demoTimer")

    init(
        cache: any SyncCache = UserDefaultsSyncCache(),
        transport: @escaping @Sendable () -> any SyncTransport = {
            PhoneSyncController.isDemo ? UnavailableSyncTransport() : CloudKitSyncTransport()
        },
        shield: FocusShieldController = FocusShieldController(),
        access: ScreenTimeAccess = ScreenTimeAccess()
    ) {
        sync = SyncEngine(transport: transport, cache: cache, device: Self.thisDevice(id: cache.deviceID))
        self.shield = shield
        self.access = access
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

    func showDemoTimerIfAsked() {
        guard Self.isDemo else { return }
        let now = Date()
        shown = TimerSnapshot(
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
            reminderFrequency: .everyFiveMinutes,
            accentHex: "#007AFF"
        )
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
        access.$status
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.apply() }
            .store(in: &cancellables)
        if Self.isDemo {
            showDemoTimerIfAsked()
            return
        }
        guard !Self.isRunningOnMac else { return }
        sync.start()
        apply()
    }

    /// In front again: ask for Screen Time access if never asked, and catch up with the store.
    func becameActive() {
        sync.pollInterval = Self.foregroundPollInterval
        sync.refresh()
        guard !Self.isRunningOnMac, !Self.isDemo else { return }
        access.requestIfNeeded()
        apply()
    }

    /// In the background only the push and the hourly heartbeat read the store.
    func becameInactive() {
        sync.pollInterval = nil
    }

    /// Reads the store and updates the shield. True when something changed.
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

    // MARK: - Applying a snapshot

    /// Runs after any apply still in flight, so a quick pair of changes lands in order.
    private func apply() {
        let previous = applying
        applying = Task { [weak self] in
            _ = await previous?.value
            self?.applyNow()
        }
    }

    private func applyNow() {
        let offered = sync.followedSnapshot
        let summary = offered.map { "\($0.phase.rawValue) \($0.state.rawValue)" } ?? "none"
        logger.info("apply: \(summary, privacy: .public) screenTime=\(String(describing: self.access.status), privacy: .public)")
        shown = offered
        guard !Self.isRunningOnMac, !Self.isDemo else { return }
        shield.apply(offered, deviceID: sync.thisDevice.id, allowed: access.isApproved)
    }
}
