import Foundation
import Testing
@testable import LiteracyKit

/// The "what is sent" screen (007-telemetry-logging Story 5) is built from `TelemetryDisclosure`; this keeps it
/// from drifting from what the types actually carry.
struct TelemetryDisclosureTests {
    private func labels(_ value: Any) -> Set<String> {
        Set(Mirror(reflecting: value).children.compactMap(\.label))
    }

    private var sentTypes: [(String, Set<String>)] {
        let event = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "1", session: UUID())
        let error = TelemetryErrorEntry(stage: "s", error: NSError(domain: "t", code: 1), languagePairID: "", appVersion: "1")
        let benchmark = TelemetryBenchmark(lines: [], appVersion: "1")
        let step = TelemetryStep(.recognize, .succeeded)
        let passage = PassageRecord(confidence: 1, relativeHeight: 1, characters: 1, kept: true, reason: nil)
        let reread = RereadRecord(outcome: .changed, reason: nil, confidenceBefore: 1, charactersBefore: 1)
        return [("event", labels(event)), ("error entry", labels(error)), ("benchmark", labels(benchmark)),
                ("step", labels(step)), ("passage record", labels(passage)), ("re-read record", labels(reread))]
    }

    private var named: Set<String> { Set(TelemetryDisclosure.items.flatMap(\.keys)) }

    @Test func everyFieldTheTypesCarryIsNamedOnTheScreen() {
        for (type, fields) in sentTypes {
            #expect(fields.subtracting(named).isEmpty, "\(type) carries \(fields.subtracting(named).sorted()) that the screen does not name")
        }
    }

    @Test func theScreenNamesNothingTheTypesDoNotCarry() {
        let carried = sentTypes.reduce(into: Set<String>()) { $0.formUnion($1.1) }
        #expect(named.subtracting(carried).subtracting(["installID"]).isEmpty,
                "named but not carried: \(named.subtracting(carried).subtracting(["installID"]).sorted())")
    }

    @Test func theInstallIDIsNamedAndEveryItemSaysSomething() {
        #expect(named.contains("installID"))
        #expect(TelemetryDisclosure.items.allSatisfy { !$0.text.isEmpty && !$0.keys.isEmpty })
        #expect(!TelemetryDisclosure.alwaysOn.isEmpty && !TelemetryDisclosure.reports.isEmpty)
    }

    private let declared = [
        EventDeclaration("settings_opened", fields: ["tab": .choice(["list", "more"]), "count": .number,
                                                     "pinned": .flag, "entry": .id]),
        EventDeclaration("app_launched"),
    ]

    @Test func everyDeclaredEventAndFieldIsNamedWithItsKind() {
        let text = TelemetryDisclosure.events(declared).joined(separator: "\n")
        for name in ["settings_opened", "app_launched", "tab", "count", "pinned", "entry", "list", "more"] {
            #expect(text.contains(name), "\(name) is not on the screen")
        }
        #expect(text.contains("a number") && text.contains("yes or no") && text.contains("an id"))
    }

    @Test func aNewDeclarationAppearsWithNoOtherChange() {
        let before = TelemetryDisclosure.events(declared)
        let after = TelemetryDisclosure.events(declared + [EventDeclaration("brand_new", fields: ["zeta": .number])])
        #expect(after.count == before.count + 1)
        #expect(after.joined().contains("brand_new") && after.joined().contains("zeta"))
        #expect(TelemetryDisclosure.events([]).isEmpty)
    }
}
