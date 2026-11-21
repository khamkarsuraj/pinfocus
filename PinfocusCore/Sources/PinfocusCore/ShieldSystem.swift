#if os(iOS)
import DeviceActivity
import Foundation
import ManagedSettings
import os

/// The Screen Time calls behind `FocusShield` (#117), shared by the app, the shield action extension and
/// the activity monitor extension: one `ManagedSettingsStore` that shields every app or nothing, and two
/// `DeviceActivity` monitors that work while the app is not running.
///
/// - `use` counts phone use across every app (an event with no tokens includes all activity). Reaching its
///   threshold is what makes a reminder due: the shield goes up and covers whatever app is open. It is
///   started when a focus phase begins (a minute of use) and again at "Not now" (the reminder interval).
/// - `phaseEnd` runs while the shield is up, until the phase's end date, and lifts it even if iCloud's push
///   never arrives. Screen Time refuses schedules under 15 minutes, so near the end the push and the panel
///   itself, which lifts a shield it finds out of date, take over.
public enum ShieldSystem {
    // Apple's name types are not Sendable, so they are made from these on each use.
    public static var storeName: ManagedSettingsStore.Name { ManagedSettingsStore.Name("focus") }
    public static var use: DeviceActivityName { DeviceActivityName("focus.use") }
    public static var phaseEnd: DeviceActivityName { DeviceActivityName("focus.phaseEnd") }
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

    /// The app's entry point: brings `state` up to date with `snapshot`, saves it and applies it. Arms the
    /// usage monitor for a phase it has not seen; leaves a running one alone.
    public static func apply(_ snapshot: TimerSnapshot?, deviceID: String, now: Date = Date()) {
        let previous = ShieldStateStore.load() ?? FocusShield.State(snapshot: nil, deviceID: deviceID)
        let state = FocusShield.updated(previous, with: snapshot, deviceID: deviceID)
        ShieldStateStore.save(state)
        let newPhase = state.phaseID != previous.phaseID
        apply(state, now: now, rearm: newPhase ? FocusShield.firstReminderAfter : nil)
    }

    /// Puts the shield and the monitors where `state` says. `rearm` restarts the usage monitor with that much
    /// use to go; nil keeps whatever monitor is running, or starts one if none is.
    public static func apply(_ state: FocusShield.State, now: Date = Date(), rearm: TimeInterval? = nil) {
        let center = DeviceActivityCenter()
        let on = FocusShield.shouldShield(state, now: now)
        setShield(on)
        if on, let endDate = state.snapshot?.endDate {
            monitorPhaseEnd(at: endDate, from: now)
        } else {
            center.stopMonitoring([phaseEnd])
        }
        guard FocusShield.isArmed(state, now: now), !on else {
            center.stopMonitoring([use])
            return
        }
        if let rearm {
            monitorUse(for: rearm, from: now)
        } else if !center.activities.contains(use) {
            monitorUse(for: FocusShield.firstReminderAfter, from: now)
        }
    }

    /// "Not now": the shield comes down, and unless the reminder is once per focus the next interval of use
    /// is counted.
    public static func notNow(now: Date = Date()) {
        guard let state = ShieldStateStore.load() else {
            setShield(false)
            return
        }
        let (next, nextAfter) = FocusShield.notNow(state)
        ShieldStateStore.save(next)
        setShield(false)
        DeviceActivityCenter().stopMonitoring([phaseEnd])
        if let nextAfter {
            monitorUse(for: nextAfter, from: now)
        } else {
            DeviceActivityCenter().stopMonitoring([use])
        }
    }

    /// The usage monitor reached its threshold: the reminder is due, if the phase is still on.
    public static func usageReached(now: Date = Date()) {
        DeviceActivityCenter().stopMonitoring([use])
        guard let state = ShieldStateStore.load() else { return }
        let next = FocusShield.reminderDue(state)
        ShieldStateStore.save(next)
        apply(next, now: now)
    }

    /// The phase's end date passed while the app was not running.
    public static func phaseEnded(now: Date = Date()) {
        DeviceActivityCenter().stopMonitoring([phaseEnd, use])
        guard let state = ShieldStateStore.load() else {
            setShield(false)
            return
        }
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
        center.stopMonitoring([use])
        // The schedule only has to outlast the interval; a day is well inside Screen Time's limits.
        let schedule = DeviceActivitySchedule(
            intervalStart: components(now),
            intervalEnd: components(now.addingTimeInterval(24 * 60 * 60)),
            repeats: false
        )
        // No applications, categories or web domains: the event counts all activity.
        let event = DeviceActivityEvent(threshold: DateComponents(minute: max(1, Int(interval / 60))))
        do {
            try center.startMonitoring(use, during: schedule, events: [usage: event])
            logger.info("usage monitor armed for \(Int(interval)) s")
        } catch {
            logger.error("usage monitor: \(error, privacy: .public)")
        }
    }

    private static func components(_ date: Date) -> DateComponents {
        Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    }
}
#endif
