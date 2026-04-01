import Foundation

enum QuestionnaireQuestions {
    static func questions(for template: BuiltInTemplates.Entry) -> [QuestionnaireQuestion] {
        switch template.name {
        case BuiltInTemplates.goingOut.name:        return goingOut
        case BuiltInTemplates.goingToWork.name:     return goingToWork
        case BuiltInTemplates.casualDayOut.name:    return casualDayOut
        case BuiltInTemplates.catchingAFlight.name: return catchingAFlight
        default: return []
        }
    }

    static let goingOut: [QuestionnaireQuestion] = [
        QuestionnaireQuestion(text: "Will you be showering?", options: [
            QuestionOption(label: "Yes, full shower"),
            QuestionOption(label: "Quick freshen up"),
            QuestionOption(label: "No, skip it"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "How much time do you need for hair?", options: [
            QuestionOption(label: "Minimal"),
            QuestionOption(label: "Styled"),
            QuestionOption(label: "Full blowout"),
            QuestionOption(label: "Skipping hair today"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Will you be doing makeup?", options: [
            QuestionOption(label: "Full routine"),
            QuestionOption(label: "Light / natural"),
            QuestionOption(label: "No makeup"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "How are you getting there?", options: [
            QuestionOption(label: "Driving"),
            QuestionOption(label: "Rideshare"),
            QuestionOption(label: "Public transit"),
            QuestionOption(label: "Walking"),
        ], kind: .transport),
    ]

    static let goingToWork: [QuestionnaireQuestion] = [
        QuestionnaireQuestion(text: "Will you shower before work?", options: [
            QuestionOption(label: "Yes"),
            QuestionOption(label: "Quick shower"),
            QuestionOption(label: "No, already done"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Do you style your hair for work?", options: [
            QuestionOption(label: "Full style"),
            QuestionOption(label: "Quick style"),
            QuestionOption(label: "No styling needed"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Will you be doing makeup?", options: [
            QuestionOption(label: "Yes"),
            QuestionOption(label: "Light / quick"),
            QuestionOption(label: "No"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Will you eat breakfast at home?", options: [
            QuestionOption(label: "Yes, sit-down breakfast"),
            QuestionOption(label: "Quick grab and go"),
            QuestionOption(label: "No / eating out"),
        ], kind: .meal),
        QuestionnaireQuestion(text: "How are you commuting?", options: [
            QuestionOption(label: "Driving"),
            QuestionOption(label: "Public transit"),
            QuestionOption(label: "Walking or cycling"),
        ], kind: .transport),
    ]

    static let casualDayOut: [QuestionnaireQuestion] = [
        QuestionnaireQuestion(text: "Will you be showering?", options: [
            QuestionOption(label: "Yes"),
            QuestionOption(label: "No"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "How much effort are you putting into hair?", options: [
            QuestionOption(label: "Just brushed"),
            QuestionOption(label: "Styled"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Any makeup today?", options: [
            QuestionOption(label: "Yes"),
            QuestionOption(label: "Minimal"),
            QuestionOption(label: "No"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "How are you getting there?", options: [
            QuestionOption(label: "Driving"),
            QuestionOption(label: "Public transit"),
            QuestionOption(label: "Walking"),
        ], kind: .transport),
    ]

    static let catchingAFlight: [QuestionnaireQuestion] = [
        QuestionnaireQuestion(text: "How packed are your bags?", options: [
            QuestionOption(label: "All packed and ready to go"),
            QuestionOption(label: "Mostly packed, need to finish"),
            QuestionOption(label: "Need to pack"),
            QuestionOption(label: "Haven't started packing"),
        ], kind: .packing),
        QuestionnaireQuestion(text: "Have you checked in online?", options: [
            QuestionOption(label: "Yes, all done"),
            QuestionOption(label: "No, need to check in"),
        ], kind: .checkIn),
        QuestionnaireQuestion(text: "Are you checking bags?", options: [
            QuestionOption(label: "Yes, dropping bags at the desk"),
            QuestionOption(label: "Carry-on only"),
        ], kind: .checkIn),
        QuestionnaireQuestion(text: "How are you getting to the airport?", options: [
            QuestionOption(label: "Driving / being dropped off"),
            QuestionOption(label: "Rideshare"),
            QuestionOption(label: "Public transit"),
        ], kind: .transport),
    ]
}
