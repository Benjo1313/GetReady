package com.benkaul.getready.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import com.benkaul.getready.logic.*

@Composable
fun ActiveScreen(model: AppViewModel, eventId: String) {
    val data by model.store.data.collectAsState()
    val event = data.events.firstOrNull { it.id == eventId } ?: return
    val now = rememberNow(1_000)
    LaunchedEffect(now) { model.tick(eventId, now) }

    PageScaffold(
        event.name,
        onBack = { model.show(Screen.Home) },
        actions = {
            IconButton({ model.show(Screen.EditTemplate(eventId, Screen.Active(eventId))) }) {
                Icon(Icons.Filled.BookmarkAdd, "Save as template")
            }
        },
    ) {
        val recovery = CheckpointProgress.recovery(event, now)
        Summary(event, recovery, now)
        val current = event.nextCheckpoint
        if (current == null) {
            CompleteCard()
        } else {
            CurrentCard(event, current, now, onStart = { model.startEarly(eventId) }, onDone = { model.completeCurrent(eventId) })
            RecoveryCard(recovery)
        }
        SectionHeader("Up next", "Tap any task to update its completion.")
        Card(padding = 8.dp) {
            Column {
                event.checkpoints.forEachIndexed { index, task ->
                    TaskRow(event, task, now, last = index == event.checkpoints.lastIndex) { model.toggle(eventId, task.id) }
                }
            }
        }
    }
}

@Composable
private fun Summary(event: Event, recovery: RecoverySuggestion, now: Long) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                val day = Clock.dayPrefix(event.arrivalAt, now).uppercase()
                Text(
                    (if (day.isEmpty()) "" else "$day · ") + "ARRIVE BY", color = palette.textSecondary,
                    fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp,
                )
                Text(Clock.time(event.arrivalAt), fontSize = 28.sp, fontWeight = FontWeight.Bold)
            }
            if (event.isComplete) Pill("READY", palette.success)
            else Pill(
                when (recovery.status) {
                    RecoveryStatus.ON_TRACK -> "ON TRACK"
                    RecoveryStatus.SLIGHTLY_BEHIND -> "CATCH UP"
                    RecoveryStatus.BEHIND -> "BEHIND"
                    RecoveryStatus.TOO_LATE -> "RESET PLAN"
                },
                recovery.status.color,
            )
        }
        event.location?.let { IconText(Icons.Filled.Place, it, palette.textSecondary, maxLines = 2) }
        event.travelSummary?.let { IconText(event.travelMode.icon, it, palette.accent, size = 14, maxLines = 2) }
        if (event.location != null) {
            AssistChip(
                onClick = { openDirections(context, event) },
                label = { Text("Open directions in Maps", fontWeight = FontWeight.SemiBold) },
                leadingIcon = { Icon(Icons.Filled.Map, null, Modifier.size(18.dp)) },
                colors = AssistChipDefaults.assistChipColors(labelColor = palette.accent, leadingIconContentColor = palette.accent),
            )
        }
    }
}

private fun openDirections(context: Context, event: Event) {
    val target = if (event.latitude != null) "${event.latitude},${event.longitude}" else event.location.orEmpty()
    val mode = when (event.travelMode) {
        TravelMode.TRANSIT -> "transit"
        TravelMode.WALKING -> "walking"
        else -> "driving"
    }
    val url = "https://www.google.com/maps/dir/?api=1&destination=${Uri.encode(target)}&travelmode=$mode"
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, url.toUri()))
    } catch (_: ActivityNotFoundException) {
        // No maps app and no browser installed.
    }
}

private val RecoveryStatus.color
    @Composable get() = when (this) {
        RecoveryStatus.ON_TRACK -> palette.success
        RecoveryStatus.SLIGHTLY_BEHIND -> Brand.orange
        RecoveryStatus.BEHIND -> Brand.coralDeep
        RecoveryStatus.TOO_LATE -> Brand.destructive
    }

@Composable
private fun CurrentCard(event: Event, task: Checkpoint, now: Long, onStart: () -> Unit, onDone: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val start = event.effectiveStart(task)
    val started = start <= now
    val fraction = if (started) CheckpointProgress.fraction(task, start, now) else 0f
    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    if (started) "IN PROGRESS" else "STARTS NEXT", color = if (started) palette.success else Brand.orange,
                    fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp,
                )
                Text(task.name, fontSize = 23.sp, fontWeight = FontWeight.Bold)
            }
            CountdownRing(fraction, if (started) CheckpointProgress.remaining(task, now) else Clock.time(start))
        }
        SegmentedProgress(fraction)
        if (started) {
            PrimaryButton("Done — next task") {
                haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                onDone()
            }
        } else {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { IconText(Icons.Filled.Schedule, "Starts at ${Clock.time(start)}") }
                if (event.startedAt == null) TextButton(onStart) { Text("Start early", fontWeight = FontWeight.Bold, fontSize = 15.sp) }
            }
        }
    }
}

@Composable
private fun CountdownRing(fraction: Float, label: String) {
    val track = palette.border
    Box(Modifier.size(88.dp), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize().padding(4.dp).rotate(-90f)) {
            val width = 8.dp.toPx()
            drawCircle(track, style = Stroke(width))
            if (fraction > 0f) drawArc(
                Brush.sweepGradient(listOf(Brand.coral, Brand.orange, Brand.mint)), 0f, 360 * fraction,
                useCenter = false, style = Stroke(width, cap = StrokeCap.Round),
            )
        }
        Text(label, Modifier.padding(12.dp), fontSize = 13.sp, lineHeight = 16.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
    }
}

@Composable
private fun CompleteCard() {
    Card {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            IconTile(Icons.Filled.Check, palette.success, 64.dp)
            Text("You're ready", fontSize = 28.sp, fontWeight = FontWeight.Bold)
            Caption("All done — enjoy your event!", size = 16)
        }
    }
}

@Composable
private fun RecoveryCard(suggestion: RecoverySuggestion) {
    val color = suggestion.status.color
    val (title, icon) = when (suggestion.status) {
        RecoveryStatus.ON_TRACK -> "You're on track" to Icons.Filled.CheckCircle
        RecoveryStatus.SLIGHTLY_BEHIND -> "Small recovery needed" to Icons.AutoMirrored.Filled.Undo
        RecoveryStatus.BEHIND -> "Running behind" to Icons.Filled.Warning
        RecoveryStatus.TOO_LATE -> "Timeline needs a reset" to Icons.Filled.Timer
    }
    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { IconText(icon, title, color, weight = FontWeight.Bold) }
            Text(Clock.time(suggestion.estimatedArrival), fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        }
        Caption(suggestion.message, size = 15)
        if (suggestion.status != RecoveryStatus.ON_TRACK) {
            suggestion.skippedTasks.forEach { IconText(Icons.Filled.Cancel, "Skip $it", Brand.orange) }
            suggestion.keepTasks.forEach { IconText(Icons.Filled.CheckCircle, "Keep $it", palette.success) }
        }
    }
}

@Composable
private fun TaskRow(event: Event, task: Checkpoint, now: Long, last: Boolean, onToggle: () -> Unit) {
    val active = event.activeCheckpoint(now)?.id == task.id
    Row(
        Modifier.fillMaxWidth().height(IntrinsicSize.Min).clip(Small)
            .background(if (active) Brand.coral.copy(alpha = 0.12f) else palette.elevated)
            .clickable(role = Role.Checkbox, onClickLabel = if (task.isCompleted) "Mark not done" else "Mark done", onClick = onToggle)
            .padding(horizontal = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.fillMaxHeight().padding(top = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            when {
                task.isCompleted -> Icon(Icons.Filled.CheckCircle, "Done", tint = Brand.mintDeep)
                active -> Icon(Icons.Filled.Circle, "In progress", tint = Brand.coral)
                else -> Icon(Icons.Outlined.Circle, "Not done", tint = palette.textSecondary)
            }
            if (!last) Box(Modifier.width(2.dp).weight(1f).background(if (task.isCompleted) Brand.mintDeep else palette.border))
        }
        Column(Modifier.weight(1f).padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                task.name, fontSize = 17.sp, fontWeight = FontWeight.SemiBold,
                color = if (task.isCompleted) palette.textSecondary else palette.text,
                textDecoration = if (task.isCompleted) TextDecoration.LineThrough else null,
            )
            Caption("${Clock.time(event.effectiveStart(task))} - ${Clock.time(task.endAt)}")
        }
        if (active) Box(Modifier.align(Alignment.CenterVertically)) { Pill("NOW", Brand.coralDeep) }
    }
}
