package com.benkaul.getready.logic

/** Adjusts a template's default tasks from the questionnaire answers. */
object QuestionnaireRules {
    private class Change(val task: String, val minutes: Int?)

    private infix fun String.takes(minutes: Int) = Change(this, minutes)
    private fun skip(task: String) = Change(task, null)

    // Keyed by question and option: several questions share option labels such as "Yes".
    // Shower answers in templates without a Shower task are informational only.
    private val changes: Map<BuiltInTemplate, Map<Pair<String, String>, Change>> = mapOf(
        BuiltInTemplate.GOING_OUT to mapOf(
            ("Will you be showering?" to "Yes, full shower") to ("Shower" takes 20),
            ("Will you be showering?" to "Quick freshen up") to ("Shower" takes 10),
            ("Will you be showering?" to "No, skip it") to skip("Shower"),
            ("How much time do you need for hair?" to "Minimal") to ("Do hair" takes 5),
            ("How much time do you need for hair?" to "Styled") to ("Do hair" takes 15),
            ("How much time do you need for hair?" to "Full blowout") to ("Do hair" takes 30),
            ("How much time do you need for hair?" to "Skipping hair today") to skip("Do hair"),
            ("Will you be doing makeup?" to "Full routine") to ("Makeup" takes 25),
            ("Will you be doing makeup?" to "Light / natural") to ("Makeup" takes 10),
            ("Will you be doing makeup?" to "No makeup") to skip("Makeup"),
        ),
        BuiltInTemplate.GOING_TO_WORK to mapOf(
            ("Do you style your hair for work?" to "Full style") to ("Do hair" takes 20),
            ("Do you style your hair for work?" to "Quick style") to ("Do hair" takes 8),
            ("Do you style your hair for work?" to "No styling needed") to skip("Do hair"),
            ("Will you be doing makeup?" to "Yes") to ("Makeup" takes 15),
            ("Will you be doing makeup?" to "Light / quick") to ("Makeup" takes 8),
            ("Will you be doing makeup?" to "No") to skip("Makeup"),
            ("Will you eat breakfast at home?" to "Yes, sit-down breakfast") to ("Eat breakfast" takes 15),
            ("Will you eat breakfast at home?" to "Quick grab and go") to ("Eat breakfast" takes 5),
            ("Will you eat breakfast at home?" to "No / eating out") to skip("Eat breakfast"),
        ),
        BuiltInTemplate.CASUAL_DAY_OUT to mapOf(
            ("How much effort are you putting into hair?" to "Just brushed") to ("Do hair" takes 5),
            ("How much effort are you putting into hair?" to "Styled") to ("Do hair" takes 15),
            ("Any makeup today?" to "Yes") to ("Makeup" takes 15),
            ("Any makeup today?" to "Minimal") to ("Makeup" takes 5),
            ("Any makeup today?" to "No") to skip("Makeup"),
        ),
        BuiltInTemplate.CATCHING_A_FLIGHT to mapOf(
            ("How packed are your bags?" to "All packed and ready to go") to ("Pack bags" takes 5),
            ("How packed are your bags?" to "Mostly packed, need to finish") to ("Pack bags" takes 15),
            ("How packed are your bags?" to "Need to pack") to ("Pack bags" takes 30),
            ("How packed are your bags?" to "Haven't started packing") to ("Pack bags" takes 45),
        ),
    )

    fun adjustedTasks(template: BuiltInTemplate, answers: List<Answer>): List<TaskDefinition> {
        val rules = changes.getValue(template)
        fun apply(tasks: List<TaskDefinition>, change: Change): List<TaskDefinition> = tasks.mapNotNull { task ->
            if (task.name != change.task) task else change.minutes?.let { task.copy(minutes = it) }
        }

        var tasks = template.tasks
        var checkedInOnline: Boolean? = null
        var droppingBags: Boolean? = null
        for (answer in answers) {
            when (answer.question.text to answer.option) {
                ("Have you checked in online?" to "Yes, all done") -> checkedInOnline = true
                ("Have you checked in online?" to "No, need to check in") -> checkedInOnline = false
                ("Are you checking bags?" to "Yes, dropping bags at the desk") -> droppingBags = true
                ("Are you checking bags?" to "Carry-on only") -> droppingBags = false
            }
            val change = rules[answer.question.text to answer.option] ?: continue
            tasks = apply(tasks, change)
        }

        if (template == BuiltInTemplate.CATCHING_A_FLIGHT && checkedInOnline != null && droppingBags != null) {
            val change = when {
                checkedInOnline && !droppingBags -> skip("Check in / drop bags")
                !checkedInOnline && droppingBags -> "Check in / drop bags" takes 20
                else -> "Check in / drop bags" takes 10
            }
            tasks = apply(tasks, change)
        }
        return tasks
    }

    fun travelMode(answers: List<Answer>): TravelMode {
        val label = answers.firstOrNull { it.question.kind == QuestionKind.TRANSPORT }?.option?.lowercase().orEmpty()
        return when {
            "walking" in label || "cycling" in label -> TravelMode.WALKING
            "transit" in label -> TravelMode.TRANSIT
            else -> TravelMode.DRIVING
        }
    }

}
