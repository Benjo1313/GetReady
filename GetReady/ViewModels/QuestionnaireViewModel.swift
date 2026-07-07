import Foundation
import Observation

@Observable
@MainActor
final class QuestionnaireViewModel {
    var questions: [QuestionnaireQuestion] = []
    var selectedAnswers: [UUID: QuestionOption] = [:]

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

    var answers: [QuestionAnswer] {
        questions.compactMap { question in
            guard let option = selectedAnswers[question.id] else { return nil }
            return QuestionAnswer(
                questionID: question.id,
                questionText: question.text,
                selectedOptionLabel: option.label,
                questionKind: question.kind
            )
        }
    }

    func buildTasks(template: BuiltInTemplates.Entry) -> [TaskDefinition] {
        QuestionnaireRules.adjustedTasks(template: template, answers: answers)
    }
}
