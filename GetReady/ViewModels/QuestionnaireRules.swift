import Foundation

/// Pure, deterministic replacement for the DeepSeek-backed task adjuster.
/// Filters and adjusts a template's default tasks based on the user's questionnaire answers.
enum QuestionnaireRules {

    // MARK: - Default durations (tune here)

    private enum Durations {
        // Going Out
        static let goingOutShowerFull = 20
        static let goingOutShowerQuick = 10
        static let goingOutHairMinimal = 5
        static let goingOutHairStyled = 15
        static let goingOutHairFull = 30
        static let goingOutMakeupFull = 25
        static let goingOutMakeupLight = 10

        // Going to Work
        static let workHairFull = 20
        static let workHairQuick = 8
        static let workMakeupFull = 15
        static let workMakeupLight = 8
        static let workBreakfastFull = 15
        static let workBreakfastQuick = 5

        // Casual Day Out
        static let casualHairBrushed = 5
        static let casualHairStyled = 15
        static let casualMakeupFull = 15
        static let casualMakeupMinimal = 5

        // Catching a Flight
        static let flightPackedReady = 5
        static let flightPackedMostly = 15
        static let flightPackedNeed = 30
        static let flightPackedNotStarted = 45
        static let flightCheckInReduced = 10
        static let flightCheckInFull = 20
    }

    // MARK: - Entry point

    static func adjustedTasks(
        template: BuiltInTemplates.Entry,
        answers: [QuestionAnswer]
    ) -> [TaskDefinition] {
        switch template.name {
        case BuiltInTemplates.goingOut.name:
            return goingOut(template: template, answers: answers)
        case BuiltInTemplates.goingToWork.name:
            return goingToWork(template: template, answers: answers)
        case BuiltInTemplates.casualDayOut.name:
            return casualDayOut(template: template, answers: answers)
        case BuiltInTemplates.catchingAFlight.name:
            return catchingAFlight(template: template, answers: answers)
        default:
            return template.tasks
        }
    }

    // MARK: - Per-template rules
    //
    // Answers are dispatched by (questionText, optionLabel) — questionText is needed
    // because some templates have multiple questions sharing the same QuestionKind
    // and overlapping option labels (e.g. "Yes" for both shower and makeup).

    private static func goingOut(
        template: BuiltInTemplates.Entry,
        answers: [QuestionAnswer]
    ) -> [TaskDefinition] {
        var tasks = template.tasks
        for answer in answers {
            switch (answer.questionText, answer.selectedOptionLabel) {
            // Shower
            case ("Will you be showering?", "Yes, full shower"):
                set(&tasks, "Shower", to: Durations.goingOutShowerFull)
            case ("Will you be showering?", "Quick freshen up"):
                set(&tasks, "Shower", to: Durations.goingOutShowerQuick)
            case ("Will you be showering?", "No, skip it"):
                drop(&tasks, "Shower")

            // Hair
            case ("How much time do you need for hair?", "Minimal"):
                set(&tasks, "Do hair", to: Durations.goingOutHairMinimal)
            case ("How much time do you need for hair?", "Styled"):
                set(&tasks, "Do hair", to: Durations.goingOutHairStyled)
            case ("How much time do you need for hair?", "Full blowout"):
                set(&tasks, "Do hair", to: Durations.goingOutHairFull)
            case ("How much time do you need for hair?", "Skipping hair today"):
                drop(&tasks, "Do hair")

            // Makeup
            case ("Will you be doing makeup?", "Full routine"):
                set(&tasks, "Makeup", to: Durations.goingOutMakeupFull)
            case ("Will you be doing makeup?", "Light / natural"):
                set(&tasks, "Makeup", to: Durations.goingOutMakeupLight)
            case ("Will you be doing makeup?", "No makeup"):
                drop(&tasks, "Makeup")

            default:
                continue
            }
        }
        return tasks
    }

    private static func goingToWork(
        template: BuiltInTemplates.Entry,
        answers: [QuestionAnswer]
    ) -> [TaskDefinition] {
        var tasks = template.tasks
        for answer in answers {
            switch (answer.questionText, answer.selectedOptionLabel) {
            // Hair
            case ("Do you style your hair for work?", "Full style"):
                set(&tasks, "Do hair", to: Durations.workHairFull)
            case ("Do you style your hair for work?", "Quick style"):
                set(&tasks, "Do hair", to: Durations.workHairQuick)
            case ("Do you style your hair for work?", "No styling needed"):
                drop(&tasks, "Do hair")

            // Makeup
            case ("Will you be doing makeup?", "Yes"):
                set(&tasks, "Makeup", to: Durations.workMakeupFull)
            case ("Will you be doing makeup?", "Light / quick"):
                set(&tasks, "Makeup", to: Durations.workMakeupLight)
            case ("Will you be doing makeup?", "No"):
                drop(&tasks, "Makeup")

            // Breakfast
            case ("Will you eat breakfast at home?", "Yes, sit-down breakfast"):
                set(&tasks, "Eat breakfast", to: Durations.workBreakfastFull)
            case ("Will you eat breakfast at home?", "Quick grab and go"):
                set(&tasks, "Eat breakfast", to: Durations.workBreakfastQuick)
            case ("Will you eat breakfast at home?", "No / eating out"):
                drop(&tasks, "Eat breakfast")

            // Shower: no Shower task in this template; question is informational.
            default:
                continue
            }
        }
        return tasks
    }

    private static func casualDayOut(
        template: BuiltInTemplates.Entry,
        answers: [QuestionAnswer]
    ) -> [TaskDefinition] {
        var tasks = template.tasks
        for answer in answers {
            switch (answer.questionText, answer.selectedOptionLabel) {
            // Hair
            case ("How much effort are you putting into hair?", "Just brushed"):
                set(&tasks, "Do hair", to: Durations.casualHairBrushed)
            case ("How much effort are you putting into hair?", "Styled"):
                set(&tasks, "Do hair", to: Durations.casualHairStyled)

            // Makeup
            case ("Any makeup today?", "Yes"):
                set(&tasks, "Makeup", to: Durations.casualMakeupFull)
            case ("Any makeup today?", "Minimal"):
                set(&tasks, "Makeup", to: Durations.casualMakeupMinimal)
            case ("Any makeup today?", "No"):
                drop(&tasks, "Makeup")

            // Shower: no Shower task in this template; question is informational.
            default:
                continue
            }
        }
        return tasks
    }

    private static func catchingAFlight(
        template: BuiltInTemplates.Entry,
        answers: [QuestionAnswer]
    ) -> [TaskDefinition] {
        var tasks = template.tasks
        var checkedInOnline: Bool?
        var droppingBags: Bool?

        for answer in answers {
            switch (answer.questionText, answer.selectedOptionLabel) {
            // Packing
            case ("How packed are your bags?", "All packed and ready to go"):
                set(&tasks, "Pack bags", to: Durations.flightPackedReady)
            case ("How packed are your bags?", "Mostly packed, need to finish"):
                set(&tasks, "Pack bags", to: Durations.flightPackedMostly)
            case ("How packed are your bags?", "Need to pack"):
                set(&tasks, "Pack bags", to: Durations.flightPackedNeed)
            case ("How packed are your bags?", "Haven't started packing"):
                set(&tasks, "Pack bags", to: Durations.flightPackedNotStarted)

            // Check-in / bags
            case ("Have you checked in online?", "Yes, all done"):
                checkedInOnline = true
            case ("Have you checked in online?", "No, need to check in"):
                checkedInOnline = false
            case ("Are you checking bags?", "Yes, dropping bags at the desk"):
                droppingBags = true
            case ("Are you checking bags?", "Carry-on only"):
                droppingBags = false

            default:
                continue
            }
        }

        switch (checkedInOnline, droppingBags) {
        case (true, false):
            drop(&tasks, "Check in / drop bags")
        case (true, true), (false, false):
            set(&tasks, "Check in / drop bags", to: Durations.flightCheckInReduced)
        case (false, true):
            set(&tasks, "Check in / drop bags", to: Durations.flightCheckInFull)
        default:
            break
        }

        return tasks
    }

    // MARK: - Mutators

    private static func set(_ tasks: inout [TaskDefinition], _ name: String, to minutes: Int) {
        guard let idx = tasks.firstIndex(where: { $0.name == name }) else { return }
        tasks[idx].defaultDurationMinutes = minutes
    }

    private static func drop(_ tasks: inout [TaskDefinition], _ name: String) {
        tasks.removeAll { $0.name == name }
    }
}
