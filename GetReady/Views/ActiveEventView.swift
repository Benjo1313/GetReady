import SwiftUI
import UIKit

struct ActiveEventView: View {
    let event: Event
    @State private var vm: ActiveEventViewModel
    @Environment(\.liveActivityManager) private var liveActivityManager
    @Environment(\.alarmService) private var alarmService

    @State private var liveActivityStarted = false
    @State private var liveActivityError: String?

    init(event: Event) {
        self.event = event
        self._vm = State(initialValue: ActiveEventViewModel(event: event))
    }

    private var firstCheckpointHasArrived: Bool {
        guard let first = vm.sortedCheckpoints.first else { return false }
        return first.startTime <= Date()
    }

    var body: some View {
        List {
            if !liveActivityStarted && !vm.isComplete {
                startEarlySection
            }
            if vm.isComplete {
                completeSection
            } else {
                nextUpSection
            }
            checkpointsSection
        }
        .animation(.easeInOut(duration: 0.3), value: vm.isComplete)
        .animation(.easeInOut(duration: 0.3), value: liveActivityStarted)
        .navigationTitle(event.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if event.hasStarted && !vm.isComplete {
                liveActivityStarted = true
                await scheduleArrivalTimeEnd()
            } else {
                await autoStartLiveActivityIfNeeded()
            }
        }
        .alert("Live Activity", isPresented: Binding(
            get: { liveActivityError != nil },
            set: { if !$0 { liveActivityError = nil } }
        )) {
            Button("OK") { liveActivityError = nil }
        } message: {
            if let error = liveActivityError {
                Text(error)
            }
        }
    }

    // MARK: - Start Early

    private var startEarlySection: some View {
        Section {
            VStack(spacing: 8) {
                if let first = vm.sortedCheckpoints.first {
                    Text("Your schedule starts at \(first.startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Button("Start Early") {
                    Task {
                        await startLiveActivity()
                    }
                }
                .font(.subheadline.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
    }

    // MARK: - Next Up

    private var nextUpSection: some View {
        Section("Next up") {
            if let next = vm.nextCheckpoint {
                VStack(alignment: .leading, spacing: 6) {
                    Text(next.name)
                        .font(.title3.weight(.semibold))
                    HStack {
                        Label(next.startTime.formatted(date: .omitted, time: .shortened), systemImage: "clock")
                        Spacer()
                        Text(next.startTime, style: .relative)
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                .padding(.vertical, 4)

                Button("Done — move to next") {
                    Task {
                        await vm.completeCurrentTask(alarmService: alarmService, manager: liveActivityManager)
                    }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
                .foregroundStyle(.blue)
            }
        }
    }

    // MARK: - Complete Banner

    private var completeSection: some View {
        Section {
            Label("All done — enjoy your event!", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
                .font(.subheadline.weight(.medium))
        }
        .transition(.opacity.combined(with: .scale))
    }

    // MARK: - Checkpoint List

    private var checkpointsSection: some View {
        Section("All tasks") {
            ForEach(vm.sortedCheckpoints) { checkpoint in
                CheckpointRow(checkpoint: checkpoint) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                        Task {
                            await vm.toggleAndUpdate(checkpoint, manager: liveActivityManager)
                        }
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
        }
    }

    // MARK: - Live Activity Helpers

    private func autoStartLiveActivityIfNeeded() async {
        if firstCheckpointHasArrived && !vm.isComplete {
            await startLiveActivity()
        }
    }

    private func startLiveActivity() async {
        do {
            try await vm.startLiveActivity(manager: liveActivityManager)
            event.hasStarted = true
            liveActivityStarted = true
            await scheduleArrivalTimeEnd()
        } catch {
            liveActivityError = error.localizedDescription
        }
    }

    /// Ends the Live Activity when arrival time passes, even if checkpoints aren't all done.
    private func scheduleArrivalTimeEnd() async {
        let delay = event.arrivalTime.timeIntervalSinceNow
        guard delay > 0 else {
            await liveActivityManager.end()
            return
        }
        do {
            try await Task.sleep(for: .seconds(delay))
        } catch {
            return // task was cancelled (view dismissed)
        }
        await liveActivityManager.end()
        liveActivityStarted = false
    }
}

// MARK: - Checkpoint Row

private struct CheckpointRow: View {
    let checkpoint: Checkpoint
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Image(systemName: checkpoint.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checkpoint.isCompleted ? .green : .secondary)
                    .symbolEffect(.bounce, value: checkpoint.isCompleted)

                VStack(alignment: .leading, spacing: 2) {
                    Text(checkpoint.name)
                        .strikethrough(checkpoint.isCompleted)
                        .foregroundStyle(checkpoint.isCompleted ? .secondary : .primary)
                    Text("\(checkpoint.startTime.formatted(date: .omitted, time: .shortened)) · \(checkpoint.durationMinutes) min")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }
}
