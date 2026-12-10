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
            ZStack {
                GetReadyScreenBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                        GetReadyCard {
                            VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.sm) {
                                Label("Template name", systemImage: "sparkles")
                                    .font(.headline)
                                TextField("Template name", text: $vm.name)
                                    .font(.title3.bold())
                                    .padding(GetReadyTheme.Spacing.md)
                                    .background(GetReadyTheme.background, in: RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small))
                            }
                        }

                        GetReadySectionHeader(
                            title: "Tasks",
                            subtitle: "This order becomes the default routine."
                        )

                        GetReadyCard {
                            VStack(spacing: 0) {
                                ForEach(Array(vmPreviewTasks.enumerated()), id: \.element.id) { index, task in
                                    HStack(spacing: GetReadyTheme.Spacing.md) {
                                        Text("\(index + 1)")
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                            .frame(width: 28, height: 28)
                                            .background(GetReadyTheme.berry, in: Circle())
                                        Text(task.name)
                                            .font(.headline)
                                        Spacer()
                                        Text("\(task.defaultDurationMinutes) min")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(GetReadyTheme.textSecondary)
                                    }
                                    .padding(.vertical, GetReadyTheme.Spacing.sm)
                                    if index < vmPreviewTasks.count - 1 {
                                        Divider().overlay(GetReadyTheme.border)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, GetReadyTheme.Spacing.lg)
                    .padding(.bottom, GetReadyTheme.Spacing.xxl)
                }
            }
            .foregroundStyle(GetReadyTheme.textPrimary)
            .tint(GetReadyTheme.berry)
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
        ZStack {
            GetReadyScreenBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                    GetReadyCard {
                        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
                            Label("Template details", systemImage: "sparkles")
                                .font(.headline)

                            TextField("e.g. Work Morning", text: $name)
                                .font(.title3.bold())
                                .padding(GetReadyTheme.Spacing.md)
                                .background(GetReadyTheme.background, in: RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small))
                                .accessibilityIdentifier("templateEditor.nameField")

                            Divider().overlay(GetReadyTheme.border)

                            Stepper(
                                "Finish \(bufferMinutes) min early",
                                value: $bufferMinutes,
                                in: 0...60,
                                step: 5
                            )
                            .font(.headline)
                        }
                    }

                    GetReadySectionHeader(
                        title: "Tasks",
                        subtitle: "Set the default order and timing."
                    )

                    VStack(spacing: GetReadyTheme.Spacing.sm) {
                        ForEach($tasks) { $task in
                            let index = tasks.firstIndex(where: { $0.id == task.id }) ?? 0
                            TemplateTaskRow(
                                task: $task,
                                position: index + 1,
                                canMoveUp: index > 0,
                                canMoveDown: index < tasks.count - 1,
                                moveUp: {
                                    guard let currentIndex = tasks.firstIndex(where: { $0.id == task.id }),
                                          currentIndex > 0 else { return }
                                    tasks.swapAt(currentIndex, currentIndex - 1)
                                },
                                moveDown: {
                                    guard let currentIndex = tasks.firstIndex(where: { $0.id == task.id }),
                                          currentIndex < tasks.count - 1 else { return }
                                    tasks.swapAt(currentIndex, currentIndex + 1)
                                },
                                delete: {
                                    tasks.removeAll { $0.id == task.id }
                                }
                            )
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("templateEditor.designCard")

                    Button {
                        tasks.append(TaskDefinition(name: "New task", defaultDurationMinutes: 10))
                    } label: {
                        Label("Add task", systemImage: "plus")
                    }
                    .buttonStyle(GetReadyOutlineButtonStyle())
                    .accessibilityIdentifier("templateEditor.addTaskButton")
                }
                .padding(.horizontal, GetReadyTheme.Spacing.lg)
                .padding(.bottom, GetReadyTheme.Spacing.xxl)
            }
        }
        .foregroundStyle(GetReadyTheme.textPrimary)
        .tint(GetReadyTheme.berry)
    }
}

private struct TemplateTaskRow: View {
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
                            .frame(width: 32, height: 44)
                    }

                    Text("\(position)")
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(GetReadyTheme.berry, in: Circle())

                    TextField("Task", text: $task.name)
                        .font(.headline)
                }

                Stepper(
                    "\(task.defaultDurationMinutes) min",
                    value: $task.defaultDurationMinutes,
                    in: 1...240,
                    step: 1
                )
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            }
        }
    }
}
