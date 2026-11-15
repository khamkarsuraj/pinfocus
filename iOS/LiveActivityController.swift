import ActivityKit
import Foundation
import os
import PinfocusCore

/// Starts, updates and ends the one Live Activity (#108). The countdown runs on the system's clock from
/// the snapshot's end date, so an update is only needed when the phase, state or round changes.
///
/// `Activity` is not `Sendable`, so every ActivityKit call happens inside one detached task that looks
/// the activities up itself; this object only remembers what it last asked for.
@MainActor
final class LiveActivityController {
    private var lastState: PinfocusActivityAttributes.ContentState?
    private var lastController: String?
    nonisolated private static let logger = Logger(subsystem: "app.pinfocus.ios", category: "LiveActivity")

    /// Shows `snapshot`: a new activity for a new controller, an update otherwise. Nothing when the user
    /// has turned Live Activities off for the app, and nothing when the content is unchanged.
    func show(_ snapshot: TimerSnapshot) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = PinfocusActivityAttributes.ContentState(snapshot: snapshot)
        let controller = snapshot.controllerName
        guard state != lastState || controller != lastController else { return }
        lastState = state
        lastController = controller
        Task.detached(priority: .userInitiated) {
            await Self.apply(state, controller: controller)
        }
    }

    /// Ends every activity of the app's, including one left from a previous launch.
    func end() {
        lastState = nil
        lastController = nil
        Task.detached(priority: .userInitiated) {
            await Self.endAll()
        }
    }

    nonisolated private static func apply(_ state: PinfocusActivityAttributes.ContentState, controller: String) async {
        let activities = Activity<PinfocusActivityAttributes>.activities
        let current = activities.first { $0.attributes.controllerName == controller && $0.activityState == .active }
        for stale in activities where stale.id != current?.id {
            await stale.end(dismissalPolicy: .immediate)
        }
        if let current {
            await current.update(using: state)
            return
        }
        do {
            _ = try Activity.request(
                attributes: PinfocusActivityAttributes(controllerName: controller),
                contentState: state,
                pushType: nil
            )
        } catch {
            logger.error("Could not start the Live Activity: \(error, privacy: .public)")
        }
    }

    nonisolated private static func endAll() async {
        for activity in Activity<PinfocusActivityAttributes>.activities {
            await activity.end(dismissalPolicy: .immediate)
        }
    }
}
