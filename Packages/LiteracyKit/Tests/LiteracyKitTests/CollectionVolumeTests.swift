import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// A week of use as a test: a hundred captures of different screens collect at least 30 words, store under
/// 200 MB, and none fails. (Replaces "a week of daily use", which no flow can wait for.)
@MainActor
struct CollectionVolumeTests {
    @Test func aHundredCapturesCollectWordsWithinTheStorageBudget() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "volume-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try VocabularyStore.local(at: folder.appending(path: "Vocabulary.store"))
        let words = ["天气", "学习", "工作", "朋友", "电脑", "手机", "银行", "医院", "学校", "老师", "学生", "公司", "城市", "国家",
                     "时间", "问题", "世界", "生活", "经济", "社会", "文化", "历史", "科学", "技术", "音乐", "电影", "运动", "健康",
                     "饮食", "旅行", "交通", "环境", "教育", "政府", "市场", "产品", "服务", "网络", "语言", "故事"]
        let numerals = Array("零一二三四五六七八九")
        let language = SimplifiedChinese(dictionary: try CEDICTDictionary.bundled())
        let telemetry = TelemetryStore(folder: folder.appending(path: "telemetry"))
        // A phone-sized screen with a few passages, each one a different pair of the dictionary's words.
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

        #expect(failures.isEmpty, "\(failures)")
        #expect(try store.count() >= 30, "distinct words collected")
        let size = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])
            .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        #expect(size < 200 * 1_000_000, "stored \(size) bytes")
    }
}
