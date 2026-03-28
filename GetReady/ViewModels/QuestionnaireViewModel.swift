import Foundation
import Observation

@Observable
@MainActor
final class QuestionnaireViewModel {
    var questions: [QuestionnaireQuestion] = []
    var selectedAnswers: [UUID: QuestionOption] = [:]
    var isLoading = false

    func loadQuestions(for template: BuiltInTemplates.Entry) {
        questions = QuestionnaireQuestions.questions(for: template)
        selectedAnswers = [:]
    }

    func select(option: QuestionOption, for question: QuestionnaireQuestion) {
        selectedAnswers[question.id] = option
    }

    var allAnswered: Bool {
        !questions.isEmpty && questions.allSatisfy { selectedAnswers[$0.id] != nil }
    }

    func buildTasks(
        aiService: AIService,
        template: BuiltInTemplates.Entry
    ) async throws -> [TaskDefinition] {
        isLoading = true
        defer { isLoading = false }
        let answers = questions.compactMap { question -> QuestionAnswer? in
            guard let option = selectedAnswers[question.id] else { return nil }
            return QuestionAnswer(
                questionID: question.id,
                questionText: question.text,
                selectedOptionLabel: option.label
            )
        }
        return try await aiService.buildTaskList(
            templateName: template.name,
            defaultTasks: template.tasks,
            answers: answers
        )
    }
}
