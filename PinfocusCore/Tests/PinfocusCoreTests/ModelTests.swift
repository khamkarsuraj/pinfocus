import Foundation
import Testing
@testable import PinfocusCore

struct TimerSnapshotTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func remainingComesFromTheEndDateWhileRunning() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, duration: 1500)
        #expect(snapshot.remaining(at: now) == 1500)
        #expect(snapshot.remaining(at: now.addingTimeInterval(100)) == 1400)
        #expect(snapshot.remaining(at: now.addingTimeInterval(2000)) == 0, "Never negative")
        #expect(snapshot.isActive)
    }

    @Test func remainingIsFrozenWhilePausedAndFullWhileIdle() {
        var snapshot = TimerSnapshot.running(by: "mac", at: now, duration: 1500)
        snapshot.state = .paused
        snapshot.endDate = nil
        snapshot.pausedRemaining = 321
        #expect(snapshot.remaining(at: now.addingTimeInterval(999)) == 321)
        #expect(snapshot.isActive)

        snapshot.state = .idle
        #expect(snapshot.remaining(at: now) == 1500)
        #expect(!snapshot.isActive)
    }

    @Test func describesSameTimerIgnoresTheWriteTimeAndTheControllerName() {
        let first = TimerSnapshot.running(by: "mac", name: "Mac", at: now)
        var second = first
        second.updatedAt = now.addingTimeInterval(60)
        second.controllerName = "Renamed"
        #expect(first.describesSameTimer(as: second))
        second.round = 2
        #expect(!first.describesSameTimer(as: second))
    }

    @Test func roundTripsThroughJSONWithISODates() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var snapshot = TimerSnapshot.running(by: "mac", at: now, targets: ["a", "b"], reminder: .everyTenMinutes)
        snapshot.accentHex = "#FF6A3D"
        let decoded = try decoder.decode(TimerSnapshot.self, from: try encoder.encode(snapshot))
        #expect(decoded == snapshot)
    }

    @Test func aColourChangeIsANewTimerToPublish() {
        var first = TimerSnapshot.running(by: "mac", at: now)
        first.accentHex = "#007AFF"
        var second = first
        second.accentHex = "#FF6A3D"
        #expect(!first.describesSameTimer(as: second))
    }
}

struct AccentColorTests {
    @Test func parsesHexWithOrWithoutTheHash() throws {
        let rgb = try #require(AccentColor.components("#FF6A3D"))
        #expect(abs(rgb.red - 1) < 0.001)
        #expect(abs(rgb.green - 0x6A / 255.0) < 0.001)
        #expect(abs(rgb.blue - 0x3D / 255.0) < 0.001)
        #expect(AccentColor.components("007aff") != nil)
        #expect(AccentColor.components("#12345") == nil)
        #expect(AccentColor.components("blue") == nil)
        #expect(AccentColor.components(AccentColor.defaultHex) != nil)
    }
}

struct FocusShieldTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let phone = "phone"

    private func state(_ snapshot: TimerSnapshot?, snooze: FocusShield.Snooze? = nil) -> FocusShield.State {
        FocusShield.State(snapshot: snapshot, deviceID: phone, snooze: snooze)
    }

    @Test func aRunningFocusAimedHereShields() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, targets: [phone])
        #expect(FocusShield.shouldShield(state(snapshot), now: now))
        #expect(FocusShield.shouldShield(state(snapshot), now: now.addingTimeInterval(24 * 60)))
    }

    @Test func nothingForBreaksPausesIdleOtherDevicesOrAnEndedPhase() {
        let other = TimerSnapshot.running(by: "mac", at: now, targets: ["tablet"])
        #expect(!FocusShield.shouldShield(state(other), now: now))
        let shortBreak = TimerSnapshot.running(by: "mac", at: now, targets: [phone], phase: .shortBreak)
        #expect(!FocusShield.shouldShield(state(shortBreak), now: now))
        var paused = TimerSnapshot.running(by: "mac", at: now, targets: [phone])
        paused.state = .paused
        #expect(!FocusShield.shouldShield(state(paused), now: now))
        paused.state = .idle
        #expect(!FocusShield.shouldShield(state(paused), now: now))
        let over = TimerSnapshot.running(by: "mac", at: now, targets: [phone])
        #expect(!FocusShield.shouldShield(state(over), now: now.addingTimeInterval(25 * 60)))
        #expect(!FocusShield.shouldShield(state(nil), now: now))
    }

    @Test func notNowOnceLastsForThePhaseAndNoLonger() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, targets: [phone])
        let snooze = FocusShield.snooze(snapshot, from: now.addingTimeInterval(60))
        #expect(snooze.until == nil)
        #expect(!FocusShield.shouldShield(state(snapshot, snooze: snooze), now: now.addingTimeInterval(20 * 60)))
        // A resumed or new focus phase has a new end date, so the reminder starts over.
        let next = TimerSnapshot.running(by: "mac", at: now.addingTimeInterval(30 * 60), targets: [phone])
        #expect(FocusShield.shouldShield(state(next, snooze: snooze), now: now.addingTimeInterval(31 * 60)))
    }

    @Test func notNowEveryFiveMinutesComesBackAfterTheInterval() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, targets: [phone], reminder: .everyFiveMinutes)
        let tapped = now.addingTimeInterval(60)
        let snooze = FocusShield.snooze(snapshot, from: tapped)
        #expect(snooze.until == tapped.addingTimeInterval(5 * 60))
        #expect(!FocusShield.shouldShield(state(snapshot, snooze: snooze), now: tapped.addingTimeInterval(4 * 60)))
        #expect(FocusShield.shouldShield(state(snapshot, snooze: snooze), now: tapped.addingTimeInterval(5 * 60)))
    }

    @Test func panelCopy() {
        let snapshot = TimerSnapshot.running(by: "mac", name: "Studio Mac", at: now, targets: [phone])
        #expect(FocusShield.title(for: snapshot, at: now.addingTimeInterval(1)) == "Focus · 24:59 left")
        #expect(FocusShield.subtitle(for: snapshot) == "Counting down on Studio Mac. Back to it whenever you're ready.")
        #expect(FocusShield.notNow == "Not now")
    }

    @Test func stateRoundTripsThroughDefaults() throws {
        let defaults = try #require(UserDefaults(suiteName: "FocusShieldTests"))
        defaults.removePersistentDomain(forName: "FocusShieldTests")
        let snapshot = TimerSnapshot.running(by: "mac", at: now, targets: [phone], reminder: .everyTenMinutes)
        let saved = state(snapshot, snooze: FocusShield.snooze(snapshot, from: now))
        ShieldStateStore.save(saved, to: defaults)
        #expect(ShieldStateStore.load(from: defaults) == saved)
        ShieldStateStore.save(nil, to: defaults)
        #expect(ShieldStateStore.load(from: defaults) == nil)
    }
}

struct ReminderFrequencyTests {
    @Test func intervalsAndNames() {
        #expect(ReminderFrequency.once.interval == nil)
        #expect(ReminderFrequency.everyFiveMinutes.interval == 300)
        #expect(ReminderFrequency.everyTenMinutes.interval == 600)
        #expect(ReminderFrequency.allCases.map(\.displayName) == ["Once per focus", "Again after 5 minutes", "Again after 10 minutes"])
    }
}

struct DeviceModelTests {
    @Test func knownIdentifiersGetTheirNames() {
        #expect(DeviceModel.name(for: "iPhone15,2") == "iPhone 14 Pro")
        #expect(DeviceModel.name(for: "iPhone16,1") == "iPhone 15 Pro")
        #expect(DeviceModel.name(for: "iPad14,3") == "iPad", "Unknown iPads are still called iPad")
        #expect(DeviceModel.name(for: "Mac15,6") == "Mac15,6", "Unknown identifiers pass through")
    }
}

struct SyncDeviceTests {
    @Test func staleAfterThirtyDays() {
        let seen = Date(timeIntervalSince1970: 1_700_000_000)
        let device = SyncDevice.mac("m", lastSeen: seen)
        #expect(!device.isStale(at: seen.addingTimeInterval(29 * 24 * 3600)))
        #expect(device.isStale(at: seen.addingTimeInterval(31 * 24 * 3600)))
    }

    @Test func everyKindHasASymbolAndAName() {
        for kind in SyncDevice.Kind.allCases {
            #expect(!kind.symbolName.isEmpty)
            #expect(!kind.displayName.isEmpty)
        }
    }
}

@MainActor
struct UserDefaultsSyncCacheTests {
    private func makeDefaults() -> UserDefaults {
        let suite = "app.pinfocus.core.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func theDeviceIDIsMadeOnceAndKept() {
        let defaults = makeDefaults()
        let first = UserDefaultsSyncCache(defaults: defaults).deviceID
        let second = UserDefaultsSyncCache(defaults: defaults).deviceID
        #expect(!first.isEmpty)
        #expect(first == second)
    }

    @Test func devicesAndSnapshotRoundTrip() {
        let defaults = makeDefaults()
        let cache = UserDefaultsSyncCache(defaults: defaults)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        cache.devices = [.phone("p"), .mac("m")]
        cache.snapshot = .running(by: "m", at: now)
        let again = UserDefaultsSyncCache(defaults: defaults)
        #expect(again.devices.map(\.id) == ["p", "m"])
        #expect(again.snapshot == .running(by: "m", at: now))
        again.snapshot = nil
        #expect(UserDefaultsSyncCache(defaults: defaults).snapshot == nil)
    }
}
