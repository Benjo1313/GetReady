import SwiftUI
import UIKit

struct ActiveEventView: View {
    let event: Event
    @State private var vm: ActiveEventViewModel
    @Environment(\.liveActivityManager) private var liveActivityManager
    @Environment(\.alarmService) private var alarmService
    @Environment(\.taskExpirationScheduler) private var taskExpirationScheduler
    @Environment(\.participantStatusSyncService) private var participantStatusSyncService
    @Environment(\.modelContext) private var modelContext

    @State private var liveActivityStarted = false
    @State private var liveActivityError: String?
    @State private var now: Date = Date()
    @State private var lastParticipantSyncMinute: Int?
    @State private var showingSaveTemplate = false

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
                recoverySection(CheckpointProgress.recoverySuggestion(
                    for: vm.sortedCheckpoints,
                    at: now,
                    deadline: event.arrivalTime
                ))
                inProgressSection
            }
            checkpointsSection
        }
        .animation(.easeInOut(duration: 0.3), value: vm.isComplete)
        .animation(.easeInOut(duration: 0.3), value: liveActivityStarted)
        .navigationTitle(event.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingSaveTemplate = true
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .accessibilityIdentifier("activeEvent.saveAsTemplateButton")
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { tick in
            now = tick
            Task {
                await vm.autoAdvanceExpiredTasks(
                    alarmService: alarmService,
                    expirationScheduler: taskExpirationScheduler,
                    manager: liveActivityManager,
                    at: tick
                )
                await syncSharedParticipantStateIfNeeded(at: tick)
            }
        }
        .task {
            if event.hasStarted && !vm.isComplete {
                liveActivityStarted = true
                await scheduleArrivalTimeEnd()
            } else {
                await autoStartLiveActivityIfNeeded()
            }
            await syncSharedParticipantStateIfNeeded(at: Date(), force: true)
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
        .sheet(isPresented: $showingSaveTemplate) {
            SaveEventTemplateView(event: event)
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

    // MARK: - In Progress

    private var inProgressSection: some View {
        Section {
            if let next = vm.nextCheckpoint {
                let effectiveStart = vm.effectiveStartTime(for: next)
                let hasStarted = effectiveStart <= now

                VStack(alignment: .leading, spacing: 12) {
                    Text(next.name)
                        .font(.title3.weight(.semibold))

                    if hasStarted {
                        let fraction = CheckpointProgress.fraction(for: next, effectiveStart: effectiveStart, at: now)
                        let remaining = CheckpointProgress.remaining(for: next, at: now)
                        let dueTime = CheckpointProgress.dueTime(for: next)

                        HStack(spacing: 8) {
                            Text("Started \(effectiveStart.formatted(date: .omitted, time: .shortened))")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Label("Running", systemImage: "circle.fill")
                                .foregroundStyle(.green)
                        }
                        .font(.subheadline)

                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color(.systemGray5))
                                Capsule()
                                    .fill(Color.green)
                                    .frame(width: geometry.size.width * fraction)
                            }
                        }
                        .frame(height: 6)

                        HStack {
                            Text(remaining)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(dueTime)
                                .foregroundStyle(.orange)
                        }
                        .font(.subheadline)

                        Button("Done — move to next") {
                            Task {
                                await vm.completeCurrentTask(alarmService: alarmService, manager: liveActivityManager)
                                await syncSharedParticipantStateIfNeeded(at: Date(), force: true)
                            }
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        }
                        .foregroundStyle(.blue)
                    } else {
                        HStack {
                            Label(effectiveStart.formatted(date: .omitted, time: .shortened), systemImage: "clock")
                            Spacer()
                            Text(effectiveStart, style: .relative)
                                .foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            if let next = vm.nextCheckpoint {
                let effectiveStart = vm.effectiveStartTime(for: next)
                let hasStarted = effectiveStart <= now

                Text(hasStarted ? "In Progress" : "Next up")
                    .foregroundStyle(hasStarted ? .green : .secondary)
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

    private func recoverySection(_ suggestion: CheckpointProgress.RecoverySuggestion) -> some View {
        Section("Recovery") {
            VStack(alignment: .leading, spacing: 10) {
                Label(suggestion.statusLabel, systemImage: suggestion.statusImage)
                    .foregroundStyle(suggestion.statusColor)
                    .font(.subheadline.weight(.semibold))

                Text(suggestion.message)
                    .font(.subheadline)

                HStack {
                    Label("Estimated arrival", systemImage: "clock")
                    Spacer()
                    Text(suggestion.estimatedArrival.formatted(date: .omitted, time: .shortened))
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)

                if !suggestion.skippedTasks.isEmpty {
                    ForEach(suggestion.skippedTasks, id: \.self) { task in
                        Label("Skip", systemImage: "xmark.circle")
                            .foregroundStyle(.orange)
                        Text(task)
                            .foregroundStyle(.primary)
                    }
                }

                if !suggestion.keepTasks.isEmpty {
                    ForEach(suggestion.keepTasks, id: \.self) { task in
                        Label("Keep", systemImage: "checkmark.circle")
                            .foregroundStyle(.green)
                        Text(task)
                            .foregroundStyle(.primary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Checkpoint List

    private var checkpointsSection: some View {
        let activeID = vm.activeCheckpoint(at: now)?.id
        return Section("All tasks") {
            ForEach(vm.sortedCheckpoints) { checkpoint in
                let effectiveStart = vm.effectiveStartTime(for: checkpoint)
                CheckpointRow(
                    checkpoint: checkpoint,
                    isActive: activeID == checkpoint.id,
                    effectiveStart: effectiveStart
                ) {
                    Task {
                        await vm.toggleAndUpdate(checkpoint, manager: liveActivityManager)
                        await syncSharedParticipantStateIfNeeded(at: Date(), force: true)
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
            await syncSharedParticipantStateIfNeeded(at: Date(), force: true)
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

    private func syncSharedParticipantStateIfNeeded(at date: Date, force: Bool = false) async {
        guard let sharedEventID = event.sharedEventID else { return }

        let currentMinute = Int(date.timeIntervalSince1970 / 60)
        guard force || currentMinute != lastParticipantSyncMinute else { return }
        lastParticipantSyncMinute = currentMinute

        do {
            try await participantStatusSyncService.syncParticipantState(
                for: sharedEventID,
                in: modelContext
            )
        } catch {
            // Solo event flow remains primary; participant sync is best-effort.
        }
    }
}

private extension CheckpointProgress.RecoverySuggestion {
    var statusLabel: String {
        switch status {
        case .onTrack:
            return "You're on track"
        case .slightlyBehind:
            return "Small recovery needed"
        case .behind:
            return "Running behind"
        case .tooLate:
            return "Timeline needs a reset"
        }
    }

    var statusImage: String {
        switch status {
        case .onTrack:
            return "checkmark.circle.fill"
        case .slightlyBehind:
            return "arrow.uturn.backward.circle.fill"
        case .behind:
            return "exclamationmark.triangle.fill"
        case .tooLate:
            return "stopwatch"
        }
    }

    var statusColor: Color {
        switch status {
        case .onTrack:
            return .green
        case .slightlyBehind:
            return .orange
        case .behind:
            return .orange
        case .tooLate:
            return .red
        }
    }
}

// MARK: - Checkpoint Row

private struct CheckpointRow: View {
    let checkpoint: Checkpoint
    let isActive: Bool
    let effectiveStart: Date
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                icon
                    .font(.title3)
                    .symbolEffect(.bounce, value: checkpoint.isCompleted)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: checkpoint.isCompleted)

                VStack(alignment: .leading, spacing: 2) {
                    Text(checkpoint.name)
                        .strikethrough(checkpoint.isCompleted)
                        .foregroundStyle(checkpoint.isCompleted ? .secondary : .primary)
                    Text(CheckpointProgress.timeRange(for: checkpoint, effectiveStart: effectiveStart))
                        .font(.caption)
                        .foregroundStyle(isActive ? .green : .secondary)
                }

                Spacer()
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? Color.green.opacity(0.10) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private var icon: some View {
        Group {
            if checkpoint.isCompleted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if isActive {
                Image(systemName: "circle.fill")
                    .foregroundStyle(.green)
            } else {
                Image(systemName: "circle")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
