import Rime

/// The pinyin engine behind the keyboard's typing mode (004-keyboard-translate-and-capture FR-039).
public enum RimeEngine {
    /// The linked librime's version, for checking the binary is present and runs.
    public static var version: String {
        rime_get_api().pointee.get_version().map { String(cString: $0) } ?? ""
    }
}
