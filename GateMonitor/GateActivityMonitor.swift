import Foundation
import DeviceActivity
import LiteracyKit

/// Blocks an app again when its allowed time of use is used up (016-app-gate-practice, T023). The watch is named after
/// the app's key and runs from the pass (`SystemGateBlocker.lift`); its threshold is the minutes of use, so time out of
/// the app is not counted. The kit decides what the end means (`Gate.timeUp`); this maps the callback onto it.
final class GateActivityMonitor: DeviceActivityMonitor {
    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        Self.timeUp(activity, defaults: AppGroup.defaults, blocker: SystemGateBlocker())
    }

    /// The watch ran its full length (a day after the pass) without the time of use being used up: what was left is gone.
    override func intervalDidEnd(for activity: DeviceActivityName) {
        Self.timeUp(activity, defaults: AppGroup.defaults, blocker: SystemGateBlocker())
    }

    static func timeUp(_ activity: DeviceActivityName, defaults: UserDefaults, blocker: some GateBlocking) {
        Gate(defaults: defaults).timeUp(for: activity.rawValue)
        blocker.shield(activity.rawValue)
    }
}
