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

    @Test("Every template has exactly one transport question")
    func everyTemplateHasOneTransportQuestion() {
        for template in BuiltInTemplates.all {
            let questions = QuestionnaireQuestions.questions(for: template)
            let transportQuestions = questions.filter { $0.kind == .transport }
            #expect(
                transportQuestions.count == 1,
                "\(template.name) should have exactly 1 transport question, found \(transportQuestions.count)"
            )
        }
    }

    @Test("Non-transport questions have specific kinds assigned")
    func nonTransportQuestionsHaveKinds() {
        let goingOut = QuestionnaireQuestions.questions(for: BuiltInTemplates.goingOut)
        // First 3 questions are grooming (shower, hair, makeup), last is transport
        #expect(goingOut[0].kind == .grooming) // "Will you be showering?"
        #expect(goingOut[1].kind == .grooming) // "How much time do you need for hair?"
        #expect(goingOut[2].kind == .grooming) // "Will you be doing makeup?"
        #expect(goingOut[3].kind == .transport) // "How are you getting there?"
    }

    @Test("Going to Work breakfast question has meal kind")
    func goingToWorkMealKind() {
        let goingToWork = QuestionnaireQuestions.questions(for: BuiltInTemplates.goingToWork)
        // Question 4 (index 3) is "Will you eat breakfast at home?"
        #expect(goingToWork[3].kind == .meal)
    }

    @Test("Catching a Flight has packing and checkIn kinds")
    func catchingAFlightKinds() {
        let flight = QuestionnaireQuestions.questions(for: BuiltInTemplates.catchingAFlight)
        #expect(flight[0].kind == .packing)   // "How packed are your bags?"
        #expect(flight[1].kind == .checkIn)   // "Have you checked in online?"
        #expect(flight[2].kind == .checkIn)   // "Are you checking bags?"
        #expect(flight[3].kind == .transport) // "How are you getting to the airport?"
    }
}
