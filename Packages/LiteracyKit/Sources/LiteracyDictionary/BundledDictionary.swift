import Foundation

/// The bundled CC-CEDICT database (tools/build_dict.py). It lives in a target of its own so only
/// the keyboard extension carries it; the app opens that copy (`DictionaryFile`).
public enum BundledDictionary {
    public static var url: URL? {
        Bundle.module.url(forResource: "cedict", withExtension: "sqlite")
    }
}
