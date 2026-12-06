import LiteracyKit
import SwiftUI

/// Sets an alarm's time, repeat days and label (012-alarm-practice, story 1). An existing alarm can also be deleted.
struct AlarmEditView: View {
    let existing: Alarm?
    let onSave: (Alarm) -> Void
    let onDelete: (Alarm) -> Void
    let onTestRing: (Alarm) -> Void
    let onCancel: () -> Void

    @State private var time: Date
    @State private var days: Set<Int>
    @State private var label: String
    @State private var pendingDelete: Alarm?

    init(existing: Alarm?, onSave: @escaping (Alarm) -> Void, onDelete: @escaping (Alarm) -> Void, onTestRing: @escaping (Alarm) -> Void, onCancel: @escaping () -> Void) {
        self.existing = existing
        self.onSave = onSave
        self.onDelete = onDelete
        self.onTestRing = onTestRing
        self.onCancel = onCancel
        let alarm = existing ?? Alarm(hour: 7, minute: 0)
        _time = State(initialValue: Calendar.current.date(from: DateComponents(hour: alarm.hour, minute: alarm.minute)) ?? .now)
        _days = State(initialValue: alarm.repeatDays)
        _label = State(initialValue: alarm.label)
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .accessibilityIdentifier("alarm-time")
                Section("Label") {
                    TextField("Label", text: $label).accessibilityIdentifier("alarm-label")
                }
                Section("Repeat") {
                    ForEach(1...7, id: \.self) { day in
                        Toggle(Calendar.current.weekdaySymbols[day - 1], isOn: Binding(
                            get: { days.contains(day) }, set: { if $0 { days.insert(day) } else { days.remove(day) } }))
                    }
                }
                if let existing {
                    Button("Test ring") { onTestRing(existing) }
                        .accessibilityHint("Rings this alarm in 10 seconds, to check that it works")
                        .accessibilityIdentifier("alarm-test-ring")
                    Button("Delete alarm", role: .destructive) { pendingDelete = existing }
                        .accessibilityIdentifier("alarm-delete")
                }
            }
            .navigationTitle(existing == nil ? "New alarm" : "Edit alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).accessibilityIdentifier("alarm-save") }
            }
            .confirmingAlarmDelete($pendingDelete, perform: onDelete)
        }
    }

    private func save() {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        var alarm = existing ?? Alarm(hour: 0, minute: 0)
        (alarm.hour, alarm.minute, alarm.repeatDays, alarm.label) = (parts.hour ?? 7, parts.minute ?? 0, days, label)
        onSave(alarm)
    }
}

extension View {
    /// Asks before the edit sheet deletes an alarm; Cancel keeps the alarm.
    func confirmingAlarmDelete(_ pending: Binding<Alarm?>, perform: @escaping (Alarm) -> Void) -> some View {
        confirmationDialog("Delete this alarm?",
                           isPresented: Binding(get: { pending.wrappedValue != nil }, set: { if !$0 { pending.wrappedValue = nil } }),
                           titleVisibility: .visible, presenting: pending.wrappedValue) { alarm in
            Button("Delete", role: .destructive) { perform(alarm) }
            Button("Cancel", role: .cancel) {}
        }
    }
}
