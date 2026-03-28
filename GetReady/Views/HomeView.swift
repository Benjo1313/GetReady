import SwiftUI
import SwiftData

struct HomeView: View {
    @Query(sort: \Event.arrivalTime) private var events: [Event]
    @State private var showingCreateEvent = false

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
            }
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
                }
            }
            .sheet(isPresented: $showingCreateEvent) {
                CreateEventView()
            }
        }
    }
}
