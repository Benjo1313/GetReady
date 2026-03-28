import SwiftData
import Foundation

@Model
final class Event {
    var id: UUID
    var name: String
    var arrivalTime: Date
    var createdAt: Date
    @Relationship(deleteRule: .cascade) var checkpoints: [Checkpoint]

    init(name: String, arrivalTime: Date) {
        self.id = UUID()
        self.name = name
        self.arrivalTime = arrivalTime
        self.createdAt = Date()
        self.checkpoints = []
    }
}
