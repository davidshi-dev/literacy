import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

/// The live presentation of a ringing or counting alarm (012-alarm-practice, research R1). AlarmKit draws the alert
/// itself; the system asks this extension for the lock screen and Dynamic Island views.
@main
struct AlarmWidgetBundle: WidgetBundle {
    var body: some Widget {
        AlarmLiveActivity()
        WordWidget()
    }
}

struct AlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<AlarmData>.self) { context in
            Label(title(context.attributes), systemImage: "alarm").padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { Text(title(context.attributes)) }
            } compactLeading: {
                Image(systemName: "alarm")
            } compactTrailing: {
                EmptyView()
            } minimal: {
                Image(systemName: "alarm")
            }
        }
    }

    private func title(_ attributes: AlarmAttributes<AlarmData>) -> String {
        attributes.metadata.map(\.label).flatMap { $0.isEmpty ? nil : $0 } ?? "Alarm"
    }
}
