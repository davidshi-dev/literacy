import LiteracyKit
import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Draws the blocking screen's card (016-app-gate-practice, T021). Reads only the App Group; the words come from
/// `GateShieldContent`.
final class GateShieldConfiguration: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        let app = application.token.flatMap { GateAppKey.key(for: $0) }
        let gate = Gate(defaults: AppGroup.defaults)
        return Self.configuration(GateShieldContent(app.flatMap { gate.shield(for: $0) }))
    }

    static func configuration(_ content: GateShieldContent) -> ShieldConfiguration {
        if #available(iOS 26.4, *) {
            return ShieldConfiguration(
                backgroundBlurStyle: .systemMaterial,
                title: ShieldConfiguration.Label(text: content.title, color: .label),
                subtitle: ShieldConfiguration.Label(text: content.subtitle, color: .secondaryLabel),
                primaryButtonLabel: content.primary.map { ShieldConfiguration.Label(text: $0, color: .white) },
                primaryButtonBackgroundColor: .systemBlue,
                secondaryButtonLabel: content.secondary.map { ShieldConfiguration.Label(text: $0, color: .systemBlue) },
                secondaryButtonSubmenuItems: content.others)
        }
        return ShieldConfiguration(
            backgroundBlurStyle: .systemMaterial,
            title: ShieldConfiguration.Label(text: content.title, color: .label),
            subtitle: ShieldConfiguration.Label(text: content.subtitle, color: .secondaryLabel),
            primaryButtonLabel: content.primary.map { ShieldConfiguration.Label(text: $0, color: .white) },
            primaryButtonBackgroundColor: .systemBlue,
            secondaryButtonLabel: content.secondary.map { ShieldConfiguration.Label(text: $0, color: .systemBlue) })
    }
}
