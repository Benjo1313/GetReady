package com.benkaul.getready.logic

import kotlinx.serialization.Serializable
import java.util.UUID

const val MINUTE_MS = 60_000L

private fun newId() = UUID.randomUUID().toString()

/** All instants are epoch milliseconds. */
@Serializable
data class Checkpoint(
    val id: String = newId(),
    val name: String,
    val startAt: Long,
    val durationMinutes: Int,
    val isCompleted: Boolean = false,
    /** Set when finished through "Done" or by running out; a manual tick leaves it null. */
    val completedAt: Long? = null,
) {
    val endAt: Long get() = startAt + durationMinutes * MINUTE_MS
}

@Serializable
enum class TravelMode { DRIVING, TRANSIT, WALKING }

@Serializable
data class Event(
    val id: String = newId(),
    val name: String,
    val arrivalAt: Long,
    val location: String? = null,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val startedAt: Long? = null,
    val bufferMinutes: Int = 0,
    val travelSummary: String? = null,
    val travelMode: TravelMode? = null,
    /** Chronological. */
    val checkpoints: List<Checkpoint> = emptyList(),
)

@Serializable
data class TaskDefinition(
    val id: String = newId(),
    val name: String,
    val minutes: Int,
)

@Serializable
data class Template(
    val id: String = newId(),
    val name: String,
    val tasks: List<TaskDefinition>,
    val bufferMinutes: Int = 0,
    val location: String? = null,
    val latitude: Double? = null,
    val longitude: Double? = null,
)

val List<TaskDefinition>.totalMinutes: Int get() = sumOf { it.minutes }

@Serializable
enum class WarningLeadTime(val minutes: Int, val label: String) {
    OFF(0, "Off"),
    ONE(1, "1 min before"),
    THREE(3, "3 min before"),
    FIVE(5, "5 min before"),
}

@Serializable
enum class AlertPriority(val label: String) { NORMAL("Normal"), HIGH("High Priority") }

@Serializable
data class AlertSettings(
    val expirationAlerts: Boolean = false,
    val warningLeadTime: WarningLeadTime = WarningLeadTime.OFF,
    val fullScreenAlarms: Boolean = false,
    val priority: AlertPriority = AlertPriority.NORMAL,
    val playSound: Boolean = true,
)
