import ActivityKit
import SwiftUI
import WidgetKit

struct GetReadyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GetReadyAttributes.self) { context in
            // MARK: - Lock Screen
            LockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                // MARK: - Expanded
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Now")
                            .font(.caption2)
                            .textCase(.uppercase)
                            .foregroundStyle(.secondary)
                        Text(context.state.currentCheckpointName)
                            .font(.headline)
                            .lineLimit(1)
                        Text("\(context.state.currentCheckpointDurationMinutes) min")
                            .font(.caption)
                            .foregroundStyle(.cyan)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.currentCheckpointStart, style: .timer)
                            .font(.title.weight(.bold))
                            .foregroundStyle(.cyan)
                            .monospacedDigit()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        CheckpointProgressBar(
                            start: context.state.currentCheckpointStart,
                            durationMinutes: context.state.currentCheckpointDurationMinutes
                        )
                        HStack {
                            if let next = context.state.nextCheckpointName {
                                Text("Next: \(next)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("Arrive by \(context.attributes.arrivalTime.formatted(date: .omitted, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } compactLeading: {
                // MARK: - Compact Leading
                HStack(spacing: 4) {
                    Circle()
                        .fill(.cyan)
                        .frame(width: 8, height: 8)
                    Text(context.state.currentCheckpointName)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }
            } compactTrailing: {
                // MARK: - Compact Trailing
                Text(context.state.currentCheckpointStart, style: .timer)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.cyan)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "clock")
                    .foregroundStyle(.cyan)
            }
        }
    }
}

// MARK: - Lock Screen View

private struct LockScreenView: View {
    let context: ActivityViewContext<GetReadyAttributes>

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("GetReady · \(context.attributes.eventName)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text("Arrive \(context.attributes.arrivalTime.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.currentCheckpointName)
                        .font(.title3.weight(.semibold))
                    HStack(spacing: 4) {
                        Text(context.state.currentCheckpointStart.formatted(date: .omitted, time: .shortened))
                        Text("·")
                        Text("\(context.state.currentCheckpointDurationMinutes) min")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.cyan)
                }
                Spacer()
                Text(context.state.currentCheckpointStart, style: .timer)
                    .font(.title.weight(.bold))
                    .foregroundStyle(.cyan)
                    .monospacedDigit()
            }

            CheckpointProgressBar(
                start: context.state.currentCheckpointStart,
                durationMinutes: context.state.currentCheckpointDurationMinutes
            )
        }
        .padding()
    }
}

// MARK: - Progress Bar

private struct CheckpointProgressBar: View {
    let start: Date
    let durationMinutes: Int

    private var endDate: Date {
        start.addingTimeInterval(TimeInterval(durationMinutes * 60))
    }

    private var progress: Double {
        let total = endDate.timeIntervalSince(start)
        guard total > 0 else { return 1.0 }
        let elapsed = Date().timeIntervalSince(start)
        return min(max(elapsed / total, 0), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.gray.opacity(0.3))
                    .frame(height: 4)
                Capsule()
                    .fill(Color.cyan)
                    .frame(width: geometry.size.width * progress, height: 4)
            }
        }
        .frame(height: 4)
    }
}
