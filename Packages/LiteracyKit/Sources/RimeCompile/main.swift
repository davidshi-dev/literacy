import Foundation
import RimeEngine

// rime-compile <shared data dir> <user data dir>: compiles a Rime schema and dictionary into
// <user data dir>/build. Run by tools/build_rime_dict.py.
// rime-compile score <shared data dir> <user data dir> <sentences.tsv>: types each "letters<TAB>text"
// line and prints how many had `text` as the first candidate. The shared dir holds build/ and the
// grammar file. Run by tools/build_rime_dict.py to fit the dictionary weight.
func fail(_ message: String, _ code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

let arguments = CommandLine.arguments
do {
    if arguments.count == 5, arguments[1] == "score" {
        let decoder = try RimeDecoder(sharedDataDir: URL(fileURLWithPath: arguments[2]),
                                      userDataDir: URL(fileURLWithPath: arguments[3]))
        let lines = try String(contentsOfFile: arguments[4], encoding: .utf8).split(separator: "\n")
        var hits = 0
        for line in lines {
            let parts = line.split(separator: "\t")
            guard parts.count >= 2 else { fail("score: a line without a tab: \(line)", 1) }
            if decoder.type(String(parts[0])).candidates.first?.text == String(parts[1]) { hits += 1 }
            decoder.reset()
        }
        print("\(hits) \(lines.count)")
    } else if arguments.count == 3 {
        try RimeEngine.deploy(sharedDataDir: URL(fileURLWithPath: arguments[1]), userDataDir: URL(fileURLWithPath: arguments[2]))
    } else {
        fail("usage: rime-compile <shared data dir> <user data dir>\n       rime-compile score <shared data dir> <user data dir> <sentences.tsv>", 2)
    }
} catch {
    fail("rime-compile failed: \(error)", 1)
}
