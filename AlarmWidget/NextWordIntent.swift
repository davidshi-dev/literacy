import AppIntents
import WidgetKit

/// The home-screen widget's next control (017-daily-word): shows the deck's next word at once and collects it. Runs
/// in the widget extension; the pick's own bounds are its only work.
struct NextWordIntent: AppIntent {
    static let title: LocalizedStringResource = "Next word"
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        if let service = await WordWidgetServices.service() {
            do { _ = try await service.next() } catch { WordWidgetServices.report("word-of-the-hour", error) }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
