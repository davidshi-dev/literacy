import Foundation
import Testing
@testable import LiteracyKit

/// The app has no dictionary of its own; it opens the one bundled with the keyboard extension.
struct DictionaryFileTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "plugins-\(UUID().uuidString)")

    func place(_ path: String) throws -> URL {
        let file = folder.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: file)
        return file
    }

    @Test func findsTheDictionaryInsideAnExtensionsResourceBundle() throws {
        _ = try place("Other.appex/Info.plist")
        let found = try place("LiteracyKeyboard.appex/LiteracyKit_LiteracyDictionary.bundle/cedict.sqlite")
        #expect(DictionaryFile.url(inPlugIns: folder)?.resolvingSymlinksInPath() == found.resolvingSymlinksInPath())
    }

    @Test func findsTheSentenceBankBesideTheDictionary() throws {
        _ = try place("LiteracyKeyboard.appex/LiteracyKit_LiteracyDictionary.bundle/cedict.sqlite")
        let bank = try place("LiteracyKeyboard.appex/LiteracyKit_LiteracyDictionary.bundle/sentences.sqlite")
        #expect(DictionaryFile.sentencesURL(inPlugIns: folder)?.resolvingSymlinksInPath() == bank.resolvingSymlinksInPath())
    }

    @Test func nilWhenNoExtensionCarriesIt() throws {
        _ = try place("Other.appex/Info.plist")
        #expect(DictionaryFile.url(inPlugIns: folder) == nil)
        #expect(DictionaryFile.url(inPlugIns: nil) == nil)
    }
}
