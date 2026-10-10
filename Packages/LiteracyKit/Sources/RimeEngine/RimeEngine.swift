import Foundation
import Rime

/// The pinyin engine behind the keyboard's typing mode (004-keyboard-translate-and-capture FR-039).
/// librime keeps process-wide state, so everything here is called from one place at a time.
public enum RimeEngine {
    public struct Failure: Error, Equatable {
        public let step: String
    }

    /// The linked librime's version, for checking the binary is present and runs.
    public static var version: String {
        rime_get_api()?.pointee.get_version().map { String(cString: $0) } ?? ""
    }

    /// Compiles the schema and dictionary found in `sharedDataDir` into `userDataDir/build`.
    /// Used by `tools/build_rime_dict.py` on the Mac; the phone only opens the result.
    public static func deploy(sharedDataDir: URL, userDataDir: URL) throws {
        guard let api = rime_get_api() else { throw Failure(step: "rime_get_api") }
        var traits = Self.traits(sharedDataDir: sharedDataDir, userDataDir: userDataDir)
        api.pointee.setup(&traits)
        api.pointee.initialize(&traits)
        defer { api.pointee.finalize() }
        guard api.pointee.start_maintenance(true) else { throw Failure(step: "start_maintenance") }
        api.pointee.join_maintenance_thread()
    }

    /// The strings live for the life of the process: librime keeps the pointers.
    static func traits(sharedDataDir: URL, userDataDir: URL) -> RimeTraits {
        var traits = RimeTraits()
        traits.data_size = Int32(MemoryLayout<RimeTraits>.size - MemoryLayout<Int32>.size)
        traits.shared_data_dir = UnsafePointer(strdup(sharedDataDir.path))
        traits.user_data_dir = UnsafePointer(strdup(userDataDir.path))
        traits.distribution_name = UnsafePointer(strdup("Literacy"))
        traits.distribution_code_name = UnsafePointer(strdup("literacy"))
        traits.distribution_version = UnsafePointer(strdup("1"))
        traits.app_name = UnsafePointer(strdup("rime.literacy"))
        traits.min_log_level = 3
        return traits
    }
}
