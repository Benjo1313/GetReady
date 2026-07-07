import SwiftUI
import SwiftData
import UIKit

struct HomeView: View {
    @Query(sort: \Event.arrivalTime) private var events: [Event]
    @Query(sort: \SharedEvent.arrivalTime) private var sharedEvents: [SharedEvent]
    @Query(sort: \Template.name) private var personalTemplates: [Template]
    @State private var showingCreateEvent = false
    @State private var showingCreateSharedEvent = false
    @State private var showingCreateOptions = false
    @State private var showingTemplateEditor = false
    @State private var showingSettings = false
    @State private var quickStartTemplate: Template?
    @Environment(\.modelContext) private var context
    @Environment(\.alarmService) private var alarmService
    @Environment(\.liveActivityManager) private var liveActivityManager
    @Environment(\.taskExpirationScheduler) private var taskExpirationScheduler
    @Environment(\.sharedEventSyncService) private var sharedEventSyncService
    @Environment(\.participantStatusSyncService) private var participantStatusSyncService
    @Environment(\.sharedEventRealtimeClient) private var sharedEventRealtimeClient
    @Environment(\.groupPlanPushRegistrationService) private var groupPlanPushRegistrationService
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                templatesSection

                if homeItems.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "No Events",
                            systemImage: "clock",
                            description: Text("Tap + to create your first event.")
                        )
                    }
                } else {
                    Section("Events") {
                        ForEach(homeItems) { item in
                            switch item {
                            case .personal(let event):
                                NavigationLink(destination: ActiveEventView(event: event)) {
                                    HomeEventRow(
                                        title: event.name,
                                        arrivalTime: event.arrivalTime,
                                        badge: "Personal"
                                    )
                                }
                                .accessibilityIdentifier("home.event.\(event.id.uuidString)")
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        Task { await deleteEvent(event) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            case .shared(let sharedEvent):
                                NavigationLink(destination: SharedEventDetailView(sharedEvent: sharedEvent)) {
                                    HomeEventRow(
                                        title: sharedEvent.name,
                                        arrivalTime: sharedEvent.arrivalTime,
                                        badge: "Shared"
                                    )
                                }
                                .accessibilityIdentifier("home.sharedEvent.\(sharedEvent.id.uuidString)")
                            }
                        }
                    }
                }
            }
            .animation(.easeInOut(duration: 0.3), value: homeItems.count)
            .accessibilityIdentifier("home.eventsList")
            .navigationTitle("GetReady")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityIdentifier("home.settingsButton")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        if AppFeatureFlags.groupPlansEnabled {
                            showingCreateOptions = true
                        } else {
                            showingCreateEvent = true
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("home.addButton")
                }
            }
            .confirmationDialog("New Event", isPresented: $showingCreateOptions, titleVisibility: .visible) {
                Button("Personal Event") {
                    showingCreateEvent = true
                }
                if AppFeatureFlags.groupPlansEnabled {
                    Button("Shared Event") {
                        showingCreateSharedEvent = true
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(isPresented: $showingCreateEvent) {
                CreateEventView()
            }
            .sheet(isPresented: $showingCreateSharedEvent) {
                if AppFeatureFlags.groupPlansEnabled {
                    CreateSharedEventView()
                }
            }
            .sheet(isPresented: $showingTemplateEditor) {
                TemplateEditorView()
            }
            .sheet(item: $quickStartTemplate) { template in
                CreateEventView(customTemplate: template)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .refreshable {
                await refreshGroupPlanState()
            }
            .task {
                await refreshGroupPlanState()
            }
            .task(id: sharedEventSubscriptionIDs) {
                await monitorRealtimeSubscriptions(for: sharedEventSubscriptionIDs)
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }
                guard AppFeatureFlags.groupPlansEnabled else { return }
                GroupPlanPushBridge.requestRemoteNotificationsRegistration()
                Task<Void, Never> { await refreshGroupPlanState() }
            }
            .onReceive(
                Timer.publish(every: 60, on: .main, in: .common).autoconnect()
            ) { _ in
                Task<Void, Never> { await syncLocalParticipantStates() }
            }
            .onReceive(NotificationCenter.default.publisher(for: GroupPlanPushBridge.deviceTokenDidUpdate)) { notification in
                guard let deviceToken = notification.userInfo?["deviceToken"] as? Data else { return }
                Task<Void, Never> { try? await groupPlanPushRegistrationService.registerDeviceToken(deviceToken) }
            }
            .onReceive(NotificationCenter.default.publisher(for: GroupPlanPushBridge.remoteNotificationDidArrive)) { _ in
                Task<Void, Never> { await refreshGroupPlanState() }
            }
        }
    }

    @ViewBuilder
    private var templatesSection: some View {
        Section(personalTemplates.isEmpty ? "Templates" : "Quick Start") {
            ForEach(personalTemplates) { template in
                Button {
                    quickStartTemplate = template
                } label: {
                    HomeTemplateRow(template: template)
                }
                .accessibilityIdentifier("home.template.\(template.id.uuidString)")
            }

            Button {
                showingTemplateEditor = true
            } label: {
                Label("Create Custom Template", systemImage: "square.and.pencil")
            }
            .accessibilityIdentifier("home.createCustomTemplateButton")
        }
    }

    private var homeItems: [HomeItem] {
        let personalItems = events
            .filter { AppFeatureFlags.groupPlansEnabled || $0.sharedEventID == nil }
            .map(HomeItem.personal)
        let groupItems = AppFeatureFlags.groupPlansEnabled ? sharedEvents.map(HomeItem.shared) : []

        return (personalItems + groupItems)
            .sorted { $0.arrivalTime < $1.arrivalTime }
    }

    private var sharedEventSubscriptionIDs: [UUID] {
        guard AppFeatureFlags.groupPlansEnabled else { return [] }
        return sharedEvents.map(\.id).sorted { $0.uuidString < $1.uuidString }
    }

    private func deleteEvent(_ event: Event) async {
        await alarmService.cancelAllAlarms(forEventId: event.id, checkpointCount: event.checkpoints.count)
        await taskExpirationScheduler.cancelAllAlerts(forEventId: event.id, checkpointCount: event.checkpoints.count)
        if event.hasStarted {
            await liveActivityManager.end()
        }
        context.delete(event)
    }

    private func refreshGroupPlanState() async {
        guard AppFeatureFlags.groupPlansEnabled else { return }
        GroupPlanPushBridge.requestRemoteNotificationsRegistration()
        await syncLocalParticipantStates()
        await syncSharedEvents()
    }

    private func syncLocalParticipantStates() async {
        guard AppFeatureFlags.groupPlansEnabled else { return }
        do {
            try await participantStatusSyncService.syncLocalParticipantStates(in: context)
        } catch {
            // Local participant sync is best-effort.
        }
    }

    private func syncSharedEvents() async {
        guard AppFeatureFlags.groupPlansEnabled else { return }
        do {
            try await sharedEventSyncService.syncVisibleSharedEvents(in: context)
        } catch {
            // Missing Supabase configuration or offline sync should not block local schedules.
        }
    }

    private func monitorRealtimeSubscriptions(for sharedEventIDs: [UUID]) async {
        guard AppFeatureFlags.groupPlansEnabled else { return }
        guard !sharedEventIDs.isEmpty else { return }

        var subscriptions: [any GroupPlanRealtimeSubscription] = []

        do {
            for sharedEventID in sharedEventIDs {
                let subscription = try await sharedEventRealtimeClient.subscribeToSharedEvent(id: sharedEventID) { _ in
                    Task<Void, Never> { @MainActor in
                        await syncSharedEvents()
                    }
                }
                subscriptions.append(subscription)
            }

            while !Task.isCancelled {
                try await Task.sleep(for: .seconds(3_600))
            }
        } catch {
            // Realtime is optional in the POC.
        }

        for subscription in subscriptions {
            await subscription.cancel()
        }
    }
}

private enum HomeItem: Identifiable {
    case personal(Event)
    case shared(SharedEvent)

    var id: String {
        switch self {
        case .personal(let event):
            "personal-\(event.id.uuidString)"
        case .shared(let sharedEvent):
            "shared-\(sharedEvent.id.uuidString)"
        }
    }

    var arrivalTime: Date {
        switch self {
        case .personal(let event):
            event.arrivalTime
        case .shared(let sharedEvent):
            sharedEvent.arrivalTime
        }
    }
}

private struct HomeEventRow: View {
    let title: String
    let arrivalTime: Date
    let badge: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(arrivalTime, style: .relative)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(badge)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.secondary.opacity(0.12), in: Capsule())
        }
        .padding(.vertical, 2)
    }
}

private struct HomeTemplateRow: View {
    let template: Template

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.clockwise.circle")
                .foregroundStyle(.blue)
                .font(.title3)

            VStack(alignment: .leading, spacing: 4) {
                Text(template.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                HStack(spacing: 6) {
                    Text("\(template.taskDefinitions.count) tasks")
                    Text("·")
                    Text("~\(template.taskDefinitions.map(\.defaultDurationMinutes).reduce(0, +)) min")
                    if template.bufferMinutes > 0 {
                        Text("·")
                        Text("\(template.bufferMinutes) min buffer")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.vertical, 4)
    }
}
