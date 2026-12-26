package com.benkaul.getready.logic

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter

/** Time text that follows the phone's 12/24-hour setting, set by the app whenever it comes to the front. */
object Clock {
    @Volatile var is24Hour = false

    fun time(at: Long): String = format(at, if (is24Hour) "HH:mm" else "h:mm a")

    fun date(at: Long): String = format(at, "EEE, MMM d")

    /** "" today, "Tomorrow" tomorrow, otherwise a short date. */
    fun dayPrefix(at: Long, now: Long): String {
        val days = localDate(at).toEpochDay() - localDate(now).toEpochDay()
        return when (days) {
            0L -> ""
            1L -> "Tomorrow"
            else -> date(at)
        }
    }

    fun countdown(at: Long, now: Long): String {
        val minutes = (at - now + MINUTE_MS - 1) / MINUTE_MS
        val days = minutes / 1440
        val hours = minutes / 60 % 24
        return when {
            days > 0 -> if (hours > 0) "$days d $hours hr" else "$days d"
            hours > 0 -> if (minutes % 60 > 0) "$hours hr ${minutes % 60} min" else "$hours hr"
            else -> "$minutes min"
        }
    }

    fun zoned(at: Long): ZonedDateTime = Instant.ofEpochMilli(at).atZone(ZoneId.systemDefault())

    private fun localDate(at: Long): LocalDate = zoned(at).toLocalDate()

    private fun format(at: Long, pattern: String): String = zoned(at).format(DateTimeFormatter.ofPattern(pattern))
}
