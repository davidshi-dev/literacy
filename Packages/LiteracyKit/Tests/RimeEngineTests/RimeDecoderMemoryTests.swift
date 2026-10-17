import Foundation
import Testing
@testable import RimeEngine

extension RimeSuites {
/// The keyboard extension has a small memory limit, so the compiled tables must be mapped from the bundle, not read
/// into memory (research R28). On the Mac this approximates the phone: the same librime code (`MappedFile` -> `mmap`).
@Suite struct Memory {
    /// What the process holds now, in bytes: `phys_footprint` (what the system charges the process), `internal`
    /// (anonymous, dirty memory), `external` (file-backed pages) and `resident` (all pages in RAM).
    private func usage() -> (footprint: Int, dirty: Int, fileBacked: Int, resident: Int) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        precondition(result == KERN_SUCCESS)
        return (Int(info.phys_footprint), Int(info.internal), Int(info.external), Int(info.resident_size))
    }

    private func megabytes(_ bytes: Int) -> String { String(format: "%.1f MB", Double(bytes) / 1_048_576) }

    @Test func loadingAndTypingMapTheTablesInsteadOfCopyingThem() throws {
        let tables = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/RimeEngine/Resources/rime/build")
        let size = try ["table", "prism", "reverse"].reduce(0) {
            $0 + (try FileManager.default.attributesOfItem(
                atPath: tables.appendingPathComponent("literacy_pinyin.\($1).bin").path)[.size] as! Int)
        }
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)

        let before = usage()
        let decoder = try RimeDecoder.bundled(userDataDir: user)
        let loaded = usage()
        for letters in ["heshui", "wokele", "buchang", "daole", "womenjintianquchifan", "zhongguo"] {
            _ = decoder.type(letters)
            decoder.reset()
        }
        let typed = usage()

        print("""
            tables \(megabytes(size)); footprint \(megabytes(before.footprint)) -> \(megabytes(loaded.footprint)) loaded -> \
            \(megabytes(typed.footprint)) typed; dirty \(megabytes(before.dirty)) -> \(megabytes(loaded.dirty)) -> \
            \(megabytes(typed.dirty)); file-backed \(megabytes(before.fileBacked)) -> \(megabytes(loaded.fileBacked)) -> \
            \(megabytes(typed.fileBacked)); resident \(megabytes(before.resident)) -> \(megabytes(loaded.resident)) -> \
            \(megabytes(typed.resident))
            """)
        // Copied tables would add at least their size as dirty memory; mapped ones add only what librime builds on top.
        #expect(typed.dirty - before.dirty < size / 2, "dirty memory grew \(megabytes(typed.dirty - before.dirty)) for \(megabytes(size)) of tables")
    }
}
}
