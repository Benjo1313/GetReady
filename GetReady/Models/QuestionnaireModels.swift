import Foundation

struct QuestionnaireQuestion: Identifiable, Equatable {
    let id: UUID
    let text: String
    let options: [QuestionOption]

    init(text: String, options: [QuestionOption]) {
        self.id = UUID()
        self.text = text
        self.options = options
    }
}

struct QuestionOption: Identifiable, Equatable {
    let id: UUID
    let label: String

    init(label: String) {
        self.id = UUID()
        self.label = label
    }
}

struct QuestionAnswer: Equatable {
    let questionID: UUID
    let questionText: String
    let selectedOptionLabel: String
}
