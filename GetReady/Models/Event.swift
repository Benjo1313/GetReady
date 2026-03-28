import SwiftData
import Foundation

@Model
final class Event {
    var id: UUID
    var name: String
    var arrivalTime: Date
    var createdAt: Date
    var location: String?
    @Relationship(deleteRule: .cascade) var checkpoints: [Checkpoint]

    init(name: String, arrivalTime: Date, location: String? = nil) {
        self.id = UUID()
        self.name = name
        self.arrivalTime = arrivalTime
        self.location = location
        self.createdAt = Date()
        self.checkpoints = []
    }
}
