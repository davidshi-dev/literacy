import LiteracyKit
import SwiftUI

/// The app's screens, one per tab in the bottom bar (the photo button between them is not a tab).
enum AppTab: Hashable, CaseIterable {
    case toLearn, practice, alarms, gate
}

private struct BarHeightKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }

extension EnvironmentValues {
    /// The height of the bottom bar drawn over the tab showing (the raised photo button included).
    fileprivate(set) var barHeight: CGFloat {
        get { self[BarHeightKey.self] }
        set { self[BarHeightKey.self] = newValue }
    }
}

extension View {
    /// Ends this tab's content above the bottom bar. Applied inside the tab's own NavigationStack, which ignores
    /// padding set outside it, and again on each screen pushed onto it (not on sheets, which cover the bar).
    func aboveTheBar() -> some View { modifier(AboveTheBar()) }

    func barHeight(_ height: CGFloat) -> some View { environment(\.barHeight, height) }
}

private struct AboveTheBar: ViewModifier {
    @Environment(\.barHeight) private var height
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: height) }
    }
}

/// The main screens' bottom bar: edge-to-edge and translucent, one tab per screen with the photo button raised in
/// the middle as the primary control. While the camera is open only the photo button (now the shutter) shows.
struct BottomBar: View {
    let services: AppServices
    @Binding var selected: AppTab
    let cameraOpen: Bool
    let onPhoto: () -> Void
    @State private var due = 0
    private static let rise: CGFloat = 26

    var body: some View {
        HStack(spacing: 0) {
            if cameraOpen {
                Color.clear.frame(height: 49)
            } else {
                tab(.toLearn, "To Learn", "list.bullet", id: "tolearn-button")
                tab(.practice, "Practice", "rectangle.on.rectangle.angled", id: "practice-button", badge: due)
                Color.clear.frame(width: 76, height: 49)   // room for the photo button
                tab(.alarms, "Alarms", "alarm", id: "alarm-button")
                tab(.gate, "App gate", "lock.shield", id: "gate-button")
            }
        }
        .frame(maxWidth: .infinity)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        // The photo button rises above the bar's top edge; the space it rises into is part of the bar's height, so it
        // never covers the screen's own buttons.
        .padding(.top, Self.rise)
        .overlay(alignment: .top) { PhotoButton(cameraOpen: cameraOpen, action: onPhoto) }
        // Like the system tab bar, the labels stop growing before they would be clipped.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(.smooth, value: cameraOpen)
        // The count is read again whenever the tab changes, so it is right after practising.
        .task(id: selected) { due = await services.practiceCounts()?.dueNow ?? 0 }
    }

    private func tab(_ tab: AppTab, _ title: String, _ icon: String, id: String, badge: Int = 0) -> some View {
        let isSelected = selected == tab
        return Button { selected = tab } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.title3)
                    .frame(height: 28)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text("\(min(badge, 99))")
                                .font(.caption2.bold()).foregroundStyle(.white)
                                .padding(.horizontal, 5).background(.red, in: .capsule)
                                .offset(x: 10, y: -4)
                        }
                    }
                Text(title).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .frame(maxWidth: .infinity, minHeight: 49)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge) words due" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}
