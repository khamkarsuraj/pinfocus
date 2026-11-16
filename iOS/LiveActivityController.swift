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

    /// True after a request or update succeeded; the Lock Screen and Dynamic Island are showing the timer.
    private(set) var isLive = false
    /// False when the user turned Live Activities off for the app in Settings; nothing can be shown then.
    var isAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Shows `snapshot`: a new activity for a new controller, an update otherwise. Returns whether the
    /// activity is up. Starting one only works while the app is in front; the system refuses it from the
    /// background, so the next foreground `show` tries again.
    @discardableResult
    func show(_ snapshot: TimerSnapshot) async -> Bool {
        guard isAllowed else {
            Self.logger.error("Live Activities are off for Pinfocus in Settings; no banner can be shown.")
            return false
        }
        let state = PinfocusActivityAttributes.ContentState(snapshot: snapshot)
        let controller = snapshot.controllerName
        if isLive, state == lastState, controller == lastController { return true }
        let live = await Task.detached(priority: .userInitiated) {
            await Self.apply(state, controller: controller)
        }.value
        Self.logger.info("show: \(snapshot.phase.rawValue, privacy: .public) \(snapshot.state.rawValue, privacy: .public) live=\(live)")
        isLive = live
        lastState = live ? state : nil
        lastController = live ? controller : nil
        return live
    }

    /// Ends every activity of the app's, including one left from a previous launch.
    func end() {
        Task { await endNow() }
    }

    /// `end()`, finished before the caller goes on; `show` right after it then starts a fresh activity.
    func endNow() async {
        isLive = false
        lastState = nil
        lastController = nil
        await Task.detached(priority: .userInitiated) {
            await Self.endAll()
        }.value
    }

    /// True when an activity shows `state` afterwards.
    nonisolated private static func apply(_ state: PinfocusActivityAttributes.ContentState, controller: String) async -> Bool {
        let activities = Activity<PinfocusActivityAttributes>.activities
        let current = activities.first { $0.attributes.controllerName == controller && $0.activityState == .active }
        for stale in activities where stale.id != current?.id {
            await stale.end(dismissalPolicy: .immediate)
        }
        if let current {
            await current.update(using: state)
            logger.info("updated activity \(current.id, privacy: .public)")
            return true
        }
        do {
            let activity = try Activity.request(
                attributes: PinfocusActivityAttributes(controllerName: controller),
                contentState: state,
                pushType: nil
            )
            logger.info("started activity \(activity.id, privacy: .public)")
            return true
        } catch {
            logger.error("Could not start the Live Activity: \(error, privacy: .public)")
            return false
        }
    }

    nonisolated private static func endAll() async {
        for activity in Activity<PinfocusActivityAttributes>.activities {
            await activity.end(dismissalPolicy: .immediate)
        }
    }
}
