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
    @State private var quickStartBuiltInTemplate: BuiltInTemplates.Entry?
    @State private var now: Date = Date()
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
            ZStack {
                GetReadyScreenBackground()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                        Text("Ready when you are")
                            .font(.title3)
                            .foregroundStyle(GetReadyTheme.textSecondary)

                        eventsSection
                        templatesSection
                    }
                    .padding(.horizontal, GetReadyTheme.Spacing.lg)
                    .padding(.bottom, 96)
                }
                .refreshable { await refreshGroupPlanState() }
                .accessibilityIdentifier("home.eventsList")
            }
            .animation(.easeInOut(duration: 0.3), value: homeItems.count)
            .navigationTitle("GetReady")
            .navigationBarTitleDisplayMode(.large)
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
            .sheet(item: $quickStartBuiltInTemplate) { template in
                CreateEventView(builtInTemplate: template)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .task {
                await refreshGroupPlanState()
            }
            .task(id: sharedEventSubscriptionIDs) {
                await monitorRealtimeSubscriptions(for: sharedEventSubscriptionIDs)
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }
                now = Date()
                guard AppFeatureFlags.groupPlansEnabled else { return }
                GroupPlanPushBridge.requestRemoteNotificationsRegistration()
                Task<Void, Never> { await refreshGroupPlanState() }
            }
            .onReceive(
                Timer.publish(every: 60, on: .main, in: .common).autoconnect()
            ) { tick in
                now = tick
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
        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
            GetReadySectionHeader(
                title: "Quick Start",
                subtitle: "Start with a routine you already know."
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GetReadyTheme.Spacing.md) {
                    ForEach(BuiltInTemplates.all) { template in
                        let style = TemplateVisualStyle.style(for: template.name)
                        Button {
                            quickStartBuiltInTemplate = template
                        } label: {
                            QuickStartTile(
                                name: template.name,
                                detail: "~\(template.tasks.map(\.defaultDurationMinutes).reduce(0, +)) min",
                                style: style
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !personalTemplates.isEmpty {
                VStack(spacing: GetReadyTheme.Spacing.sm) {
                    ForEach(personalTemplates) { template in
                        ZStack(alignment: .trailing) {
                            Button {
                                quickStartTemplate = template
                            } label: {
                                HomeTemplateRow(template: template)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("home.template.\(template.id.uuidString)")

                            Menu {
                                Button(role: .destructive) {
                                    context.delete(template)
                                    try? context.save()
                                } label: {
                                    Label("Delete template", systemImage: "trash")
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(GetReadyTheme.textSecondary)
                                    .frame(width: 44, height: 44)
                            }
                            .padding(.trailing, GetReadyTheme.Spacing.xs)
                        }
                    }
                }
            }

            Button {
                showingTemplateEditor = true
            } label: {
                Label("Create Custom Template", systemImage: "square.and.pencil")
            }
            .buttonStyle(GetReadyOutlineButtonStyle())
            .accessibilityIdentifier("home.createCustomTemplateButton")
        }
    }

    @ViewBuilder
    private var eventsSection: some View {
        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
            if homeItems.isEmpty {
                EmptyScheduleCard {
                    showingCreateEvent = true
                }
            } else {
                GetReadySectionHeader(
                    title: "Coming up",
                    subtitle: "Your next arrival plans, sorted by deadline."
                )

                ForEach(Array(homeItems.enumerated()), id: \.element.id) { index, item in
                    switch item {
                    case .personal(let event):
                        let isFeatured = index == 0
                        ZStack(alignment: .topTrailing) {
                            NavigationLink(destination: ActiveEventView(event: event)) {
                                HomeEventCard(
                                    title: event.name,
                                    arrivalTime: event.arrivalTime,
                                    now: now,
                                    badge: "PERSONAL",
                                    travelSubtitle: event.travelSummary ?? event.location,
                                    travelIcon: travelIcon(for: event),
                                    checkpoints: event.checkpoints,
                                    isFeatured: isFeatured,
                                    hasTrailingAction: true
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("home.event.\(event.id.uuidString)")

                            Menu {
                                Button(role: .destructive) {
                                    Task { await deleteEvent(event) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(isFeatured ? GetReadyTheme.ink : GetReadyTheme.textPrimary)
                                    .frame(width: 34, height: 34)
                                    .background(
                                        (isFeatured ? Color.white.opacity(0.32) : GetReadyTheme.border.opacity(0.35)),
                                        in: Circle()
                                    )
                                    .frame(width: 44, height: 44)
                            }
                            .padding(.top, 8)
                            .padding(.trailing, 8)
                            .accessibilityLabel("Event actions")
                        }
                    case .shared(let sharedEvent):
                        NavigationLink(destination: SharedEventDetailView(sharedEvent: sharedEvent)) {
                            HomeEventCard(
                                title: sharedEvent.name,
                                arrivalTime: sharedEvent.arrivalTime,
                                now: now,
                                badge: "SHARED",
                                travelSubtitle: sharedEvent.location,
                                travelIcon: "mappin.and.ellipse",
                                checkpoints: [],
                                isFeatured: index == 0,
                                hasTrailingAction: false
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.sharedEvent.\(sharedEvent.id.uuidString)")
                    }
                }
            }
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

    private func travelIcon(for event: Event) -> String {
        guard event.travelSummary != nil else { return "mappin.and.ellipse" }
        switch event.travelModeRaw {
        case "transit": return "tram.fill"
        case "walking": return "figure.walk"
        case "automobile": return "car.fill"
        default: return "mappin.and.ellipse"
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

private struct HomeEventCard: View {
    let title: String
    let arrivalTime: Date
    let now: Date
    let badge: String
    let travelSubtitle: String?
    let travelIcon: String
    let checkpoints: [Checkpoint]
    let isFeatured: Bool
    let hasTrailingAction: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.lg) {
            HStack(spacing: GetReadyTheme.Spacing.sm) {
                Text(badge)
                    .font(.caption.weight(.bold))
                    .tracking(1)
                    .padding(.horizontal, GetReadyTheme.Spacing.md)
                    .padding(.vertical, 6)
                    .background(GetReadyTheme.coral.opacity(0.18), in: Capsule())
                    .layoutPriority(1)

                Spacer(minLength: GetReadyTheme.Spacing.sm)

                if arrivalTime > now {
                    Text(arrivalTime, style: .relative)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else {
                    Text("Passed")
                        .font(.subheadline.weight(.semibold))
                        .opacity(0.75)
                }
            }
            // Reserve space so the overlaid ellipsis menu never covers the countdown text.
            .padding(.trailing, hasTrailingAction ? 40 : 0)

            VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.sm) {
                Text(title)
                    .font(isFeatured ? .title2.bold() : .title3.bold())
                    .lineLimit(2)

                Label {
                    Text(arrivalLabel)
                } icon: {
                    Image(systemName: "clock.fill")
                }
                .font(.subheadline.weight(.medium))

                if let travelSubtitle, !travelSubtitle.isEmpty {
                    Label(travelSubtitle, systemImage: travelIcon)
                        .font(.caption.weight(.medium))
                        .opacity(0.8)
                        .lineLimit(1)
                }
            }

            timelinePreview
        }
        .foregroundStyle(isFeatured ? GetReadyTheme.ink : GetReadyTheme.textPrimary)
        .padding(GetReadyTheme.Spacing.lg)
        .background(
            isFeatured
                ? AnyShapeStyle(GetReadyTheme.sunriseGradient)
                : AnyShapeStyle(GetReadyTheme.surfaceElevated)
        )
        .clipShape(RoundedRectangle(cornerRadius: GetReadyTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: GetReadyTheme.Radius.large, style: .continuous)
                .stroke(GetReadyTheme.border.opacity(isFeatured ? 0.25 : 0.7), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.07), radius: 16, y: 7)
    }

    private var arrivalLabel: String {
        let timeString = arrivalTime.formatted(date: .omitted, time: .shortened)
        let calendar = Calendar.current
        if calendar.isDateInToday(arrivalTime) {
            return "Arrive by \(timeString)"
        } else if calendar.isDateInTomorrow(arrivalTime) {
            return "Tomorrow · Arrive by \(timeString)"
        } else {
            let day = arrivalTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            return "\(day) · Arrive by \(timeString)"
        }
    }

    private var timelinePreview: some View {
        let visibleCheckpoints = checkpoints
            .sorted { $0.startTime < $1.startTime }
            .prefix(4)

        return HStack(spacing: 0) {
            ForEach(Array(visibleCheckpoints.enumerated()), id: \.element.id) { index, checkpoint in
                Circle()
                    .fill(checkpoint.isCompleted ? GetReadyTheme.mintDeep : GetReadyTheme.surfaceElevated)
                    .frame(width: 24, height: 24)
                    .overlay {
                        Image(systemName: checkpoint.isCompleted ? "checkmark" : "circle.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(checkpoint.isCompleted ? .white : GetReadyTheme.orange)
                    }

                if index < visibleCheckpoints.count - 1 {
                    Capsule()
                        .fill(checkpoint.isCompleted ? GetReadyTheme.mintDeep : GetReadyTheme.textPrimary.opacity(0.22))
                        .frame(maxWidth: .infinity, minHeight: 3, maxHeight: 3)
                }
            }

            if visibleCheckpoints.isEmpty {
                ForEach(0..<4, id: \.self) { index in
                    Circle()
                        .fill(index == 0 ? GetReadyTheme.orange : GetReadyTheme.surfaceElevated.opacity(0.82))
                        .frame(width: 20, height: 20)
                    if index < 3 {
                        Capsule()
                            .fill(GetReadyTheme.textPrimary.opacity(0.2))
                            .frame(maxWidth: .infinity, minHeight: 3, maxHeight: 3)
                    }
                }
            }

            Image(systemName: "mappin.circle.fill")
                .font(.title3)
                .foregroundStyle(GetReadyTheme.berry)
                .padding(.leading, GetReadyTheme.Spacing.sm)
        }
        .accessibilityHidden(true)
    }
}

private struct HomeTemplateRow: View {
    let template: Template

    var body: some View {
        GetReadyCard {
            HStack(spacing: GetReadyTheme.Spacing.md) {
                GetReadyIconTile(systemName: "arrow.clockwise", color: GetReadyTheme.berry)

                VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
                    Text(template.name)
                        .font(.headline)
                        .foregroundStyle(GetReadyTheme.textPrimary)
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
                    .foregroundStyle(GetReadyTheme.textSecondary)
                }

                Spacer()
            }
            .padding(.trailing, 32)
        }
    }
}

private struct QuickStartTile: View {
    let name: String
    let detail: String
    let style: TemplateVisualStyle

    var body: some View {
        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
            Image(systemName: style.iconName)
                .font(.system(size: 34, weight: .semibold))
            Spacer()
            VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
                Text(name)
                    .font(.headline)
                    .lineLimit(2)
                Text(detail)
                    .font(.caption.weight(.semibold))
                    .opacity(0.85)
            }
        }
        .foregroundStyle(style.palette.foregroundColor)
        .frame(width: 126, height: 136, alignment: .leading)
        .padding(GetReadyTheme.Spacing.lg)
        .background(style.palette.gradient)
        .clipShape(RoundedRectangle(cornerRadius: GetReadyTheme.Radius.medium, style: .continuous))
        .shadow(color: .black.opacity(0.1), radius: 10, y: 5)
    }
}

private struct EmptyScheduleCard: View {
    let createAction: () -> Void

    var body: some View {
        GetReadyCard {
            VStack(spacing: GetReadyTheme.Spacing.md) {
                GetReadyIconTile(systemName: "sunrise.fill", color: GetReadyTheme.orange, size: 56)
                Text("Nothing scheduled yet")
                    .font(.title3.bold())
                Text("Choose an arrival time and GetReady will build the plan backward for you.")
                    .font(.subheadline)
                    .foregroundStyle(GetReadyTheme.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Plan an event", action: createAction)
                    .buttonStyle(GetReadyPrimaryButtonStyle())
            }
        }
    }
}
