import AlarmKit

/// What the app hands the alarm's live presentation (the widget extension AlarmKit needs): the alarm's label.
struct AlarmData: AlarmMetadata {
    var label: String
}
