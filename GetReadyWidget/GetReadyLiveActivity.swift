import ActivityKit
import SwiftUI
import WidgetKit

struct GetReadyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GetReadyAttributes.self) { context in
            Text(context.state.currentCheckpointName)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.currentCheckpointName)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("--:--")
                }
            } compactLeading: {
                Text(context.state.currentCheckpointName)
            } compactTrailing: {
                Text("--:--")
            } minimal: {
                Image(systemName: "clock")
            }
        }
    }
}
