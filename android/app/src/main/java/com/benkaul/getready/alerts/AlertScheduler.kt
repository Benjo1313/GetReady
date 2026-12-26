package com.benkaul.getready.alerts

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.net.toUri
import com.benkaul.getready.MainActivity
import com.benkaul.getready.app
import com.benkaul.getready.data.Preferences
import com.benkaul.getready.data.Store
import com.benkaul.getready.logic.Clock
import com.benkaul.getready.logic.Event
import com.benkaul.getready.logic.autoAdvance
import com.benkaul.getready.logic.startIfDue

private const val EXTRA_EVENT = "event"
private const val EXTRA_CHECKPOINT = "checkpoint"
private const val EXTRA_NAME = "name"
private const val EXTRA_ROLE = "role"

class AlertScheduler(
    private val context: Context,
    private val store: Store,
    private val preferences: Preferences,
    private val notifications: Notifications,
) {
    private val alarms = context.getSystemService(AlarmManager::class.java)

    private val canScheduleExact: Boolean
        get() = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()

    /** Replaces every pending alert for [event] with what its current state needs. */
    fun sync(event: Event) {
        cancelPending(event)
        val plans = planAlerts(event, preferences.settings.value, System.currentTimeMillis())
        plans.forEach(::schedule)
        if (plans.isNotEmpty()) {
            val fullScreen = plans.count { it.fullScreen }
            preferences.record(
                "${event.name}: ${plans.size} alerts set, $fullScreen full-screen, next at ${Clock.time(plans.minOf { it.fireAt })}" +
                    if (canScheduleExact) "" else " (exact alarms not allowed, may be late)",
            )
        }
        notifications.refresh(event)
    }

    /** Catches every plan up with the clock and re-arms its alerts, e.g. after a restart. */
    fun restoreAll() {
        val now = System.currentTimeMillis()
        store.update { data -> data.copy(events = data.events.map { it.startIfDue(now).autoAdvance(now) }) }
        store.data.value.events.filter { it.arrivalAt > now }.forEach(::sync)
    }

    fun remove(event: Event) {
        cancelPending(event)
        for (task in event.checkpoints) AlertRole.entries.forEach { notifications.cancelAlert(task.id, it) }
        notifications.cancelCountdown(event.id)
    }

    private fun cancelPending(event: Event) {
        for (id in event.checkpoints.map { it.id } + event.id) {
            for (role in AlertRole.entries) {
                PendingIntent.getBroadcast(
                    context, 0, intent(id, role), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
                )?.let(alarms::cancel)
            }
        }
    }

    private fun schedule(plan: AlertPlan) {
        val operation = PendingIntent.getBroadcast(
            context, 0,
            intent(plan.checkpointId, plan.role)
                .putExtra(EXTRA_EVENT, plan.eventId)
                .putExtra(EXTRA_CHECKPOINT, plan.checkpointId)
                .putExtra(EXTRA_NAME, plan.taskName)
                .putExtra(EXTRA_ROLE, plan.role.name),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        when {
            !canScheduleExact -> alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, plan.fireAt, operation)
            plan.fullScreen -> {
                val show = PendingIntent.getActivity(
                    context, 0, MainActivity.intent(context, plan.eventId),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                alarms.setAlarmClock(AlarmManager.AlarmClockInfo(plan.fireAt, show), operation)
            }
            else -> alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, plan.fireAt, operation)
        }
    }

    /** The data URI is what makes each task and role a separate pending alarm. */
    private fun intent(id: String, role: AlertRole) =
        Intent(context, AlertReceiver::class.java).setData("getready://alert/$id/$role".toUri())
}

class AlertReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.app
        val eventId = intent.getStringExtra(EXTRA_EVENT) ?: return
        val checkpointId = intent.getStringExtra(EXTRA_CHECKPOINT) ?: return
        val name = intent.getStringExtra(EXTRA_NAME) ?: return
        val role = AlertRole.valueOf(intent.getStringExtra(EXTRA_ROLE) ?: return)
        val now = System.currentTimeMillis()

        // Alerts are not re-synced here: that would cancel this task's end alert when the
        // next task's start alert, due at the same moment, is delivered first.
        val event = app.store.updateEvent(eventId) { it.startIfDue(now).autoAdvance(now) } ?: return
        app.notifications.refresh(event, now)

        val settings = app.preferences.settings.value
        when {
            role == AlertRole.ARRIVAL -> return
            role == AlertRole.EXPIRATION && settings.fullScreenAlarms && settings.playSound -> {
                app.notifications.showAlarm(eventId, checkpointId, name)
                app.preferences.record("Alarm fired: $name")
            }
            else -> app.notifications.showAlert(eventId, checkpointId, name, role, settings)
        }
    }
}

/** Alarms do not survive a restart or an app update. */
class RestoreReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            context.app.alerts.restoreAll()
        }
    }
}

class StopAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val checkpointId = intent.data?.lastPathSegment ?: return
        context.app.notifications.cancelAlert(checkpointId, AlertRole.EXPIRATION)
    }
}
