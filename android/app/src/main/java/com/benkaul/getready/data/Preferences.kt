package com.benkaul.getready.data

import android.content.Context
import androidx.core.content.edit
import com.benkaul.getready.logic.AlertSettings
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

@Serializable
data class DiagnosticEntry(val at: Long, val message: String)

class Preferences(context: Context) {
    private val prefs = context.getSharedPreferences("getready", Context.MODE_PRIVATE)
    private val json = Json { ignoreUnknownKeys = true; coerceInputValues = true }
    private val entrySerializer = ListSerializer(DiagnosticEntry.serializer())

    private val settingsState = MutableStateFlow(
        prefs.getString("alertSettings", null)?.let { json.decodeFromString(AlertSettings.serializer(), it) }
            ?: AlertSettings(),
    )
    val settings: StateFlow<AlertSettings> = settingsState.asStateFlow()

    private val diagnosticsState = MutableStateFlow(
        prefs.getString("diagnostics", null)?.let { json.decodeFromString(entrySerializer, it) }.orEmpty(),
    )
    /** Newest first. */
    val diagnostics: StateFlow<List<DiagnosticEntry>> = diagnosticsState.asStateFlow()

    var hasOnboarded: Boolean
        get() = prefs.getBoolean("hasOnboarded", false)
        set(value) = prefs.edit { putBoolean("hasOnboarded", value) }

    fun setSettings(value: AlertSettings) {
        prefs.edit { putString("alertSettings", json.encodeToString(AlertSettings.serializer(), value)) }
        settingsState.value = value
    }

    fun record(message: String) =
        setDiagnostics((listOf(DiagnosticEntry(System.currentTimeMillis(), message)) + diagnosticsState.value).take(50))

    fun clearDiagnostics() = setDiagnostics(emptyList())

    @Synchronized
    private fun setDiagnostics(entries: List<DiagnosticEntry>) {
        prefs.edit { putString("diagnostics", json.encodeToString(entrySerializer, entries)) }
        diagnosticsState.value = entries
    }
}
