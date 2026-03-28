import Testing
import Foundation
@testable import GetReady

@Suite("QuestionnaireModels")
struct QuestionnaireModelsTests {

    @Test("QuestionnaireQuestion gets a stable id on init")
    func questionHasId() {
        let q = QuestionnaireQuestion(text: "Will you shower?", options: [
            QuestionOption(label: "Yes")
        ])
        let q2 = QuestionnaireQuestion(text: "Will you shower?", options: [
            QuestionOption(label: "Yes")
        ])
        // Two separate instances have different ids
        #expect(q.id != q2.id)
    }

    @Test("QuestionOption gets a stable id on init")
    func optionHasId() {
        let a = QuestionOption(label: "Yes")
        let b = QuestionOption(label: "Yes")
        #expect(a.id != b.id)
    }

    @Test("QuestionAnswer equality checks all fields")
    func questionAnswerEquality() {
        let qID = UUID()
        let a = QuestionAnswer(questionID: qID, questionText: "Shower?", selectedOptionLabel: "Yes", questionKind: .grooming)
        let b = QuestionAnswer(questionID: qID, questionText: "Shower?", selectedOptionLabel: "Yes", questionKind: .grooming)
        let c = QuestionAnswer(questionID: qID, questionText: "Shower?", selectedOptionLabel: "No", questionKind: .grooming)
        #expect(a == b)
        #expect(a != c)
    }

    @Test("QuestionnaireQuestion carries a QuestionKind")
    func questionCarriesKind() {
        let q = QuestionnaireQuestion(
            text: "How are you getting there?",
            options: [QuestionOption(label: "Driving")],
            kind: .transport
        )
        #expect(q.kind == .transport)
    }

    @Test("QuestionnaireQuestion defaults kind to .general")
    func questionDefaultsToGeneral() {
        let q = QuestionnaireQuestion(
            text: "Will you shower?",
            options: [QuestionOption(label: "Yes")]
        )
        #expect(q.kind == .general)
    }

    @Test("QuestionAnswer carries questionKind")
    func answerCarriesKind() {
        let a = QuestionAnswer(
            questionID: UUID(),
            questionText: "Commute?",
            selectedOptionLabel: "Driving",
            questionKind: .transport
        )
        #expect(a.questionKind == .transport)
    }
}
