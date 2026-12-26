package com.benkaul.getready.ui

import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import com.benkaul.getready.app
import com.benkaul.getready.logic.AlertSettings
import com.benkaul.getready.logic.BuiltInTemplate
import com.benkaul.getready.logic.Event
import com.benkaul.getready.logic.Template
import com.benkaul.getready.logic.autoAdvance
import com.benkaul.getready.logic.completeCurrent
import com.benkaul.getready.logic.startIfDue
import com.benkaul.getready.logic.toggle

sealed interface Screen {
    data object Onboarding : Screen
    data object Home : Screen
    data object Create : Screen
    data object Settings : Screen
    data class Active(val eventId: String) : Screen
    /** [eventId] saves that event's tasks as a template; null starts a blank one. */
    data class EditTemplate(val eventId: String?, val back: Screen) : Screen
}

class AppViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application.app
    val store = app.store
    val preferences = app.preferences
    val travel = app.travel
    val notifications = app.notifications

    var screen: Screen by mutableStateOf(if (preferences.hasOnboarded) Screen.Home else Screen.Onboarding)
        private set
    var draft by mutableStateOf(EventDraft(travel))
        private set

    fun show(target: Screen) {
        screen = target
    }

    fun finishOnboarding() {
        preferences.hasOnboarded = true
        screen = Screen.Home
    }

    fun create(builtIn: BuiltInTemplate? = null, template: Template? = null) {
        draft = EventDraft(travel).apply {
            template?.let(::select)
            builtIn?.let(::select)
        }
        screen = Screen.Create
    }

    fun save(draft: EventDraft) {
        val event = draft.buildEvent()
        store.update { it.copy(events = (it.events + event).sortedBy(Event::arrivalAt)) }
        app.alerts.sync(event)
        screen = Screen.Home
    }

    fun delete(event: Event) {
        app.alerts.remove(event)
        store.update { data -> data.copy(events = data.events.filter { it.id != event.id }) }
    }

    /** Keeps an open plan in step with the clock; pending alerts are left to fire on their own. */
    fun tick(eventId: String, now: Long) {
        val before = store.event(eventId) ?: return
        val after = before.startIfDue(now).autoAdvance(now)
        if (after != before) store.updateEvent(eventId) { after }?.let(notifications::refresh)
    }

    fun startEarly(eventId: String) = change(eventId) { it.copy(startedAt = System.currentTimeMillis()) }
    fun completeCurrent(eventId: String) = change(eventId) { it.completeCurrent(System.currentTimeMillis()) }
    fun toggle(eventId: String, checkpointId: String) = change(eventId) { it.toggle(checkpointId) }

    private fun change(eventId: String, transform: (Event) -> Event) {
        store.updateEvent(eventId, transform)?.let(app.alerts::sync)
    }

    fun saveTemplate(template: Template) = store.update { data ->
        data.copy(templates = (data.templates + template).sortedBy { it.name.lowercase() })
    }

    fun delete(template: Template) = store.update { data ->
        data.copy(templates = data.templates.filter { it.id != template.id })
    }

    fun setSettings(settings: AlertSettings) {
        preferences.setSettings(settings)
        rescheduleAll()
    }

    fun rescheduleAll() = app.alerts.restoreAll()
}
