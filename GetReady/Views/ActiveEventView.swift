import SwiftUI
import UIKit

struct ActiveEventView: View {
    let event: Event
    @State private var vm: ActiveEventViewModel

    init(event: Event) {
        self.event = event
        self._vm = State(initialValue: ActiveEventViewModel(event: event))
    }

    var body: some View {
        List {
            if vm.isComplete {
                completeSection
            } else {
                nextUpSection
            }
            checkpointsSection
        }
        .animation(.easeInOut(duration: 0.3), value: vm.isComplete)
        .navigationTitle(event.name)
        .navigationBarTitleDisplayMode(.inline)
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
                        vm.toggle(checkpoint)
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
        }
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
