import Testing
@testable import LiteracyKit

struct CEDICTDictionaryTests {
    let dictionary: CEDICTDictionary

    init() throws {
        dictionary = try CEDICTDictionary.bundled()
    }

    @Test func looksUpPinyinAndDefinitions() {
        let readings = dictionary.readings(for: "天气")
        #expect(readings.first?.pinyin == "tiān qì")
        #expect(readings.first?.pinyinPlain == "tianqi")
        #expect(readings.first?.definitions == ["weather"])
    }

    @Test func returnsEmptyForUnknownWord() {
        #expect(dictionary.readings(for: "不存在的词语") == [])
        #expect(!dictionary.contains("不存在的词语"))
        #expect(dictionary.contains("今天"))
    }

    @Test func returnsAllReadingsWithMostSensesFirst() {
        let pinyins = dictionary.readings(for: "行").map(\.pinyin)
        #expect(pinyins.first == "xíng")
        #expect(Set(pinyins).isSuperset(of: ["xíng", "háng"]))
    }

    @Test func rankingPutsVariantOnlyReadingsLast() {
        let variant = Reading(pinyin: "rǔ", pinyinPlain: "ru", definitions: ["old variant of 汝[ru3]"])
        let real = Reading(pinyin: "nǚ", pinyinPlain: "nu", definitions: ["female"])
        #expect(CEDICTDictionary.ranked([variant, real]) == [real, variant])
    }

    @Test func rankingPrefersMoreSenses() {
        let few = Reading(pinyin: "a", pinyinPlain: "a", definitions: ["x"])
        let many = Reading(pinyin: "b", pinyinPlain: "b", definitions: ["x", "y", "z"])
        #expect(CEDICTDictionary.ranked([few, many]) == [many, few])
    }

    @Test func rankingPutsProperNounReadingsAfterCommonOnes() {
        let surname = Reading(pinyin: "Zhāng", pinyinPlain: "zhang", definitions: ["surname Zhang", "a", "b"])
        let common = Reading(pinyin: "zhāng", pinyinPlain: "zhang", definitions: ["to open up"])
        #expect(CEDICTDictionary.ranked([surname, common]) == [common, surname])
    }
}

extension CEDICTDictionaryTests {
    @Test func sharedStatementsAnswerConcurrentLookupsCorrectly() async {
        let dictionary = self.dictionary
        let ok = await withTaskGroup(of: Bool.self) { group in
            for i in 0..<200 {
                group.addTask {
                    i.isMultiple(of: 2)
                        ? dictionary.readings(for: "天气").first?.pinyin == "tiān qì"
                        : !dictionary.contains("不存在的词语") && dictionary.contains("今天")
                }
            }
            return await group.reduce(true) { $0 && $1 }
        }
        #expect(ok)
    }
}
