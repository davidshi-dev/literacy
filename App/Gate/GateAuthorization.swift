import FamilyControls

/// Whether the phone has let the app block other apps, and if not, why (016-app-gate-practice, story 1).
enum GateAccess: Equatable {
    case on
    /// The phone was never asked: the first ask happens when the owner turns the gate on.
    case notAsked
    /// `canAsk`: asking again can change it (not so on an iOS too old for blocking).
    case off(reason: String, canAsk: Bool)
}

@MainActor
protocol GateAuthorizing {
    var access: GateAccess { get }
    /// Asks the phone's permission; the answer is read from `access` afterwards.
    func request() async
}

/// The system's Screen Time permission for this person's own apps.
struct SystemGateAuthorization: GateAuthorizing {
    /// The shield's 4-meaning menu needs iOS 26.4 (research R7); before it no app is blocked.
    static let needsNewerSystem = "Answering on the blocking screen needs iOS 26.4 or later, so no app is blocked on this phone."

    var access: GateAccess {
        guard #available(iOS 26.4, *) else { return .off(reason: Self.needsNewerSystem, canAsk: false) }
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return .on
        case .denied: return .off(reason: "Screen Time access was refused or taken back. Ask again, or allow it in Settings → Screen Time.", canAsk: true)
        case .notDetermined: return .notAsked
        @unknown default: return .off(reason: "Screen Time access is not available.", canAsk: true)
        }
    }

    func request() async {
        guard #available(iOS 26.4, *) else { return }
        try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
    }
}
