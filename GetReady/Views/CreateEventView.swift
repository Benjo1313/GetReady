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

    init(sharedPrep: SharedPrepConfiguration? = nil) {
        _vm = State(initialValue: CreateEventViewModel(sharedPrep: sharedPrep))
        let locationSearchVM = LocationSearchViewModel()
        if let sharedPrep, let location = sharedPrep.location {
            locationSearchVM.queryFragment = location
            locationSearchVM.selectedAddress = location
            if let latitude = sharedPrep.latitude, let longitude = sharedPrep.longitude {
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
            Group {
                switch vm.currentStep {
                case .templatePicker:
                    TemplatePickerStep(vm: vm)
                case .details:
                    DetailsStep(vm: vm, locationSearchVM: locationSearchVM)
                case .questionnaire:
                    QuestionnaireStep(vm: questionnaireVM, isLoading: isCreating) {
                        await buildAndAdvance()
                    }
                    .onAppear {
                        if let template = vm.selectedTemplate {
                            questionnaireVM.loadQuestions(for: template)
                        }
                    }
                case .taskReview:
                    TaskReviewStep(vm: vm, isCreating: isCreating) {
                        await createEvent()
                    }
                }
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

    var body: some View {
        List {
            Section("Choose a template") {
                ForEach(BuiltInTemplates.all) { entry in
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            vm.selectTemplate(entry)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("\(entry.tasks.count) tasks · ~\(entry.tasks.map(\.defaultDurationMinutes).reduce(0, +)) min")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            Section {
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
                .accessibilityIdentifier("createEvent.startFromScratchButton")
            }
        }
    }
}

// MARK: - Details Step

private struct DetailsStep: View {
    @Bindable var vm: CreateEventViewModel
    @Bindable var locationSearchVM: LocationSearchViewModel
    @FocusState private var locationFieldFocused: Bool

    var body: some View {
        Form {
            Section("Event name") {
                TextField("e.g. Saturday night out", text: $vm.eventName)
                    .accessibilityIdentifier("createEvent.eventNameField")
            }

            Section("Arrival / deadline time") {
                DatePicker(
                    "When do you need to be there?",
                    selection: $vm.arrivalTime,
                    in: Date.now...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.graphical)
            }

            Section {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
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
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !locationSearchVM.results.isEmpty && locationSearchVM.selectedCoordinate == nil {
                    ForEach(locationSearchVM.results) { suggestion in
                        Button {
                            Task {
                                await locationSearchVM.selectResult(
                                    title: suggestion.title,
                                    subtitle: suggestion.subtitle
                                )
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.title)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                if !suggestion.subtitle.isEmpty {
                                    Text(suggestion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                if locationSearchVM.isResolving {
                    HStack {
                        ProgressView()
                        Text("Resolving location...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let coordinate = locationSearchVM.selectedCoordinate {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: coordinate,
                        latitudinalMeters: 1000,
                        longitudinalMeters: 1000
                    ))) {
                        Marker("", coordinate: coordinate)
                    }
                    .frame(height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .allowsHitTesting(false)
                    .id("\(coordinate.latitude),\(coordinate.longitude)")
                }

                if let address = locationSearchVM.selectedAddress {
                    Text(address)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Where are you going?")
            } footer: {
                Text("Used to calculate real travel time.")
                    .font(.caption)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                syncLocationToVM()
                withAnimation(.easeInOut(duration: 0.3)) {
                    vm.currentStep = vm.nextStepAfterDetails
                }
            } label: {
                Text("Next")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding()
            .disabled(vm.eventName.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier("createEvent.detailsNextButton")
        }
    }

    private func syncLocationToVM() {
        vm.destination = locationSearchVM.selectedAddress ?? locationSearchVM.queryFragment
        vm.destinationLatitude = locationSearchVM.selectedCoordinate?.latitude
        vm.destinationLongitude = locationSearchVM.selectedCoordinate?.longitude
    }
}

// MARK: - Task Review Step

private struct TaskReviewStep: View {
    @Bindable var vm: CreateEventViewModel
    let isCreating: Bool
    let onCreate: () async -> Void

    var body: some View {
        List {
            Section {
                ForEach($vm.tasks) { $task in
                    HStack {
                        Text(task.name)
                        Spacer()
                        Stepper(
                            "\(task.defaultDurationMinutes) min",
                            value: $task.defaultDurationMinutes,
                            in: 1...240,
                            step: 5
                        )
                        .fixedSize()
                    }
                }
                .onDelete { vm.tasks.remove(atOffsets: $0) }
                .onMove { vm.tasks.move(fromOffsets: $0, toOffset: $1) }
            } header: {
                Text("Tasks · \(totalMinutes) min total")
            }

            Section {
                Button {
                    vm.tasks.append(TaskDefinition(name: "New task", defaultDurationMinutes: 10))
                } label: {
                    Label("Add task", systemImage: "plus")
                }
                .accessibilityIdentifier("createEvent.addTaskButton")
            }
        }
        .environment(\.editMode, .constant(.active))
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
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding()
            .disabled(isCreating || vm.tasks.isEmpty)
            .accessibilityIdentifier("createEvent.submitButton")
        }
    }

    private var totalMinutes: Int {
        vm.tasks.map(\.defaultDurationMinutes).reduce(0, +)
    }
}
