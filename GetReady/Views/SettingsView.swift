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
            ZStack {
                GetReadyScreenBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                        settingsSection(title: "Task Expiration Alerts") {
                            SettingsToggleRow(
                                icon: "bell.fill",
                                title: "Task expiration alerts",
                                color: GetReadyTheme.coral,
                                isOn: bind(\.expirationAlertsEnabled)
                            )

                            Divider().overlay(GetReadyTheme.border)

                            SettingsPickerRow(
                                icon: "clock.fill",
                                title: "Warning lead time",
                                color: GetReadyTheme.orange,
                                selection: bind(\.warningLeadTime)
                            ) {
                                ForEach(WarningLeadTime.allCases, id: \.self) { option in
                                    Text(option.label).tag(option)
                                }
                            }

                            Divider().overlay(GetReadyTheme.border)

                            SettingsPickerRow(
                                icon: "exclamationmark.circle.fill",
                                title: "Alert priority",
                                color: GetReadyTheme.cobalt,
                                selection: bind(\.alertPriority)
                            ) {
                                ForEach(ExpirationAlertPriority.allCases, id: \.self) { priority in
                                    Text(priority.label).tag(priority)
                                }
                            }

                            Divider().overlay(GetReadyTheme.border)

                            SettingsToggleRow(
                                icon: "speaker.wave.2.fill",
                                title: "Play sound",
                                color: GetReadyTheme.coral,
                                isOn: bind(\.playSound)
                            )
                        }

                        settingsSection(title: "Native Alarms") {
                            SettingsToggleRow(
                                icon: "alarm.fill",
                                title: "Use native alarms",
                                color: GetReadyTheme.coral,
                                isOn: bind(\.useNativeAlarmsWhenSupported)
                            )
                            .disabled(!nativeStatus.isAvailable)

                            Divider().overlay(GetReadyTheme.border)

                            HStack(alignment: .top, spacing: GetReadyTheme.Spacing.md) {
                                GetReadyIconTile(
                                    systemName: nativeStatus.isAuthorized ? "checkmark" : "info.circle.fill",
                                    color: nativeStatus.isAuthorized ? GetReadyTheme.mintDeep : GetReadyTheme.orange
                                )
                                Text(statusMessage)
                                    .font(.footnote)
                                    .foregroundStyle(GetReadyTheme.textSecondary)
                            }

                            if nativeStatus.authorizationState == .notDetermined {
                                Button("Request Native Alarm Permission") {
                                    Task {
                                        nativeStatus = await taskExpirationScheduler.requestNativeAlarmAuthorization()
                                        reloadDiagnostics()
                                        await reschedulePendingEvents(using: settingsStore.snapshot)
                                    }
                                }
                                .buttonStyle(GetReadyOutlineButtonStyle())
                            }

                            if nativeStatus.authorizationState == .denied {
                                Button("Open App Settings") {
                                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                                    UIApplication.shared.open(url)
                                }
                                .buttonStyle(GetReadyOutlineButtonStyle())
                            }
                        }

                        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
                            GetReadySectionHeader(title: "Alarm Diagnostics")
                                .accessibilityIdentifier("settings.alarmDiagnosticsSection")

                            GetReadyCard {
                                VStack(spacing: GetReadyTheme.Spacing.md) {
                                    if diagnosticEntries.isEmpty {
                                        VStack(spacing: GetReadyTheme.Spacing.sm) {
                                            GetReadyIconTile(
                                                systemName: "waveform.path.ecg",
                                                color: GetReadyTheme.orange,
                                                size: 52
                                            )
                                            Text("No AlarmKit diagnostic events recorded yet.")
                                                .font(.footnote)
                                                .foregroundStyle(GetReadyTheme.textSecondary)
                                                .multilineTextAlignment(.center)
                                        }
                                        .frame(maxWidth: .infinity)
                                    } else {
                                        ForEach(Array(diagnosticEntries.enumerated()), id: \.element.id) { index, entry in
                                            HStack(alignment: .top, spacing: GetReadyTheme.Spacing.md) {
                                                GetReadyIconTile(
                                                    systemName: "waveform.path.ecg",
                                                    color: index.isMultiple(of: 2) ? GetReadyTheme.coral : GetReadyTheme.mintDeep
                                                )
                                                VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
                                                    Text(entry.message)
                                                        .font(.footnote.weight(.semibold))
                                                    Text(entry.timestamp.formatted(date: .abbreviated, time: .standard))
                                                        .font(.caption)
                                                        .foregroundStyle(GetReadyTheme.textSecondary)
                                                }
                                                Spacer()
                                            }
                                            if index < diagnosticEntries.count - 1 {
                                                Divider().overlay(GetReadyTheme.border)
                                            }
                                        }
                                    }

                                    Divider().overlay(GetReadyTheme.border)

                                    HStack {
                                        Button("Reload Diagnostics") { reloadDiagnostics() }
                                            .font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Button("Clear", role: .destructive) {
                                            alarmDiagnosticsStore.clear()
                                            reloadDiagnostics()
                                        }
                                        .font(.subheadline.weight(.semibold))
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

    private func settingsSection<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
            GetReadySectionHeader(title: title)
                .accessibilityIdentifier(sectionIdentifier(for: title))
            GetReadyCard {
                VStack(spacing: GetReadyTheme.Spacing.md) {
                    content()
                }
            }
        }
    }

    private func sectionIdentifier(for title: String) -> String {
        switch title {
        case "Task Expiration Alerts": "settings.taskExpirationAlertsSection"
        case "Native Alarms": "settings.nativeAlarmsSection"
        default: ""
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

private struct SettingsToggleRow: View {
    let icon: String
    let title: String
    let color: Color
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: GetReadyTheme.Spacing.md) {
            GetReadyIconTile(systemName: icon, color: color)
            Toggle(title, isOn: $isOn)
                .font(.subheadline.weight(.semibold))
                .tint(GetReadyTheme.mintDeep)
        }
    }
}

private struct SettingsPickerRow<Selection: Hashable, Content: View>: View {
    let icon: String
    let title: String
    let color: Color
    @Binding var selection: Selection
    let content: Content

    init(
        icon: String,
        title: String,
        color: Color,
        selection: Binding<Selection>,
        @ViewBuilder content: () -> Content
    ) {
        self.icon = icon
        self.title = title
        self.color = color
        self._selection = selection
        self.content = content()
    }

    var body: some View {
        HStack(spacing: GetReadyTheme.Spacing.md) {
            GetReadyIconTile(systemName: icon, color: color)
            Picker(title, selection: $selection) {
                content
            }
            .font(.subheadline.weight(.semibold))
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
