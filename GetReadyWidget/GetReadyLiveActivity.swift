import ActivityKit
import SwiftUI
import WidgetKit

struct GetReadyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GetReadyAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(GetReadyTheme.surface)
                .activitySystemActionForegroundColor(GetReadyTheme.berry)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        LiveActivityIcon(size: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("NOW")
                                .font(.caption2.bold())
                                .foregroundStyle(GetReadyTheme.orange)
                            Text(context.state.currentCheckpointName)
                                .font(.headline)
                                .lineLimit(1)
                        }
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    checkpointTimer(context: context)
                        .font(.title2.bold())
                        .foregroundStyle(GetReadyTheme.mint)
                        .monospacedDigit()
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        CheckpointProgressBar(
                            start: context.state.currentCheckpointStart,
                            durationMinutes: context.state.currentCheckpointDurationMinutes
                        )

                        HStack(spacing: 8) {
                            if let next = context.state.nextCheckpointName {
                                Label("Next: \(next)", systemImage: "arrow.right.circle.fill")
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text("Arrive by \(context.attributes.arrivalTime.formatted(date: .omitted, time: .shortened))")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(GetReadyTheme.mint)
                        .frame(width: 8, height: 8)
                    Text(context.state.currentCheckpointName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
            } compactTrailing: {
                checkpointTimer(context: context)
                    .font(.caption.bold())
                    .foregroundStyle(GetReadyTheme.mint)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "clock.arrow.2.circlepath")
                    .foregroundStyle(GetReadyTheme.mint)
                    .accessibilityLabel("GetReady timer")
            }
            .keylineTint(GetReadyTheme.berry)
        }
    }

    private func checkpointTimer(
        context: ActivityViewContext<GetReadyAttributes>
    ) -> Text {
        let end = context.state.currentCheckpointStart.addingTimeInterval(
            TimeInterval(context.state.currentCheckpointDurationMinutes * 60)
        )
        return Text(
            timerInterval: context.state.currentCheckpointStart...end,
            countsDown: true
        )
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<GetReadyAttributes>

    private var endDate: Date {
        context.state.currentCheckpointStart.addingTimeInterval(
            TimeInterval(context.state.currentCheckpointDurationMinutes * 60)
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("GetReady · \(context.attributes.eventName)")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                Spacer()
                Text("Arrive \(context.attributes.arrivalTime.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(GetReadyTheme.coralDeep)
            }

            HStack(spacing: 12) {
                LiveActivityIcon(size: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text(context.state.currentCheckpointName)
                        .font(.title3.bold())
                    Text(
                        "\(context.state.currentCheckpointStart.formatted(date: .omitted, time: .shortened)) · \(context.state.currentCheckpointDurationMinutes) min"
                    )
                    .font(.subheadline)
                    .foregroundStyle(GetReadyTheme.textSecondary)
                }

                Spacer()

                Text(
                    timerInterval: context.state.currentCheckpointStart...endDate,
                    countsDown: true
                )
                .font(.title.bold())
                .foregroundStyle(GetReadyTheme.mintDeep)
                .monospacedDigit()
            }

            CheckpointProgressBar(
                start: context.state.currentCheckpointStart,
                durationMinutes: context.state.currentCheckpointDurationMinutes
            )

            if let next = context.state.nextCheckpointName {
                HStack {
                    Label("Next: \(next)", systemImage: "arrow.right.circle.fill")
                    Spacer()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(GetReadyTheme.textSecondary)
            }
        }
        .foregroundStyle(GetReadyTheme.textPrimary)
        .padding(16)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "GetReady, \(context.attributes.eventName). Current task \(context.state.currentCheckpointName). Arrive by \(context.attributes.arrivalTime.formatted(date: .omitted, time: .shortened))."
        )
    }
}

private struct LiveActivityIcon: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "clock.arrow.2.circlepath")
            .font(.system(size: size * 0.48, weight: .bold))
            .foregroundStyle(GetReadyTheme.berry)
            .frame(width: size, height: size)
            .background(GetReadyTheme.apricot.opacity(0.28), in: Circle())
            .accessibilityHidden(true)
    }
}

private struct CheckpointProgressBar: View {
    let start: Date
    let durationMinutes: Int

    private var endDate: Date {
        start.addingTimeInterval(TimeInterval(durationMinutes * 60))
    }

    var body: some View {
        ProgressView(timerInterval: start...endDate, countsDown: false)
            .progressViewStyle(.linear)
            .tint(GetReadyTheme.mintDeep)
            .background(GetReadyTheme.coral.opacity(0.16), in: Capsule())
            .accessibilityLabel("Current task progress")
    }
}
