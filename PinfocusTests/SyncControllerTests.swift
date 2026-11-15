import Foundation
import PinfocusCore
import Testing
@testable import Pinfocus

/// Records what the Mac writes to the store and hands back what was queued.
private final class RecordingSyncTransport: SyncTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var storedCalls: [String] = []
    private var storedSnapshots: [TimerSnapshot] = []
    private var storedPending: [SyncChanges] = []

    var calls: [String] { lock.withLock { storedCalls } }
    var snapshots: [TimerSnapshot] { lock.withLock { storedSnapshots } }

    func queue(_ changes: SyncChanges) {
        lock.withLock { storedPending.append(changes) }
    }

    func accountStatus() async throws -> SyncAccountStatus {
        lock.withLock { storedCalls.append("accountStatus") }
        return .available
    }

    func prepare() async throws { lock.withLock { storedCalls.append("prepare") } }
    func save(device: SyncDevice) async throws { lock.withLock { storedCalls.append("save(device)") } }
    func delete(deviceID: String) async throws { lock.withLock { storedCalls.append("delete") } }
    func deleteSnapshot() async throws { lock.withLock { storedCalls.append("deleteSnapshot") } }

    func save(snapshot: TimerSnapshot) async throws {
        lock.withLock {
            storedCalls.append("save(snapshot)")
            storedSnapshots.append(snapshot)
        }
    }

    func fetchChanges() async throws -> SyncChanges {
        lock.withLock {
            storedCalls.append("fetchChanges")
            return storedPending.isEmpty ? .none : storedPending.removeFirst()
        }
    }
}

@MainActor
private final class Harness {
    let clock = ManualClock()
    let ticks = ManualTickSource()
    let transport = RecordingSyncTransport()
    let cache = MemorySyncCache(deviceID: "this-mac")
    let settings: SettingsStore
    let engine: TimerEngine
    let controller: SyncController

    init() {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        settings = SettingsStore(userDefaults: defaults)
        engine = TimerEngine(configuration: settings.timerConfiguration, clock: clock, tickSource: ticks)
        controller = SyncController(
            engine: engine,
            settings: settings,
            cache: cache,
            transport: { [transport] in transport },
            now: { [clock] in clock.now() }
        )
        controller.sync.publishDelay = 0
        controller.start()
    }

    /// Lets the main-queue hops in the controller run, then waits for the store calls they queued.
    func settle() async {
        for _ in 0..<3 {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            await controller.sync.flush()
        }
    }

    func otherMacsTimer(targets: Set<String> = ["this-mac"], at date: Date? = nil) -> TimerSnapshot {
        let now = date ?? clock.now()
        return TimerSnapshot(
            phase: .focus,
            state: .running,
            round: 2,
            roundsPerSet: 4,
            phaseDuration: 25 * 60,
            endDate: now.addingTimeInterval(20 * 60),
            pausedRemaining: nil,
            controllerID: "other-mac",
            controllerName: "Studio Mac",
            updatedAt: now,
            targetDeviceIDs: targets,
            reminderFrequency: .once
        )
    }
}

@MainActor
struct SyncControllerTests {
    @Test func syncOffTouchesNothing() async {
        let harness = Harness()
        harness.engine.start()
        await harness.settle()
        #expect(harness.transport.calls.isEmpty)
        #expect(!harness.controller.sync.isActive)
    }

    @Test func turningSyncOnRegistersThisMacAndPublishesTheTimer() async {
        let harness = Harness()
        harness.settings.syncEnabled = true
        await harness.settle()

        #expect(harness.transport.calls.prefix(4) == ["accountStatus", "prepare", "save(device)", "fetchChanges"])
        #expect(harness.transport.snapshots.count == 1)
        let published = harness.transport.snapshots[0]
        #expect(published.state == .idle)
        #expect(published.controllerID == "this-mac")
        #expect(published.controllerName == harness.controller.sync.thisDevice.name)
        #expect(published.phaseDuration == 25 * 60)
        #expect(published.accentHex == harness.settings.accentColor.hexString)
    }

    @Test func aNewRingColourIsPublished() async {
        let harness = Harness()
        harness.settings.syncEnabled = true
        await harness.settle()

        harness.settings.accentColorMode = .theme
        harness.settings.themeColor = "#FF6A3D"
        await harness.settle()
        #expect(harness.transport.snapshots.last?.accentHex == "#FF6A3D")
    }

    @Test func aControlPublishesOnceAndTicksDoNot() async {
        let harness = Harness()
        harness.settings.syncEnabled = true
        await harness.settle()

        harness.engine.start()
        await harness.settle()
        for _ in 0..<5 {
            harness.clock.advance(by: 1)
            harness.ticks.tick()
            await harness.settle()
        }
        #expect(harness.transport.snapshots.count == 2, "Idle at switch-on, then the start; no write per tick")
        let running = harness.transport.snapshots[1]
        #expect(running.state == .running)
        #expect(running.endDate == harness.engine.endDate)

        harness.engine.pause()
        await harness.settle()
        #expect(harness.transport.snapshots.last?.state == .paused)
        #expect(harness.transport.snapshots.last?.pausedRemaining == harness.engine.pausedRemaining)
    }

    @Test func deviceAndReminderChoicesTravelInTheNextWrite() async {
        let harness = Harness()
        harness.settings.syncEnabled = true
        await harness.settle()

        harness.settings.syncEnabledDevices = ["phone"]
        await harness.settle()
        harness.settings.syncReminderFrequency = .everyTenMinutes
        await harness.settle()

        let last = harness.transport.snapshots.last
        #expect(last?.targetDeviceIDs == ["phone"])
        #expect(last?.reminderFrequency == .everyTenMinutes)
        #expect(harness.transport.snapshots.count == 3)
    }

    @Test func aTimerAnotherMacAimsHereIsFollowed() async {
        let harness = Harness()
        harness.settings.syncEnabled = true
        await harness.settle()
        let writes = harness.transport.snapshots.count

        harness.transport.queue(SyncChanges(snapshot: .updated(harness.otherMacsTimer(at: harness.clock.now().addingTimeInterval(5)))))
        harness.controller.didReceiveRemoteNotification()
        await harness.settle()

        #expect(harness.engine.isFollowing)
        #expect(harness.engine.remoteController == "Studio Mac")
        #expect(harness.engine.state == .running)
        #expect(harness.engine.round == 2)
        #expect(harness.engine.remaining(at: harness.clock.now()) == 20 * 60 + 5, "Its end date, five seconds after ours")
        #expect(harness.transport.snapshots.count == writes, "Following writes nothing")

        // A control here takes over and publishes this Mac as the controller.
        harness.engine.pause()
        await harness.settle()
        #expect(!harness.engine.isFollowing)
        #expect(harness.transport.snapshots.last?.controllerID == "this-mac")
        #expect(harness.transport.snapshots.last?.state == .paused)
    }

    @Test func notFollowedWhenNotATargetOrWhenFollowingIsOff() async {
        let harness = Harness()
        harness.settings.syncEnabled = true
        await harness.settle()

        harness.transport.queue(SyncChanges(snapshot: .updated(harness.otherMacsTimer(targets: ["someone-else"]))))
        harness.controller.didReceiveRemoteNotification()
        await harness.settle()
        #expect(!harness.engine.isFollowing)

        harness.settings.syncFollowsOtherMacs = false
        harness.transport.queue(SyncChanges(snapshot: .updated(harness.otherMacsTimer(at: harness.clock.now().addingTimeInterval(5)))))
        harness.controller.didReceiveRemoteNotification()
        await harness.settle()
        #expect(!harness.engine.isFollowing)

        harness.settings.syncFollowsOtherMacs = true
        await harness.settle()
        #expect(harness.engine.isFollowing, "Turning following back on picks up the offered timer")
    }

    @Test func turningSyncOffLetsGoOfAFollowedTimerAndLeavesTheStore() async {
        let harness = Harness()
        harness.settings.syncEnabled = true
        await harness.settle()
        harness.transport.queue(SyncChanges(snapshot: .updated(harness.otherMacsTimer(at: harness.clock.now().addingTimeInterval(5)))))
        harness.controller.didReceiveRemoteNotification()
        await harness.settle()
        #expect(harness.engine.isFollowing)

        harness.settings.syncEnabled = false
        await harness.settle()
        #expect(!harness.engine.isFollowing)
        #expect(harness.engine.state == .running, "What was on screen carries on as this Mac's own timer")
        #expect(harness.transport.calls.last == "delete")
        #expect(!harness.transport.calls.contains("deleteSnapshot"), "The other Mac's timer is not ours to delete")
    }

    @Test func thisMacIsDescribedForTheOthers() {
        let device = SyncController.thisMac(id: "abc", at: Date(timeIntervalSince1970: 1_700_000_000))
        #expect(device.id == "abc")
        #expect(device.kind == .mac)
        #expect(!device.name.isEmpty)
        #expect(device.model.hasPrefix("Mac") || device.model.hasPrefix("iMac") || device.model.hasPrefix("Virtual"))
    }
}

struct SyncDeviceRowTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func recentDevicesShowWhenTheyWereSeen() {
        let device = SyncDevice(
            id: "p", name: "Phone", kind: .iPhone, model: "iPhone16,1", lastSeen: now.addingTimeInterval(-7200), appVersion: "0.2"
        )
        #expect(SyncDeviceRow.detail(for: device, now: now) == "iPhone16,1 · Last seen 2 hours ago")
    }

    @Test func staleDevicesSayHowLongAndSkipAMissingModel() {
        let device = SyncDevice(
            id: "m", name: "Old Mac", kind: .mac, model: "", lastSeen: now.addingTimeInterval(-45 * 86_400), appVersion: "0.2"
        )
        #expect(SyncDeviceRow.detail(for: device, now: now) == "Not seen for 45 days")
    }
}
