package com.benkaul.getready.logic

import kotlin.math.floor

enum class RecoveryStatus { ON_TRACK, SLIGHTLY_BEHIND, BEHIND, TOO_LATE }

data class RecoverySuggestion(
    val status: RecoveryStatus,
    val minutesBehind: Int,
    val estimatedArrival: Long,
    val skippedTasks: List<String>,
    val keepTasks: List<String>,
    val message: String,
)

object CheckpointProgress {
    private val nonSkippableWords = listOf(
        "travel", "leave", "depart", "airport", "security", "gate", "check in", "drop bags", "arrival",
    )

    fun fraction(checkpoint: Checkpoint, effectiveStart: Long, now: Long): Float {
        val total = checkpoint.endAt - effectiveStart
        if (total <= 0) return 1f
        return ((now - effectiveStart).toFloat() / total).coerceIn(0f, 1f)
    }

    fun remaining(checkpoint: Checkpoint, now: Long): String {
        val seconds = (checkpoint.endAt - now) / 1000
        return when {
            seconds <= 0 -> ""
            seconds < 60 -> "< 1 min left"
            else -> "${seconds / 60} min left"
        }
    }

    fun recovery(event: Event, now: Long): RecoverySuggestion {
        val deadline = event.arrivalAt
        val remaining = event.checkpoints.filter { !it.isCompleted }.sortedBy { it.startAt }
        if (remaining.isEmpty()) {
            return RecoverySuggestion(
                RecoveryStatus.ON_TRACK, 0, deadline, emptyList(), emptyList(), "All done — enjoy your event!",
            )
        }

        val plannedArrival = now + remaining.sumOf { it.durationMinutes } * MINUTE_MS
        val overrun = maxOf(0L, plannedArrival - deadline)
        val minutesBehind = if (overrun == 0L) 0 else (floor(overrun / 1000.0 + 59) / 60).toInt()

        // The shortest optional task that wins back the whole overrun.
        val skip = if (overrun == 0L) null else remaining
            .filter { task -> nonSkippableWords.none { it in task.name.lowercase() } }
            .sortedBy { it.durationMinutes }
            .firstOrNull { it.durationMinutes * MINUTE_MS >= overrun }
        val keep = remaining.filter { it.id != skip?.id }.map { it.name }
        val estimatedArrival = plannedArrival - (skip?.durationMinutes ?: 0) * MINUTE_MS

        val status = when {
            overrun == 0L -> RecoveryStatus.ON_TRACK
            estimatedArrival <= deadline || overrun <= 5 * MINUTE_MS -> RecoveryStatus.SLIGHTLY_BEHIND
            overrun > 30 * MINUTE_MS -> RecoveryStatus.TOO_LATE
            else -> RecoveryStatus.BEHIND
        }

        val behind = if (minutesBehind == 1) "1 minute" else "$minutesBehind minutes"
        val base = when (status) {
            RecoveryStatus.ON_TRACK -> "You're on track."
            RecoveryStatus.SLIGHTLY_BEHIND -> "You're a little behind, but still close."
            RecoveryStatus.BEHIND -> "You're $behind behind."
            RecoveryStatus.TOO_LATE -> "You're $behind behind. Consider changing the plan."
        }
        val message = when {
            skip != null -> "$base Skip \"${skip.name}\" and keep ${readableList(keep)}."
            status != RecoveryStatus.ON_TRACK -> "$base Keep ${readableList(keep)}."
            else -> base
        }
        return RecoverySuggestion(status, minutesBehind, estimatedArrival, listOfNotNull(skip?.name), keep, message)
    }

    private fun readableList(items: List<String>): String {
        val quoted = items.map { "\"$it\"" }
        return when (quoted.size) {
            0 -> "the remaining tasks"
            1 -> quoted[0]
            2 -> "${quoted[0]} and ${quoted[1]}"
            else -> quoted.dropLast(1).joinToString(", ") + ", and ${quoted.last()}"
        }
    }
}
