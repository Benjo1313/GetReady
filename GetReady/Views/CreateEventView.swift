import SwiftUI
import SwiftData
import UIKit
import CoreLocation

struct CreateEventView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.alarmService) private var alarmService
    @Environment(\.aiService) private var aiService
    @Environment(\.travelService) private var travelService
    @Environment(\.dismiss) private var dismiss

    @State private var vm = CreateEventViewModel()
    @State private var questionnaireVM = QuestionnaireViewModel()
    @State private var isCreating = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                switch vm.currentStep {
                case .templatePicker:
                    TemplatePickerStep(vm: vm)
                case .details:
                    DetailsStep(vm: vm)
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
        do {
            let aiTasks = try await questionnaireVM.buildTasks(aiService: aiService, template: template)
            let coordinate: CLLocationCoordinate2D? = {
                guard let lat = vm.destinationLatitude, let lon = vm.destinationLongitude else { return nil }
                return CLLocationCoordinate2D(latitude: lat, longitude: lon)
            }()
            let updatedTasks = await vm.applyTravelETA(
                tasks: aiTasks,
                answers: questionnaireVM.answers,
                travelService: travelService,
                coordinate: coordinate
            )
            withAnimation(.easeInOut(duration: 0.3)) {
                vm.tasks = updatedTasks
                vm.currentStep = .taskReview
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createEvent() async {
        isCreating = true
        defer { isCreating = false }
        do {
            try await vm.createEvent(in: modelContext, alarmService: alarmService)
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
                        vm.eventName = ""
                        vm.tasks = []
                        vm.selectedTemplate = nil
                        vm.currentStep = .details
                    }
                } label: {
                    Label("Start from scratch", systemImage: "plus.circle")
                }
            }
        }
    }
}

// MARK: - Details Step

private struct DetailsStep: View {
    @Bindable var vm: CreateEventViewModel

    var body: some View {
        Form {
            Section("Event name") {
                TextField("e.g. Saturday night out", text: $vm.eventName)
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
                TextField("Address or place name (optional)", text: $vm.destination)
                    .autocorrectionDisabled()
                    .textContentType(.fullStreetAddress)
            } header: {
                Text("Where are you going?")
            } footer: {
                Text("Used to calculate real travel time.")
                    .font(.caption)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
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
        }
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
        }
    }

    private var totalMinutes: Int {
        vm.tasks.map(\.defaultDurationMinutes).reduce(0, +)
    }
}
