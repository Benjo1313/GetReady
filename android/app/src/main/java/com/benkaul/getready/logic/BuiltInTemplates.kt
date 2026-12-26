package com.benkaul.getready.logic

enum class QuestionKind { GROOMING, MEAL, TRANSPORT, PACKING, CHECK_IN }

data class Question(val text: String, val kind: QuestionKind, val options: List<String>)

data class Answer(val question: Question, val option: String)

enum class BuiltInTemplate(val title: String, val tasks: List<TaskDefinition>, val questions: List<Question>) {
    GOING_OUT(
        "Going Out",
        tasks("Pick outfit" to 10, "Shower" to 20, "Do hair" to 30, "Makeup" to 20, "Pack bag" to 5, "Travel" to 20),
        listOf(
            Question(
                "Will you be showering?", QuestionKind.GROOMING,
                listOf("Yes, full shower", "Quick freshen up", "No, skip it"),
            ),
            Question(
                "How much time do you need for hair?", QuestionKind.GROOMING,
                listOf("Minimal", "Styled", "Full blowout", "Skipping hair today"),
            ),
            Question(
                "Will you be doing makeup?", QuestionKind.GROOMING,
                listOf("Full routine", "Light / natural", "No makeup"),
            ),
            Question(
                "How are you getting there?", QuestionKind.TRANSPORT,
                listOf("Driving", "Rideshare", "Public transit", "Walking"),
            ),
        ),
    ),
    GOING_TO_WORK(
        "Going to Work",
        tasks("Eat breakfast" to 10, "Pick outfit" to 5, "Do hair" to 20, "Makeup" to 15, "Pack bag" to 5, "Travel" to 20),
        listOf(
            Question(
                "Will you shower before work?", QuestionKind.GROOMING,
                listOf("Yes", "Quick shower", "No, already done"),
            ),
            Question(
                "Do you style your hair for work?", QuestionKind.GROOMING,
                listOf("Full style", "Quick style", "No styling needed"),
            ),
            Question("Will you be doing makeup?", QuestionKind.GROOMING, listOf("Yes", "Light / quick", "No")),
            Question(
                "Will you eat breakfast at home?", QuestionKind.MEAL,
                listOf("Yes, sit-down breakfast", "Quick grab and go", "No / eating out"),
            ),
            Question(
                "How are you commuting?", QuestionKind.TRANSPORT,
                listOf("Driving", "Public transit", "Walking or cycling"),
            ),
        ),
    ),
    CASUAL_DAY_OUT(
        "Casual Day Out",
        tasks("Pick outfit" to 5, "Do hair" to 15, "Makeup" to 10, "Travel" to 15),
        listOf(
            Question("Will you be showering?", QuestionKind.GROOMING, listOf("Yes", "No")),
            Question(
                "How much effort are you putting into hair?", QuestionKind.GROOMING,
                listOf("Just brushed", "Styled"),
            ),
            Question("Any makeup today?", QuestionKind.GROOMING, listOf("Yes", "Minimal", "No")),
            Question(
                "How are you getting there?", QuestionKind.TRANSPORT,
                listOf("Driving", "Public transit", "Walking"),
            ),
        ),
    ),

    /** Deadline is boarding time, so airport check-in and security are included. */
    CATCHING_A_FLIGHT(
        "Catching a Flight",
        tasks(
            "Pack bags" to 30, "Get dressed" to 10, "Check documents" to 5, "Travel to airport" to 45,
            "Check in / drop bags" to 20, "Security" to 30, "Get to gate" to 15,
        ),
        listOf(
            Question(
                "How packed are your bags?", QuestionKind.PACKING,
                listOf(
                    "All packed and ready to go", "Mostly packed, need to finish", "Need to pack",
                    "Haven't started packing",
                ),
            ),
            Question(
                "Have you checked in online?", QuestionKind.CHECK_IN,
                listOf("Yes, all done", "No, need to check in"),
            ),
            Question(
                "Are you checking bags?", QuestionKind.CHECK_IN,
                listOf("Yes, dropping bags at the desk", "Carry-on only"),
            ),
            Question(
                "How are you getting to the airport?", QuestionKind.TRANSPORT,
                listOf("Driving / being dropped off", "Rideshare", "Public transit"),
            ),
        ),
    ),
}

private fun tasks(vararg tasks: Pair<String, Int>) = tasks.map { (name, minutes) -> TaskDefinition(name = name, minutes = minutes) }
