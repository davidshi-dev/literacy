import LiteracyKit
import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Draws the blocking screen's card (016-app-gate-practice, T021). Reads only the App Group; the words come from
/// `GateShieldContent`.
final class GateShieldConfiguration: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        // Setup gates nothing before iOS 26.4 (the 4-meaning menu needs it), so no app is shielded here then.
        guard #available(iOS 26.4, *) else { return ShieldConfiguration() }
        let content = application.token.flatMap { GateAppKey.key(for: $0) }
            .map { Gate(defaults: AppGroup.defaults).content(for: $0) } ?? GateShieldContent(nil)
        return Self.configuration(content)
    }

    @available(iOS 26.4, *)
    static func configuration(_ content: GateShieldContent) -> ShieldConfiguration {
        ShieldConfiguration(
            backgroundBlurStyle: .systemMaterial,
            title: ShieldConfiguration.Label(text: content.title, color: .label),
            subtitle: ShieldConfiguration.Label(text: content.subtitle, color: .secondaryLabel),
            primaryButtonLabel: content.primary.map { ShieldConfiguration.Label(text: $0, color: .white) },
            primaryButtonBackgroundColor: .systemBlue,
            secondaryButtonLabel: content.secondary.map { ShieldConfiguration.Label(text: $0, color: .systemBlue) },
            secondaryButtonSubmenuItems: content.others)
    }
}
