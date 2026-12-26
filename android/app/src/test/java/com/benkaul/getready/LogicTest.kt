package com.benkaul.getready

import com.benkaul.getready.alerts.AlertRole
import com.benkaul.getready.alerts.planAlerts
import com.benkaul.getready.data.Store
import com.benkaul.getready.logic.*
import com.benkaul.getready.ui.EventDraft
import com.benkaul.getready.travel.*
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

private const val T0 = 1_800_000_000_000L
private fun min(n: Int) = n * MINUTE_MS

private fun event(vararg tasks: Pair<String, Int>, buffer: Int = 0): Event {
    val list = tasks.map { TaskDefinition(name = it.first, minutes = it.second) }
    val arrival = T0 + min(list.totalMinutes + buffer)
    return Event(
        name = "E", arrivalAt = arrival, bufferMinutes = buffer,
        checkpoints = scheduleBackward(list, arrival - min(buffer)),
    )
}

class LogicTest {
    @Test fun `schedule works backward and finishes before the buffer`() {
        val e = event("A" to 10, "B" to 20, "C" to 5, buffer = 10)
        assertEquals(listOf(T0, T0 + min(10), T0 + min(30)), e.checkpoints.map { it.startAt })
        assertEquals(e.arrivalAt - min(10), e.checkpoints.last().endAt)
        assertTrue(scheduleBackward(emptyList(), T0).isEmpty())
    }

    @Test fun `finishing early pulls the next start forward but keeps its deadline`() {
        val e = event("A" to 10, "B" to 20).completeCurrent(T0 + min(4))
        val b = e.checkpoints[1]
        assertEquals(T0 + min(4), e.effectiveStart(b))
        assertEquals(T0 + min(30), b.endAt)
        assertEquals(b.id, e.activeCheckpoint(T0 + min(5))?.id)
    }

    @Test fun `auto advance completes only tasks whose end has passed`() {
        val e = event("A" to 10, "B" to 20, "C" to 5)
        assertSame(e, e.autoAdvance(T0 + min(10) - 1))
        val advanced = e.autoAdvance(T0 + min(30))
        assertEquals("C", advanced.nextCheckpoint?.name)
        assertEquals(T0 + min(10), advanced.checkpoints[0].completedAt)
        assertTrue(e.autoAdvance(e.arrivalAt).isComplete)
    }

    @Test fun `start early changes the first effective start only`() {
        val e = event("A" to 10, "B" to 20).copy(startedAt = T0 - min(5))
        assertEquals(T0 - min(5), e.effectiveStart(e.checkpoints[0]))
        assertEquals(e.checkpoints[1].startAt, e.effectiveStart(e.checkpoints[1]))
    }

    @Test fun `recovery statuses`() {
        val e = event("Makeup" to 10, "Travel" to 60)
        assertEquals(RecoveryStatus.ON_TRACK, CheckpointProgress.recovery(e, T0).status)

        val late = CheckpointProgress.recovery(e, T0 + min(8))
        assertEquals(RecoveryStatus.SLIGHTLY_BEHIND, late.status)
        assertEquals(listOf("Makeup"), late.skippedTasks)
        assertEquals("You're a little behind, but still close. Skip \"Makeup\" and keep \"Travel\".", late.message)

        val behind = CheckpointProgress.recovery(e, T0 + min(20))
        assertEquals(RecoveryStatus.BEHIND, behind.status)
        assertEquals(20, behind.minutesBehind)
        assertTrue(behind.skippedTasks.isEmpty())

        assertEquals(RecoveryStatus.TOO_LATE, CheckpointProgress.recovery(e, T0 + min(31)).status)
    }

    @Test fun `every questionnaire answer has the intended effect`() {
        fun minutes(t: BuiltInTemplate, vararg picks: Int): Map<String, Int> {
            val answers = t.questions.zip(picks.toList()).map { (q, i) -> Answer(q, q.options[i]) }
            return QuestionnaireRules.adjustedTasks(t, answers).associate { it.name to it.minutes }
        }
        val out = minutes(BuiltInTemplate.GOING_OUT, 1, 3, 0, 2)
        assertEquals(mapOf("Pick outfit" to 10, "Shower" to 10, "Makeup" to 25, "Pack bag" to 5, "Travel" to 20), out)

        val work = minutes(BuiltInTemplate.GOING_TO_WORK, 0, 1, 2, 0, 0)
        assertEquals(8, work["Do hair"]); assertNull(work["Makeup"]); assertEquals(15, work["Eat breakfast"])

        val casual = minutes(BuiltInTemplate.CASUAL_DAY_OUT, 0, 0, 1, 0)
        assertEquals(5, casual["Do hair"]); assertEquals(5, casual["Makeup"])

        val desk = "Check in / drop bags"
        assertNull(minutes(BuiltInTemplate.CATCHING_A_FLIGHT, 0, 0, 1, 0)[desk])
        assertEquals(10, minutes(BuiltInTemplate.CATCHING_A_FLIGHT, 0, 0, 0, 0)[desk])
        assertEquals(10, minutes(BuiltInTemplate.CATCHING_A_FLIGHT, 0, 1, 1, 0)[desk])
        assertEquals(20, minutes(BuiltInTemplate.CATCHING_A_FLIGHT, 3, 1, 0, 0)[desk])
        assertEquals(45, minutes(BuiltInTemplate.CATCHING_A_FLIGHT, 3, 1, 0, 0)["Pack bags"])
    }

    @Test fun `alerts cover unfinished future tasks only`() {
        val e = event("A" to 10, "B" to 20)
        val start = planAlerts(e, AlertSettings(), T0 - 1)
        assertEquals(listOf(AlertRole.START, AlertRole.START, AlertRole.ARRIVAL), start.map { it.role })

        val full = AlertSettings(expirationAlerts = true, warningLeadTime = WarningLeadTime.FIVE, fullScreenAlarms = true)
        val plans = planAlerts(e.completeCurrent(T0 + min(5)), full, T0 + min(5))
        assertEquals(
            listOf(
                AlertRole.START to T0 + min(10), AlertRole.WARNING to T0 + min(25),
                AlertRole.EXPIRATION to T0 + min(30), AlertRole.ARRIVAL to T0 + min(30),
            ),
            plans.map { it.role to it.fireAt },
        )
        assertTrue(plans.single { it.role == AlertRole.EXPIRATION }.fullScreen)
        assertTrue(planAlerts(e, full.copy(playSound = false), T0).none { it.fullScreen })
        assertTrue(planAlerts(e, full, e.arrivalAt).isEmpty())
    }

    @Test fun `transit keeps the latest on time departures and drops walks and duplicates`() {
        fun trip(start: String, end: String, mode: String = "SUBWAY") =
            """{"startTime":"$start","endTime":"$end","legs":[{"mode":"$mode","agencyName":"Chicago Transit Authority",
               "routeShortName":"Blue","routeLongName":null,"startTime":"$start","endTime":"$end"}]}"""
        val body = """{"itineraries":[${
            listOf(
                trip("2027-01-15T10:00:00Z", "2027-01-15T10:40:00Z"),
                trip("2027-01-15T10:10:00.000Z", "2027-01-15T10:50:00Z"),
                trip("2027-01-15T10:10:00Z", "2027-01-15T10:50:00Z"),
                trip("2027-01-15T10:30:00Z", "2027-01-15T11:10:00Z"),
                trip("2027-01-15T10:00:00Z", "2027-01-15T10:20:00Z", "WALK"),
            ).joinToString()
        }]}"""
        val deadline = Instant.parse("2027-01-15T11:00:00Z").toEpochMilli()
        val result = decodeItineraries(body, deadline)
        assertEquals(listOf(50, 60), result.map { it.requiredMinutes(deadline) })
        assertTrue(result.first().summary.startsWith("CTA Blue · Leave "))
        val tooEarly = Instant.parse("2027-01-15T10:00:00Z").toEpochMilli()
        assertEquals(40, decodeItineraries(body, tooEarly).first().durationMinutes)
    }

    @Test fun `finishing a task late does not move the next start`() {
        val e = event("A" to 10, "B" to 20, "C" to 5)
        val late = e.completeCurrent(T0 + min(15))
        val b = late.checkpoints[1]
        assertEquals(b.startAt, late.effectiveStart(b))
        assertEquals("B", late.activeCheckpoint(T0 + min(16))?.name)
        assertTrue(kotlin.math.abs(CheckpointProgress.fraction(b, late.effectiveStart(b), T0 + min(20)) - 0.5f) < 0.001f)
    }

    @Test fun `ticking a task by hand does not move the next start`() {
        val e = event("A" to 10, "B" to 20)
        val skipped = e.toggle(e.checkpoints[0].id)
        assertEquals("B", skipped.nextCheckpoint?.name)
        assertEquals(skipped.checkpoints[1].startAt, skipped.effectiveStart(skipped.checkpoints[1]))
    }

    @Test fun `completing the last task finishes the plan`() {
        val e = event("A" to 10, "B" to 20)
        val done = e.completeCurrent(T0 + min(9)).completeCurrent(T0 + min(99))
        assertTrue(done.isComplete)
        assertNull(done.nextCheckpoint)
        assertSame(done, done.completeCurrent(T0 + min(120)))
    }

    @Test fun `effective start ignores checkpoints outside the event`() {
        val foreign = Checkpoint(name = "X", startAt = T0 + min(200), durationMinutes = 5)
        val e = event("A" to 10).copy(startedAt = T0 - min(5))
        assertEquals(foreign.startAt, e.effectiveStart(foreign))
    }

    @Test fun `checkpoints are considered in start order even when stored out of order`() {
        val e = event("Aaa" to 10, "Bbb" to 10, "Travel" to 60)
        val shuffled = e.copy(checkpoints = e.checkpoints.reversed())
        assertEquals("Aaa", shuffled.nextCheckpoint?.name)
        val completed = shuffled.completeCurrent(T0 + min(4))
        assertTrue(completed.checkpoints.single { it.name == "Aaa" }.isCompleted)
        assertEquals(T0 + min(4), completed.effectiveStart(completed.checkpoints.single { it.name == "Bbb" }))
        val suggestion = CheckpointProgress.recovery(shuffled, T0 + min(15))
        assertEquals(RecoveryStatus.BEHIND, suggestion.status)
        assertEquals(listOf("Aaa", "Bbb", "Travel"), suggestion.keepTasks)
    }

    @Test fun `startIfDue only marks an unfinished plan whose first task has arrived`() {
        val e = event("A" to 10, "B" to 20)
        assertSame(e, e.startIfDue(T0 - 1))
        assertEquals(T0, e.startIfDue(T0).startedAt)
        val complete = e.completeCurrent(T0).completeCurrent(T0 + min(30))
        assertSame(complete, complete.startIfDue(T0 + min(40)))
    }

    @Test fun `recovery boundaries and minute rounding`() {
        val only = event("Travel" to 60)
        assertEquals(RecoveryStatus.SLIGHTLY_BEHIND, CheckpointProgress.recovery(only, T0 + min(5)).status)
        val six = CheckpointProgress.recovery(only, T0 + min(5) + 1_000)
        assertEquals(RecoveryStatus.BEHIND, six.status)
        assertEquals(6, six.minutesBehind)
        assertEquals(RecoveryStatus.BEHIND, CheckpointProgress.recovery(only, T0 + min(30)).status)
        assertEquals(RecoveryStatus.TOO_LATE, CheckpointProgress.recovery(only, T0 + min(30) + 1_000).status)

        val e = event("Makeup" to 10, "Travel" to 60)
        val justLate = CheckpointProgress.recovery(e, T0 + 61_000)
        assertEquals(2, justLate.minutesBehind)
        assertEquals(listOf("Makeup"), justLate.skippedTasks)
    }

    @Test fun `questionnaire answers apply in order`() {
        val out = BuiltInTemplate.GOING_OUT
        fun oa(text: String, option: String): Answer {
            val q = out.questions.single { it.text == text }
            return Answer(q, option)
        }
        val dropped = QuestionnaireRules.adjustedTasks(
            out,
            listOf(oa("Will you be showering?", "No, skip it"), oa("Will you be showering?", "Yes, full shower")),
        )
        assertNull(dropped.singleOrNull { it.name == "Shower" })
        val lastWins = QuestionnaireRules.adjustedTasks(
            out,
            listOf(oa("How much time do you need for hair?", "Minimal"), oa("How much time do you need for hair?", "Full blowout")),
        )
        assertEquals(30, lastWins.single { it.name == "Do hair" }.minutes)
        val partial = QuestionnaireRules.adjustedTasks(out, listOf(oa("Will you be showering?", "Quick freshen up")))
        assertEquals(10, partial.single { it.name == "Shower" }.minutes)
        assertEquals(30, partial.single { it.name == "Do hair" }.minutes)
        assertEquals(20, partial.single { it.name == "Makeup" }.minutes)

        val flight = BuiltInTemplate.CATCHING_A_FLIGHT
        fun fa(text: String, option: String): Answer {
            val q = flight.questions.single { it.text == text }
            return Answer(q, option)
        }
        val desk = QuestionnaireRules.adjustedTasks(
            flight,
            listOf(
                fa("Have you checked in online?", "Yes, all done"),
                fa("Have you checked in online?", "No, need to check in"),
                fa("Are you checking bags?", "Yes, dropping bags at the desk"),
            ),
        )
        assertEquals(20, desk.single { it.name == "Check in / drop bags" }.minutes)
    }

    @Test fun `travel mode follows the transport answer`() {
        val out = BuiltInTemplate.GOING_OUT
        val transport = out.questions.single { it.kind == QuestionKind.TRANSPORT }
        assertEquals(TravelMode.WALKING, QuestionnaireRules.travelMode(listOf(Answer(transport, "Walking"))))
        val work = BuiltInTemplate.GOING_TO_WORK
        assertEquals(
            TravelMode.WALKING,
            QuestionnaireRules.travelMode(listOf(Answer(work.questions.single { it.kind == QuestionKind.TRANSPORT }, "Walking or cycling"))),
        )
        assertEquals(TravelMode.TRANSIT, QuestionnaireRules.travelMode(listOf(Answer(transport, "Public transit"))))
        assertEquals(TravelMode.DRIVING, QuestionnaireRules.travelMode(listOf(Answer(transport, "Driving"))))
        assertEquals(TravelMode.DRIVING, QuestionnaireRules.travelMode(emptyList()))
    }

    @Test fun `a warning due exactly now is not planned`() {
        val e = event("A" to 10)
        val settings = AlertSettings(expirationAlerts = true, warningLeadTime = WarningLeadTime.FIVE)
        val plans = planAlerts(e, settings, T0 + min(5))
        assertEquals(listOf(AlertRole.EXPIRATION, AlertRole.ARRIVAL), plans.map { it.role })
    }

    @Test fun `clock rolls over at midnight`() {
        val zone = ZoneId.systemDefault()
        val now = ZonedDateTime.of(2026, 12, 25, 23, 30, 0, 0, zone).toInstant().toEpochMilli()
        val tomorrow = ZonedDateTime.of(2026, 12, 26, 0, 30, 0, 0, zone).toInstant().toEpochMilli()
        assertEquals("", Clock.dayPrefix(now, now))
        assertEquals("Tomorrow", Clock.dayPrefix(tomorrow, now))
        assertEquals("2 min", Clock.countdown(now + 90_000, now))
        assertEquals("1 hr", Clock.countdown(now + min(60), now))
        assertEquals("1 d", Clock.countdown(now + min(24 * 60), now))
        assertEquals("1 d 1 hr", Clock.countdown(now + min(25 * 60), now))
    }

    @Test fun `default arrival mirrors the iOS rounding`() {
        val zone = ZoneId.systemDefault()
        fun at(day: Int, hour: Int, minute: Int, second: Int) =
            ZonedDateTime.of(2027, 1, day, hour, minute, second, 0, zone).toInstant().toEpochMilli()
        assertEquals(at(15, 12, 0, 0), EventDraft.defaultArrival(at(15, 10, 0, 30)))
        assertEquals(at(15, 12, 5, 0), EventDraft.defaultArrival(at(15, 10, 2, 30)))
        assertEquals(at(15, 12, 5, 0), EventDraft.defaultArrival(at(15, 10, 4, 0)))
        assertEquals(at(16, 2, 0, 0), EventDraft.defaultArrival(at(15, 23, 58, 15)))
    }

    @Test fun `store survives reload and preserves an unreadable file`() {
        val file = Files.createTempDirectory("store").resolve("data.json").toFile()
        val e = event("A" to 10)
        Store(file).update { it.copy(events = listOf(e)) }
        assertEquals(listOf(e), Store(file).data.value.events)
        file.writeText("{broken")
        assertTrue(Store(file).data.value.events.isEmpty())
        assertEquals("{broken", java.io.File(file.path + ".unreadable").readText())
    }
}
