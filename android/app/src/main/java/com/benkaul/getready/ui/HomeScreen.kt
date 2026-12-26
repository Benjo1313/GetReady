package com.benkaul.getready.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.benkaul.getready.logic.*
import kotlinx.coroutines.delay

@Composable
fun Root(model: AppViewModel) {
    val screen = model.screen
    BackHandler(screen != Screen.Home && screen != Screen.Onboarding) {
        when {
            screen is Screen.EditTemplate -> model.show(screen.back)
            screen == Screen.Create && model.draft.step != CreateStep.TEMPLATE -> model.draft.back()
            else -> model.show(Screen.Home)
        }
    }
    when (screen) {
        Screen.Onboarding -> OnboardingScreen(model::finishOnboarding)
        Screen.Home -> HomeScreen(model)
        Screen.Create -> CreateScreen(model)
        Screen.Settings -> SettingsScreen(model)
        is Screen.Active -> ActiveScreen(model, screen.eventId)
        is Screen.EditTemplate -> TemplateScreen(model, screen)
    }
}

/** Current time, refreshed every [periodMs] while the app is visible. */
@Composable
fun rememberNow(periodMs: Long): Long {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var visible by remember { mutableStateOf(true) }
    LifecycleResumeEffect(Unit) {
        now = System.currentTimeMillis()
        visible = true
        onPauseOrDispose { visible = false }
    }
    LaunchedEffect(visible) {
        while (visible) {
            delay(periodMs - System.currentTimeMillis() % periodMs)
            now = System.currentTimeMillis()
        }
    }
    return now
}

class TemplateStyle(val icon: ImageVector, val brush: Brush, val content: Color)

val BuiltInTemplate.style: TemplateStyle
    get() = when (this) {
        BuiltInTemplate.GOING_OUT ->
            TemplateStyle(Icons.Filled.Celebration, Brush.linearGradient(listOf(Brand.coral, Brand.coralDeep)), Color.White)
        BuiltInTemplate.GOING_TO_WORK ->
            TemplateStyle(Icons.Filled.Work, Brush.linearGradient(listOf(Brand.cobalt, Brand.cobaltDeep)), Color.White)
        BuiltInTemplate.CASUAL_DAY_OUT ->
            TemplateStyle(Icons.Filled.WbSunny, Brush.linearGradient(listOf(Brand.apricot, Brand.orange)), Brand.ink)
        BuiltInTemplate.CATCHING_A_FLIGHT ->
            TemplateStyle(Icons.Filled.Flight, Brush.linearGradient(listOf(Brand.mint, Brand.mintDeep)), Brand.ink)
    }

val TravelMode?.icon: ImageVector
    get() = when (this) {
        TravelMode.DRIVING -> Icons.Filled.DirectionsCar
        TravelMode.TRANSIT -> Icons.Filled.Tram
        TravelMode.WALKING -> Icons.AutoMirrored.Filled.DirectionsWalk
        null -> Icons.Filled.Place
    }

@Composable
private fun HomeScreen(model: AppViewModel) {
    val data by model.store.data.collectAsState()
    val now = rememberNow(MINUTE_MS)
    ScreenBackground {
        Column(Modifier.fillMaxSize().safeDrawingPadding()) {
            Row(Modifier.padding(start = 16.dp, end = 4.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { LargeTitle("GetReady") }
                IconButton({ model.show(Screen.Settings) }) { Icon(Icons.Filled.Settings, "Settings") }
                IconButton({ model.create() }) { Icon(Icons.Filled.Add, "New event") }
            }
            Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 40.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Caption("Ready when you are", size = 18)
                Spacer(Modifier.height(4.dp))
                if (data.events.isEmpty()) {
                    EmptyCard { model.create() }
                } else {
                    SectionHeader("Coming up", "Your next arrival plans, sorted by deadline.")
                    data.events.forEachIndexed { index, event ->
                        key(event.id) { EventCard(event, now, featured = index == 0, onOpen = { model.show(Screen.Active(event.id)) }, onDelete = { model.delete(event) }) }
                    }
                }
                Spacer(Modifier.height(8.dp))
                SectionHeader("Quick Start", "Start with a routine you already know.")
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    BuiltInTemplate.entries.forEach { TemplateTile(it, Modifier.size(150.dp, 160.dp)) { model.create(builtIn = it) } }
                }
                data.templates.forEach { template ->
                    TemplateRow(template, onOpen = { model.create(template = template) }, onDelete = { model.delete(template) })
                }
                OutlineButton("Create Custom Template", Icons.Filled.Edit) { model.show(Screen.EditTemplate(null, Screen.Home)) }
            }
        }
    }
}

@Composable
fun TemplateTile(template: BuiltInTemplate, modifier: Modifier, onClick: () -> Unit) {
    val style = template.style
    CompositionLocalProvider(LocalContentColor provides style.content) {
        Column(modifier.clip(Medium).background(style.brush).clickable(onClick = onClick).padding(16.dp)) {
            Icon(style.icon, null, Modifier.size(38.dp))
            Spacer(Modifier.weight(1f))
            Text(template.title, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            Text("~${template.tasks.totalMinutes} min", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
fun TemplateRow(template: Template, onOpen: () -> Unit, onDelete: (() -> Unit)? = null) {
    Card(Modifier.clip(Medium).clickable(onClick = onOpen), padding = 12.dp) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            IconTile(Icons.Filled.AutoAwesome, palette.accent)
            Column(Modifier.weight(1f)) {
                Text(template.name, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                val buffer = if (template.bufferMinutes > 0) " · ${template.bufferMinutes} min buffer" else ""
                val count = template.tasks.size
                Caption("$count ${if (count == 1) "task" else "tasks"} · ~${template.tasks.totalMinutes} min$buffer")
            }
            if (onDelete != null) OverflowMenu("Template actions") { close ->
                MenuItem("Delete template", Icons.Filled.Delete, color = Brand.destructive) { close(); onDelete() }
            }
        }
    }
}

@Composable
private fun EmptyCard(onCreate: () -> Unit) {
    Card {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            IconTile(Icons.Filled.WbTwilight, Brand.orange, 56.dp)
            Text("Nothing scheduled yet", fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Caption("Choose an arrival time and GetReady will build the plan backward for you.", size = 15, align = TextAlign.Center)
            PrimaryButton("Plan an event", onClick = onCreate)
        }
    }
}

@Composable
private fun EventCard(event: Event, now: Long, featured: Boolean, onOpen: () -> Unit, onDelete: () -> Unit) {
    val color = if (featured) Brand.ink else palette.text
    Surface(
        onOpen, shape = Large, color = palette.elevated, contentColor = color,
        border = BorderStroke(1.dp, palette.border.copy(alpha = if (featured) 0.25f else 0.7f)), shadowElevation = 3.dp,
    ) {
        Column((if (featured) Modifier.background(Brand.sunrise) else Modifier).fillMaxWidth().padding(start = 16.dp, bottom = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    if (event.arrivalAt > now) "In ${Clock.countdown(event.arrivalAt, now)}" else "Passed",
                    Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                )
                OverflowMenu("Event actions", tint = color) { close ->
                    MenuItem("Delete", Icons.Filled.Delete, color = Brand.destructive) { close(); onDelete() }
                }
            }
            Column(Modifier.padding(end = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(event.name, fontSize = 23.sp, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                val day = Clock.dayPrefix(event.arrivalAt, now)
                IconText(Icons.Filled.Schedule, (if (day.isEmpty()) "" else "$day · ") + "Arrive by ${Clock.time(event.arrivalAt)}", color)
                (event.travelSummary ?: event.location)?.let {
                    IconText((if (event.travelSummary != null) event.travelMode else null).icon, it, color, size = 13)
                }
                Spacer(Modifier.height(4.dp))
                Timeline(event, color)
            }
        }
    }
}

@Composable
private fun Timeline(event: Event, color: Color) {
    val shown = event.checkpoints.take(4)
    Row(Modifier.clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically) {
        shown.forEachIndexed { index, task ->
            Box(Modifier.size(24.dp).background(if (task.isCompleted) Brand.mintDeep else palette.elevated, CircleShape), contentAlignment = Alignment.Center) {
                if (task.isCompleted) Icon(Icons.Filled.Check, null, Modifier.size(16.dp), tint = Color.White)
                else Box(Modifier.size(9.dp).background(Brand.orange, CircleShape))
            }
            if (index < shown.lastIndex) {
                Box(Modifier.weight(1f).height(3.dp).background(if (task.isCompleted) Brand.mintDeep else color.copy(alpha = 0.22f)))
            }
        }
        Icon(Icons.Filled.Place, null, Modifier.padding(start = 8.dp).size(24.dp), tint = Brand.berryDeep)
    }
}
