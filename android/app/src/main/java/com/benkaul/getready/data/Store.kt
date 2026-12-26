package com.benkaul.getready.data

import com.benkaul.getready.logic.Event
import com.benkaul.getready.logic.Template
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.SerializationException
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption

@Serializable
data class AppData(val events: List<Event> = emptyList(), val templates: List<Template> = emptyList())

/** Events and templates, kept in one small JSON file that is replaced atomically. */
class Store(private val file: File) {
    private val json = Json { ignoreUnknownKeys = true }
    private val state = MutableStateFlow(load())
    val data: StateFlow<AppData> = state.asStateFlow()

    fun event(id: String): Event? = state.value.events.firstOrNull { it.id == id }

    @Synchronized
    fun update(transform: (AppData) -> AppData) {
        val next = transform(state.value)
        if (next == state.value) return
        val temp = File(file.path + ".tmp")
        temp.writeText(json.encodeToString(AppData.serializer(), next))
        Files.move(temp.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        state.value = next
    }

    /** Applies [transform] to one event and returns the stored result, or null if it no longer exists. */
    fun updateEvent(id: String, transform: (Event) -> Event): Event? {
        update { data -> data.copy(events = data.events.map { if (it.id == id) transform(it) else it }) }
        return event(id)
    }

    private fun load(): AppData {
        if (!file.exists()) return AppData()
        return try {
            json.decodeFromString(AppData.serializer(), file.readText())
        } catch (_: SerializationException) {
            // Keep the unreadable file for recovery rather than overwriting it.
            file.renameTo(File(file.path + ".unreadable"))
            AppData()
        }
    }
}
