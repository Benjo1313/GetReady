import SwiftData
import Foundation

@Model
final class Checkpoint {
    var id: UUID
    var name: String
    var startTime: Date
    var durationMinutes: Int
    var isCompleted: Bool
    var event: Event?

    init(name: String, startTime: Date, durationMinutes: Int) {
        self.id = UUID()
        self.name = name
        self.startTime = startTime
        self.durationMinutes = durationMinutes
        self.isCompleted = false
    }
}
