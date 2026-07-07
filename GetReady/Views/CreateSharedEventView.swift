import SwiftData
import SwiftUI
import UIKit

struct CreateSharedEventView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.sharedEventCreationService) private var sharedEventCreationService
    @Environment(\.groupPlanAuthService) private var groupPlanAuthService

    @State private var vm: CreateSharedEventViewModel?
    @State private var saveErrorMessage: String?
    @State private var authState: GroupPlanAuthState?
    @State private var isSigningIn = false
    @State private var signInErrorMessage: String?
    private let localStore = SharedEventLocalStore()

    var body: some View {
        NavigationStack {
            Group {
                if let authState {
                    if case .signedIn(let session) = authState, !session.isAnonymous {
                        if let vm {
                            CreateSharedEventForm(
                                vm: vm,
                                canSubmit: canSubmit(vm),
                                onSubmit: { await submit(vm) }
                            )
                        } else {
                            ProgressView()
                                .accessibilityIdentifier("createSharedEvent.loading")
                        }
                    } else {
                        HostSignInRequiredView(
                            isSigningIn: isSigningIn,
                            onSignIn: handleGoogleSignIn,
                            errorMessage: signInErrorMessage
                        )
                    }
                } else {
                    ProgressView()
                        .accessibilityIdentifier("createSharedEvent.loading")
                }
            }
            .navigationTitle("Shared Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(vm?.shareURL == nil ? "Cancel" : "Done") {
                        dismiss()
                    }
                }
            }
            .task {
                let state = await groupPlanAuthService.restoreSession()
                authState = state
                if case .signedIn(let session) = state, !session.isAnonymous, vm == nil {
                    vm = CreateSharedEventViewModel(creationService: sharedEventCreationService)
                }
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
        vm?.errorMessage ?? saveErrorMessage
    }

    private func clearErrors() {
        vm?.errorMessage = nil
        saveErrorMessage = nil
    }

    private func canSubmit(_ vm: CreateSharedEventViewModel) -> Bool {
        !vm.isSaving
            && !vm.eventName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !vm.hostDisplayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && vm.shareURL == nil
            && !vm.checkpoints.isEmpty
            && vm.checkpoints.allSatisfy { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func submit(_ vm: CreateSharedEventViewModel) async {
        saveErrorMessage = nil
        let result = await vm.submit() ?? vm.creationResult

        guard let result else { return }

        do {
            try localStore.upsertCreatedSharedEvent(result, in: modelContext)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            saveErrorMessage = "The shared event was created, but it could not be saved locally."
        }
    }

    private func handleGoogleSignIn() {
        signInErrorMessage = nil
        isSigningIn = true

        Task {
            defer { isSigningIn = false }
            do {
                let session = try await groupPlanAuthService.signInWithGoogle()
                authState = .signedIn(session)
                if vm == nil {
                    vm = CreateSharedEventViewModel(creationService: sharedEventCreationService)
                }
            } catch {
                signInErrorMessage = "Sign in with Google failed. Please try again."
            }
        }
    }
}

private struct HostSignInRequiredView: View {
    let isSigningIn: Bool
    let onSignIn: () -> Void
    let errorMessage: String?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "person.badge.shield.checkmark")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            VStack(spacing: 8) {
                Text("Sign in required")
                    .font(.title2.weight(.semibold))
                Text("Sign in with Google to host a shared event.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            Button {
                onSignIn()
            } label: {
                HStack(spacing: 8) {
                    if isSigningIn {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "globe")
                        Text("Sign in with Google")
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 32)
            .disabled(isSigningIn)
            .accessibilityIdentifier("createSharedEvent.signInButton")
            Spacer()
        }
        .padding()
    }
}

private struct CreateSharedEventForm: View {
    @Bindable var vm: CreateSharedEventViewModel
    let canSubmit: Bool
    let onSubmit: () async -> Void

    var body: some View {
        Form {
            Section("Event") {
                TextField("Event name", text: $vm.eventName)
                    .accessibilityIdentifier("createSharedEvent.eventNameField")
                TextField("Your name", text: $vm.hostDisplayName)
                    .textContentType(.name)
                    .accessibilityIdentifier("createSharedEvent.hostNameField")
                DatePicker(
                    "Arrival",
                    selection: $vm.arrivalTime,
                    in: Date.now...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                TextField("Location", text: $vm.location)
                    .textContentType(.fullStreetAddress)
                    .accessibilityIdentifier("createSharedEvent.locationField")
            }

            Section("Shared timeline") {
                ForEach(vm.checkpoints) { checkpoint in
                    SharedCheckpointDraftRow(vm: vm, checkpoint: checkpoint)
                }
                .onDelete { offsets in
                    offsets
                        .map { vm.checkpoints[$0].id }
                        .forEach { vm.removeCheckpoint(id: $0) }
                }
                .onMove { offsets, destination in
                    vm.moveCheckpoint(fromOffsets: offsets, toOffset: destination)
                }

                Button {
                    vm.addCheckpoint()
                } label: {
                    Label("Add checkpoint", systemImage: "plus")
                }
                .accessibilityIdentifier("createSharedEvent.addCheckpointButton")
            }

            if let shareURL = vm.shareURL {
                Section("Invite") {
                    Text(shareURL.absoluteString)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("createSharedEvent.shareURL")
                    ShareLink(item: shareURL) {
                        Label("Share Invite", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("createSharedEvent.shareInviteButton")
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await onSubmit() }
            } label: {
                Group {
                    if vm.isSaving {
                        ProgressView()
                    } else {
                        Text(vm.shareURL == nil ? "Create Shared Event" : "Created")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding()
            .disabled(!canSubmit)
            .accessibilityIdentifier("createSharedEvent.submitButton")
        }
    }
}

private struct SharedCheckpointDraftRow: View {
    @Bindable var vm: CreateSharedEventViewModel
    let checkpoint: CreateSharedEventViewModel.CheckpointDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Checkpoint", text: Binding(
                get: {
                    vm.checkpoints.first(where: { $0.id == checkpoint.id })?.name ?? ""
                },
                set: { name in
                    vm.updateCheckpoint(id: checkpoint.id, name: name)
                }
            ))
            .accessibilityIdentifier("createSharedEvent.checkpointNameField")

            DatePicker(
                "Time",
                selection: Binding(
                    get: {
                        vm.checkpoints.first(where: { $0.id == checkpoint.id })?.startTime ?? vm.arrivalTime
                    },
                    set: { startTime in
                        vm.updateCheckpoint(id: checkpoint.id, startTime: startTime)
                    }
                ),
                in: Date.now...vm.arrivalTime,
                displayedComponents: [.date, .hourAndMinute]
            )
            .font(.subheadline)
        }
        .padding(.vertical, 4)
    }
}
