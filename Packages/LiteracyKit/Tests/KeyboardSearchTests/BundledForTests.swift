import Foundation
import LiteracyDictionary
@testable import LiteracyKit

extension SimplifiedChinese {
    /// The language over the bundled dictionary, as the keyboard opens it.
    static func bundled() throws -> SimplifiedChinese { try SimplifiedChinese(dictionaryAt: BundledDictionary.url!) }
}
