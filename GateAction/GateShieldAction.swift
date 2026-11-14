import Foundation
import LiteracyKit
import ManagedSettings

/// Takes the taps on the blocking screen's buttons (016-app-gate-practice, T022). The kit grades and counts the
/// answer; this maps the system's callback onto it and lifts the shield when the app's count is reached. `.defer`
/// redraws the screen with the next card.
final class GateShieldAction: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        Self.handle(action, app: GateAppKey.key(for: application), defaults: AppGroup.defaults, blocker: SystemGateBlocker())
        completionHandler(.defer)
    }

    /// The tap a button press stands for.
    static func tap(_ action: ShieldAction) -> GateTap? {
        switch action {
        case .primaryButtonPressed: return .primary
        case .secondaryButtonPressed: return .openMore
        default: break
        }
        guard #available(iOS 26.4, *) else { return nil }
        switch action {
        case .firstSecondarySubmenuItemPressed: return .more(0)
        case .secondSecondarySubmenuItemPressed: return .more(1)
        case .thirdSecondarySubmenuItemPressed: return .more(2)
        default: return nil
        }
    }

    static func handle(_ action: ShieldAction, app: String?, defaults: UserDefaults, blocker: some GateBlocking) {
        guard let app, let tap = tap(action),
              case .passed? = Gate(defaults: defaults).tap(tap, for: app) else { return }
        // A failed watch leaves the app shielded (the blocker re-shields); the count is already spent, which is the
        // cost of a system limit and is shown by the screen still blocking.
        try? blocker.lift(app, minutes: GateSettings(defaults: defaults).allowedMinutes)
    }
}
