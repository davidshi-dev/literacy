import Foundation
import LiteracyKit

// A line of the file may hold several sentences: each is cut with the kit's own `sentences(in:)` and judged alone.
// sentence-line <cedict.sqlite> <sentences.txt>: scores each sentence with the kit's scorer and the dictionary's
// segmenter, and prints the pass lines (SentenceLines.json) of the scores.
// sentence-line bank <cedict.sqlite> <sentences.tsv>: for each sentence of each "id<TAB>text" line that the kit judges
// good (at or above the dictionary's line), prints "id<TAB>score<TAB>sentence" (a cut line's sentences share its id).
// sentence-line words <cedict.sqlite> <sentences.txt>: for each line prints its words as the segmenter cuts them,
// tab-separated (tools/rime_corpus.py drops the converted lines that hold a traditional form).
// All are run by tools/ (build_dict.py, build_sentences.py, rime_corpus.py).
func fail(_ message: String, _ code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

let usage = "usage: sentence-line [bank|words] <cedict.sqlite> <sentences file>"
var arguments = Array(CommandLine.arguments.dropFirst())
let bank = arguments.first == "bank"
let words = arguments.first == "words"
if bank || words { arguments.removeFirst() }
guard arguments.count == 2 else { fail(usage, 2) }
do {
    let language = try SimplifiedChinese(dictionaryAt: URL(fileURLWithPath: arguments[0]))
    let lines = try String(contentsOfFile: arguments[1], encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: !words)
    if words {
        for line in lines { print(language.segmenter.words(in: String(line)).map(\.text).joined(separator: "\t")) }
    } else if bank {
        guard language.goodSentenceLines != nil else { fail("sentence-line: \(arguments[0]) has no sentence_lines", 1) }
        for line in lines {
            let fields = line.split(separator: "\t", maxSplits: 1)
            guard fields.count == 2 else { fail("sentence-line: not \"id<TAB>text\": \(line)", 1) }
            for sentence in language.sentences(in: String(fields[1])) {
                if let score = language.goodSentenceScore(sentence) { print("\(fields[0])\t\(score)\t\(sentence)") }
            }
        }
    } else {
        let scores = lines.flatMap { language.sentences(in: String($0)) }.compactMap { language.sentenceScore($0) }
        guard let lines = SentenceLines(of: scores) else {
            fail("sentence-line: fewer than \(SentenceLines.bucketSize) one-word sentences in \(arguments[1])", 1)
        }
        print(lines.json)
    }
} catch {
    fail("sentence-line failed: \(error)", 1)
}
