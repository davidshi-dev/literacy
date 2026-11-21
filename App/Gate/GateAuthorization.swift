import FamilyControls

/// Whether the phone lets the app block other apps, and if not, why.
enum GateAccess: Equatable {
    case on
    /// The phone was not asked yet. The first ask is when the owner turns the gate on.
    case notAsked
    /// `canAsk`: asking again can change it (not on an iOS that is too old for blocking).
    case off(reason: String, canAsk: Bool)
}

@MainActor
protocol GateAuthorizing {
    var access: GateAccess { get }
    /// Asks the phone for permission. Read the answer from `access` afterwards.
    func request() async
}

/// The system's Screen Time permission for this person's own apps.
struct SystemGateAuthorization: GateAuthorizing {
    /// Gating needs iOS 26.4. Before that, no app is blocked.
    static let needsNewerSystem = "Gating needs iOS 26.4 or later, so no app is blocked on this phone."

    var access: GateAccess {
        guard #available(iOS 26.4, *) else { return .off(reason: Self.needsNewerSystem, canAsk: false) }
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved, .approvedWithDataAccess: return .on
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
