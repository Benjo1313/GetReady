package com.benkaul.getready.logic

/** Reverse-schedules [tasks] (in execution order) so the last one ends at [deadline]. */
fun scheduleBackward(tasks: List<TaskDefinition>, deadline: Long): List<Checkpoint> {
    var cursor = deadline - tasks.totalMinutes * MINUTE_MS
    return tasks.map { task ->
        Checkpoint(name = task.name, startAt = cursor, durationMinutes = task.minutes)
            .also { cursor = it.endAt }
    }
}

val Event.nextCheckpoint: Checkpoint? get() = checkpoints.sortedBy { it.startAt }.firstOrNull { !it.isCompleted }
val Event.isComplete: Boolean get() = nextCheckpoint == null

/** Start of [checkpoint], pulled earlier when the user started early or finished the previous task early. */
fun Event.effectiveStart(checkpoint: Checkpoint): Long {
    val sorted = checkpoints.sortedBy { it.startAt }
    val index = sorted.indexOfFirst { it.id == checkpoint.id }
    if (index < 0) return checkpoint.startAt
    val earlier = if (index == 0) startedAt else sorted[index - 1].completedAt
    return minOf(checkpoint.startAt, earlier ?: checkpoint.startAt)
}

fun Event.activeCheckpoint(now: Long): Checkpoint? = checkpoints.sortedBy { it.startAt }.firstOrNull {
    val start = effectiveStart(it)
    !it.isCompleted && now >= start && now < start + it.durationMinutes * MINUTE_MS
}

fun Event.toggle(checkpointId: String): Event = copy(
    checkpoints = checkpoints.map {
        if (it.id == checkpointId) it.copy(isCompleted = !it.isCompleted, completedAt = null) else it
    },
)

fun Event.completeCurrent(at: Long): Event {
    val current = nextCheckpoint ?: return this
    return copy(
        checkpoints = checkpoints.map {
            if (it.id == current.id) it.copy(isCompleted = true, completedAt = at) else it
        },
    )
}

/** Completes leading tasks whose scheduled end has passed. Returns the same instance when nothing changed. */
fun Event.autoAdvance(now: Long): Event {
    var event = this
    while (true) {
        val current = event.nextCheckpoint ?: return event
        if (now < current.endAt) return event
        event = event.completeCurrent(current.endAt)
    }
}

/** Marks the plan as running once its first task is due. */
fun Event.startIfDue(now: Long): Event {
    val first = checkpoints.minByOrNull { it.startAt } ?: return this
    return if (startedAt == null && !isComplete && now >= first.startAt) copy(startedAt = first.startAt) else this
}
