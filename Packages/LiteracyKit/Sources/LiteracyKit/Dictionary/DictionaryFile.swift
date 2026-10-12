import Foundation

/// Where the app finds the dictionary: bundled once, inside the keyboard extension.
public enum DictionaryFile {
    /// `cedict.sqlite` in a resource bundle of any extension in `plugIns` (the app's PlugIns folder).
    public static func url(inPlugIns plugIns: URL?) -> URL? {
        guard let plugIns else { return nil }
        let files = FileManager.default
        let extensions = (try? files.contentsOfDirectory(at: plugIns, includingPropertiesForKeys: nil)) ?? []
        for appex in extensions where appex.pathExtension == "appex" {
            let bundles = (try? files.contentsOfDirectory(at: appex, includingPropertiesForKeys: nil)) ?? []
            for bundle in bundles where bundle.pathExtension == "bundle" {
                let file = bundle.appending(path: "cedict.sqlite")
                if files.fileExists(atPath: file.path) { return file }
            }
        }
        return nil
    }
}
