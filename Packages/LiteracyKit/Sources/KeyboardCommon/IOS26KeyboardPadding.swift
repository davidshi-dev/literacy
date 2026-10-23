import CoreGraphics

/// WORKAROUND FOR AN iOS 26+ BUG (research R29). iOS adds empty space above a custom keyboard every time it shows it
/// except the first time after the host app launches: reached with the globe key, or dismissed and shown again, the
/// keyboard is taller than on that first showing. A keyboard with no code of its own does the same, so it is iOS, not
/// this keyboard; Apple acknowledges custom-keyboard sizing problems with no workaround (forums thread 808167).
/// Measured on an iPhone 18 Pro Max with iOS 27.0: 17 pt. The simulator doesn't add it (R23).
///
/// The first showing is the one where iOS first lays the keyboard out at its own default height (224 pt there),
/// well below the keyboard's; on the others it starts at the keyboard's last height or near it. On that showing the
/// keyboard adds the same space itself, so it is the same height however it appears. Delete this when iOS stops adding
/// the space: the first showing would then be taller than the rest.
public enum IOS26KeyboardPadding {
    /// The space iOS adds, as measured.
    public static let space: CGFloat = 17

    /// The space the keyboard adds above itself this showing, from the first height iOS gave it (not the full-screen
    /// placeholder) and the keyboard's own height.
    public static func topSpace(firstHeight: CGFloat, keyboardHeight: CGFloat) -> CGFloat {
        firstHeight < keyboardHeight - space ? space : 0
    }
}
