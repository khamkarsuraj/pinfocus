import Foundation
import ManagedSettings
import PinfocusCore

/// "Not now" (#117): lifts the shield for the rest of the focus, or until the reminder interval of phone
/// use has passed (the activity monitor brings it back). "Continue" on an out-of-date panel just lifts it.
/// `.none` tells iOS the shield itself changed, so the app the user opened comes through.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(
        action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        completionHandler(Self.respond(to: action))
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(Self.respond(to: action))
    }

    override func handle(
        action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        completionHandler(Self.respond(to: action))
    }

    static func respond(to action: ShieldAction, now: Date = Date()) -> ShieldActionResponse {
        guard action == .primaryButtonPressed else { return .defer }
        guard var state = ShieldStateStore.load(), FocusShield.shouldShield(state, now: now) else {
            ShieldSystem.setShield(false)
            return .none
        }
        ShieldSystem.snooze(&state, now: now)
        return .none
    }
}
