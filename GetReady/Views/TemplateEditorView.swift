import SwiftData
import SwiftUI

struct TemplateEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var vm = TemplateEditorViewModel()
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            TemplateForm(
                name: $vm.name,
                bufferMinutes: $vm.bufferMinutes,
                tasks: $vm.tasks
            )
            .navigationTitle("Custom Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(vm.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.tasks.isEmpty)
                }
            }
            .alert("Template not saved", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func save() {
        do {
            try vm.save(in: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct SaveEventTemplateView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var vm: SaveEventTemplateViewModel
    @State private var errorMessage: String?

    init(event: Event) {
        _vm = State(initialValue: SaveEventTemplateViewModel(event: event))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Template name") {
                    TextField("Template name", text: $vm.name)
                }

                Section("Tasks") {
                    ForEach(vmPreviewTasks) { task in
                        HStack {
                            Text(task.name)
                            Spacer()
                            Text("\(task.defaultDurationMinutes) min")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Save Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(vm.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Template not saved", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var vmPreviewTasks: [TaskDefinition] {
        vm.previewTasks
    }

    private func save() {
        do {
            try vm.save(in: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct TemplateForm: View {
    @Binding var name: String
    @Binding var bufferMinutes: Int
    @Binding var tasks: [TaskDefinition]

    var body: some View {
        Form {
            Section("Name") {
                TextField("e.g. Work Morning", text: $name)
                    .accessibilityIdentifier("templateEditor.nameField")
            }

            Section {
                Stepper(
                    "\(bufferMinutes) min buffer",
                    value: $bufferMinutes,
                    in: 0...60,
                    step: 5
                )
            } header: {
                Text("Default buffer")
            }

            Section {
                ForEach($tasks) { $task in
                    HStack {
                        TextField("Task", text: $task.name)
                        Stepper(
                            "\(task.defaultDurationMinutes) min",
                            value: $task.defaultDurationMinutes,
                            in: 1...240,
                            step: 5
                        )
                        .fixedSize()
                    }
                }
                .onDelete { tasks.remove(atOffsets: $0) }
                .onMove { tasks.move(fromOffsets: $0, toOffset: $1) }

                Button {
                    tasks.append(TaskDefinition(name: "New task", defaultDurationMinutes: 10))
                } label: {
                    Label("Add task", systemImage: "plus")
                }
                .accessibilityIdentifier("templateEditor.addTaskButton")
            } header: {
                Text("Tasks")
            }
        }
        .environment(\.editMode, .constant(.active))
    }
}
