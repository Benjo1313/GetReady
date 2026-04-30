import SwiftUI
import SwiftData
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.taskExpirationSettingsStore) private var settingsStore
    @Environment(\.taskExpirationScheduler) private var taskExpirationScheduler
    @Environment(\.alarmDiagnosticsStore) private var alarmDiagnosticsStore
    @Query(sort: \Event.arrivalTime) private var events: [Event]

    @State private var nativeStatus = NativeAlarmStatus(isAvailable: false, isAuthorized: false)
    @State private var diagnosticEntries: [AlarmDiagnosticEntry] = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Task Expiration Alerts", isOn: bind(\.expirationAlertsEnabled))

                    Picker("Warning Lead Time", selection: bind(\.warningLeadTime)) {
                        ForEach(WarningLeadTime.allCases, id: \.self) { option in
                            Text(option.label).tag(option)
                        }
                    }

                    Picker("Alert Priority", selection: bind(\.alertPriority)) {
                        ForEach(ExpirationAlertPriority.allCases, id: \.self) { priority in
                            Text(priority.label).tag(priority)
                        }
                    }

                    Toggle("Play Sound", isOn: bind(\.playSound))
                } header: {
                    Text("Task Expiration Alerts")
                        .accessibilityIdentifier("settings.taskExpirationAlertsSection")
                }

                Section {
                    Toggle("Use Native Alarms When Supported", isOn: bind(\.useNativeAlarmsWhenSupported))
                        .disabled(!nativeStatus.isAvailable)

                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    if nativeStatus.authorizationState == .notDetermined {
                        Button("Request Native Alarm Permission") {
                            Task {
                                nativeStatus = await taskExpirationScheduler.requestNativeAlarmAuthorization()
                                reloadDiagnostics()
                                await reschedulePendingEvents(using: settingsStore.snapshot)
                            }
                        }
                    }

                    if nativeStatus.authorizationState == .denied {
                        Button("Open App Settings") {
                            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                            UIApplication.shared.open(url)
                        }
                    }
                } header: {
                    Text("Native Alarms")
                        .accessibilityIdentifier("settings.nativeAlarmsSection")
                }

                Section {
                    if diagnosticEntries.isEmpty {
                        Text("No AlarmKit diagnostic events recorded yet.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(diagnosticEntries) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.message)
                                    .font(.footnote)
                                Text(entry.timestamp.formatted(date: .abbreviated, time: .standard))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    Button("Reload Diagnostics") {
                        reloadDiagnostics()
                    }

                    Button("Clear Diagnostics", role: .destructive) {
                        alarmDiagnosticsStore.clear()
                        reloadDiagnostics()
                    }
                } header: {
                    Text("Alarm Diagnostics")
                        .accessibilityIdentifier("settings.alarmDiagnosticsSection")
                }
            }
            .accessibilityIdentifier("settings.form")
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                nativeStatus = await taskExpirationScheduler.nativeAlarmStatus()
                reloadDiagnostics()
            }
            .onChange(of: settingsStore.snapshot) { _, newSettings in
                Task {
                    await reschedulePendingEvents(using: newSettings)
                }
            }
        }
    }

    private func bind<Value>(_ keyPath: ReferenceWritableKeyPath<TaskExpirationSettingsStore, Value>) -> Binding<Value> {
        Binding(
            get: { settingsStore[keyPath: keyPath] },
            set: { settingsStore[keyPath: keyPath] = $0 }
        )
    }

    private var statusMessage: String {
        switch nativeStatus.authorizationState {
        case .unavailable:
            "Native alarms are unavailable on this device or OS version."
        case .notDetermined:
            "Native alarms are supported on this device, but permission has not been requested yet."
        case .denied:
            "Native alarm permission is denied. Open app settings to allow it."
        case .authorized:
            "Native alarms are available and authorized."
        }
    }

    private func reschedulePendingEvents(using settings: TaskExpirationSettings) async {
        for event in events where event.arrivalTime > Date() {
            let checkpoints = event.checkpoints
                .filter { !$0.isCompleted }
                .sorted { $0.startTime < $1.startTime }
                .map {
                    ScheduledCheckpoint(
                        name: $0.name,
                        startTime: $0.startTime,
                        durationMinutes: $0.durationMinutes
                    )
                }
            await taskExpirationScheduler.rescheduleAlerts(
                for: checkpoints,
                eventId: event.id,
                settings: settings
            )
        }
    }

    private func reloadDiagnostics() {
        diagnosticEntries = alarmDiagnosticsStore.entries()
    }
}
