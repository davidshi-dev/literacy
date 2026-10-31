import Foundation
import LiteracyKit

// sentence-line <cedict.sqlite> <sentences.txt>: scores each line of the file with the kit's scorer and the
// dictionary's segmenter, and prints the pass lines (SentenceLines.json) of the scores.
// sentence-line bank <cedict.sqlite> <sentences.tsv>: for each "id<TAB>text" line the kit judges good (at or above
// the dictionary's line), prints "id<TAB>score". Both are run by tools/ (build_dict.py, build_sentences.py).
func fail(_ message: String, _ code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

let usage = "usage: sentence-line [bank] <cedict.sqlite> <sentences file>"
var arguments = Array(CommandLine.arguments.dropFirst())
let bank = arguments.first == "bank"
if bank { arguments.removeFirst() }
guard arguments.count == 2 else { fail(usage, 2) }
do {
    let language = try SimplifiedChinese(dictionaryAt: URL(fileURLWithPath: arguments[0]))
    let lines = try String(contentsOfFile: arguments[1], encoding: .utf8).split(separator: "\n")
    if bank {
        guard language.goodSentenceLines != nil else { fail("sentence-line: \(arguments[0]) has no sentence_lines", 1) }
        for line in lines {
            let fields = line.split(separator: "\t", maxSplits: 1)
            guard fields.count == 2 else { fail("sentence-line: not \"id<TAB>text\": \(line)", 1) }
            if let score = language.goodSentenceScore(String(fields[1])) { print("\(fields[0])\t\(score)") }
        }
    } else {
        let scores = lines.compactMap { language.sentenceScore(String($0)) }
        guard let lines = SentenceLines(of: scores) else {
            fail("sentence-line: fewer than \(SentenceLines.bucketSize) one-word sentences in \(arguments[1])", 1)
        }
        print(lines.json)
    }
} catch {
    fail("sentence-line failed: \(error)", 1)
}
