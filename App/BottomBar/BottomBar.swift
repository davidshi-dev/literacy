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
    /// How far the hump rises above the bar's flat edge, and the button's gap below the hump's top.
    private static let rise: CGFloat = 36
    private static let buttonInset: CGFloat = 8
    static let tabHeight: CGFloat = 62

    var body: some View {
        HStack(spacing: 0) {
            if cameraOpen {
                Color.clear.frame(height: Self.tabHeight)
            } else {
                tab(.toLearn, "To Learn", "list.bullet", id: "tolearn-button")
                tab(.practice, "Practice", "rectangle.on.rectangle.angled", id: "practice-button", badge: due)
                Color.clear.frame(width: 76, height: Self.tabHeight)   // room for the photo button
                tab(.alarms, "Alarms", "alarm", id: "alarm-button")
                tab(.gate, "App gate", "lock.shield", id: "gate-button")
            }
        }
        .frame(maxWidth: .infinity)
        // The hump's space is part of the bar's height, so the button never covers the screen's own buttons.
        .padding(.top, Self.rise)
        // The bar and the hump around the photo button are one translucent shape with one hairline along its top.
        .background {
            let hump = BarShape(rise: Self.rise)
            ZStack {
                hump.fill(.bar)
                BarEdge(rise: Self.rise).stroke(Color(.separator), lineWidth: 1 / UIScreen.main.scale)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) { PhotoButton(cameraOpen: cameraOpen, action: onPhoto).padding(.top, Self.buttonInset) }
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
            .frame(maxWidth: .infinity, minHeight: Self.tabHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge) words due" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

/// The bar's outline: a flat top edge that rises in one smooth hump (flat tangents at both feet and at the top, so
/// no corner anywhere) around the photo button in the middle, then runs flat again. `rise` is the hump's height.
private func humpEdge(in rect: CGRect, rise: CGFloat) -> Path {
    let halfWidth: CGFloat = 74, flat = rect.minY + rise, mid = rect.midX
    var path = Path()
    path.move(to: CGPoint(x: rect.minX, y: flat))
    path.addLine(to: CGPoint(x: mid - halfWidth, y: flat))
    path.addCurve(to: CGPoint(x: mid, y: rect.minY),
                  control1: CGPoint(x: mid - halfWidth * 0.45, y: flat),
                  control2: CGPoint(x: mid - halfWidth * 0.55, y: rect.minY))
    path.addCurve(to: CGPoint(x: mid + halfWidth, y: flat),
                  control1: CGPoint(x: mid + halfWidth * 0.55, y: rect.minY),
                  control2: CGPoint(x: mid + halfWidth * 0.45, y: flat))
    path.addLine(to: CGPoint(x: rect.maxX, y: flat))
    return path
}

/// The filled bar, hump included, down to the bottom of its rect.
private struct BarShape: Shape {
    let rise: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = humpEdge(in: rect, rise: rise)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Only the top edge of the bar, for its hairline.
private struct BarEdge: Shape {
    let rise: CGFloat
    func path(in rect: CGRect) -> Path { humpEdge(in: rect, rise: rise) }
}
