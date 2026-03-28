import Testing
import Foundation
@testable import GetReady

@MainActor
@Suite("QuestionnaireViewModel")
struct QuestionnaireViewModelTests {

    private func makeAIService(tasks: [(name: String, minutes: Int)]) -> AIService {
        let mock = MockHTTPClient()
        let innerEscaped = "{\"tasks\":[\(tasks.map { "{\"name\":\"\($0.name)\",\"minutes\":\($0.minutes)}" }.joined(separator: ","))]}"
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let json = "{\"choices\":[{\"message\":{\"content\":\"\(innerEscaped)\"}}]}"
        mock.stubbedData = json.data(using: .utf8)!
        return AIService(apiKey: "test", client: mock)
    }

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

    @Test("buildTasks calls AIService and returns TaskDefinitions")
    func buildTasksReturnsAIResult() async throws {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.goingOut)
        for q in vm.questions { vm.select(option: q.options[0], for: q) }

        let aiService = makeAIService(tasks: [("Shower", 20), ("Travel", 20)])
        let tasks = try await vm.buildTasks(aiService: aiService, template: BuiltInTemplates.goingOut)

        #expect(tasks.count == 2)
        #expect(tasks[0].name == "Shower")
        #expect(tasks[1].name == "Travel")
    }

    @Test("buildTasks sets isLoading to false after completion")
    func buildTasksClearsLoading() async throws {
        let vm = QuestionnaireViewModel()
        vm.loadQuestions(for: BuiltInTemplates.goingOut)
        for q in vm.questions { vm.select(option: q.options[0], for: q) }

        let aiService = makeAIService(tasks: [("Shower", 20)])
        _ = try await vm.buildTasks(aiService: aiService, template: BuiltInTemplates.goingOut)

        #expect(vm.isLoading == false)
    }
}
