import CoreGraphics
import Foundation
import Testing
import KeyboardCommon
@testable import LiteracyKit

/// Volume through the kit: a hundred captures of different screens collect at least 30 words and none fails;
/// a hundred keyboard insertions and a hundred captures into one list add at least 20 words with no failure.
/// Both runs leave the store folder under 200 MB.
@MainActor
struct CollectionVolumeTests {
    static let words = ["天气", "学习", "工作", "朋友", "电脑", "手机", "银行", "医院", "学校", "老师", "学生", "公司", "城市", "国家",
                        "时间", "问题", "世界", "生活", "经济", "社会", "文化", "历史", "科学", "技术", "音乐", "电影", "运动", "健康",
                        "饮食", "旅行", "交通", "环境", "教育", "政府", "市场", "产品", "服务", "网络", "语言", "故事"]

    /// A hundred captures of different screens: a phone-sized image with five passages each, every passage a
    /// different pair of the dictionary's words. Returns what failed.
    func captureHundredScreens(into store: VocabularyStore, language: SimplifiedChinese,
                               telemetry: TelemetryStore) async -> [String] {
        let words = Self.words
        let numerals = Array("零一二三四五六七八九")
        let image = TextImage.render([], size: CGSize(width: 1206, height: 2622))
        var failures: [String] = []
        for capture in 0..<100 {
            let passages = (0..<5).map { i in
                Passage(text: words[(capture * 5 + i) % 40] + words[(capture + i * 7) % 40]
                    + String(numerals[capture / 10 % 10]) + String(numerals[capture % 10]) + String(numerals[i]),
                        boundingBox: CGRect(x: 0.1, y: 0.1 + Double(i) * 0.15, width: 0.6, height: 0.04))
            }
            let session = CaptureSession(
                image: image,
                pipeline: CapturePipeline(recognizer: FakeRecognizer(result: passages),
                                          translator: FakeTranslator(status: .installed)),
                language: language, native: "en", store: store,
                telemetry: CaptureTelemetry(languagePairID: "zh-Hans>en", appVersion: "test",
                                            writer: TelemetryWriter(store: telemetry)))
            await session.run(mode: "overlay", startup: .zero)
            await session.collection()
            if let error = session.collectError { failures.append("capture \(capture): \(error)") }
        }
        return failures
    }

    func scratchFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "volume-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func expectStoredSizeWithinBudget(_ folder: URL) throws {
        let size = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])
            .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        #expect(size < 200 * 1_000_000, "stored \(size) bytes")
    }

    @Test func aHundredCapturesCollectWordsWithinTheStorageBudget() async throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try VocabularyStore.local(at: folder.appending(path: "Vocabulary.store"))
        let language = SimplifiedChinese(dictionary: try CEDICTDictionary.bundled())
        let telemetry = TelemetryStore(folder: folder.appending(path: "telemetry"))

        let failures = await captureHundredScreens(into: store, language: language, telemetry: telemetry)

        #expect(failures.isEmpty, "\(failures)")
        #expect(try store.count() >= 30, "distinct words collected")
        try expectStoredSizeWithinBudget(folder)
    }

    @Test func aHundredKeyboardInsertionsAndAHundredCapturesCollectWordsWithNoFailure() async throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try VocabularyStore.local(at: folder.appending(path: "Vocabulary.store"))
        let language = SimplifiedChinese(dictionary: try CEDICTDictionary.bundled())
        let telemetry = TelemetryStore(folder: folder.appending(path: "telemetry"))
        let keyboard = StoreKeyboardCollector(store: store, language: language, native: "en")
        var failures: [String] = []

        for insertion in 0..<100 {
            let text = Self.words[insertion * 3 % 40] + Self.words[(insertion + 11) % 40]
            let occasion = Collector.occasion(inserting: text, typed: "typed \(insertion)", language: language)
            do { _ = try await keyboard.collect(occasion) } catch { failures.append("insertion \(insertion): \(error)") }
        }
        let afterKeyboard = try store.count()
        failures += await captureHundredScreens(into: store, language: language, telemetry: telemetry)

        #expect(failures.isEmpty, "\(failures)")
        #expect(afterKeyboard >= 20, "keyboard words collected")
        #expect(try store.count() - afterKeyboard >= 20, "new words from the captures")
        #expect(try store.occasionCount() >= 200, "every insertion and capture is an example")
        try expectStoredSizeWithinBudget(folder)
    }
}
