import Foundation
import Testing

/// Story 4: the conversation's speech, tutor and listener write no audio or transcript to disk and keep
/// nothing after the talk ends. (Network is held by `NoNetworkTests`.) The only store use is the user's own
/// "add word" and practice answers in `ConversationSession`, which go through `VocabularyStore`.
struct ConversationPrivacyTests {
    private static let diskAPIs = ["AVAudioFile", "FileManager", "FileHandle", "UserDefaults", "NSKeyedArchiver",
                                   "createFile", ".write(", "write(to", "outputURL", "temporaryDirectory", "NSTemporaryDirectory",
                                   "ModelContext", "ModelContainer", "SpeechRecorder", "AVAudioRecorder", "AVAssetWriter"]

    @Test func conversationFilesWriteNothingToDisk(filePath: String = #filePath) throws {
        let repo = URL(filePath: filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let kit = repo.appending(path: "Packages/LiteracyKit/Sources/LiteracyKit/Practice/Conversation")
        let app = repo.appending(path: "App/Practice")
        let files = try FileManager.default.contentsOfDirectory(at: kit, includingPropertiesForKeys: nil)
            + FileManager.default.contentsOfDirectory(at: app, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("Conversation") }
        let swift = files.filter { $0.pathExtension == "swift" }
        #expect(swift.count >= 5, "scanned \(swift.map(\.lastPathComponent))")
        let hits = try swift.flatMap { file in
            let text = try String(contentsOf: file, encoding: .utf8)
            return Self.diskAPIs.filter { text.contains($0) }.map { "\(file.lastPathComponent): \($0)" }
        }
        #expect(hits.isEmpty, "\(hits)")
    }
}
