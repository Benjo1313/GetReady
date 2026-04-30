import SwiftUI
import SwiftData

struct HomeView: View {
    @Query(sort: \Event.arrivalTime) private var events: [Event]
    @State private var showingCreateEvent = false
    @State private var showingSettings = false
    @Environment(\.modelContext) private var context
    @Environment(\.alarmService) private var alarmService
    @Environment(\.liveActivityManager) private var liveActivityManager
    @Environment(\.taskExpirationScheduler) private var taskExpirationScheduler

    var body: some View {
        NavigationStack {
            List(events) { event in
                NavigationLink(destination: ActiveEventView(event: event)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.name)
                            .font(.headline)
                        Text(event.arrivalTime, style: .relative)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
                .accessibilityIdentifier("home.event.\(event.id.uuidString)")
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        Task { await deleteEvent(event) }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
            .animation(.easeInOut(duration: 0.3), value: events.count)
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
                        showingCreateEvent = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("home.addButton")
                }
            }
            .overlay {
                if events.isEmpty {
                    ContentUnavailableView(
                        "No Events",
                        systemImage: "clock",
                        description: Text("Tap + to create your first event.")
                    )
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: events.isEmpty)
            .sheet(isPresented: $showingCreateEvent) {
                CreateEventView()
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
    }

    private func deleteEvent(_ event: Event) async {
        await alarmService.cancelAllAlarms(forEventId: event.id, checkpointCount: event.checkpoints.count)
        await taskExpirationScheduler.cancelAllAlerts(forEventId: event.id, checkpointCount: event.checkpoints.count)
        if event.hasStarted {
            await liveActivityManager.end()
        }
        context.delete(event)
    }
}
