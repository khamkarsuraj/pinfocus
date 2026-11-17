#if os(iOS)
import DeviceActivity
import Foundation
import ManagedSettings
import os

/// The Screen Time calls behind `FocusShield` (#117), shared by the app, the shield action extension and
/// the activity monitor extension: one `ManagedSettingsStore` that shields every app or nothing, and the
/// two `DeviceActivity` monitors that work while the app is not running.
///
/// - `phaseEnd` runs from the start of a focus phase to its end date; its end lifts the shield even if
///   iCloud's push never arrives. Screen Time refuses schedules under 15 minutes, so shorter phases rely on
///   the push and on the panel itself, which lifts a shield it finds out of date.
/// - `snoozeUse` starts at "Not now" with one event: the reminder interval of phone use, across every app.
///   Reaching it puts the shield back.
public enum ShieldSystem {
    // Apple's name types are not Sendable, so they are made from these on each use.
    public static var storeName: ManagedSettingsStore.Name { ManagedSettingsStore.Name("focus") }
    public static var phaseEnd: DeviceActivityName { DeviceActivityName("focus.phaseEnd") }
    public static var snoozeUse: DeviceActivityName { DeviceActivityName("focus.snoozeUse") }
    public static var usage: DeviceActivityEvent.Name { DeviceActivityEvent.Name("use") }
    /// `DeviceActivityCenter.MonitoringError.intervalTooShort` below this.
    public static let minimumSchedule: TimeInterval = 15 * 60
    private static let logger = Logger(subsystem: "app.pinfocus.ios", category: "Shield")

    /// Shields every app (iOS keeps a few of its own, such as Phone and Settings, reachable) or clears ours.
    public static func setShield(_ on: Bool) {
        let store = ManagedSettingsStore(named: storeName)
        if on {
            store.shield.applicationCategories = .all()
        } else {
            store.clearAllSettings()
        }
        logger.info("shield \(on ? "on" : "off", privacy: .public)")
    }

    /// Applies `state` at `now`: the shield, and the phase-end monitor while it is up.
    public static func apply(_ state: FocusShield.State, now: Date = Date()) {
        let on = FocusShield.shouldShield(state, now: now)
        setShield(on)
        if on, let endDate = state.snapshot?.endDate {
            monitorPhaseEnd(at: endDate, from: now)
        } else {
            DeviceActivityCenter().stopMonitoring([phaseEnd])
        }
    }

    /// "Not now": records the snooze, lifts the shield and, unless the reminder is once per focus, counts the
    /// next interval of phone use. Returns the snooze.
    @discardableResult
    public static func snooze(_ state: inout FocusShield.State, now: Date = Date()) -> FocusShield.Snooze? {
        guard let snapshot = state.snapshot else { return nil }
        let snooze = FocusShield.snooze(snapshot, from: now)
        state.snooze = snooze
        ShieldStateStore.save(state)
        setShield(false)
        if let interval = snapshot.reminderFrequency.interval {
            monitorUse(for: interval, from: now)
        }
        return snooze
    }

    /// The usage monitor reached its threshold: the shield comes back if the phase is still on.
    public static func snoozeExpired(now: Date = Date()) {
        DeviceActivityCenter().stopMonitoring([snoozeUse])
        guard var state = ShieldStateStore.load() else { return }
        state.snooze = nil
        ShieldStateStore.save(state)
        apply(state, now: now)
    }

    private static func monitorPhaseEnd(at endDate: Date, from now: Date) {
        let center = DeviceActivityCenter()
        center.stopMonitoring([phaseEnd])
        guard endDate.timeIntervalSince(now) >= minimumSchedule else { return }
        let schedule = DeviceActivitySchedule(intervalStart: components(now), intervalEnd: components(endDate), repeats: false)
        do {
            try center.startMonitoring(phaseEnd, during: schedule)
        } catch {
            logger.error("phase-end monitor: \(error, privacy: .public)")
        }
    }

    private static func monitorUse(for interval: TimeInterval, from now: Date) {
        let center = DeviceActivityCenter()
        center.stopMonitoring([snoozeUse])
        // The schedule only has to outlast the interval; a day is well inside Screen Time's limits.
        let schedule = DeviceActivitySchedule(
            intervalStart: components(now),
            intervalEnd: components(now.addingTimeInterval(24 * 60 * 60)),
            repeats: false
        )
        // No applications, categories or web domains: the event counts all activity.
        let event = DeviceActivityEvent(threshold: DateComponents(minute: Int(interval / 60)))
        do {
            try center.startMonitoring(snoozeUse, during: schedule, events: [usage: event])
        } catch {
            logger.error("usage monitor: \(error, privacy: .public)")
        }
    }

    private static func components(_ date: Date) -> DateComponents {
        Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    }
}
#endif
