import Foundation
import Testing
@testable import LiteracyKit

/// Finding a word from its meaning (004-keyboard-translate-and-capture FR-006, FR-007, SC-002, SC-004).
struct CEDICTMeaningTests {
    let dictionary: CEDICTDictionary

    init() throws {
        dictionary = try CEDICTDictionary.bundled()
    }

    @Test func wholeMeaningComesFirst() {
        #expect(dictionary.words(meaning: "train station", limit: 5).first?.text == "火车站")
    }

    @Test func verbsMatchWithOrWithoutTo() {
        #expect(dictionary.words(meaning: "eat", limit: 5).map(\.text).contains("吃"))
        #expect(dictionary.words(meaning: "to eat", limit: 5).map(\.text).contains("吃"))
    }

    @Test func inflectedQueriesFindTheBaseWord() {
        #expect(dictionary.words(meaning: "eating", limit: 5).map(\.text).contains("吃"))
        #expect(dictionary.words(meaning: "friends", limit: 5).map(\.text).contains("朋友"))
    }

    @Test func caseAndSurroundingSpaceDoNotMatter() {
        #expect(dictionary.words(meaning: "  Train   Station ", limit: 5).first?.text == "火车站")
    }

    @Test func commonWordsComeBeforeRareOnes() {
        let words = dictionary.words(meaning: "friend", limit: 10).map(\.text)
        #expect(words.first == "朋友", "a word whose meaning is friend beats a character with many other meanings")
        #expect(!words.prefix(3).contains("朋"), "the rare single character 朋 comes after common words")
    }

    @Test func returnsAtMostLimitAndNothingForNoMatch() {
        #expect(dictionary.words(meaning: "water", limit: 3).count == 3)
        #expect(dictionary.words(meaning: "qzxvkj", limit: 5).isEmpty)
        #expect(dictionary.words(meaning: "   ", limit: 5).isEmpty)
        #expect(dictionary.words(meaning: "\"*", limit: 5).isEmpty)
    }

    @Test func aSingleLetterDoesNotExpandToEveryWordStartingWithIt() {
        #expect(dictionary.words(meaning: "s", limit: 8).count < 8)
    }

    @Test func eachWordAppearsOnceWithItsReadings() {
        let words = dictionary.words(meaning: "bank", limit: 10)
        #expect(Set(words.map(\.text)).count == words.count)
        #expect(words.allSatisfy { !$0.readings.isEmpty })
    }

    /// SC-002: for 100 common English words and phrases, the expected word is in the top 5 for 90 percent.
    @Test func expectedWordIsInTheTopFiveForMostCommonWords() {
        let misses = Self.common.filter { english, chinese in
            !dictionary.words(meaning: english, limit: 5).map(\.text).contains(chinese)
        }
        #expect(Self.common.count >= 100)
        #expect(Double(Self.common.count - misses.count) / Double(Self.common.count) >= 0.9, "missed \(misses)")
    }

    /// SC-004: candidates update within 0.2 s of a keystroke.
    @Test func everyQueryAnswersWithinTwoTenthsOfASecond() {
        for (english, _) in Self.common {
            let start = ContinuousClock.now
            _ = dictionary.words(meaning: english, limit: 8)
            #expect(ContinuousClock.now - start < .milliseconds(200), "\(english)")
        }
    }

    static let common: [(String, String)] = [
        ("hello", "你好"),
        ("thank you", "谢谢"),
        ("goodbye", "再见"),
        ("friend", "朋友"),
        ("water", "水"),
        ("eat", "吃"),
        ("drink", "喝"),
        ("house", "房子"),
        ("car", "汽车"),
        ("book", "书"),
        ("school", "学校"),
        ("teacher", "老师"),
        ("student", "学生"),
        ("today", "今天"),
        ("tomorrow", "明天"),
        ("yesterday", "昨天"),
        ("morning", "早上"),
        ("night", "晚上"),
        ("big", "大"),
        ("small", "小"),
        ("good", "好"),
        ("bad", "坏"),
        ("beautiful", "漂亮"),
        ("happy", "高兴"),
        ("sad", "伤心"),
        ("love", "爱"),
        ("like", "喜欢"),
        ("go", "去"),
        ("come", "来"),
        ("look", "看"),
        ("listen", "听"),
        ("speak", "说"),
        ("read", "读"),
        ("write", "写"),
        ("buy", "买"),
        ("sell", "卖"),
        ("money", "钱"),
        ("time", "时间"),
        ("work", "工作"),
        ("study", "学习"),
        ("help", "帮助"),
        ("know", "知道"),
        ("think", "想"),
        ("understand", "明白"),
        ("remember", "记得"),
        ("forget", "忘记"),
        ("sleep", "睡觉"),
        ("walk", "走"),
        ("run", "跑"),
        ("fly", "飞"),
        ("open", "开"),
        ("close", "关"),
        ("ask", "问"),
        ("answer", "回答"),
        ("family", "家"),
        ("mother", "妈妈"),
        ("father", "爸爸"),
        ("brother", "哥哥"),
        ("sister", "姐姐"),
        ("child", "孩子"),
        ("man", "男人"),
        ("woman", "女人"),
        ("dog", "狗"),
        ("cat", "猫"),
        ("bird", "鸟"),
        ("fish", "鱼"),
        ("rice", "米饭"),
        ("noodles", "面条"),
        ("tea", "茶"),
        ("coffee", "咖啡"),
        ("milk", "牛奶"),
        ("fruit", "水果"),
        ("apple", "苹果"),
        ("vegetable", "蔬菜"),
        ("meat", "肉"),
        ("egg", "鸡蛋"),
        ("hot", "热"),
        ("cold", "冷"),
        ("new", "新"),
        ("old", "旧"),
        ("fast", "快速"),
        ("slow", "慢"),
        ("many", "多"),
        ("few", "少"),
        ("city", "城市"),
        ("country", "国家"),
        ("train station", "火车站"),
        ("airport", "机场"),
        ("hospital", "医院"),
        ("restaurant", "餐厅"),
        ("hotel", "酒店"),
        ("bank", "银行"),
        ("store", "商店"),
        ("phone", "电话"),
        ("computer", "电脑"),
        ("weather", "天气"),
        ("rain", "雨"),
        ("sun", "太阳"),
        ("moon", "月亮"),
        ("wait", "等"),
    ]
}
