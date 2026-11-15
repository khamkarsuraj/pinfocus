import Foundation
import os
import PinfocusCore
import UserNotifications

/// Posts the Mac's reminders as local notifications (#109): time-sensitive, so they show on the Lock
/// Screen even under a Focus mode. Rescheduled on every change and cleared when the phase stops.
@MainActor
final class ReminderScheduler {
    static let identifierPrefix = "pinfocus.reminder."

    private let center = UNUserNotificationCenter.current()
    private var scheduledFor: TimerSnapshot?
    private(set) var denied = false
    private let logger = Logger(subsystem: "app.pinfocus.ios", category: "Reminders")

    /// Asks once, with the system prompt; the screen explains why before the first phase arrives.
    func refreshAuthorization() {
        Task {
            let settings = await center.notificationSettings()
            switch settings.authorizationStatus {
            case .notDetermined:
                do {
                    denied = try await !center.requestAuthorization(options: [.alert, .sound])
                } catch {
                    logger.error("Authorization failed: \(error, privacy: .public)")
                }
            case .denied:
                denied = true
            default:
                denied = false
            }
        }
    }

    private var scheduledWithStart = false

    func schedule(for snapshot: TimerSnapshot, includeStart: Bool = true) {
        let same = scheduledFor.map { $0.describesSameTimer(as: snapshot) } ?? false
        guard !same || (includeStart && !scheduledWithStart) else { return }
        scheduledFor = snapshot
        scheduledWithStart = includeStart || (same && scheduledWithStart)
        let reminders = ReminderSchedule.reminders(for: snapshot, now: Date(), includeStart: includeStart)
        Task {
            await clearPending()
            for (index, reminder) in reminders.enumerated() {
                let content = UNMutableNotificationContent()
                content.title = reminder.title
                content.body = reminder.body
                content.interruptionLevel = .timeSensitive
                let delay = max(1, reminder.date.timeIntervalSinceNow)
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
                let request = UNNotificationRequest(identifier: "\(Self.identifierPrefix)\(index)", content: content, trigger: trigger)
                do {
                    try await center.add(request)
                } catch {
                    logger.error("Could not schedule a reminder: \(error, privacy: .public)")
                }
            }
        }
    }

    func cancel() {
        guard scheduledFor != nil else { return }
        scheduledFor = nil
        scheduledWithStart = false
        Task { await clearPending() }
    }

    private func clearPending() async {
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(Self.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)
    }
}
