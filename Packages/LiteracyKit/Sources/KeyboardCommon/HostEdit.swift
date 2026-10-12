/// A change the host text field must make (004-keyboard-translate-and-capture).
public enum HostEdit: Equatable, Sendable {
    case insert(String)
    case deleteBackward
}
