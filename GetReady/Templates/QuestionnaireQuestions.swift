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
            QuestionOption(label: "Yes, full shower (~20 min)"),
            QuestionOption(label: "Quick freshen up (~10 min)"),
            QuestionOption(label: "No, skip it"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "How much time do you need for hair?", options: [
            QuestionOption(label: "Minimal — just brushed (~5 min)"),
            QuestionOption(label: "Styled (~20 min)"),
            QuestionOption(label: "Full blowout (~40 min)"),
            QuestionOption(label: "Skipping hair today"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Will you be doing makeup?", options: [
            QuestionOption(label: "Full routine (~20 min)"),
            QuestionOption(label: "Light / natural (~10 min)"),
            QuestionOption(label: "No makeup"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "How are you getting there?", options: [
            QuestionOption(label: "Driving (~20 min)"),
            QuestionOption(label: "Rideshare (~25 min)"),
            QuestionOption(label: "Public transit (~30 min)"),
            QuestionOption(label: "Walking (~15 min)"),
        ], kind: .transport),
    ]

    static let goingToWork: [QuestionnaireQuestion] = [
        QuestionnaireQuestion(text: "Will you shower before work?", options: [
            QuestionOption(label: "Yes (~15 min)"),
            QuestionOption(label: "Quick shower (~8 min)"),
            QuestionOption(label: "No, already done"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Do you style your hair for work?", options: [
            QuestionOption(label: "Full style (~20 min)"),
            QuestionOption(label: "Quick style (~10 min)"),
            QuestionOption(label: "No styling needed"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Will you be doing makeup?", options: [
            QuestionOption(label: "Yes (~15 min)"),
            QuestionOption(label: "Light / quick (~8 min)"),
            QuestionOption(label: "No"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Will you eat breakfast at home?", options: [
            QuestionOption(label: "Yes, sit-down breakfast (~10 min)"),
            QuestionOption(label: "Quick grab and go (~5 min)"),
            QuestionOption(label: "No / eating out"),
        ], kind: .meal),
        QuestionnaireQuestion(text: "How are you commuting?", options: [
            QuestionOption(label: "Driving (~20 min)"),
            QuestionOption(label: "Public transit (~30 min)"),
            QuestionOption(label: "Walking or cycling (~20 min)"),
        ], kind: .transport),
    ]

    static let casualDayOut: [QuestionnaireQuestion] = [
        QuestionnaireQuestion(text: "Will you be showering?", options: [
            QuestionOption(label: "Yes (~15 min)"),
            QuestionOption(label: "No"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "How much effort are you putting into hair?", options: [
            QuestionOption(label: "Just brushed (~5 min)"),
            QuestionOption(label: "Styled (~15 min)"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "Any makeup today?", options: [
            QuestionOption(label: "Yes (~10 min)"),
            QuestionOption(label: "Minimal (~5 min)"),
            QuestionOption(label: "No"),
        ], kind: .grooming),
        QuestionnaireQuestion(text: "How are you getting there?", options: [
            QuestionOption(label: "Driving (~15 min)"),
            QuestionOption(label: "Public transit (~20 min)"),
            QuestionOption(label: "Walking (~10 min)"),
        ], kind: .transport),
    ]

    static let catchingAFlight: [QuestionnaireQuestion] = [
        QuestionnaireQuestion(text: "How packed are your bags?", options: [
            QuestionOption(label: "All packed and ready to go"),
            QuestionOption(label: "Mostly packed, need to finish (~15 min)"),
            QuestionOption(label: "Need to pack (~30 min)"),
            QuestionOption(label: "Haven't started packing (~45 min)"),
        ], kind: .packing),
        QuestionnaireQuestion(text: "Have you checked in online?", options: [
            QuestionOption(label: "Yes, all done"),
            QuestionOption(label: "No, need to check in (~5 min)"),
        ], kind: .checkIn),
        QuestionnaireQuestion(text: "Are you checking bags?", options: [
            QuestionOption(label: "Yes, dropping bags at the desk"),
            QuestionOption(label: "Carry-on only"),
        ], kind: .checkIn),
        QuestionnaireQuestion(text: "How are you getting to the airport?", options: [
            QuestionOption(label: "Driving / being dropped off (~45 min)"),
            QuestionOption(label: "Rideshare (~50 min)"),
            QuestionOption(label: "Public transit (~60 min)"),
        ], kind: .transport),
    ]
}
