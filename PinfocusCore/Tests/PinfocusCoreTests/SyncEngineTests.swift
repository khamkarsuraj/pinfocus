import Foundation
import Testing
@testable import PinfocusCore

@MainActor
struct SyncEngineTests {
    private let transport = FakeSyncTransport()
    private let cache = MemorySyncCache(deviceID: "this-mac")
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeEngine() -> SyncEngine {
        let engine = SyncEngine(
            transport: { [transport] in transport },
            cache: cache,
            device: .mac("this-mac", name: "This Mac"),
            now: { [now] in now }
        )
        engine.publishDelay = 0
        return engine
    }

    @Test func startChecksTheAccountPreparesTheStoreRegistersAndPulls() async {
        transport.queueChanges(SyncChanges(devices: [.phone("phone", name: "Phone")]))
        let engine = makeEngine()
        engine.start()
        await engine.flush()

        #expect(transport.calls == ["accountStatus", "prepare", "save(device)", "fetchChanges"])
        #expect(engine.accountStatus == .available)
        #expect(transport.devices["this-mac"]?.lastSeen == now, "lastSeen is stamped on registration")
        #expect(engine.devices.map(\.name) == ["Phone", "This Mac"])
        #expect(engine.otherDevices.map(\.id) == ["phone"])
        #expect(engine.devices(of: .iPhone).count == 1)
        #expect(cache.devices.count == 2, "The list is cached for the next launch")
        #expect(engine.lastError == nil)
    }

    @Test func noAccountMeansNoStoreCalls() async {
        transport.status = .noAccount
        let engine = makeEngine()
        engine.start()
        await engine.flush()

        #expect(engine.accountStatus == .noAccount)
        #expect(transport.calls == ["accountStatus"])
        #expect(!transport.prepared)
    }

    @Test func rapidPublishesCollapseIntoTheLastWrite() async {
        let engine = makeEngine()
        engine.start()
        await engine.flush()

        let first = TimerSnapshot.running(by: "this-mac", at: now)
        var second = first
        second.phase = .shortBreak
        second.updatedAt = now.addingTimeInterval(1)
        engine.publish(first)
        engine.publish(second)
        #expect(engine.snapshot == second, "Shown locally at once")
        await engine.flush()

        #expect(transport.calls.filter { $0 == "save(snapshot)" }.count == 1)
        #expect(transport.snapshot == second)
        #expect(cache.snapshot == second)
    }

    @Test func publishIsIgnoredWhileInactive() async {
        let engine = makeEngine()
        engine.publish(.running(by: "this-mac", at: now))
        await engine.flush()
        #expect(transport.calls.isEmpty)
        #expect(engine.snapshot == nil)
    }

    @Test func pullMergesDevicesAndDropsDeletedOnes() async {
        cache.devices = [.phone("old-phone", name: "Old phone"), .mac("other-mac", name: "Other Mac")]
        let engine = makeEngine()
        #expect(engine.devices.count == 2, "The cached list is shown before the store answers")

        transport.queueChanges(SyncChanges(devices: [.mac("other-mac", name: "Renamed Mac")], deletedDeviceIDs: ["old-phone"]))
        engine.start()
        await engine.flush()

        #expect(engine.devices.map(\.name) == ["Renamed Mac", "This Mac"])
    }

    @Test func theNewestSnapshotWins() async {
        let engine = makeEngine()
        engine.start()
        await engine.flush()

        let mine = TimerSnapshot.running(by: "this-mac", at: now.addingTimeInterval(10))
        engine.publish(mine)
        await engine.flush()

        // A stale write from another Mac arrives after ours: ignored.
        transport.queueChanges(SyncChanges(snapshot: .updated(.running(by: "other-mac", at: now))))
        engine.refresh()
        await engine.flush()
        #expect(engine.snapshot == mine)

        // A newer one replaces ours.
        let theirs = TimerSnapshot.running(by: "other-mac", at: now.addingTimeInterval(20), targets: ["this-mac"])
        transport.queueChanges(SyncChanges(snapshot: .updated(theirs)))
        engine.refresh()
        await engine.flush()
        #expect(engine.snapshot == theirs)
        #expect(engine.followedSnapshot == theirs)
        #expect(cache.snapshot == theirs)
    }

    @Test func followedSnapshotNeedsAnotherControllerAimingAtThisDevice() async {
        let engine = makeEngine()
        engine.start()
        await engine.flush()

        transport.queueChanges(SyncChanges(snapshot: .updated(.running(by: "other-mac", at: now, targets: ["someone-else"]))))
        engine.refresh()
        await engine.flush()
        #expect(engine.snapshot != nil)
        #expect(engine.followedSnapshot == nil, "Not a target")

        engine.publish(.running(by: "this-mac", at: now.addingTimeInterval(5), targets: ["this-mac"]))
        await engine.flush()
        #expect(engine.followedSnapshot == nil, "Our own timer is not followed")
    }

    @Test func aDeletedTimerClearsTheSnapshot() async {
        let engine = makeEngine()
        engine.start()
        await engine.flush()
        transport.queueChanges(SyncChanges(snapshot: .updated(.running(by: "other-mac", at: now))))
        engine.refresh()
        await engine.flush()
        #expect(engine.snapshot != nil)

        transport.queueChanges(SyncChanges(snapshot: .deleted))
        engine.refresh()
        await engine.flush()
        #expect(engine.snapshot == nil)
        #expect(cache.snapshot == nil)
    }

    @Test func stopRemovesThisDeviceAndItsOwnTimer() async {
        let engine = makeEngine()
        engine.start()
        await engine.flush()
        engine.publish(.running(by: "this-mac", at: now))
        await engine.flush()
        #expect(transport.snapshot != nil)

        engine.stop()
        await engine.flush()
        #expect(!engine.isActive)
        #expect(transport.snapshot == nil)
        #expect(transport.devices["this-mac"] == nil)
        #expect(engine.snapshot == nil)
        #expect(cache.devices.contains { $0.id == "this-mac" }, "The cached list is kept for next time")
    }

    @Test func stopLeavesAnotherControllersTimerAlone() async {
        let engine = makeEngine()
        engine.start()
        await engine.flush()
        let theirs = TimerSnapshot.running(by: "other-mac", at: now)
        transport.queueChanges(SyncChanges(snapshot: .updated(theirs)))
        engine.refresh()
        await engine.flush()

        engine.stop()
        await engine.flush()
        #expect(!transport.calls.contains("deleteSnapshot"))
        #expect(transport.calls.last == "delete")
    }

    @Test func aFailureIsRecordedAndLaterWorkStillRuns() async {
        transport.failing = ["prepare"]
        let engine = makeEngine()
        engine.start()
        await engine.flush()
        #expect(engine.lastError == "prepare failed")
        #expect(!transport.calls.contains("save(device)"), "Registration waits for a prepared store")

        transport.failing = []
        engine.refresh()
        await engine.flush()
        #expect(engine.lastError == nil, "Cleared by the next success")
        #expect(transport.calls.last == "fetchChanges")
    }

    @Test func removeForgetsADeviceEverywhere() async {
        transport.seed(.phone("phone"))
        transport.queueChanges(SyncChanges(devices: [.phone("phone")]))
        let engine = makeEngine()
        engine.start()
        await engine.flush()
        #expect(transport.devices["phone"] != nil)

        engine.remove(deviceID: "phone")
        #expect(engine.devices.map(\.id) == ["this-mac"], "Gone from the list at once")
        await engine.flush()
        #expect(transport.devices["phone"] == nil)
        #expect(cache.devices.map(\.id) == ["this-mac"])
    }

    @Test func pollingReReadsTheStoreUntilStopped() async throws {
        let engine = makeEngine()
        engine.pollInterval = 0.02
        engine.start()
        await engine.flush()
        let before = transport.calls.filter { $0 == "fetchChanges" }.count
        try await Task.sleep(for: .seconds(0.15))
        await engine.flush()
        let during = transport.calls.filter { $0 == "fetchChanges" }.count
        #expect(during > before + 1)

        engine.stop()
        await engine.flush()
        let stopped = transport.calls.filter { $0 == "fetchChanges" }.count
        try await Task.sleep(for: .seconds(0.1))
        #expect(transport.calls.filter { $0 == "fetchChanges" }.count == stopped)
    }

    @Test func startTwiceIsOneStart() async {
        let engine = makeEngine()
        engine.start()
        engine.start()
        await engine.flush()
        #expect(transport.calls.filter { $0 == "accountStatus" }.count == 1)
    }
}
