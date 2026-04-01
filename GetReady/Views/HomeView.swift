import SwiftUI
import SwiftData

struct HomeView: View {
    @Query(sort: \Event.arrivalTime) private var events: [Event]
    @State private var showingCreateEvent = false
    @Environment(\.modelContext) private var context
    @Environment(\.alarmService) private var alarmService
    @Environment(\.liveActivityManager) private var liveActivityManager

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
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        Task { await deleteEvent(event) }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
            .animation(.easeInOut(duration: 0.3), value: events.count)
            .navigationTitle("GetReady")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingCreateEvent = true
                    } label: {
                        Image(systemName: "plus")
                    }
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
        }
    }

    private func deleteEvent(_ event: Event) async {
        await alarmService.cancelAllAlarms(forEventId: event.id, checkpointCount: event.checkpoints.count)
        if event.hasStarted {
            await liveActivityManager.end()
        }
        context.delete(event)
    }
}
