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
        case .primaryButtonPressed: return .yes
        case .secondaryButtonPressed: return .no
        default: return nil
        }
    }

    static func handle(_ action: ShieldAction, app: String?, defaults: UserDefaults, blocker: some GateBlocking) {
        guard let app, let tap = tap(action) else { return }
        let errors = ErrorReporter(writer: .group, languagePairID: LanguageSettingsStore(defaults: defaults).pair.telemetryID, appVersion: AppVersion.current)
        Gate(defaults: defaults).tap(tap, for: app, errors: errors) { try blocker.lift(app, minutes: $0) }
    }
}
