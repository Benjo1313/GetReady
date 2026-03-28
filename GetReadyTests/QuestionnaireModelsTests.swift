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
        let a = QuestionAnswer(questionID: qID, questionText: "Shower?", selectedOptionLabel: "Yes")
        let b = QuestionAnswer(questionID: qID, questionText: "Shower?", selectedOptionLabel: "Yes")
        let c = QuestionAnswer(questionID: qID, questionText: "Shower?", selectedOptionLabel: "No")
        #expect(a == b)
        #expect(a != c)
    }
}
