import Foundation
import Testing

/// The two keyboard modes share only `KeyboardCommon` and never refer to each other (004-keyboard-translate-and-capture
/// FR-050, SC-020). The package's dependencies already make that a build error; this keeps a mention in a
/// comment, a string or a moved file from creeping back, and guards the dependency list itself.
struct KeyboardBoundaryTests {
    private static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources")

    private func swiftFiles(in target: String) throws -> [(name: String, text: String)] {
        let folder = Self.sources.appendingPathComponent(target)
        let files = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
        return try files.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
            .map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }

    @Test(arguments: [
        ("KeyboardSearch", ["KeyboardTyping", "KeyboardKit", "RimeEngine", "TypingSession", "KeyboardController"]),
        ("KeyboardTyping", ["KeyboardSearch", "KeyboardKit", "SearchSession", "KeyboardController",
                            "TextTranslating", "KeyboardCollecting", "Collector"]),
        ("KeyboardCommon", ["KeyboardSearch", "KeyboardTyping", "KeyboardKit", "RimeEngine",
                            "SearchSession", "TypingSession", "KeyboardController"]),
    ])
    func aTargetNamesNothingItMustNotReach(target: String, forbidden: [String]) throws {
        for file in try swiftFiles(in: target) {
            for word in forbidden {
                #expect(!file.text.contains(word), "\(target)/\(file.name) mentions \(word)")
            }
        }
    }

    @Test func typingNeverCollectsWords() throws {
        // FR-053: only search insertions are collected, so the typing target has nothing to collect with.
        for file in try swiftFiles(in: "KeyboardTyping") {
            #expect(!file.text.contains("VocabularyStore"), "\(file.name) reaches the list")
            #expect(!file.text.contains("NewOccasion"), "\(file.name) builds a sighting")
        }
    }

    @Test func thePackageKeepsTheModesApart() throws {
        let manifest = try String(contentsOf: Self.sources.deletingLastPathComponent().appendingPathComponent("Package.swift"),
                                  encoding: .utf8)
        for (target, forbidden) in [("KeyboardSearch", "KeyboardTyping"), ("KeyboardTyping", "KeyboardSearch")] {
            let line = try #require(manifest.split(separator: "\n").first { $0.contains(".target(name: \"\(target)\"") })
            #expect(!line.contains("\"\(forbidden)\""), "\(target) depends on \(forbidden)")
        }
    }
}
