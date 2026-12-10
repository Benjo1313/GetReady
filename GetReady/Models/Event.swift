import SwiftData
import Foundation

@Model
final class Event {
    var id: UUID
    var name: String
    var arrivalTime: Date
    var createdAt: Date
    var location: String?
    var latitude: Double?
    var longitude: Double?
    var hasStarted: Bool
    var sharedEventID: UUID?
    var bufferMinutes: Int = 0
    var travelSummary: String? = nil
    var travelModeRaw: String? = nil
    @Relationship(deleteRule: .cascade) var checkpoints: [Checkpoint]

    init(name: String, arrivalTime: Date, location: String? = nil,
         latitude: Double? = nil, longitude: Double? = nil,
         sharedEventID: UUID? = nil,
         bufferMinutes: Int = 0,
         travelSummary: String? = nil,
         travelModeRaw: String? = nil) {
        self.id = UUID()
        self.name = name
        self.arrivalTime = arrivalTime
        self.location = location
        self.latitude = latitude
        self.longitude = longitude
        self.createdAt = Date()
        self.hasStarted = false
        self.sharedEventID = sharedEventID
        self.bufferMinutes = max(0, bufferMinutes)
        self.travelSummary = travelSummary
        self.travelModeRaw = travelModeRaw
        self.checkpoints = []
    }
}
