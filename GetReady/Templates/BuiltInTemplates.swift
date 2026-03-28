import Foundation

enum BuiltInTemplates {
    struct Entry: Identifiable {
        let id = UUID()
        let name: String
        let tasks: [TaskDefinition]
    }

    static let all: [Entry] = [goingOut, goingToWork, casualDayOut, catchingAFlight]

    /// Tasks listed in execution order (first → last before deadline).
    static let goingOut = Entry(name: "Going Out", tasks: [
        TaskDefinition(name: "Pick outfit",   defaultDurationMinutes: 10),
        TaskDefinition(name: "Shower",        defaultDurationMinutes: 20),
        TaskDefinition(name: "Do hair",       defaultDurationMinutes: 30),
        TaskDefinition(name: "Makeup",        defaultDurationMinutes: 20),
        TaskDefinition(name: "Pack bag",      defaultDurationMinutes: 5),
        TaskDefinition(name: "Travel",        defaultDurationMinutes: 20),
    ])

    static let goingToWork = Entry(name: "Going to Work", tasks: [
        TaskDefinition(name: "Eat breakfast", defaultDurationMinutes: 10),
        TaskDefinition(name: "Pick outfit",   defaultDurationMinutes: 5),
        TaskDefinition(name: "Do hair",       defaultDurationMinutes: 20),
        TaskDefinition(name: "Makeup",        defaultDurationMinutes: 15),
        TaskDefinition(name: "Pack bag",      defaultDurationMinutes: 5),
        TaskDefinition(name: "Travel",        defaultDurationMinutes: 20),
    ])

    static let casualDayOut = Entry(name: "Casual Day Out", tasks: [
        TaskDefinition(name: "Pick outfit",   defaultDurationMinutes: 5),
        TaskDefinition(name: "Do hair",       defaultDurationMinutes: 15),
        TaskDefinition(name: "Makeup",        defaultDurationMinutes: 10),
        TaskDefinition(name: "Travel",        defaultDurationMinutes: 15),
    ])

    /// Deadline = boarding time. Includes airport buffer for check-in and security.
    static let catchingAFlight = Entry(name: "Catching a Flight", tasks: [
        TaskDefinition(name: "Pack bags",            defaultDurationMinutes: 30),
        TaskDefinition(name: "Get dressed",          defaultDurationMinutes: 10),
        TaskDefinition(name: "Check documents",      defaultDurationMinutes: 5),
        TaskDefinition(name: "Travel to airport",    defaultDurationMinutes: 45),
        TaskDefinition(name: "Check in / drop bags", defaultDurationMinutes: 20),
        TaskDefinition(name: "Security",             defaultDurationMinutes: 30),
        TaskDefinition(name: "Get to gate",          defaultDurationMinutes: 15),
    ])
}
