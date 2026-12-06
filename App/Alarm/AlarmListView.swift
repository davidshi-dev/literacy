import LiteracyKit
import SwiftUI

/// The alarms with their next ring times (012-alarm-practice, story 1). While an alarm rings, or rings again because
/// its challenge is not met, the owner cannot turn it off, edit or delete it. Its row says why.
struct AlarmListView: View {
    let alarms: AlarmServices

    @Environment(\.openURL) private var openURL
    @State private var items: [Alarm] = []
    @State private var editing: Editing?
    @State private var problems: [UUID: AlarmProblem] = [:]
    @State private var testRingComing = false

    private enum Editing: Identifiable {
        case new
        case existing(Alarm)
        var id: String { if case .existing(let alarm) = self { alarm.id.uuidString } else { "new" } }
    }

    private var settings: AlarmSettings { alarms.settings }

    var body: some View {
        NavigationStack {
            List {
                if alarms.coordinator.permissionRefused { permissionNotice }
                if alarms.notificationsOff && !items.isEmpty {
                    Text("Notifications are off, so the backup and warning notifications can't show. Allow them in Settings.")
                        .font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("alarm-notifications-off")
                    Button("Open Settings", action: openSettings).font(.footnote).buttonStyle(.borderless)
                        .accessibilityIdentifier("alarm-notifications-open-settings")
                }
                if testRingComing {
                    Text("Test ring: this alarm rings in 10 seconds.")
                        .font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("alarm-test-ring-note")
                }
                if items.isEmpty && !alarms.coordinator.permissionRefused {
                    ContentUnavailableView("No alarms", systemImage: "alarm",
                                           description: Text("An alarm stops ringing once you answer some of your cards."))
                        .listRowBackground(Color.clear)
                }
                ForEach(items) { row($0) }
            }
            .aboveTheBar()
            .navigationTitle("Alarms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add alarm", systemImage: "plus") { editing = .new }.accessibilityIdentifier("alarm-add")
                }
            }
            .sheet(item: $editing) { target in
                AlarmEditView(existing: { if case .existing(let alarm) = target { alarm } else { nil } }(),
                              onSave: { save($0, isNew: { if case .new = target { true } else { false } }()) },
                              onDelete: { delete($0) }, onTestRing: { testRing($0) }, onCancel: { editing = nil })
            }
        }
        .task { await refresh() }
        .onChange(of: alarms.coordinator.challenge == nil) {
            reload()
            testRingComing = false   // the ring started, or its challenge ended
        }
    }

    private var permissionNotice: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("Alarms can't ring", systemImage: "exclamationmark.triangle").font(.headline)
                Text("literacy isn't allowed to set alarms, so none of these will ring. Allow it in Settings.")
                Button("Open Settings", action: openSettings)
                .accessibilityIdentifier("alarm-open-settings")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("alarm-permission-notice")
        }
    }

    private func row(_ alarm: Alarm) -> some View {
        let reason = settings.lockReason(for: alarm.id)
        let time = Self.timeText(alarm)
        let failed = alarm.isOn && alarms.coordinator.failedIDs.contains(alarm.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button { editing = .existing(alarm) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(time).font(.largeTitle.weight(.light))
                        Text(Self.detail(alarm)).font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(failed ? "Couldn't set this alarm" : alarm.nextRing(clock: SystemWallClock()).map { "Rings \($0.formatted(.dateTime.weekday(.wide).hour().minute()))" } ?? "Off")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)   // wraps and grows at large text sizes
                            .accessibilityIdentifier("alarm-next-ring")
                    }
                }
                .buttonStyle(.plain)
                .disabled(reason != nil)
                .accessibilityHint(reason ?? "")   // a dimmed control tells VoiceOver why
                .accessibilityIdentifier("alarm-row")
                Toggle("\(time) alarm", isOn: Binding(get: { alarm.isOn }, set: { set(alarm, on: $0) }))
                    .labelsHidden()
                    .disabled(reason != nil)
                    .accessibilityHint(reason ?? "")
                    .accessibilityIdentifier("alarm-toggle")
            }
            if failed {
                Button("Try again") { Task { await refresh() } }
                    .buttonStyle(.borderless)   // in a list row, a default-style button also fires the row's other buttons
                    .font(.footnote).accessibilityLabel("Try again, \(time) alarm").accessibilityIdentifier("alarm-retry")
            }
            if let problem = problems[alarm.id], alarm.isOn { problemRow(problem, time: time) }
            if let reason {
                Text(reason).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("alarm-locked-reason")
            }
        }
        .swipeActions {
            // A pending alarm offers no Delete, and its row says why. The swipe is the confirmation, so it deletes
            // at once.
            if reason == nil { Button("Delete", role: .destructive) { delete(alarm) } }
        }
    }

    /// Says why an alarm that is on may not ring, with the fix.
    private func problemRow(_ problem: AlarmProblem, time: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            switch problem {
            case .permissionOff:
                Text("May not ring: alarms aren't allowed").font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("alarm-problem")
                Button("Open Settings", action: openSettings)
                .buttonStyle(.borderless).frame(minHeight: 44).font(.footnote)
                .accessibilityLabel("Open Settings, \(time) alarm").accessibilityIdentifier("alarm-problem-fix")
            case .notRegistered:
                Text("May not ring: the system holds no alarm for it").font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("alarm-problem")
                Button("Set it again") { Task { await refresh() } }
                    .buttonStyle(.borderless).frame(minHeight: 44).font(.footnote)
                    .accessibilityLabel("Set it again, \(time) alarm").accessibilityIdentifier("alarm-problem-fix")
            }
        }
    }

    private static func timeText(_ alarm: Alarm) -> String {
        (Calendar.current.date(from: DateComponents(hour: alarm.hour, minute: alarm.minute)) ?? .now)
            .formatted(.dateTime.hour().minute())
    }

    private static func detail(_ alarm: Alarm) -> String {
        let days = alarm.repeatDays.isEmpty ? "Once" : alarm.repeatDays.count == 7 ? "Every day"
            : alarm.repeatDays.sorted().map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
        return alarm.label.isEmpty ? days : "\(alarm.label), \(days)"
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func reload() { items = settings.alarms }

    /// Puts what the list shows with the system again, which also finds out whether alarms are allowed.
    private func refresh() async {
        reload()
        if !items.isEmpty { await alarms.coordinator.scheduleAll() }
        problems = await alarms.coordinator.check()
    }

    private func testRing(_ alarm: Alarm) {
        editing = nil
        testRingComing = true
        Task {
            await alarms.testRing(alarm.id)
            try? await Task.sleep(for: .seconds(15))   // a ring that never shows still clears the note
            testRingComing = false
        }
    }

    private func save(_ alarm: Alarm, isNew: Bool) {
        editing = nil
        if isNew { settings.add(alarm) } else { try? settings.update(alarm) }
        Task {
            await alarms.askForNotifications()
            await refresh()
        }
    }

    private func set(_ alarm: Alarm, on: Bool) {
        try? settings.setOn(alarm.id, on)
        Task { await refresh() }
    }

    private func delete(_ alarm: Alarm) {
        editing = nil
        Task {
            try? await alarms.coordinator.delete(alarm.id)
            await refresh()
        }
    }
}
