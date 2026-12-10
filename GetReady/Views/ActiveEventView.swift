import SwiftUI
import UIKit
import MapKit
import CoreLocation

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
        ZStack {
            GetReadyScreenBackground()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                    eventSummary

                    if vm.isComplete {
                        completeSection
                    } else {
                        currentCheckpointCard
                        recoveryCard(CheckpointProgress.recoverySuggestion(
                            for: vm.sortedCheckpoints,
                            at: now,
                            deadline: event.arrivalTime
                        ))
                    }

                    checkpointsSection
                }
                .padding(.horizontal, GetReadyTheme.Spacing.lg)
                .padding(.bottom, GetReadyTheme.Spacing.xxl)
            }
        }
        .foregroundStyle(GetReadyTheme.textPrimary)
        .tint(GetReadyTheme.berry)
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

    private var currentRecoverySuggestion: CheckpointProgress.RecoverySuggestion {
        CheckpointProgress.recoverySuggestion(
            for: vm.sortedCheckpoints,
            at: now,
            deadline: event.arrivalTime
        )
    }

    private var eventSummary: some View {
        let suggestion = currentRecoverySuggestion
        return VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.sm) {
            HStack(alignment: .top, spacing: GetReadyTheme.Spacing.md) {
                VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
                    Text(arrivalHeaderLabel)
                        .font(.caption.weight(.bold))
                        .tracking(1)
                        .foregroundStyle(GetReadyTheme.textSecondary)
                    Text(event.arrivalTime.formatted(date: .omitted, time: .shortened))
                        .font(.title.bold())
                    if let location = event.location {
                        Label(location, systemImage: "mappin.and.ellipse")
                            .font(.subheadline)
                            .foregroundStyle(GetReadyTheme.textSecondary)
                            .lineLimit(1)
                    }
                    if let travelSummary = event.travelSummary {
                        Label(travelSummary, systemImage: travelModeIcon)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GetReadyTheme.berry)
                            .lineLimit(2)
                    }
                }
                Spacer()
                GetReadyStatusPill(
                    label: vm.isComplete ? "READY" : suggestion.shortPillLabel,
                    color: vm.isComplete ? GetReadyTheme.mintDeep : suggestion.statusColor,
                    systemImage: vm.isComplete ? "checkmark" : nil
                )
            }

            if event.location != nil || (event.latitude != nil && event.longitude != nil) {
                Button {
                    openDirectionsInMaps()
                } label: {
                    Label("Open directions in Maps", systemImage: "map.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GetReadyTheme.cobalt)
                        .padding(.horizontal, GetReadyTheme.Spacing.md)
                        .padding(.vertical, 7)
                        .background(GetReadyTheme.cobalt.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var arrivalHeaderLabel: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(event.arrivalTime) {
            return "ARRIVE BY"
        } else if calendar.isDateInTomorrow(event.arrivalTime) {
            return "TOMORROW · ARRIVE BY"
        } else {
            let day = event.arrivalTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            return "\(day.uppercased()) · ARRIVE BY"
        }
    }

    private var travelModeIcon: String {
        switch event.travelModeRaw {
        case "transit": "tram.fill"
        case "walking": "figure.walk"
        default: "car.fill"
        }
    }

    private func openDirectionsInMaps() {
        let launchMode: String
        let dirFlag: String
        switch event.travelModeRaw {
        case "transit":
            launchMode = MKLaunchOptionsDirectionsModeTransit
            dirFlag = "r"
        case "walking":
            launchMode = MKLaunchOptionsDirectionsModeWalking
            dirFlag = "w"
        default:
            launchMode = MKLaunchOptionsDirectionsModeDriving
            dirFlag = "d"
        }

        if let lat = event.latitude, let lon = event.longitude {
            let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
            item.name = event.location ?? event.name
            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: launchMode])
            return
        }

        if let location = event.location,
           let encoded = location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let url = URL(string: "http://maps.apple.com/?daddr=\(encoded)&dirflg=\(dirFlag)") {
            UIApplication.shared.open(url)
        }
    }

    @ViewBuilder
    private var currentCheckpointCard: some View {
        if let next = vm.nextCheckpoint {
            let effectiveStart = vm.effectiveStartTime(for: next)
            let hasStarted = effectiveStart <= now
            let fraction = hasStarted
                ? CheckpointProgress.fraction(for: next, effectiveStart: effectiveStart, at: now)
                : 0

            GetReadyCard {
                VStack(spacing: GetReadyTheme.Spacing.lg) {
                    HStack {
                        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
                            Text(hasStarted ? "IN PROGRESS" : "STARTS NEXT")
                                .font(.caption.weight(.bold))
                                .tracking(1.1)
                                .foregroundStyle(hasStarted ? GetReadyTheme.mintDeep : GetReadyTheme.orange)
                            Text(next.name)
                                .font(.title2.bold())
                        }
                        Spacer()
                        countdownRing(
                            fraction: fraction,
                            label: hasStarted
                                ? CheckpointProgress.remaining(for: next, at: now)
                                : effectiveStart.formatted(date: .omitted, time: .shortened)
                        )
                    }

                    GetReadySegmentedProgress(fraction: fraction)

                    if hasStarted {
                        Button("Done — next task") {
                            Task {
                                await vm.completeCurrentTask(
                                    alarmService: alarmService,
                                    expirationScheduler: taskExpirationScheduler,
                                    manager: liveActivityManager
                                )
                                await syncSharedParticipantStateIfNeeded(at: Date(), force: true)
                            }
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        }
                        .buttonStyle(GetReadyPrimaryButtonStyle())
                    } else {
                        HStack {
                            Label("Starts at \(effectiveStart.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            if !liveActivityStarted {
                                Button("Start early") {
                                    Task { await startLiveActivity() }
                                }
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(GetReadyTheme.berry)
                            }
                        }
                    }
                }
            }
            .accessibilityIdentifier("activeEvent.currentCard")
        }
    }

    private func countdownRing(fraction: Double, label: String) -> some View {
        ZStack {
            Circle()
                .stroke(GetReadyTheme.border, lineWidth: 8)
            Circle()
                .trim(from: 0, to: max(0.02, fraction))
                .stroke(
                    AngularGradient(
                        colors: [GetReadyTheme.coral, GetReadyTheme.orange, GetReadyTheme.mint],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Text(label)
                .font(.caption.weight(.bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .padding(8)
        }
        .frame(width: 88, height: 88)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time remaining")
        .accessibilityValue(label)
    }

    private var completeSection: some View {
        GetReadyCard {
            VStack(spacing: GetReadyTheme.Spacing.md) {
                GetReadyIconTile(systemName: "checkmark", color: GetReadyTheme.mintDeep, size: 64)
                Text("You're ready")
                    .font(.title.bold())
                Text("All done — enjoy your event!")
                    .foregroundStyle(GetReadyTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
        .transition(.opacity.combined(with: .scale))
    }

    private func recoveryCard(_ suggestion: CheckpointProgress.RecoverySuggestion) -> some View {
        GetReadyCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(suggestion.statusLabel, systemImage: suggestion.statusImage)
                        .foregroundStyle(suggestion.statusColor)
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    Text(suggestion.estimatedArrival.formatted(date: .omitted, time: .shortened))
                        .font(.subheadline.weight(.semibold))
                }

                Text(suggestion.message)
                    .font(.subheadline)
                    .foregroundStyle(GetReadyTheme.textSecondary)

                if !suggestion.skippedTasks.isEmpty {
                    ForEach(suggestion.skippedTasks, id: \.self) { task in
                        Label("Skip \(task)", systemImage: "xmark.circle.fill")
                            .foregroundStyle(GetReadyTheme.orange)
                    }
                }

                if !suggestion.keepTasks.isEmpty {
                    ForEach(suggestion.keepTasks, id: \.self) { task in
                        Label("Keep \(task)", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(GetReadyTheme.mintDeep)
                    }
                }
            }
        }
    }

    private var checkpointsSection: some View {
        let activeID = vm.activeCheckpoint(at: now)?.id
        return VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
            GetReadySectionHeader(
                title: "Up next",
                subtitle: "Tap any task to update its completion."
            )

            GetReadyCard(padding: GetReadyTheme.Spacing.md) {
                VStack(spacing: 0) {
                    ForEach(Array(vm.sortedCheckpoints.enumerated()), id: \.element.id) { index, checkpoint in
                        let effectiveStart = vm.effectiveStartTime(for: checkpoint)
                        CheckpointRow(
                            checkpoint: checkpoint,
                            isActive: activeID == checkpoint.id,
                            effectiveStart: effectiveStart,
                            showsConnector: index < vm.sortedCheckpoints.count - 1
                        ) {
                            Task {
                                let wasCompleted = checkpoint.isCompleted
                                await vm.toggleAndUpdate(checkpoint, manager: liveActivityManager)
                                if !wasCompleted && checkpoint.isCompleted {
                                    await alarmService.cancelAlarm(forEventId: event.id, checkpointIndex: index)
                                    await taskExpirationScheduler.cancelAlerts(forEventId: event.id, checkpointIndex: index)
                                }
                                await syncSharedParticipantStateIfNeeded(at: Date(), force: true)
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    }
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
            return GetReadyTheme.mintDeep
        case .slightlyBehind:
            return GetReadyTheme.orange
        case .behind:
            return GetReadyTheme.coral
        case .tooLate:
            return GetReadyTheme.destructive
        }
    }

    var shortPillLabel: String {
        switch status {
        case .onTrack: "ON TRACK"
        case .slightlyBehind: "CATCH UP"
        case .behind: "BEHIND"
        case .tooLate: "RESET PLAN"
        }
    }
}

// MARK: - Checkpoint Row

private struct CheckpointRow: View {
    let checkpoint: Checkpoint
    let isActive: Bool
    let effectiveStart: Date
    let showsConnector: Bool
    let onToggle: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: GetReadyTheme.Spacing.md) {
                VStack(spacing: 0) {
                    icon
                        .font(.title2)
                        .symbolEffect(.bounce, value: reduceMotion ? false : checkpoint.isCompleted)
                    if showsConnector {
                        Rectangle()
                            .fill(checkpoint.isCompleted ? GetReadyTheme.mintDeep : GetReadyTheme.border)
                            .frame(width: 2, height: 28)
                    }
                }

                VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
                    Text(checkpoint.name)
                        .font(.headline)
                        .strikethrough(checkpoint.isCompleted)
                        .foregroundStyle(checkpoint.isCompleted ? GetReadyTheme.textSecondary : GetReadyTheme.textPrimary)
                    Text(CheckpointProgress.timeRange(for: checkpoint, effectiveStart: effectiveStart))
                        .font(.caption)
                        .foregroundStyle(isActive ? GetReadyTheme.coral : GetReadyTheme.textSecondary)
                }

                Spacer()
                if isActive {
                    GetReadyStatusPill(label: "NOW", color: GetReadyTheme.coral)
                }
            }
            .padding(.vertical, GetReadyTheme.Spacing.sm)
            .padding(.horizontal, GetReadyTheme.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small, style: .continuous)
                    .fill(isActive ? GetReadyTheme.coral.opacity(0.1) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private var icon: some View {
        Group {
            if checkpoint.isCompleted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(GetReadyTheme.mintDeep)
            } else if isActive {
                Image(systemName: "circle.fill")
                    .foregroundStyle(GetReadyTheme.coral)
            } else {
                Image(systemName: "circle")
                    .foregroundStyle(GetReadyTheme.textSecondary)
            }
        }
    }
}
