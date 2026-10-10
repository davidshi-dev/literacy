import Testing

/// librime keeps process-wide state, so every suite that opens a decoder runs inside this one,
/// one test at a time.
@Suite(.serialized) enum RimeSuites {}
