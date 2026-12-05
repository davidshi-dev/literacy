import Foundation

/// The usage events (007 Story 7): which actions happen, never a word, a passage or typed text.
/// Each is recorded once, at its action. `WhatIsSentView` lists them from this one list.
public enum UsageEvents {
    public static let wordSheetOpened = EventDeclaration("wordSheetOpened")
    public static let spoken = EventDeclaration("spoken", fields: ["what": .choice(["word", "passage"])])
    public static let passageMerged = EventDeclaration("passageMerged")
    public static let passageSplit = EventDeclaration("passageSplit")
    public static let rejectedPassageAccepted = EventDeclaration("rejectedPassageAccepted")
    public static let listSearched = EventDeclaration("listSearched", fields: ["results": .number])
    public static let listFiltered = EventDeclaration(
        "listFiltered", fields: ["familiarity": .choice(Familiarity.allCases.map { String($0.rawValue) })])
    public static let entryOpened = EventDeclaration("entryOpened")
    public static let entryDeleted = EventDeclaration("entryDeleted")
    public static let triageTaken = EventDeclaration(
        "triageTaken", fields: ["action": .choice(["know", "setLevel", "markAllKnow", "undo"])])
    public static let languageChanged = EventDeclaration("languageChanged", fields: ["learning": .id, "native": .id])
    /// One keyboard appearance: how many times the bar offered suggestions and how many were used.
    public static let keyboardSession = EventDeclaration("keyboardSession", fields: ["shown": .number, "used": .number])
    public static let reportFiled = EventDeclaration(
        "reportFiled", fields: ["kind": .choice(FeedbackReport.Kind.allCases.map(\.rawValue))])
    public static let setupCompleted = EventDeclaration("setupCompleted")
    /// Milliseconds from the alarm opening to its first card ready (target: under 1000).
    public static let alarmFirstCard = EventDeclaration("alarmFirstCard", fields: ["ms": .number])

    public static let all: [EventDeclaration] = [
        wordSheetOpened, spoken, passageMerged, passageSplit, rejectedPassageAccepted, listSearched, listFiltered,
        entryOpened, entryDeleted, triageTaken, languageChanged, keyboardSession, reportFiled, setupCompleted,
        alarmFirstCard,
    ]
}

extension EventRecorder {
    /// Records the usage events into `writer`, as this install. The app, keyboard and reports all use it.
    public static func usage(writer: TelemetryWriter, appVersion: String = AppVersion.current) -> EventRecorder {
        EventRecorder(writer: writer, declarations: UsageEvents.all, installID: InstallIdentity.main.id, appVersion: appVersion)
    }
}
