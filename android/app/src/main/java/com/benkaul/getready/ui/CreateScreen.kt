package com.benkaul.getready.ui

import android.Manifest
import android.graphics.Bitmap
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.benkaul.getready.logic.BuiltInTemplate
import com.benkaul.getready.logic.Clock
import com.benkaul.getready.logic.MINUTE_MS
import com.benkaul.getready.logic.TravelMode
import com.benkaul.getready.logic.totalMinutes
import com.benkaul.getready.travel.Coordinate
import com.benkaul.getready.travel.TransitItinerary
import com.benkaul.getready.travel.TransitMode
import com.benkaul.getready.travel.TravelEstimate
import com.benkaul.getready.travel.TravelService
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset
import kotlin.math.PI
import kotlin.math.asinh
import kotlin.math.floor
import kotlin.math.tan

@Composable
fun CreateScreen(model: AppViewModel) {
    val draft = model.draft
    val scope = rememberCoroutineScope()
    val onBack = { if (draft.step == CreateStep.TEMPLATE) model.show(Screen.Home) else draft.back() }
    // A fresh scaffold per step starts each one scrolled to the top.
    key(draft.step) {
        PageScaffold(
            draft.step.title, onBack,
            actions = { TextButton({ model.show(Screen.Home) }) { Text("Cancel") } },
            bottom = when (draft.step) {
                CreateStep.TEMPLATE -> null
                CreateStep.DETAILS -> {
                    { PrimaryButton("Continue", enabled = draft.name.isNotBlank(), busy = draft.isBusy) { scope.launch { draft.continueFromDetails() } } }
                }
                CreateStep.QUESTIONS -> {
                    { PrimaryButton("Build My Schedule", enabled = draft.allAnswered, busy = draft.isBusy) { scope.launch { draft.continueFromQuestions() } } }
                }
                CreateStep.REVIEW -> {
                    { PrimaryButton("Create Event", enabled = draft.tasks.isNotEmpty()) { model.save(draft) } }
                }
            },
        ) {
            ProgressSteps(draft.step.ordinal + 1)
            when (draft.step) {
                CreateStep.TEMPLATE -> TemplateStep(model, draft)
                CreateStep.DETAILS -> DetailsStep(draft, model.travel)
                CreateStep.QUESTIONS -> QuestionsStep(draft)
                CreateStep.REVIEW -> ReviewStep(draft)
            }
        }
    }
}

@Composable
private fun TemplateStep(model: AppViewModel, draft: EventDraft) {
    val data by model.store.data.collectAsState()
    LargeTitle("Choose your starting point")
    if (data.templates.isNotEmpty()) {
        SectionHeader("My templates")
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            data.templates.forEach { TemplateRow(it, onOpen = { draft.select(it) }) }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BuiltInTemplate.entries.chunked(2).forEach { pair ->
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                pair.forEach { TemplateTile(it, Modifier.weight(1f).height(160.dp)) { draft.select(it) } }
            }
        }
    }
    OutlineButton("Start from scratch", Icons.Filled.AddCircleOutline, draft::startFromScratch)
    TextButton({ model.show(Screen.EditTemplate(null, Screen.Create)) }, Modifier.fillMaxWidth()) {
        Icon(Icons.Filled.Edit, null, Modifier.size(20.dp))
        Spacer(Modifier.width(8.dp))
        Text("Create Custom Template", fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun DetailsStep(draft: EventDraft, travel: TravelService) {
    LargeTitle("Plan your arrival")
    Card {
        IconText(Icons.Filled.Event, "Event name", weight = FontWeight.SemiBold, size = 16)
        Field(draft.name, "Saturday night out") { draft.name = it }
    }
    ArrivalCard(draft)
    Card {
        Stepper("Finish ${draft.bufferMinutes} min early", draft.bufferMinutes, 0..60, step = 5) { draft.bufferMinutes = it }
        Caption("This cushion is applied before your arrival deadline.")
    }
    DestinationCard(draft, travel)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ArrivalCard(draft: EventDraft) {
    var pickingDate by remember { mutableStateOf(false) }
    var pickingTime by remember { mutableStateOf(false) }
    val arrival = Clock.zoned(draft.arrivalAt)
    fun set(date: java.time.LocalDate = arrival.toLocalDate(), time: LocalTime = arrival.toLocalTime()) =
        draft.setArrival(date.atTime(time).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli())

    Card {
        IconText(Icons.Filled.Schedule, "Arrive by", weight = FontWeight.SemiBold, size = 16)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FilledTonalButton({ pickingDate = true }, Modifier.weight(1f), shape = Small) { Text(Clock.date(draft.arrivalAt), fontSize = 16.sp) }
            FilledTonalButton({ pickingTime = true }, Modifier.weight(1f), shape = Small) { Text(Clock.time(draft.arrivalAt), fontSize = 16.sp) }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (delta in listOf(-15, -5, 5, 15)) {
                Box(
                    Modifier.weight(1f).height(40.dp).clip(CircleShape).background(palette.background).border(1.dp, palette.border, CircleShape)
                        .clickable(role = Role.Button) { draft.setArrival(draft.arrivalAt + delta * MINUTE_MS) },
                    contentAlignment = Alignment.Center,
                ) { Text(if (delta > 0) "+${delta}m" else "${delta}m", fontSize = 13.sp, fontWeight = FontWeight.Bold) }
            }
        }
    }

    if (pickingDate) {
        // The picker works in UTC midnights.
        val today = Clock.zoned(System.currentTimeMillis()).toLocalDate().atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val state = rememberDatePickerState(
            initialSelectedDateMillis = arrival.toLocalDate().atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis >= today
            },
        )
        DatePickerDialog(
            onDismissRequest = { pickingDate = false },
            confirmButton = {
                TextButton({
                    state.selectedDateMillis?.let { set(date = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                    pickingDate = false
                }) { Text("OK") }
            },
            dismissButton = { TextButton({ pickingDate = false }) { Text("Cancel") } },
        ) { DatePicker(state) }
    }
    if (pickingTime) {
        val state = rememberTimePickerState(arrival.hour, arrival.minute, Clock.is24Hour)
        AlertDialog(
            onDismissRequest = { pickingTime = false },
            confirmButton = {
                TextButton({
                    set(time = LocalTime.of(state.hour, state.minute))
                    pickingTime = false
                }) { Text("OK") }
            },
            dismissButton = { TextButton({ pickingTime = false }) { Text("Cancel") } },
            text = { TimePicker(state) },
        )
    }
}

@Composable
private fun DestinationCard(draft: EventDraft, travel: TravelService) {
    val focus = LocalFocusManager.current
    var permissionResult by remember { mutableIntStateOf(0) }
    var asked by remember { mutableStateOf(false) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { permissionResult++ }
    val requester = remember { BringIntoViewRequester() }
    LaunchedEffect(draft.query) { draft.search() }
    LaunchedEffect(draft.suggestions) { if (draft.suggestions.isNotEmpty()) requester.bringIntoView() }
    LaunchedEffect(draft.coordinate, draft.deadline, permissionResult) { draft.loadPreview() }

    Card(Modifier.bringIntoViewRequester(requester)) {
        IconText(Icons.Filled.Place, "Destination", weight = FontWeight.SemiBold, size = 16)
        Field(
            draft.query, "Search for a place",
            Modifier.onFocusChanged {
                if (it.isFocused && !asked && !travel.hasLocationPermission) {
                    asked = true
                    permission.launch(locationPermissions)
                }
            },
            leading = Icons.Filled.Search,
            trailing = if (draft.query.isEmpty()) null else {
                { IconButton(draft::clearDestination) { Icon(Icons.Filled.Cancel, "Clear destination") } }
            },
            onChange = draft::editQuery,
        )
        draft.suggestions.forEach { place ->
            Column(
                Modifier.fillMaxWidth().clip(Small).clickable { focus.clearFocus(); draft.choose(place) }.padding(horizontal = 8.dp, vertical = 8.dp),
            ) {
                Text(place.title, fontSize = 16.sp)
                if (place.subtitle.isNotEmpty()) Caption(place.subtitle, maxLines = 1)
            }
        }
        if (draft.searchFailed) Caption("Search isn't available right now. Check your connection.", color = Brand.destructive)

        val coordinate = draft.coordinate
        if (coordinate == null) {
            Caption("Optional · shows driving time and scheduled transit (CTA, MTA & more)")
            return@Card
        }
        MapPreview(coordinate, travel)
        draft.address?.let { IconText(Icons.Filled.CheckCircle, it, palette.success, size = 13, maxLines = 2) }
        TravelOptions(draft, travel) { permission.launch(locationPermissions) }
    }
}

val locationPermissions = arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION)

@Composable
private fun TravelOptions(draft: EventDraft, travel: TravelService, onAllowLocation: () -> Unit) {
    HorizontalDivider()
    val preview = draft.preview
    val target = Clock.time(draft.deadline)
    when {
        !travel.hasLocationPermission -> {
            Caption("Allow location to see how long the trip takes from here.")
            TextButton(onAllowLocation) { Text("Allow location") }
        }
        draft.isLoadingPreview -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
            Caption("Checking routes for $target…")
        }
        preview == null || (preview.driving == null && preview.transit == null) ->
            Caption("Couldn't find travel times. The template's estimate will be used.")
        else -> {
            Caption("Travel options for $target")
            preview.driving?.let { drive ->
                Row(
                    Modifier.fillMaxWidth().background(palette.background, Small).padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Icon(Icons.Filled.DirectionsCar, null, tint = Brand.cobalt)
                    Column(Modifier.weight(1f)) {
                        Text("Drive · ~${drive.minutes} min", fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                        Caption(drive.source, size = 12)
                    }
                    drive.departAt?.let { Caption("Leave ${Clock.time(it)}") }
                }
            }
            preview.transit?.let { transit ->
                Caption("Scheduled buses & trains")
                transit.itineraries.take(3).forEach { ItineraryRow(it, draft.itinerary?.id == it.id) { draft.choose(it) } }
            }
        }
    }
}

@Composable
private fun ItineraryRow(itinerary: TransitItinerary, selected: Boolean, onSelect: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clip(Small)
            .background(if (selected) Brand.mint.copy(alpha = 0.16f) else palette.background)
            .border(if (selected) 1.5.dp else 1.dp, if (selected) Brand.mintDeep else palette.border, Small)
            .clickable(role = Role.RadioButton, onClick = onSelect).padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                itinerary.agency?.let { Caption(it, size = 12, maxLines = 1) }
                itinerary.transitLegs.take(3).forEach { leg ->
                    val fill = hexColor(leg.colorHex) ?: when (leg.mode) {
                        TransitMode.BUS -> Brand.cobalt
                        TransitMode.SUBWAY, TransitMode.RAIL -> Brand.berry
                        TransitMode.TRAM -> Brand.mintDeep
                        TransitMode.FERRY -> Brand.cobaltDeep
                        else -> palette.textSecondary
                    }
                    Text(
                        leg.badge, Modifier.background(fill, CircleShape).padding(horizontal = 8.dp, vertical = 3.dp),
                        color = hexColor(leg.textColorHex) ?: Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                    )
                }
            }
            Text(
                "Leave ${Clock.time(itinerary.startAt)} → ${Clock.time(itinerary.endAt)} · ${itinerary.durationMinutes} min",
                fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
            )
            itinerary.transitLegs.first().let { leg ->
                if (!leg.fromName.isNullOrEmpty()) {
                    Caption("Board at ${leg.fromName}" + if (leg.headsign.isNullOrEmpty()) "" else " → ${leg.headsign}", maxLines = 1)
                }
            }
        }
        Icon(
            if (selected) Icons.Filled.CheckCircle else Icons.Outlined.Circle, if (selected) "Selected" else null,
            tint = if (selected) Brand.mintDeep else palette.border,
        )
    }
}

/** A still OpenStreetMap view centred on the destination. */
@Composable
private fun MapPreview(at: Coordinate, travel: TravelService) {
    val zoom = 15
    val scale = 1 shl zoom
    val x = (at.longitude + 180) / 360 * scale
    val y = (1 - asinh(tan(at.latitude * PI / 180)) / PI) / 2 * scale
    // 2x2 tiles around the point always leave it at least half a tile from every edge.
    val left = floor(x - 0.5).toInt()
    val top = floor(y - 0.5).toInt()
    val tiles = remember(at) { mutableStateMapOf<Pair<Int, Int>, Bitmap>() }
    LaunchedEffect(at) {
        for (dx in 0..1) for (dy in 0..1) launch { travel.tile(zoom, left + dx, top + dy)?.let { tiles[dx to dy] = it } }
    }
    Box(Modifier.fillMaxWidth().height(150.dp).clip(Small).background(palette.border)) {
        Canvas(Modifier.fillMaxSize()) {
            val tile = size.width.toInt()
            val originX = size.width / 2 - ((x - left) * tile).toFloat()
            val originY = size.height / 2 - ((y - top) * tile).toFloat()
            for ((position, bitmap) in tiles) {
                drawImage(
                    bitmap.asImageBitmap(),
                    dstOffset = IntOffset((originX + position.first * tile).toInt(), (originY + position.second * tile).toInt()),
                    dstSize = IntSize(tile, tile),
                )
            }
        }
        Icon(Icons.Filled.Place, "Destination on map", Modifier.align(Alignment.Center).offset(y = (-16).dp).size(36.dp), tint = Brand.berryDeep)
        Text(
            "© OpenStreetMap contributors",
            Modifier.align(Alignment.BottomEnd).background(Color.White.copy(alpha = 0.8f)).padding(horizontal = 4.dp),
            color = Color.Black, fontSize = 10.sp, lineHeight = 14.sp,
        )
    }
}

@Composable
private fun QuestionsStep(draft: EventDraft) {
    LargeTitle("A few quick details")
    draft.builtIn?.questions.orEmpty().forEach { question ->
        Card {
            Text(question.text, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            question.options.chunked(2).forEach { pair ->
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    pair.forEach { option ->
                        ChoiceChip(option, draft.answers[question] == option, Modifier.weight(1f).fillMaxHeight()) { draft.answer(question, option) }
                    }
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}

@Composable
private fun ReviewStep(draft: EventDraft) {
    Card {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTile(Icons.Filled.Check, palette.success, 54.dp)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                val total = draft.tasks.totalMinutes
                Text("Ready in ${if (total == 0) "0 min" else Clock.countdown(total * MINUTE_MS, 0)}", fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Text("Start at ${Clock.time(draft.startAt)}", color = palette.accent, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Caption(if (draft.bufferMinutes > 0) "Finish ${draft.bufferMinutes} min early" else "Finish at your arrival time")
            }
        }
        if (draft.tasks.isNotEmpty() && draft.startAt < System.currentTimeMillis()) {
            IconText(Icons.Filled.Warning, "This start time has already passed.", Brand.coralDeep, size = 14, maxLines = 2)
        }
    }
    draft.warning?.let { Card { IconText(Icons.Filled.Info, it, palette.text, size = 14, maxLines = 4) } }
    draft.estimate?.let { EstimateCard(it, draft) }
    TaskEditor(draft.tasks) { draft.tasks = it }
}

@Composable
private fun EstimateCard(estimate: TravelEstimate, draft: EventDraft) {
    Card {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            IconTile(estimate.mode.icon, if (estimate.mode == TravelMode.TRANSIT) palette.accent else Brand.cobalt, 36.dp)
            Column {
                Text(if (estimate.itineraries.isEmpty()) "Travel estimate" else "Choose your transit option", fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                Caption(estimate.source)
            }
        }
        if (estimate.itineraries.isEmpty()) {
            val leave = estimate.departAt?.let { " · Leave ${Clock.time(it)}" }.orEmpty()
            Text("${estimate.minutes} min$leave", fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        } else {
            estimate.itineraries.forEach { ItineraryRow(it, draft.itinerary?.id == it.id) { draft.choose(it) } }
        }
    }
}
