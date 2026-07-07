import SwiftUI
import SwiftData

struct SharedEventDetailView: View {
    let sharedEvent: SharedEvent
    @Query(sort: \Event.arrivalTime) private var personalEvents: [Event]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.participantStatusSyncService) private var participantStatusSyncService
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingBuildPrep = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(sharedEvent.name)
                        .font(.title2.weight(.semibold))
                    if let location = sharedEvent.location, !location.isEmpty {
                        Label(location, systemImage: "mappin.and.ellipse")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Label(sharedEvent.arrivalTime.formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("Timeline") {
                ForEach(sortedCheckpoints) { checkpoint in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(checkpoint.name)
                                .font(.body)
                            Text(checkpoint.startTime, style: .time)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .accessibilityIdentifier("sharedEventDetail.checkpoint.\(checkpoint.id.uuidString)")
                }
            }

            Section("Personal Prep") {
                if let prepEvent {
                    NavigationLink(destination: ActiveEventView(event: prepEvent)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(prepEvent.name)
                                .font(.headline)
                            Text(prepEvent.arrivalTime, style: .relative)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("sharedEventDetail.personalPrepRow")
                } else {
                    Button {
                        showingBuildPrep = true
                    } label: {
                        Label("Build prep", systemImage: "checklist")
                    }
                    .accessibilityIdentifier("sharedEventDetail.buildPrepButton")
                }
            }

            if !invitees.isEmpty {
                Section("Invitee") {
                    ForEach(invitees) { participant in
                        ParticipantStatusRow(participant: participant)
                    }
                }
            }

            Section("Host") {
                Text(sharedEvent.hostDisplayName)
            }
        }
        .navigationTitle("Shared Event")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingBuildPrep) {
            CreateEventView(sharedPrep: sharedPrepConfiguration)
        }
        .task(id: prepEvent?.id) {
            await syncParticipantStateIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task { await syncParticipantStateIfNeeded() }
        }
        .onReceive(
            Timer.publish(every: 60, on: .main, in: .common).autoconnect()
        ) { _ in
            Task { await syncParticipantStateIfNeeded() }
        }
        .accessibilityIdentifier("sharedEventDetail")
    }

    private var prepEvent: Event? {
        personalEvents.first { $0.sharedEventID == sharedEvent.id }
    }

    private var invitees: [Participant] {
        sharedEvent.participants
            .filter { $0.role == GroupPlanRole.invitee.rawValue }
            .sorted { $0.joinedAt < $1.joinedAt }
    }

    private var sortedCheckpoints: [SharedCheckpoint] {
        sharedEvent.checkpoints.sorted {
            if $0.position == $1.position {
                $0.startTime < $1.startTime
            } else {
                $0.position < $1.position
            }
        }
    }

    private var sharedPrepConfiguration: SharedPrepConfiguration {
        SharedPrepConfiguration(
            sharedEventID: sharedEvent.id,
            eventName: "\(sharedEvent.name) prep",
            arrivalTime: sharedEvent.arrivalTime,
            location: sharedEvent.location,
            latitude: sharedEvent.latitude,
            longitude: sharedEvent.longitude
        )
    }

    private func syncParticipantStateIfNeeded() async {
        guard prepEvent != nil else { return }
        do {
            try await participantStatusSyncService.syncParticipantState(
                for: sharedEvent.id,
                in: modelContext
            )
        } catch {
            // Shared detail should remain readable when participant sync is unavailable.
        }
    }
}

private struct ParticipantStatusRow: View {
    let participant: Participant

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(participant.displayName)
                    .font(.headline)
                Text(statusLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if shouldShowETA, let eta = participant.etaArrivalTime {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(eta, style: .time)
                        .font(.title3.weight(.semibold))
                    Text("ETA")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("sharedEventDetail.inviteeETA")
            }
        }
        .accessibilityIdentifier("sharedEventDetail.participant.\(participant.id.uuidString)")
    }

    private var shouldShowETA: Bool {
        participant.sharingTier == GroupPlanSharingTier.eta.rawValue
    }

    private var statusLabel: String {
        switch GroupPlanParticipantStatus(rawValue: participant.status) {
        case .notStarted: "Not started"
        case .onTrack: "On track"
        case .behind: "Behind"
        case .arrived: "Arrived"
        case nil: participant.status
        }
    }
}

typealias SharedEventDetailHostView = SharedEventDetailView
