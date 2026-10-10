/// How held delete repeats (004-keyboard-translate-and-capture FR-035): after a short hold, then faster
/// the longer it is held, down to a limit. The figures are a first guess to be tuned against the system
/// keyboard in D20.
public enum DeleteRepeat {
    /// The wait before the first repeat.
    public static let initialDelay = Duration.milliseconds(400)
    public static let slowest = Duration.milliseconds(100)
    public static let fastest = Duration.milliseconds(40)
    /// Each repeat shortens the wait by this much.
    private static let speedUp = Duration.milliseconds(3)

    /// The wait before repeat number `n` (0 is the first).
    public static func delay(beforeRepeat n: Int) -> Duration {
        guard n > 0 else { return initialDelay }
        return max(fastest, slowest - speedUp * (n - 1))
    }
}
