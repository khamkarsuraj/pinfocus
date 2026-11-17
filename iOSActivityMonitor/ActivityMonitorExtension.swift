import DeviceActivity
import Foundation
import PinfocusCore

/// Screen Time's callbacks while the app is not running (#117): enough phone use makes the reminder due (the
/// shield goes up over the open app), and the end of the focus phase lifts it.
final class ActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity == ShieldSystem.phaseEnd else { return }
        ShieldSystem.phaseEnded()
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        guard activity == ShieldSystem.use, event == ShieldSystem.usage else { return }
        ShieldSystem.usageReached()
    }
}
