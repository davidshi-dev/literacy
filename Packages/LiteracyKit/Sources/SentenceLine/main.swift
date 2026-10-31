import Foundation
import LiteracyKit

// sentence-line <cedict.sqlite> <sentences.txt>: scores each line of the file with the kit's scorer and the
// dictionary's segmenter, and prints the pass line (SentenceScore.line) of the scores. Run by tools/build_dict.py.
func fail(_ message: String, _ code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else { fail("usage: sentence-line <cedict.sqlite> <sentences.txt>", 2) }
do {
    let language = try SimplifiedChinese(dictionaryAt: URL(fileURLWithPath: arguments[1]))
    let lines = try String(contentsOfFile: arguments[2], encoding: .utf8).split(separator: "\n")
    let scores = lines.compactMap { language.sentenceScore(String($0)) }
    guard !scores.isEmpty else { fail("sentence-line: no scorable sentence in \(arguments[2])", 1) }
    print(SentenceScore.line(of: scores))
} catch {
    fail("sentence-line failed: \(error)", 1)
}
