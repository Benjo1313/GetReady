import SwiftData
import SwiftUI
import UIKit

struct InviteAcceptView: View {
    let inviteToken: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.groupInviteAcceptanceService) private var groupInviteAcceptanceService
    @Environment(\.sharedEventSyncService) private var sharedEventSyncService

    @State private var vm: InviteAcceptViewModel?
    @State private var syncErrorMessage: String?
    @State private var acceptedSharedEvent: SharedEvent?

    var body: some View {
        NavigationStack {
            Group {
                if let acceptedSharedEvent {
                    SharedEventDetailView(sharedEvent: acceptedSharedEvent)
                } else if let vm {
                    InviteAcceptForm(
                        vm: vm,
                        canAccept: vm.canAccept,
                        onAccept: { await accept(vm) }
                    )
                } else {
                    ProgressView()
                        .accessibilityIdentifier("inviteAccept.loading")
                }
            }
            .navigationTitle("Join Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(acceptedSharedEvent == nil ? "Close" : "Done") {
                        dismiss()
                    }
                }
            }
            .task {
                guard vm == nil else { return }
                let viewModel = InviteAcceptViewModel(
                    inviteToken: inviteToken,
                    acceptanceService: groupInviteAcceptanceService
                )
                vm = viewModel
                await viewModel.loadPreview()
            }
            .alert("Something went wrong", isPresented: .init(
                get: { activeErrorMessage != nil },
                set: { if !$0 { clearErrors() } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(activeErrorMessage ?? "")
            }
        }
    }

    private var activeErrorMessage: String? {
        vm?.errorMessage ?? syncErrorMessage
    }

    private func clearErrors() {
        vm?.errorMessage = nil
        syncErrorMessage = nil
    }

    private func accept(_ vm: InviteAcceptViewModel) async {
        syncErrorMessage = nil
        guard let accepted = await vm.accept() else { return }

        do {
            try await sharedEventSyncService.syncVisibleSharedEvents(in: modelContext)
            guard let sharedEvent = try fetchSharedEvent(id: accepted.sharedEventID) else {
                syncErrorMessage = "You joined the event, but it could not be opened locally."
                return
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            acceptedSharedEvent = sharedEvent
        } catch {
            syncErrorMessage = "You joined the event, but it could not be saved locally."
        }
    }

    private func fetchSharedEvent(id: UUID) throws -> SharedEvent? {
        var descriptor = FetchDescriptor<SharedEvent>(
            predicate: #Predicate { $0.id == id }
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }
}

private struct InviteAcceptForm: View {
    @Bindable var vm: InviteAcceptViewModel
    let canAccept: Bool
    let onAccept: () async -> Void

    var body: some View {
        Form {
            if vm.isLoadingPreview {
                Section {
                    HStack {
                        Spacer()
                        ProgressView()
                            .accessibilityIdentifier("inviteAccept.previewLoading")
                        Spacer()
                    }
                }
            } else if let preview = vm.preview {
                Section("Invite") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(preview.eventName)
                            .font(.headline)
                        Text("Hosted by \(preview.hostDisplayName)")
                            .foregroundStyle(.secondary)
                        Label(preview.arrivalTime.formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                            .foregroundStyle(.secondary)
                        if let location = preview.location, !location.isEmpty {
                            Label(location, systemImage: "mappin.and.ellipse")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("inviteAccept.preview")
                }

                Section("You") {
                    TextField("Your name", text: $vm.displayName)
                        .textContentType(.name)
                        .accessibilityIdentifier("inviteAccept.displayNameField")
                }

                Section("Sharing") {
                    Picker("Sharing", selection: $vm.sharingTier) {
                        Text("Status only").tag(GroupPlanSharingTier.status)
                        Text("Status + ETA").tag(GroupPlanSharingTier.eta)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("inviteAccept.sharingPicker")
                }
            } else {
                ContentUnavailableView(
                    "Invite unavailable",
                    systemImage: "link.badge.plus",
                    description: Text("This invite could not be loaded.")
                )
                .accessibilityIdentifier("inviteAccept.unavailable")
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await onAccept() }
            } label: {
                Group {
                    if vm.isAccepting {
                        ProgressView()
                    } else {
                        Text("Join Event")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding()
            .disabled(!canAccept)
            .accessibilityIdentifier("inviteAccept.joinButton")
        }
    }
}
