import Foundation

struct QuestionnaireQuestion: Identifiable, Equatable {
    let id: UUID
    let text: String
    let options: [QuestionOption]
    let kind: QuestionKind

    init(text: String, options: [QuestionOption], kind: QuestionKind = .general) {
        self.id = UUID()
        self.text = text
        self.options = options
        self.kind = kind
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
    let questionText: String  // forwarded to AI for context; not used for runtime classification
    let selectedOptionLabel: String
    let questionKind: QuestionKind
}
