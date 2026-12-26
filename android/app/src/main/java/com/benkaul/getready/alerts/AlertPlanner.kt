package com.benkaul.getready.alerts

import com.benkaul.getready.logic.AlertSettings
import com.benkaul.getready.logic.Event
import com.benkaul.getready.logic.MINUTE_MS
import com.benkaul.getready.logic.WarningLeadTime

enum class AlertRole { START, WARNING, EXPIRATION, ARRIVAL }

data class AlertPlan(
    val eventId: String,
    /** The event's own id for [AlertRole.ARRIVAL]. */
    val checkpointId: String,
    val taskName: String,
    val role: AlertRole,
    val fireAt: Long,
    val fullScreen: Boolean = false,
)

/** Every future alert for the unfinished tasks of [event]. */
fun planAlerts(event: Event, settings: AlertSettings, now: Long): List<AlertPlan> = buildList {
    for (task in event.checkpoints) {
        if (task.isCompleted) continue
        fun plan(role: AlertRole, at: Long, fullScreen: Boolean = false) {
            if (at > now) add(AlertPlan(event.id, task.id, task.name, role, at, fullScreen))
        }
        plan(AlertRole.START, task.startAt)
        if (!settings.expirationAlerts) continue
        if (settings.warningLeadTime != WarningLeadTime.OFF) {
            plan(AlertRole.WARNING, task.endAt - settings.warningLeadTime.minutes * MINUTE_MS)
        }
        plan(AlertRole.EXPIRATION, task.endAt, fullScreen = settings.fullScreenAlarms && settings.playSound)
    }
    // Clears the countdown notification even when tasks are left unfinished.
    if (event.arrivalAt > now) {
        add(AlertPlan(event.id, event.id, event.name, AlertRole.ARRIVAL, event.arrivalAt))
    }
}
