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

struct ReminderScheduleTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func onceIsTheStartFallbackAndOneNudgeFiveMinutesIn() {
        let snapshot = TimerSnapshot.running(by: "mac", name: "Studio Mac", at: now, duration: 25 * 60)
        let reminders = ReminderSchedule.reminders(for: snapshot, now: now)
        #expect(reminders.map { $0.date.timeIntervalSince(now) } == [0, 300])
        #expect(reminders[0].title == "Focus started · 25:00")
        #expect(reminders[0].body == "On Studio Mac. Open Pinfocus once and the countdown stays on your Lock Screen.")
        #expect(reminders[1].title == "Time to refocus · 20:00 left")
        #expect(reminders[1].body == "Counting down on Studio Mac. Back to it whenever you're ready.")
    }

    @Test func theStartFallbackIsSkippedWhenTheBannerIsUp() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, duration: 25 * 60)
        let reminders = ReminderSchedule.reminders(for: snapshot, now: now, includeStart: false)
        #expect(reminders.map { $0.date.timeIntervalSince(now) } == [300])
    }

    @Test func everyFiveMinutesRepeatsUntilJustBeforeTheEnd() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, duration: 25 * 60, reminder: .everyFiveMinutes)
        let reminders = ReminderSchedule.reminders(for: snapshot, now: now, includeStart: false)
        #expect(reminders.map { $0.date.timeIntervalSince(now) } == [300, 600, 900, 1200])
        #expect(reminders.last?.title == "Time to refocus · 05:00 left")
    }

    @Test func everyTenMinutesFromTheMiddleOfAPhase() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, duration: 25 * 60, reminder: .everyTenMinutes)
        let later = now.addingTimeInterval(7 * 60)
        let reminders = ReminderSchedule.reminders(for: snapshot, now: later)
        #expect(reminders.map { $0.date.timeIntervalSince(later) } == [0, 600])
        #expect(reminders[1].title == "Time to refocus · 08:00 left")
    }

    @Test func aShortPhaseGetsNoNudge() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, duration: 4 * 60)
        #expect(ReminderSchedule.reminders(for: snapshot, now: now, includeStart: false).isEmpty)
        #expect(ReminderSchedule.reminders(for: snapshot, now: now).count == 1)
    }

    @Test func nothingWhilePausedIdleOrOver() {
        var snapshot = TimerSnapshot.running(by: "mac", at: now)
        snapshot.state = .paused
        #expect(ReminderSchedule.reminders(for: snapshot, now: now).isEmpty)
        snapshot.state = .idle
        #expect(ReminderSchedule.reminders(for: snapshot, now: now).isEmpty)
        snapshot = .running(by: "mac", at: now)
        #expect(ReminderSchedule.reminders(for: snapshot, now: now.addingTimeInterval(30 * 60)).isEmpty)
    }

    @Test func breaksHaveTheirOwnCopy() {
        let snapshot = TimerSnapshot.running(
            by: "mac", name: "Mac", at: now, duration: 10 * 60, reminder: .everyFiveMinutes, phase: .shortBreak
        )
        let reminders = ReminderSchedule.reminders(for: snapshot, now: now)
        #expect(reminders[0].title == "Short break started · 10:00")
        #expect(reminders[1].title == "Short break · 05:00 left")
        #expect(reminders[1].body == "Enjoy the break. Mac will let you know when focus starts again.")
    }

    @Test func theListStaysUnderTheSystemLimit() {
        let snapshot = TimerSnapshot.running(by: "mac", at: now, duration: 10 * 60 * 60, reminder: .everyFiveMinutes)
        #expect(ReminderSchedule.reminders(for: snapshot, now: now).count == ReminderSchedule.limit)
    }
}

struct ReminderFrequencyTests {
    @Test func intervalsAndNames() {
        #expect(ReminderFrequency.once.interval == nil)
        #expect(ReminderFrequency.everyFiveMinutes.interval == 300)
        #expect(ReminderFrequency.everyTenMinutes.interval == 600)
        #expect(ReminderFrequency.allCases.map(\.displayName) == ["Once, after 5 minutes", "Every 5 minutes", "Every 10 minutes"])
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
