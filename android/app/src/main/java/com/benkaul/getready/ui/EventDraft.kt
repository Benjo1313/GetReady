package com.benkaul.getready.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.benkaul.getready.logic.Answer
import com.benkaul.getready.logic.BuiltInTemplate
import com.benkaul.getready.logic.Clock
import com.benkaul.getready.logic.Event
import com.benkaul.getready.logic.MINUTE_MS
import com.benkaul.getready.logic.Question
import com.benkaul.getready.logic.QuestionnaireRules
import com.benkaul.getready.logic.TaskDefinition
import com.benkaul.getready.logic.Template
import com.benkaul.getready.logic.TravelMode
import com.benkaul.getready.logic.scheduleBackward
import com.benkaul.getready.logic.totalMinutes
import com.benkaul.getready.travel.Coordinate
import com.benkaul.getready.travel.Place
import com.benkaul.getready.travel.TransitItinerary
import com.benkaul.getready.travel.TravelEstimate
import com.benkaul.getready.travel.TravelPreview
import com.benkaul.getready.travel.TravelService
import kotlinx.coroutines.delay
import java.io.IOException
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit

enum class CreateStep(val title: String) {
    TEMPLATE("New Event"), DETAILS("Details"), QUESTIONS("Personalise"), REVIEW("Review Tasks")
}

private val travelTaskNames = setOf("Travel", "Travel to airport")

/** The event being created, from template choice to final task list. */
class EventDraft(private val travel: TravelService) {
    var step by mutableStateOf(CreateStep.TEMPLATE)
    var name by mutableStateOf("")
    var arrivalAt by mutableLongStateOf(defaultArrival())
        private set
    var bufferMinutes by mutableIntStateOf(10)
    var tasks by mutableStateOf(emptyList<TaskDefinition>())
    var builtIn by mutableStateOf<BuiltInTemplate?>(null)
        private set
    var answers by mutableStateOf(emptyMap<Question, String>())
        private set

    var query by mutableStateOf("")
        private set
    var suggestions by mutableStateOf(emptyList<Place>())
        private set
    var searchFailed by mutableStateOf(false)
        private set
    var address by mutableStateOf<String?>(null)
        private set
    var coordinate by mutableStateOf<Coordinate?>(null)
        private set

    var preview by mutableStateOf<TravelPreview?>(null)
        private set
    var isLoadingPreview by mutableStateOf(false)
        private set
    var estimate by mutableStateOf<TravelEstimate?>(null)
        private set
    var itinerary by mutableStateOf<TransitItinerary?>(null)
        private set
    var warning by mutableStateOf<String?>(null)
    var isBusy by mutableStateOf(false)
        private set

    val deadline: Long get() = arrivalAt - maxOf(0, bufferMinutes) * MINUTE_MS
    val startAt: Long get() = deadline - tasks.totalMinutes * MINUTE_MS
    val allAnswered: Boolean get() = builtIn?.questions.orEmpty().let { it.isNotEmpty() && it.all { q -> q in answers } }

    fun select(template: BuiltInTemplate) {
        if (name.isBlank()) name = template.title
        tasks = template.tasks
        builtIn = template
        answers = emptyMap()
        step = CreateStep.DETAILS
    }

    fun select(template: Template) {
        name = template.name
        tasks = template.tasks
        bufferMinutes = maxOf(0, template.bufferMinutes)
        builtIn = null
        query = template.location.orEmpty()
        address = template.location
        coordinate = if (template.latitude != null && template.longitude != null) {
            Coordinate(template.latitude, template.longitude)
        } else null
        step = CreateStep.DETAILS
    }

    fun startFromScratch() {
        name = ""
        tasks = emptyList()
        builtIn = null
        step = CreateStep.DETAILS
    }

    fun back() {
        step = when (step) {
            CreateStep.TEMPLATE, CreateStep.DETAILS -> CreateStep.TEMPLATE
            CreateStep.QUESTIONS -> CreateStep.DETAILS
            CreateStep.REVIEW -> if (builtIn != null) CreateStep.QUESTIONS else CreateStep.DETAILS
        }
    }

    fun setArrival(at: Long) {
        val snapped = Math.floorDiv(at, MINUTE_MS) * MINUTE_MS
        arrivalAt = maxOf(snapped, System.currentTimeMillis() + MINUTE_MS)
    }

    fun answer(question: Question, option: String) {
        answers = answers + (question to option)
    }

    // Destination

    fun editQuery(text: String) {
        if (text == query) return
        query = text
        address = null
        clearRoute()
    }

    fun clearDestination() {
        query = ""
        address = null
        clearRoute()
    }

    private fun clearRoute() {
        coordinate = null
        suggestions = emptyList()
        preview = null
        estimate = null
        itinerary = null
    }

    suspend fun search() {
        searchFailed = false
        if (coordinate != null || query.isBlank()) return
        delay(300)
        try {
            suggestions = travel.search(query.trim())
        } catch (_: IOException) {
            searchFailed = true
        } catch (_: IllegalArgumentException) { // malformed response
            searchFailed = true
        }
    }

    fun choose(place: Place) {
        query = place.title
        address = place.address
        suggestions = emptyList()
        coordinate = Coordinate(place.latitude, place.longitude)
    }

    suspend fun loadPreview() {
        val to = coordinate ?: return
        isLoadingPreview = true
        try {
            delay(300)
            val loaded = travel.preview(to, deadline)
            preview = loaded
            if (loaded?.transit?.itineraries.orEmpty().none { it.id == itinerary?.id }) itinerary = null
        } finally {
            isLoadingPreview = false
        }
    }

    fun choose(option: TransitItinerary) {
        itinerary = option
        setTravelMinutes(option.requiredMinutes(deadline))
    }

    // Steps

    suspend fun continueFromDetails() {
        if (builtIn != null) {
            step = CreateStep.QUESTIONS
            return
        }
        busy {
            // A plan without questions uses the picked departure, otherwise driving.
            applyTravel(if (itinerary != null) TravelMode.TRANSIT else TravelMode.DRIVING)
        }
        step = CreateStep.REVIEW
    }

    suspend fun continueFromQuestions() {
        val template = builtIn ?: return
        val given = template.questions.mapNotNull { q -> answers[q]?.let { Answer(q, it) } }
        tasks = QuestionnaireRules.adjustedTasks(template, given)
        busy { applyTravel(QuestionnaireRules.travelMode(given)) }
        step = CreateStep.REVIEW
    }

    private suspend fun busy(work: suspend () -> Unit) {
        isBusy = true
        try {
            work()
        } finally {
            isBusy = false
        }
    }

    /** Replaces the travel task's default length with a real route when a destination was picked. */
    private suspend fun applyTravel(mode: TravelMode) {
        estimate = null
        warning = null
        if (mode != TravelMode.TRANSIT) itinerary = null
        val to = coordinate ?: return
        if (tasks.none { it.name in travelTaskNames }) return

        val picked = itinerary
        val previewed = preview?.transit
        if (picked != null && previewed != null) {
            estimate = previewed
            setTravelMinutes(picked.requiredMinutes(deadline))
            return
        }
        val result = travel.estimate(to, mode, deadline)
        if (result == null) {
            itinerary = null
            warning = when {
                !travel.hasLocationPermission ->
                    "Location isn't allowed, so travel time is the template's estimate. Check it below."
                mode == TravelMode.TRANSIT ->
                    "No transit trip was found for that time, so travel time is the template's estimate. Check it below."
                else -> "Couldn't get a travel time, so it's the template's estimate. Check it below."
            }
            return
        }
        estimate = result
        itinerary = result.itineraries.firstOrNull()
        setTravelMinutes(result.minutes)
    }

    private fun setTravelMinutes(minutes: Int) {
        val index = tasks.indexOfFirst { it.name in travelTaskNames }
        if (index >= 0) tasks = tasks.toMutableList().also { it[index] = it[index].copy(minutes = minutes) }
    }

    fun buildEvent(): Event {
        val place = (address ?: query).trim().ifEmpty { null }
        val route = estimate
        val summary = itinerary?.summary ?: route?.let {
            when (it.mode) {
                TravelMode.WALKING -> "~${it.minutes} min walk"
                TravelMode.TRANSIT -> it.departAt?.let { depart ->
                    "Transit · Leave ${Clock.time(depart)} (~${it.minutes} min)"
                } ?: "~${it.minutes} min transit"
                TravelMode.DRIVING -> "~${it.minutes} min drive"
            }
        }
        return Event(
            name = name.trim(),
            arrivalAt = arrivalAt,
            location = place,
            latitude = if (place == null) null else coordinate?.latitude,
            longitude = if (place == null) null else coordinate?.longitude,
            bufferMinutes = maxOf(0, bufferMinutes),
            travelSummary = if (place == null) null else summary,
            travelMode = if (place == null) null else route?.mode,
            checkpoints = scheduleBackward(tasks.map { it.copy(name = it.name.trim().ifEmpty { "Task" }) }, deadline),
        )
    }

    companion object {
        /** Two hours from now, rounded up to five minutes. */
        fun defaultArrival(now: Long = System.currentTimeMillis()): Long {
            val base = Instant.ofEpochMilli(now + 120 * MINUTE_MS)
                .atZone(ZoneId.systemDefault())
                .truncatedTo(ChronoUnit.MINUTES)
            val toAdd = (5 - base.minute % 5) % 5
            return base.plusMinutes(toAdd.toLong()).toInstant().toEpochMilli()
        }
    }
}
