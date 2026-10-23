#if DEBUG
/// A dictionary with no words, for tests that need a language but not its words. Compiled only in DEBUG.
public struct EmptyDictionary: DictionaryLookup {
    public init() {}
    public func readings(for simplified: String) -> [Reading] { [] }
    public func contains(_ simplified: String) -> Bool { false }
    public func words(meaning: String, limit: Int) -> [WordToken] { [] }
}
#endif
