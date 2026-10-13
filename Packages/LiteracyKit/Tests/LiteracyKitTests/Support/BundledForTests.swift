import Foundation
import LiteracyDictionary
@testable import LiteracyKit

/// Tests open the dictionary from the `LiteracyDictionary` target, as the keyboard does.
extension CEDICTDictionary {
    static func bundled() throws -> CEDICTDictionary { try CEDICTDictionary(url: BundledDictionary.url!) }
}

extension SimplifiedChinese {
    static func bundled() throws -> SimplifiedChinese { try SimplifiedChinese(dictionaryAt: BundledDictionary.url!) }
}
