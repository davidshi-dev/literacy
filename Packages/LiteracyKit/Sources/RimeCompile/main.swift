import Foundation
import RimeEngine

// rime-compile <shared data dir> <user data dir>: compiles a Rime schema and dictionary into
// <user data dir>/build. Run by tools/build_rime_dict.py.
let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: rime-compile <shared data dir> <user data dir>\n".utf8))
    exit(2)
}
do {
    try RimeEngine.deploy(sharedDataDir: URL(fileURLWithPath: arguments[1]), userDataDir: URL(fileURLWithPath: arguments[2]))
} catch {
    FileHandle.standardError.write(Data("rime-compile failed: \(error)\n".utf8))
    exit(1)
}
