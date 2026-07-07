import Testing
import Foundation
@testable import GetReady

@MainActor
@Suite("QuestionnaireViewModel")
struct QuestionnaireViewModelTests {

    @Test("loadQuestions populates questions for the given template")
    func loadQuestionsPopulates() {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.goingOut)
        #expect(vm.questions.count == 4)
    }

    @Test("loadQuestions resets selectedAnswers")
    func loadQuestionsResetsAnswers() {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.goingOut)
        let q = vm.questions[0]
        vm.select(option: q.options[0], for: q)
        #expect(vm.selectedAnswers[q.id] != nil)

        vm.loadQuestions(for: BuiltInTemplates.goingOut)
        #expect(vm.selectedAnswers.isEmpty)
    }

    @Test("allAnswered is false when no answers selected")
    func allAnsweredFalseInitially() {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.casualDayOut)
        #expect(vm.allAnswered == false)
    }

    @Test("allAnswered is true when every question has a selected answer")
    func allAnsweredTrueWhenComplete() {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.casualDayOut)
        for q in vm.questions {
            vm.select(option: q.options[0], for: q)
        }
        #expect(vm.allAnswered == true)
    }

    @Test("select stores the option for the question")
    func selectStoresAnswer() {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.goingOut)
        let q = vm.questions[0]
        let option = q.options[1]
        vm.select(option: option, for: q)
        #expect(vm.selectedAnswers[q.id] == option)
    }

    @Test("selecting a new option replaces the previous one")
    func selectReplacesAnswer() {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.goingOut)
        let q = vm.questions[0]
        vm.select(option: q.options[0], for: q)
        vm.select(option: q.options[1], for: q)
        #expect(vm.selectedAnswers[q.id] == q.options[1])
    }

    @Test("buildTasks runs the deterministic rule engine against current answers")
    func buildTasksUsesRules() {
        let vm = QuestionnaireViewModel()
        let template = BuiltInTemplates.goingOut
        vm.loadQuestions(for: template)
        // Pick the first option for every question — known-good defaults.
        for q in vm.questions { vm.select(option: q.options[0], for: q) }

        let tasks = vm.buildTasks(template: template)
        let expected = QuestionnaireRules.adjustedTasks(template: template, answers: vm.answers)

        #expect(tasks.map(\.name) == expected.map(\.name))
        #expect(tasks.map(\.defaultDurationMinutes) == expected.map(\.defaultDurationMinutes))
    }

    @Test("answers returns QuestionAnswer for each answered question")
    func answersReturnsAnsweredQuestions() {
        let vm = QuestionnaireViewModel()
        let entry = BuiltInTemplates.goingOut
        vm.loadQuestions(for: entry)

        // answer only the first question
        let firstQ = vm.questions[0]
        vm.select(option: firstQ.options[0], for: firstQ)

        // only 1 answer even though there are 4 questions
        #expect(vm.answers.count == 1)
        #expect(vm.answers[0].questionText == firstQ.text)
        #expect(vm.answers[0].selectedOptionLabel == firstQ.options[0].label)
    }

    @Test("answers is empty when nothing selected")
    func answersEmptyWhenNothingSelected() {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.goingOut)
        #expect(vm.answers.isEmpty)
    }

    @Test("answers carries questionKind from the question")
    func answersCarriesKind() {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.goingOut)

        // Answer all questions
        for q in vm.questions {
            vm.select(option: q.options[0], for: q)
        }

        // Last question is transport (kind: .transport)
        let transportAnswer = vm.answers.last!
        #expect(transportAnswer.questionKind == .transport)

        // First question is grooming (kind: .grooming)
        let groomingAnswer = vm.answers.first!
        #expect(groomingAnswer.questionKind == .grooming)
    }

}
