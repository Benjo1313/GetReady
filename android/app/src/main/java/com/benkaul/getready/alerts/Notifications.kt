package com.benkaul.getready.alerts

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.net.toUri
import com.benkaul.getready.MainActivity
import com.benkaul.getready.R
import com.benkaul.getready.logic.AlertPriority
import com.benkaul.getready.logic.AlertSettings
import com.benkaul.getready.logic.Clock
import com.benkaul.getready.logic.Event
import com.benkaul.getready.logic.effectiveStart
import com.benkaul.getready.logic.isComplete
import com.benkaul.getready.logic.nextCheckpoint

private const val BERRY = 0xFFA64AC9.toInt()

class Notifications(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    init {
        // Sound and priority belong to the channel on Android, so each combination has its own.
        fun channel(id: String, name: String, importance: Int, silent: Boolean = false) =
            NotificationChannel(id, name, importance).apply { if (silent) setSound(null, null) }
        manager.createNotificationChannels(
            listOf(
                channel("start", "Task starting", NotificationManager.IMPORTANCE_HIGH),
                channel("end_normal", "Task ending", NotificationManager.IMPORTANCE_DEFAULT),
                channel("end_normal_silent", "Task ending (silent)", NotificationManager.IMPORTANCE_DEFAULT, true),
                channel("end_high", "Task ending, high priority", NotificationManager.IMPORTANCE_HIGH),
                channel("end_high_silent", "Task ending, high priority (silent)", NotificationManager.IMPORTANCE_HIGH, true),
                channel("countdown", "Current task countdown", NotificationManager.IMPORTANCE_LOW),
                channel("alarm", "Full-screen alarms", NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(
                        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
                        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build(),
                    )
                    enableVibration(true)
                },
            ),
        )
    }

    val enabled: Boolean
        get() = manager.areNotificationsEnabled() &&
            (Build.VERSION.SDK_INT < 33 ||
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)

    val canShowFullScreen: Boolean
        get() = enabled && (Build.VERSION.SDK_INT < 34 || manager.canUseFullScreenIntent())

    fun showAlert(eventId: String, checkpointId: String, taskName: String, role: AlertRole, settings: AlertSettings) {
        val channel = when {
            role == AlertRole.START -> "start"
            settings.priority == AlertPriority.HIGH -> "end_high"
            else -> "end_normal"
        } + if (role != AlertRole.START && !settings.playSound) "_silent" else ""
        val text = when (role) {
            AlertRole.START -> "Time to start"
            AlertRole.WARNING -> "About to end"
            else -> "Has ended"
        }
        manager.notify(
            alertTag(checkpointId, role), 0,
            builder(channel, eventId).setContentTitle(taskName).setContentText(text).setAutoCancel(true).build(),
        )
    }

    fun showAlarm(eventId: String, checkpointId: String, taskName: String) {
        val screen = PendingIntent.getActivity(
            context, 0, AlarmActivity.intent(context, checkpointId, taskName),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, StopAlarmReceiver::class.java).setData("getready://stop/$checkpointId".toUri()),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = builder("alarm", eventId)
            .setContentTitle("$taskName — Time's up")
            .setContentText("Tap Stop to silence")
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setFullScreenIntent(screen, true)
            .setOngoing(true)
            .setDeleteIntent(stop)
            .setTimeoutAfter(5 * 60_000L)
            .addAction(0, "Stop", stop)
            .build()
        notification.flags = notification.flags or Notification.FLAG_INSISTENT
        manager.notify(alertTag(checkpointId, AlertRole.EXPIRATION), 0, notification)
    }

    fun cancelAlert(checkpointId: String, role: AlertRole) = manager.cancel(alertTag(checkpointId, role), 0)

    /** Drops reminders for finished tasks and shows the live countdown while the plan is running. */
    fun refresh(event: Event, now: Long = System.currentTimeMillis()) {
        for (task in event.checkpoints) if (task.isCompleted) {
            cancelAlert(task.id, AlertRole.START)
            cancelAlert(task.id, AlertRole.WARNING)
        }
        val current = event.nextCheckpoint
        if (event.startedAt == null || current == null || now >= event.arrivalAt) return cancelCountdown(event.id)
        val next = event.checkpoints.dropWhile { it.id != current.id }.drop(1).firstOrNull { !it.isCompleted }
        val detail = listOfNotNull(
            "${Clock.time(event.effectiveStart(current))} - ${Clock.time(current.endAt)}",
            next?.let { "Next: ${it.name}" },
            "Arrive by ${Clock.time(event.arrivalAt)}",
        ).joinToString(" · ")
        manager.notify(
            "countdown-${event.id}", 0,
            builder("countdown", event.id)
                .setContentTitle(current.name)
                .setContentText(detail)
                .setStyle(NotificationCompat.BigTextStyle().bigText(detail))
                .setSubText(event.name)
                .setWhen(current.endAt).setShowWhen(true)
                .setUsesChronometer(true).setChronometerCountDown(true)
                .setOngoing(true).setOnlyAlertOnce(true)
                .setCategory(NotificationCompat.CATEGORY_PROGRESS)
                .build(),
        )
    }

    fun cancelCountdown(eventId: String) = manager.cancel("countdown-$eventId", 0)

    private fun alertTag(checkpointId: String, role: AlertRole) = "$checkpointId-$role"

    private fun builder(channel: String, eventId: String) = NotificationCompat.Builder(context, channel)
        .setSmallIcon(R.drawable.ic_notification)
        .setColor(BERRY)
        .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
        .setContentIntent(
            PendingIntent.getActivity(
                context, 0, MainActivity.intent(context, eventId),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
}
