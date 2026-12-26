package com.benkaul.getready.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.benkaul.getready.logic.AlertPriority
import com.benkaul.getready.logic.Clock
import com.benkaul.getready.logic.TaskDefinition
import com.benkaul.getready.logic.Template
import com.benkaul.getready.logic.WarningLeadTime

@Composable
fun OnboardingScreen(onComplete: () -> Unit) {
    var page by rememberSaveable { mutableIntStateOf(0) }
    val notifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { page = 2 }
    val location = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { onComplete() }
    when (page) {
        0 -> OnboardingPage(
            page, Icons.Filled.WbTwilight, Brand.orange, "GetReady",
            "Be ready, right on time.\nA personalised schedule that works backward from your arrival.",
            "Let's go", { page = 1 },
        )
        1 -> OnboardingPage(
            page, Icons.Filled.Notifications, Brand.coral, "Stay on track", "Get a gentle nudge when each task begins and ends.",
            "Enable notifications",
            { if (Build.VERSION.SDK_INT >= 33) notifications.launch(Manifest.permission.POST_NOTIFICATIONS) else page = 2 },
            { page = 2 },
        )
        else -> OnboardingPage(
            page, Icons.Filled.NearMe, Brand.cobalt, "Plan real travel time", "Use your location to calculate when you need to leave.",
            "Enable location", { location.launch(locationPermissions) }, onComplete,
        )
    }
}

@Composable
private fun OnboardingPage(
    page: Int, icon: ImageVector, color: Color, title: String, message: String,
    primary: String, onPrimary: () -> Unit, onSkip: (() -> Unit)? = null,
) {
    ScreenBackground {
        Column(
            Modifier.fillMaxSize().safeDrawingPadding().verticalScroll(rememberScrollState()).padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Spacer(Modifier.height(32.dp))
            Text(title, fontSize = 32.sp, lineHeight = 38.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            Caption(message, size = 17, align = TextAlign.Center)
            Spacer(Modifier.height(16.dp))
            Box(
                Modifier.size(230.dp).background(color.copy(alpha = 0.12f), CircleShape).padding(28.dp)
                    .background(Brush.radialGradient(listOf(color, color.copy(alpha = 0.55f))), CircleShape),
                contentAlignment = Alignment.Center,
            ) { Icon(icon, null, Modifier.size(84.dp), tint = Color.White) }
            Spacer(Modifier.height(24.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                repeat(3) { Box(Modifier.size(10.dp).background(if (it == page) Brand.berry else palette.border, CircleShape)) }
            }
            PrimaryButton(primary, onClick = onPrimary)
            if (onSkip != null) TextButton(onSkip) { Text("Not now", fontSize = 16.sp, fontWeight = FontWeight.SemiBold) }
        }
    }
}

@Composable
fun AlarmScreen(taskName: String, onStop: () -> Unit) {
    ScreenBackground {
        Column(
            Modifier.fillMaxSize().safeDrawingPadding().padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Spacer(Modifier.weight(1f))
            IconTile(Icons.Filled.Alarm, Brand.coralDeep, 120.dp)
            Text(taskName, fontSize = 34.sp, lineHeight = 40.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            Caption("Time's up", size = 22)
            Spacer(Modifier.weight(1f))
            PrimaryButton("Stop", onClick = onStop)
        }
    }
}

@Composable
fun TemplateScreen(model: AppViewModel, screen: Screen.EditTemplate) {
    val source = remember(screen) { screen.eventId?.let(model.store::event) }
    var name by remember(screen) { mutableStateOf(source?.let { "${it.name} Routine" }.orEmpty()) }
    var buffer by remember(screen) { mutableIntStateOf(source?.bufferMinutes ?: 10) }
    var tasks by remember(screen) {
        mutableStateOf(
            source?.checkpoints?.map { TaskDefinition(name = it.name, minutes = it.durationMinutes) }
                ?: listOf(TaskDefinition(name = "New task", minutes = 10)),
        )
    }
    PageScaffold(
        if (source != null) "Save Template" else "Custom Template",
        onBack = { model.show(screen.back) },
        bottom = {
            PrimaryButton("Save", enabled = name.isNotBlank() && tasks.isNotEmpty() && tasks.none { it.name.isBlank() }) {
                model.saveTemplate(
                    Template(
                        name = name.trim(), tasks = tasks.map { it.copy(name = it.name.trim()) }, bufferMinutes = buffer,
                        location = source?.location, latitude = source?.latitude, longitude = source?.longitude,
                    ),
                )
                model.show(screen.back)
            }
        },
    ) {
        Card {
            IconText(Icons.Filled.AutoAwesome, "Template details", weight = FontWeight.SemiBold, size = 16)
            Field(name, "e.g. Work Morning") { name = it }
            HorizontalDivider()
            Stepper("Finish $buffer min early", buffer, 0..60, step = 5) { buffer = it }
        }
        SectionHeader("Tasks", "Set the default order and timing.")
        TaskEditor(tasks) { tasks = it }
    }
}

@Composable
fun SettingsScreen(model: AppViewModel) {
    val context = LocalContext.current
    val settings by model.preferences.settings.collectAsState()
    val diagnostics by model.preferences.diagnostics.collectAsState()
    var notificationsOn by remember { mutableStateOf(model.notifications.enabled) }
    var fullScreenOn by remember { mutableStateOf(model.notifications.canShowFullScreen) }
    LifecycleResumeEffect(Unit) {
        notificationsOn = model.notifications.enabled
        fullScreenOn = model.notifications.canShowFullScreen
        onPauseOrDispose {}
    }

    PageScaffold("Settings", onBack = { model.show(Screen.Home) }) {
        if (!notificationsOn) Card {
            IconText(Icons.Filled.NotificationsOff, "Notifications are off, so GetReady can't remind you.", Brand.coralDeep, maxLines = 3)
            OutlineButton("Open notification settings") { context.openNotificationSettings() }
        }

        SectionHeader("Task Expiration Alerts")
        Card {
            ToggleRow(Icons.Filled.Notifications, Brand.coral, "Task expiration alerts", settings.expirationAlerts) {
                model.setSettings(settings.copy(expirationAlerts = it))
            }
            HorizontalDivider()
            PickerRow(Icons.Filled.Schedule, Brand.orange, "Warning lead time", WarningLeadTime.entries, settings.warningLeadTime, { it.label }) {
                model.setSettings(settings.copy(warningLeadTime = it))
            }
            HorizontalDivider()
            PickerRow(Icons.Filled.PriorityHigh, Brand.cobalt, "Alert priority", AlertPriority.entries, settings.priority, { it.label }) {
                model.setSettings(settings.copy(priority = it))
            }
            HorizontalDivider()
            ToggleRow(Icons.AutoMirrored.Filled.VolumeUp, Brand.coral, "Play sound", settings.playSound) {
                model.setSettings(settings.copy(playSound = it))
            }
        }

        SectionHeader("Full-Screen Alarms")
        Card {
            ToggleRow(Icons.Filled.Alarm, Brand.coral, "Use full-screen alarms", settings.fullScreenAlarms) {
                model.setSettings(settings.copy(fullScreenAlarms = it))
            }
            HorizontalDivider()
            Caption(
                if (fullScreenOn) "Rings until you stop it when a task runs out. Needs task expiration alerts and sound turned on."
                else "Android isn't letting GetReady show alarms over the lock screen. They will appear as notifications instead.",
                size = 14,
            )
            if (!fullScreenOn && notificationsOn) OutlineButton("Allow full-screen alarms") { context.openFullScreenSettings() }
        }

        SectionHeader("Alarm Diagnostics")
        Card {
            if (diagnostics.isEmpty()) Caption("No alarm events recorded yet.", size = 14)
            diagnostics.forEach { entry ->
                Column {
                    Text(entry.message, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                    Caption("${Clock.date(entry.at)}, ${Clock.time(entry.at)}")
                }
                HorizontalDivider()
            }
            if (diagnostics.isNotEmpty()) TextButton(model.preferences::clearDiagnostics) { Text("Clear", color = Brand.destructive) }
        }
    }
}

private fun Context.openNotificationSettings() =
    startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))

@SuppressLint("InlinedApi") // only offered when canUseFullScreenIntent() is false, which needs API 34
private fun Context.openFullScreenSettings() =
    startActivity(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, "package:$packageName".toUri()))

@Composable
private fun ToggleRow(icon: ImageVector, color: Color, title: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        IconTile(icon, color)
        Text(title, Modifier.weight(1f), fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        Switch(checked, onChange, colors = SwitchDefaults.colors(checkedTrackColor = Brand.mintDeep, checkedThumbColor = Color.White))
    }
}

@Composable
private fun <T> PickerRow(
    icon: ImageVector, color: Color, title: String, options: List<T>, selected: T, label: (T) -> String, onSelect: (T) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        IconTile(icon, color)
        Text(title, Modifier.weight(1f), fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        Box {
            TextButton({ open = true }) {
                Text(label(selected), fontSize = 15.sp)
                Icon(Icons.Filled.ArrowDropDown, null)
            }
            DropdownMenu(open, { open = false }, containerColor = palette.elevated) {
                options.forEach { MenuItem(label(it)) { open = false; onSelect(it) } }
            }
        }
    }
}
