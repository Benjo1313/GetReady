import SwiftUI
import SwiftData
import UIKit
import CoreLocation
import MapKit

struct CreateEventView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.alarmService) private var alarmService
    @Environment(\.travelService) private var travelService
    @Environment(\.taskExpirationScheduler) private var taskExpirationScheduler
    @Environment(\.taskExpirationSettingsStore) private var taskExpirationSettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var vm: CreateEventViewModel
    @State private var questionnaireVM = QuestionnaireViewModel()
    @State private var locationSearchVM: LocationSearchViewModel
    @State private var isCreating = false
    @State private var errorMessage: String?

    init(
        sharedPrep: SharedPrepConfiguration? = nil,
        customTemplate: Template? = nil,
        builtInTemplate: BuiltInTemplates.Entry? = nil
    ) {
        _vm = State(initialValue: CreateEventViewModel(
            sharedPrep: sharedPrep,
            customTemplate: customTemplate,
            builtInTemplate: builtInTemplate
        ))
        let locationSearchVM = LocationSearchViewModel()
        let initialLocation = sharedPrep?.location ?? customTemplate?.defaultLocation
        let initialLatitude = sharedPrep?.latitude ?? customTemplate?.defaultLatitude
        let initialLongitude = sharedPrep?.longitude ?? customTemplate?.defaultLongitude

        if let initialLocation {
            locationSearchVM.queryFragment = initialLocation
            locationSearchVM.selectedAddress = initialLocation
            if let latitude = initialLatitude, let longitude = initialLongitude {
                locationSearchVM.selectedCoordinate = CLLocationCoordinate2D(
                    latitude: latitude,
                    longitude: longitude
                )
            }
        }
        _locationSearchVM = State(initialValue: locationSearchVM)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GetReadyScreenBackground()

                Group {
                    switch vm.currentStep {
                    case .templatePicker:
                        TemplatePickerStep(vm: vm)
                    case .details:
                        DetailsStep(
                            vm: vm,
                            locationSearchVM: locationSearchVM,
                            travelService: travelService,
                            isAdvancing: isCreating
                        ) {
                            await advanceFromDetails()
                        }
                    case .questionnaire:
                        QuestionnaireStep(vm: questionnaireVM, isLoading: isCreating) {
                            await buildAndAdvance()
                        }
                    case .taskReview:
                        TaskReviewStep(vm: vm, isCreating: isCreating) {
                            await createEvent()
                        }
                    }
                }
            }
            .foregroundStyle(GetReadyTheme.textPrimary)
            .tint(GetReadyTheme.berry)
            .onChange(of: vm.currentStep) { oldStep, newStep in
                guard oldStep != .questionnaire, newStep == .questionnaire else { return }
                guard let template = vm.selectedTemplate else { return }
                questionnaireVM.loadQuestions(for: template)
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if vm.currentStep != .templatePicker {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Back") {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                vm.currentStep = previousStep
                            }
                        }
                    }
                }
            }
            .alert("Something went wrong", isPresented: .init(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .alert("Travel time estimate", isPresented: .init(
                get: { vm.travelWarning != nil },
                set: { if !$0 { vm.travelWarning = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(vm.travelWarning ?? "")
            }
        }
    }

    private var navigationTitle: String {
        switch vm.currentStep {
        case .templatePicker: "New Event"
        case .details: "Details"
        case .questionnaire: "Personalise"
        case .taskReview: "Review Tasks"
        }
    }

    private var previousStep: CreateEventViewModel.Step {
        switch vm.currentStep {
        case .templatePicker: .templatePicker
        case .details: .templatePicker
        case .questionnaire: .details
        case .taskReview: vm.selectedTemplate != nil ? .questionnaire : .details
        }
    }

    private func advanceFromDetails() async {
        vm.destination = locationSearchVM.selectedAddress ?? locationSearchVM.queryFragment
        vm.destinationLatitude = locationSearchVM.selectedCoordinate?.latitude
        vm.destinationLongitude = locationSearchVM.selectedCoordinate?.longitude

        let next = vm.nextStepAfterDetails
        if next == .taskReview, locationSearchVM.selectedCoordinate != nil {
            isCreating = true
            await vm.applyPreviewTravelForDirectReview(
                travelService: travelService,
                coordinate: locationSearchVM.selectedCoordinate
            )
            isCreating = false
        }

        withAnimation(.easeInOut(duration: 0.3)) {
            vm.currentStep = next
        }
    }

    private func buildAndAdvance() async {
        isCreating = true
        defer { isCreating = false }
        guard let template = vm.selectedTemplate else { return }
        let baseTasks = questionnaireVM.buildTasks(template: template)
        let updatedTasks = await vm.applyTravelETA(
            tasks: baseTasks,
            answers: questionnaireVM.answers,
            travelService: travelService,
            coordinate: locationSearchVM.selectedCoordinate
        )
        withAnimation(.easeInOut(duration: 0.3)) {
            vm.tasks = updatedTasks
            vm.currentStep = .taskReview
        }
    }

    private func createEvent() async {
        isCreating = true
        defer { isCreating = false }
        do {
            try await vm.createEvent(
                in: modelContext,
                alarmService: alarmService,
                expirationScheduler: taskExpirationScheduler,
                expirationSettings: taskExpirationSettingsStore.snapshot
            )
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Template Picker Step

private struct TemplatePickerStep: View {
    @Bindable var vm: CreateEventViewModel
    @Query(sort: \Template.name) private var personalTemplates: [Template]
    @State private var showingTemplateEditor = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                GetReadyProgressHeader(step: 1, total: 4)
                    .frame(maxWidth: .infinity)

                Text("Choose your starting point")
                    .font(.largeTitle.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !personalTemplates.isEmpty {
                    GetReadySectionHeader(title: "My templates")
                    VStack(spacing: GetReadyTheme.Spacing.sm) {
                        ForEach(personalTemplates) { template in
                            Button {
                                withAnimation(.easeInOut(duration: 0.3)) {
                                    vm.selectCustomTemplate(template)
                                }
                            } label: {
                                PersonalTemplateSelectionRow(template: template)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: GetReadyTheme.Spacing.md),
                        GridItem(.flexible(), spacing: GetReadyTheme.Spacing.md),
                    ],
                    spacing: GetReadyTheme.Spacing.md
                ) {
                    ForEach(BuiltInTemplates.all) { entry in
                        Button {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                vm.selectTemplate(entry)
                            }
                        } label: {
                            TemplateSelectionCard(entry: entry)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("createEvent.template.\(entry.name)")
                    }
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        if vm.sharedEventID == nil {
                            vm.eventName = ""
                        }
                        vm.tasks = []
                        vm.selectedTemplate = nil
                        vm.currentStep = .details
                    }
                } label: {
                    Label("Start from scratch", systemImage: "plus.circle")
                }
                .buttonStyle(GetReadyOutlineButtonStyle())
                .accessibilityIdentifier("createEvent.startFromScratchButton")

                Button {
                    showingTemplateEditor = true
                } label: {
                    Label("Create Custom Template", systemImage: "square.and.pencil")
                }
                .font(.headline)
                .foregroundStyle(GetReadyTheme.berry)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("createEvent.createCustomTemplateButton")
            }
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .padding(.bottom, GetReadyTheme.Spacing.xxl)
        }
        .sheet(isPresented: $showingTemplateEditor) {
            TemplateEditorView()
        }
    }
}

// MARK: - Details Step

private struct DetailsStep: View {
    @Bindable var vm: CreateEventViewModel
    @Bindable var locationSearchVM: LocationSearchViewModel
    let travelService: TravelService
    let isAdvancing: Bool
    let onContinue: () async -> Void
    @FocusState private var locationFieldFocused: Bool

    private var travelPreviewTaskID: String {
        guard let coordinate = locationSearchVM.selectedCoordinate else { return "none" }
        let roundedDeadline = Int(vm.schedulingDeadline.timeIntervalSince1970 / 60)
        return "\(coordinate.latitude),\(coordinate.longitude)-\(roundedDeadline)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                GetReadyProgressHeader(step: 2, total: 4)
                    .frame(maxWidth: .infinity)

                Text("Plan your arrival")
                    .font(.largeTitle.bold())

                GetReadyCard {
                    LabeledContent {
                        TextField("Saturday night out", text: $vm.eventName)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("createEvent.eventNameField")
                    } label: {
                        Label("Event name", systemImage: "calendar")
                            .foregroundStyle(GetReadyTheme.textSecondary)
                    }
                }

                GetReadyCard {
                    VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
                        DatePicker(
                            "Arrive by",
                            selection: $vm.arrivalTime,
                            in: Date.now...,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .font(.headline)

                        HStack(spacing: GetReadyTheme.Spacing.sm) {
                            ForEach([-15, -5, 5, 15], id: \.self) { delta in
                                Button {
                                    vm.nudgeArrivalTime(byMinutes: delta)
                                    UISelectionFeedbackGenerator().selectionChanged()
                                } label: {
                                    Text(delta > 0 ? "+\(delta)m" : "\(delta)m")
                                        .font(.caption.weight(.bold))
                                        .monospacedDigit()
                                        .frame(maxWidth: .infinity, minHeight: 32)
                                        .background(GetReadyTheme.background, in: Capsule())
                                        .overlay {
                                            Capsule().stroke(GetReadyTheme.border, lineWidth: 1)
                                        }
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(GetReadyTheme.textPrimary)
                                .disabled(delta < 0 && vm.arrivalTime.addingTimeInterval(Double(delta * 60)) <= Date.now)
                            }
                        }
                    }
                }

                GetReadyCard {
                    VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.sm) {
                        Stepper(
                            "Finish \(vm.bufferMinutes) min early",
                            value: $vm.bufferMinutes,
                            in: 0...60,
                            step: 5
                        )
                        .font(.headline)
                        Text("This cushion is applied before your arrival deadline.")
                            .font(.caption)
                            .foregroundStyle(GetReadyTheme.textSecondary)
                    }
                }

                GetReadyCard {
                    VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
                        Label("Destination", systemImage: "mappin.and.ellipse")
                            .font(.headline)
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(GetReadyTheme.textSecondary)
                            TextField("Search for a place", text: $locationSearchVM.queryFragment)
                                .autocorrectionDisabled()
                                .textContentType(.fullStreetAddress)
                                .focused($locationFieldFocused)
                                .onChange(of: locationFieldFocused) { _, focused in
                                    if focused {
                                        locationSearchVM.requestLocationPermissionIfNeeded()
                                    }
                                }
                            if locationSearchVM.selectedCoordinate != nil {
                                Button {
                                    locationSearchVM.clearSelection()
                                    vm.travelPreview = nil
                                    vm.selectedTransitItinerary = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(GetReadyTheme.textSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(GetReadyTheme.Spacing.md)
                        .background(GetReadyTheme.background, in: RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small))

                        if !locationSearchVM.results.isEmpty && locationSearchVM.selectedCoordinate == nil {
                            VStack(spacing: 0) {
                                ForEach(locationSearchVM.results) { suggestion in
                                    Button {
                                        Task {
                                            await locationSearchVM.selectResult(
                                                title: suggestion.title,
                                                subtitle: suggestion.subtitle
                                            )
                                        }
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(suggestion.title)
                                                    .foregroundStyle(GetReadyTheme.textPrimary)
                                                if !suggestion.subtitle.isEmpty {
                                                    Text(suggestion.subtitle)
                                                        .font(.caption)
                                                        .foregroundStyle(GetReadyTheme.textSecondary)
                                                }
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .foregroundStyle(GetReadyTheme.textSecondary)
                                        }
                                        .padding(.vertical, GetReadyTheme.Spacing.sm)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if locationSearchVM.isResolving {
                            HStack {
                                ProgressView()
                                Text("Resolving location…")
                                    .font(.caption)
                                    .foregroundStyle(GetReadyTheme.textSecondary)
                            }
                        }

                        if let coordinate = locationSearchVM.selectedCoordinate {
                            Map(initialPosition: .region(MKCoordinateRegion(
                                center: coordinate,
                                latitudinalMeters: 1000,
                                longitudinalMeters: 1000
                            ))) {
                                Marker("", coordinate: coordinate)
                                    .tint(GetReadyTheme.berry)
                            }
                            .frame(height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small))
                            .allowsHitTesting(false)
                            .id("\(coordinate.latitude),\(coordinate.longitude)")
                        }

                        if let address = locationSearchVM.selectedAddress {
                            Label(address, systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(GetReadyTheme.mintDeep)
                        } else {
                            Text("Optional · shows traffic-adjusted driving & scheduled transit (CTA, MTA & more)")
                                .font(.caption)
                                .foregroundStyle(GetReadyTheme.textSecondary)
                        }

                        if locationSearchVM.selectedCoordinate != nil {
                            travelPreviewSection
                        }
                    }
                }
            }
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .padding(.bottom, 96)
        }
        .task(id: travelPreviewTaskID) {
            await vm.loadTravelPreview(
                travelService: travelService,
                coordinate: locationSearchVM.selectedCoordinate
            )
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await onContinue() }
            } label: {
                Group {
                    if isAdvancing {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Text("Continue")
                    }
                }
            }
            .buttonStyle(GetReadyPrimaryButtonStyle())
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .padding(.vertical, GetReadyTheme.Spacing.sm)
            .background(.ultraThinMaterial)
            .disabled(isAdvancing || vm.eventName.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier("createEvent.detailsNextButton")
        }
    }

    @ViewBuilder
    private var travelPreviewSection: some View {
        let targetTime = vm.schedulingDeadline.formatted(date: .omitted, time: .shortened)

        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.sm) {
            Divider().overlay(GetReadyTheme.border)

            if vm.isLoadingTravelPreview {
                HStack(spacing: GetReadyTheme.Spacing.sm) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Checking traffic & transit for \(targetTime)…")
                        .font(.caption)
                        .foregroundStyle(GetReadyTheme.textSecondary)
                }
            } else if let preview = vm.travelPreview, !preview.isEmpty {
                Text("Travel options for \(targetTime)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GetReadyTheme.textSecondary)

                if let drive = preview.drivingEstimate {
                    HStack(spacing: GetReadyTheme.Spacing.sm) {
                        Image(systemName: "car.fill")
                            .foregroundStyle(GetReadyTheme.cobalt)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Drive · ~\(drive.durationMinutes) min")
                                .font(.subheadline.weight(.semibold))
                            Text(drive.sourceLabel)
                                .font(.caption2)
                                .foregroundStyle(GetReadyTheme.textSecondary)
                        }
                        Spacer()
                        if let departure = drive.expectedDepartureDate {
                            Text("Leave \(departure.formatted(date: .omitted, time: .shortened))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(GetReadyTheme.textSecondary)
                                .monospacedDigit()
                        }
                    }
                    .padding(GetReadyTheme.Spacing.md)
                    .background(GetReadyTheme.background, in: RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small))
                }

                if let transit = preview.transitEstimate {
                    if !transit.transitItineraries.isEmpty {
                        Text("Scheduled buses & trains")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GetReadyTheme.textSecondary)
                            .padding(.top, 2)

                        VStack(spacing: GetReadyTheme.Spacing.xs) {
                            ForEach(transit.transitItineraries.prefix(3)) { itinerary in
                                TransitItineraryRow(
                                    itinerary: itinerary,
                                    isSelected: vm.selectedTransitItinerary?.id == itinerary.id
                                ) {
                                    vm.selectTransitItinerary(itinerary)
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                            }
                        }
                    } else {
                        HStack(spacing: GetReadyTheme.Spacing.sm) {
                            Image(systemName: "tram.fill")
                                .foregroundStyle(GetReadyTheme.berry)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Public transit · ~\(transit.durationMinutes) min")
                                    .font(.subheadline.weight(.semibold))
                                Text(transit.sourceLabel)
                                    .font(.caption2)
                                    .foregroundStyle(GetReadyTheme.textSecondary)
                            }
                            Spacer()
                            if let departure = transit.expectedDepartureDate {
                                Text("Leave \(departure.formatted(date: .omitted, time: .shortened))")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(GetReadyTheme.textSecondary)
                                    .monospacedDigit()
                            }
                        }
                        .padding(GetReadyTheme.Spacing.md)
                        .background(GetReadyTheme.background, in: RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small))
                    }
                }
            }
        }
    }
}

// MARK: - Task Review Step

private struct TaskReviewStep: View {
    @Bindable var vm: CreateEventViewModel
    let isCreating: Bool
    let onCreate: () async -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                GetReadyProgressHeader(step: 4, total: 4)
                    .frame(maxWidth: .infinity)

                GetReadyCard {
                    HStack(spacing: GetReadyTheme.Spacing.md) {
                        GetReadyIconTile(
                            systemName: "checkmark",
                            color: GetReadyTheme.mintDeep,
                            size: 54
                        )
                        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
                            Text("Ready in \(formattedTotal)")
                                .font(.title3.bold())
                            Text("Start at \(vm.estimatedStartTime.formatted(date: .omitted, time: .shortened))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(GetReadyTheme.berry)
                            Text(vm.bufferMinutes > 0 ? "Finish \(vm.bufferMinutes) min early" : "Finish at your arrival time")
                                .font(.caption)
                                .foregroundStyle(GetReadyTheme.textSecondary)
                        }
                    }
                }

                if let estimate = vm.travelEstimate {
                    travelEstimateCard(estimate)
                }

                VStack(spacing: GetReadyTheme.Spacing.sm) {
                    ForEach($vm.tasks) { $task in
                        let index = vm.tasks.firstIndex(where: { $0.id == task.id }) ?? 0
                        TaskReviewRow(
                            task: $task,
                            position: index + 1,
                            canMoveUp: index > 0,
                            canMoveDown: index < vm.tasks.count - 1,
                            moveUp: {
                                guard let currentIndex = vm.tasks.firstIndex(where: { $0.id == task.id }),
                                      currentIndex > 0 else { return }
                                vm.tasks.swapAt(currentIndex, currentIndex - 1)
                            },
                            moveDown: {
                                guard let currentIndex = vm.tasks.firstIndex(where: { $0.id == task.id }),
                                      currentIndex < vm.tasks.count - 1 else { return }
                                vm.tasks.swapAt(currentIndex, currentIndex + 1)
                            },
                            delete: {
                                vm.tasks.removeAll { $0.id == task.id }
                            }
                        )
                    }
                }

                Button {
                    vm.tasks.append(TaskDefinition(name: "New task", defaultDurationMinutes: 10))
                } label: {
                    Label("Add task", systemImage: "plus")
                }
                .buttonStyle(GetReadyOutlineButtonStyle())
                .accessibilityIdentifier("createEvent.addTaskButton")
            }
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .padding(.bottom, 96)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await onCreate() }
            } label: {
                Group {
                    if isCreating {
                        ProgressView()
                    } else {
                        Text("Create Event")
                    }
                }
            }
            .buttonStyle(GetReadyPrimaryButtonStyle())
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .padding(.vertical, GetReadyTheme.Spacing.sm)
            .background(.ultraThinMaterial)
            .disabled(isCreating || vm.tasks.isEmpty)
            .accessibilityIdentifier("createEvent.submitButton")
        }
    }

    @ViewBuilder
    private func travelEstimateCard(_ estimate: TravelEstimate) -> some View {
        GetReadyCard {
            VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
                HStack(spacing: GetReadyTheme.Spacing.sm) {
                    GetReadyIconTile(
                        systemName: estimate.mode == .transit ? "tram.fill" : (estimate.mode == .walking ? "figure.walk" : "car.fill"),
                        color: estimate.mode == .transit ? GetReadyTheme.berry : GetReadyTheme.cobalt,
                        size: 36
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(estimate.transitItineraries.isEmpty ? "Travel estimate" : "Choose your transit option")
                            .font(.headline)
                        Text(estimate.sourceLabel)
                            .font(.caption)
                            .foregroundStyle(GetReadyTheme.textSecondary)
                    }
                    Spacer()
                }

                if !estimate.transitItineraries.isEmpty {
                    VStack(spacing: GetReadyTheme.Spacing.xs) {
                        ForEach(estimate.transitItineraries) { itinerary in
                            TransitItineraryRow(
                                itinerary: itinerary,
                                isSelected: vm.selectedTransitItinerary?.id == itinerary.id
                            ) {
                                vm.selectTransitItinerary(itinerary)
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                        }
                    }
                } else {
                    HStack {
                        Text("Estimated duration: \(estimate.durationMinutes) min")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if let departure = estimate.expectedDepartureDate {
                            Text("Leave \(departure.formatted(date: .omitted, time: .shortened))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(GetReadyTheme.textSecondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    private var totalMinutes: Int {
        vm.tasks.totalDurationMinutes
    }

    private var formattedTotal: String {
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 { return "\(minutes) min" }
        if minutes == 0 { return "\(hours) hr" }
        return "\(hours) hr \(minutes) min"
    }
}

private struct TaskReviewRow: View {
    @Binding var task: TaskDefinition
    let position: Int
    let canMoveUp: Bool
    let canMoveDown: Bool
    let moveUp: () -> Void
    let moveDown: () -> Void
    let delete: () -> Void

    var body: some View {
        GetReadyCard(padding: GetReadyTheme.Spacing.md) {
            VStack(spacing: GetReadyTheme.Spacing.sm) {
                HStack(spacing: GetReadyTheme.Spacing.md) {
                    Menu {
                        Button("Move up", systemImage: "arrow.up", action: moveUp)
                            .disabled(!canMoveUp)
                        Button("Move down", systemImage: "arrow.down", action: moveDown)
                            .disabled(!canMoveDown)
                        Button("Delete", systemImage: "trash", role: .destructive, action: delete)
                    } label: {
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(GetReadyTheme.textSecondary)
                            .frame(width: 32, height: 36)
                    }

                    Text("\(position)")
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(positionColor, in: Circle())

                    TextField("Task name", text: $task.name)
                        .font(.headline)
                }

                HStack {
                    Text("\(task.defaultDurationMinutes) min")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GetReadyTheme.textSecondary)
                        .monospacedDigit()
                        .padding(.leading, 44)

                    Spacer()

                    Stepper(
                        "\(task.defaultDurationMinutes) min",
                        value: $task.defaultDurationMinutes,
                        in: 1...240,
                        step: 1
                    )
                    .labelsHidden()
                }
            }
        }
    }

    private var positionColor: Color {
        switch position % 5 {
        case 1: GetReadyTheme.coral
        case 2: GetReadyTheme.orange
        case 3: GetReadyTheme.mintDeep
        case 4: GetReadyTheme.cobalt
        default: GetReadyTheme.berry
        }
    }
}

private struct TemplateSelectionCard: View {
    let entry: BuiltInTemplates.Entry

    private var style: TemplateVisualStyle {
        TemplateVisualStyle.style(for: entry.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
            Image(systemName: style.iconName)
                .font(.system(size: 36, weight: .semibold))
            Spacer()
            Text(entry.name)
                .font(.headline)
                .lineLimit(2)
            Label("~\(entry.tasks.totalDurationMinutes) min", systemImage: "clock")
                .font(.caption.weight(.semibold))
                .opacity(0.85)
        }
        .foregroundStyle(style.palette.foregroundColor)
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
        .padding(GetReadyTheme.Spacing.lg)
        .background(style.palette.gradient)
        .clipShape(RoundedRectangle(cornerRadius: GetReadyTheme.Radius.medium, style: .continuous))
        .shadow(color: .black.opacity(0.1), radius: 10, y: 5)
    }
}

private struct PersonalTemplateSelectionRow: View {
    let template: Template

    var body: some View {
        GetReadyCard {
            HStack(spacing: GetReadyTheme.Spacing.md) {
                GetReadyIconTile(systemName: "sparkles", color: GetReadyTheme.berry)
                VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
                    Text(template.name)
                        .font(.headline)
                    Text("\(template.taskDefinitions.count) tasks · ~\(template.taskDefinitions.totalDurationMinutes) min")
                        .font(.caption)
                        .foregroundStyle(GetReadyTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(GetReadyTheme.textSecondary)
            }
        }
    }
}

private extension Array where Element == TaskDefinition {
    var totalDurationMinutes: Int {
        map(\.defaultDurationMinutes).reduce(0, +)
    }
}
