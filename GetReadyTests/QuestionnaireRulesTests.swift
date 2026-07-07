import Testing
import Foundation
@testable import GetReady

@Suite("QuestionnaireRules")
struct QuestionnaireRulesTests {

    // MARK: - Helpers

    private func answer(_ text: String, _ label: String, _ kind: QuestionKind) -> QuestionAnswer {
        QuestionAnswer(
            questionID: UUID(),
            questionText: text,
            selectedOptionLabel: label,
            questionKind: kind
        )
    }

    private func duration(of name: String, in tasks: [TaskDefinition]) -> Int? {
        tasks.first { $0.name == name }?.defaultDurationMinutes
    }

    // MARK: - Empty answers preserves template defaults

    @Test("with no answers, returns the template's default tasks unchanged")
    func emptyAnswersReturnsDefaults() {
        for template in BuiltInTemplates.all {
            let tasks = QuestionnaireRules.adjustedTasks(template: template, answers: [])
            #expect(tasks.count == template.tasks.count)
            for (i, task) in tasks.enumerated() {
                #expect(task.name == template.tasks[i].name)
                #expect(task.defaultDurationMinutes == template.tasks[i].defaultDurationMinutes)
            }
        }
    }

    // MARK: - Going Out

    @Test("Going Out: 'No, skip it' drops Shower")
    func goingOutDropsShower() {
        let tasks = QuestionnaireRules.adjustedTasks(
            template: BuiltInTemplates.goingOut,
            answers: [answer("Will you be showering?", "No, skip it", .grooming)]
        )
        #expect(duration(of: "Shower", in: tasks) == nil)
    }

    @Test("Going Out: 'Quick freshen up' shortens Shower")
    func goingOutQuickShower() {
        let tasks = QuestionnaireRules.adjustedTasks(
            template: BuiltInTemplates.goingOut,
            answers: [answer("Will you be showering?", "Quick freshen up", .grooming)]
        )
        #expect(duration(of: "Shower", in: tasks) == 10)
    }

    @Test("Going Out: hair effort adjusts Do hair duration")
    func goingOutHairOptions() {
        let cases: [(String, Int?)] = [
            ("Minimal", 5),
            ("Styled", 15),
            ("Full blowout", 30),
            ("Skipping hair today", nil),
        ]
        for (label, expected) in cases {
            let tasks = QuestionnaireRules.adjustedTasks(
                template: BuiltInTemplates.goingOut,
                answers: [answer("How much time do you need for hair?", label, .grooming)]
            )
            #expect(duration(of: "Do hair", in: tasks) == expected)
        }
    }

    @Test("Going Out: makeup options adjust Makeup")
    func goingOutMakeupOptions() {
        let cases: [(String, Int?)] = [
            ("Full routine", 25),
            ("Light / natural", 10),
            ("No makeup", nil),
        ]
        for (label, expected) in cases {
            let tasks = QuestionnaireRules.adjustedTasks(
                template: BuiltInTemplates.goingOut,
                answers: [answer("Will you be doing makeup?", label, .grooming)]
            )
            #expect(duration(of: "Makeup", in: tasks) == expected)
        }
    }

    @Test("Going Out: transport answer does not change tasks")
    func goingOutTransportIsNoOp() {
        let tasks = QuestionnaireRules.adjustedTasks(
            template: BuiltInTemplates.goingOut,
            answers: [answer("How are you getting there?", "Driving", .transport)]
        )
        #expect(tasks.count == BuiltInTemplates.goingOut.tasks.count)
    }

    // MARK: - Going to Work

    @Test("Going to Work: hair options adjust Do hair")
    func workHair() {
        let cases: [(String, Int?)] = [
            ("Full style", 20),
            ("Quick style", 8),
            ("No styling needed", nil),
        ]
        for (label, expected) in cases {
            let tasks = QuestionnaireRules.adjustedTasks(
                template: BuiltInTemplates.goingToWork,
                answers: [answer("Do you style your hair for work?", label, .grooming)]
            )
            #expect(duration(of: "Do hair", in: tasks) == expected)
        }
    }

    @Test("Going to Work: makeup options adjust Makeup")
    func workMakeup() {
        let cases: [(String, Int?)] = [
            ("Yes", 15),
            ("Light / quick", 8),
            ("No", nil),
        ]
        for (label, expected) in cases {
            let tasks = QuestionnaireRules.adjustedTasks(
                template: BuiltInTemplates.goingToWork,
                answers: [answer("Will you be doing makeup?", label, .grooming)]
            )
            #expect(duration(of: "Makeup", in: tasks) == expected)
        }
    }

    @Test("Going to Work: breakfast options adjust Eat breakfast")
    func workBreakfast() {
        let cases: [(String, Int?)] = [
            ("Yes, sit-down breakfast", 15),
            ("Quick grab and go", 5),
            ("No / eating out", nil),
        ]
        for (label, expected) in cases {
            let tasks = QuestionnaireRules.adjustedTasks(
                template: BuiltInTemplates.goingToWork,
                answers: [answer("Will you eat breakfast at home?", label, .meal)]
            )
            #expect(duration(of: "Eat breakfast", in: tasks) == expected)
        }
    }

    // MARK: - Casual Day Out

    @Test("Casual Day Out: hair effort adjusts Do hair")
    func casualHair() {
        let cases: [(String, Int?)] = [
            ("Just brushed", 5),
            ("Styled", 15),
        ]
        for (label, expected) in cases {
            let tasks = QuestionnaireRules.adjustedTasks(
                template: BuiltInTemplates.casualDayOut,
                answers: [answer("How much effort are you putting into hair?", label, .grooming)]
            )
            #expect(duration(of: "Do hair", in: tasks) == expected)
        }
    }

    @Test("Casual Day Out: makeup options adjust Makeup")
    func casualMakeup() {
        let cases: [(String, Int?)] = [
            ("Yes", 15),
            ("Minimal", 5),
            ("No", nil),
        ]
        for (label, expected) in cases {
            let tasks = QuestionnaireRules.adjustedTasks(
                template: BuiltInTemplates.casualDayOut,
                answers: [answer("Any makeup today?", label, .grooming)]
            )
            #expect(duration(of: "Makeup", in: tasks) == expected)
        }
    }

    // MARK: - Catching a Flight

    @Test("Flight: packing answer adjusts Pack bags duration")
    func flightPacking() {
        let cases: [(String, Int?)] = [
            ("All packed and ready to go", 5),
            ("Mostly packed, need to finish", 15),
            ("Need to pack", 30),
            ("Haven't started packing", 45),
        ]
        for (label, expected) in cases {
            let tasks = QuestionnaireRules.adjustedTasks(
                template: BuiltInTemplates.catchingAFlight,
                answers: [answer("How packed are your bags?", label, .packing)]
            )
            #expect(duration(of: "Pack bags", in: tasks) == expected)
        }
    }

    @Test("Flight: already checked in + carry-on drops Check in / drop bags")
    func flightCheckedInCarryOn() {
        let tasks = QuestionnaireRules.adjustedTasks(
            template: BuiltInTemplates.catchingAFlight,
            answers: [
                answer("Have you checked in online?", "Yes, all done", .checkIn),
                answer("Are you checking bags?", "Carry-on only", .checkIn),
            ]
        )
        #expect(duration(of: "Check in / drop bags", in: tasks) == nil)
    }

    @Test("Flight: already checked in + dropping bags reduces Check in / drop bags")
    func flightCheckedInDropBags() {
        let tasks = QuestionnaireRules.adjustedTasks(
            template: BuiltInTemplates.catchingAFlight,
            answers: [
                answer("Have you checked in online?", "Yes, all done", .checkIn),
                answer("Are you checking bags?", "Yes, dropping bags at the desk", .checkIn),
            ]
        )
        #expect(duration(of: "Check in / drop bags", in: tasks) == 10)
    }

    @Test("Flight: needs check in + carry-on reduces Check in / drop bags")
    func flightNeedsCheckInCarryOn() {
        let tasks = QuestionnaireRules.adjustedTasks(
            template: BuiltInTemplates.catchingAFlight,
            answers: [
                answer("Have you checked in online?", "No, need to check in", .checkIn),
                answer("Are you checking bags?", "Carry-on only", .checkIn),
            ]
        )
        #expect(duration(of: "Check in / drop bags", in: tasks) == 10)
    }

    @Test("Flight: needs check in + dropping bags keeps full Check in / drop bags")
    func flightNeedsCheckInDropBags() {
        let tasks = QuestionnaireRules.adjustedTasks(
            template: BuiltInTemplates.catchingAFlight,
            answers: [
                answer("Have you checked in online?", "No, need to check in", .checkIn),
                answer("Are you checking bags?", "Yes, dropping bags at the desk", .checkIn),
            ]
        )
        #expect(duration(of: "Check in / drop bags", in: tasks) == 20)
    }

    // MARK: - Order preservation

    @Test("preserves template task order after adjustments")
    func preservesOrder() {
        let tasks = QuestionnaireRules.adjustedTasks(
            template: BuiltInTemplates.goingOut,
            answers: [
                answer("Will you be showering?", "Quick freshen up", .grooming),
                answer("Will you be doing makeup?", "Light / natural", .grooming),
            ]
        )
        let names = tasks.map(\.name)
        #expect(names == ["Pick outfit", "Shower", "Do hair", "Makeup", "Pack bag", "Travel"])
    }

    // MARK: - Stable IDs from template

    @Test("returned tasks reuse template task IDs (stable identity)")
    func stableIDs() {
        let template = BuiltInTemplates.goingOut
        let tasks = QuestionnaireRules.adjustedTasks(template: template, answers: [])
        for (i, task) in tasks.enumerated() {
            #expect(task.id == template.tasks[i].id)
        }
    }
}
