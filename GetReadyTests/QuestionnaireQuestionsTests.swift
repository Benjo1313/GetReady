import Testing
import Foundation
@testable import GetReady

@Suite("QuestionnaireQuestions")
struct QuestionnaireQuestionsTests {

    @Test("Going Out has 4 questions")
    func goingOutCount() {
        let qs = QuestionnaireQuestions.questions(for: BuiltInTemplates.goingOut)
        #expect(qs.count == 4)
    }

    @Test("Going to Work has 5 questions")
    func goingToWorkCount() {
        let qs = QuestionnaireQuestions.questions(for: BuiltInTemplates.goingToWork)
        #expect(qs.count == 5)
    }

    @Test("Casual Day Out has 4 questions")
    func casualDayOutCount() {
        let qs = QuestionnaireQuestions.questions(for: BuiltInTemplates.casualDayOut)
        #expect(qs.count == 4)
    }

    @Test("Catching a Flight has 4 questions")
    func catchingAFlightCount() {
        let qs = QuestionnaireQuestions.questions(for: BuiltInTemplates.catchingAFlight)
        #expect(qs.count == 4)
    }

    @Test("All questions have at least 2 options")
    func allQuestionsHaveOptions() {
        for template in BuiltInTemplates.all {
            let questions = QuestionnaireQuestions.questions(for: template)
            for q in questions {
                #expect(q.options.count >= 2, "'\(q.text)' in \(template.name) has fewer than 2 options")
            }
        }
    }

    @Test("Unknown template returns empty array")
    func unknownTemplateEmpty() {
        let unknown = BuiltInTemplates.Entry(name: "Unknown", tasks: [])
        let qs = QuestionnaireQuestions.questions(for: unknown)
        #expect(qs.isEmpty)
    }
}
