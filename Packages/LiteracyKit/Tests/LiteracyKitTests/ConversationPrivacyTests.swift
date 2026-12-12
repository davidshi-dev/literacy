import Foundation
import Testing

/// Story 4: the conversation's speech, tutor and listener write no audio or transcript to disk and keep
/// nothing after the talk ends. (Network is held by `NoNetworkTests`.) The only store use is the user's own
/// "add word" and practice answers in `ConversationSession`, which go through `VocabularyStore`.
struct ConversationPrivacyTests {
    private static let files: Set<String> = ["SystemSpeechListener.swift", "ConversationSession.swift",
                                             "SystemTutorModel.swift", "SpeechListening.swift", "TutorModel.swift"]
    private static let diskAPIs = ["AVAudioFile", "FileManager", "FileHandle", "UserDefaults", "NSKeyedArchiver",
                                   "createFile", ".write(", "write(to", "outputURL", "temporaryDirectory", "NSTemporaryDirectory",
                                   "ModelContext", "ModelContainer", "SpeechRecorder", "AVAudioRecorder", "AVAssetWriter"]

    @Test func conversationFilesWriteNothingToDisk() throws {
        var seen: Set<String> = []
        let hits = try SourceScan.hits { name, text in
            guard Self.files.contains(name) else { return [] }
            seen.insert(name)
            return Self.diskAPIs.filter { text.contains($0) }
        }
        #expect(seen == Self.files, "scanned \(seen)")
        #expect(hits.isEmpty, "\(hits)")
    }
}
