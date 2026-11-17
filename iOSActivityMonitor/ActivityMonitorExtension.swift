import DeviceActivity
import Foundation
import PinfocusCore

/// Screen Time's callbacks while the app is not running (#117): the end of the focus phase lifts the shield,
/// and the reminder interval of phone use after "Not now" brings it back.
final class ActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity == ShieldSystem.phaseEnd else { return }
        guard let state = ShieldStateStore.load() else {
            ShieldSystem.setShield(false)
            return
        }
        ShieldSystem.apply(state)
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        guard activity == ShieldSystem.snoozeUse, event == ShieldSystem.usage else { return }
        ShieldSystem.snoozeExpired()
    }
}
