import Foundation
import MapKit

enum TransitMode: String, Sendable, Equatable, Hashable, Codable {
    case walk
    case bus
    case subway
    case rail
    case tram
    case ferry
    case other

    init(motisMode: String) {
        switch motisMode.uppercased() {
        case "WALK":
            self = .walk
        case "BUS", "COACH":
            self = .bus
        case "SUBWAY", "METRO":
            self = .subway
        case "RAIL", "REGIONAL_RAIL", "REGIONAL_FAST_RAIL", "LONG_DISTANCE", "SUBURBAN":
            self = .rail
        case "TRAM", "LIGHT_RAIL":
            self = .tram
        case "FERRY":
            self = .ferry
        default:
            self = .other
        }
    }

    var sfSymbol: String {
        switch self {
        case .walk: "figure.walk"
        case .bus: "bus.fill"
        case .subway: "tram.fill.tunnel"
        case .rail: "train.side.front.car"
        case .tram: "tram.fill"
        case .ferry: "ferry.fill"
        case .other: "tram.fill"
        }
    }

    var displayLabel: String {
        switch self {
        case .walk: "Walk"
        case .bus: "Bus"
        case .subway: "Train"
        case .rail: "Rail"
        case .tram: "Tram"
        case .ferry: "Ferry"
        case .other: "Transit"
        }
    }
}

struct TransitLeg: Sendable, Equatable, Hashable, Identifiable {
    let id: String
    let mode: TransitMode
    let agencyName: String?
    let routeShortName: String?
    let routeLongName: String?
    let routeColorHex: String?
    let routeTextColorHex: String?
    let headsign: String?
    let fromName: String?
    let toName: String?
    let startTime: Date
    let endTime: Date
    let isRealTime: Bool

    var durationMinutes: Int {
        max(1, Int(ceil(endTime.timeIntervalSince(startTime) / 60.0)))
    }

    var badgeLabel: String {
        let short = routeShortName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !short.isEmpty {
            return mode == .bus ? "#\(short)" : short
        }
        let long = routeLongName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !long.isEmpty {
            return long
        }
        return mode.displayLabel
    }

    var displayTitle: String {
        let short = routeShortName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let long = routeLongName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        switch mode {
        case .bus:
            if !short.isEmpty && !long.isEmpty {
                return "Bus #\(short) · \(long)"
            } else if !short.isEmpty {
                return "Bus #\(short)"
            } else if !long.isEmpty {
                return long
            }
            return "Bus"
        case .subway, .rail, .tram, .ferry, .other:
            if !short.isEmpty && !long.isEmpty && short.caseInsensitiveCompare(long) != .orderedSame {
                return "\(short) · \(long)"
            } else if !long.isEmpty {
                return long
            } else if !short.isEmpty {
                return short
            }
            return mode.displayLabel
        case .walk:
            return "Walk"
        }
    }

    var agencyShortLabel: String? {
        guard let agency = agencyName?.trimmingCharacters(in: .whitespacesAndNewlines), !agency.isEmpty else {
            return nil
        }
        let lower = agency.lowercased()
        if lower.contains("chicago transit") { return "CTA" }
        if lower.contains("metra") { return "Metra" }
        if lower.contains("pace") { return "Pace" }
        if lower.contains("mta") || lower.contains("new york city transit") { return "MTA" }
        return agency
    }
}

struct TransitItinerary: Sendable, Equatable, Hashable, Identifiable {
    let id: String
    let startTime: Date
    let endTime: Date
    let durationMinutes: Int
    let legs: [TransitLeg]

    var transitLegs: [TransitLeg] {
        legs.filter { $0.mode != .walk }
    }

    var primaryTransitLeg: TransitLeg? {
        transitLegs.first
    }

    var walkingMinutes: Int {
        legs
            .filter { $0.mode == .walk }
            .reduce(0) { $0 + max(0, Int(round($1.endTime.timeIntervalSince($1.startTime) / 60.0))) }
    }

    var boardingStopName: String? {
        primaryTransitLeg?.fromName
    }

    var agencyLabel: String? {
        primaryTransitLeg?.agencyShortLabel
    }

    var shortRouteSummary: String {
        let labels = transitLegs.map(\.badgeLabel)
        if labels.isEmpty { return "Walk" }
        return labels.joined(separator: " → ")
    }

    var summary: String {
        let routeText: String
        if transitLegs.count == 1, let leg = transitLegs.first {
            routeText = leg.displayTitle
        } else {
            routeText = shortRouteSummary
        }
        let prefix = agencyLabel.map { "\($0) " } ?? ""
        return "\(prefix)\(routeText) · Leave \(startTime.formatted(date: .omitted, time: .shortened))"
    }

    /// Computes how many minutes before `deadline` the Travel checkpoint should start
    /// so the user actually leaves in time to catch this scheduled departure.
    func requiredDurationMinutes(forDeadline deadline: Date) -> Int {
        let leaveGapMinutes = Int(ceil(deadline.timeIntervalSince(startTime) / 60.0))
        if leaveGapMinutes >= durationMinutes && leaveGapMinutes <= 240 {
            return max(1, leaveGapMinutes)
        }
        return max(1, durationMinutes)
    }
}

struct TravelEstimate: Sendable, Equatable {
    let durationMinutes: Int
    let mode: MKDirectionsTransportType
    let arrivalDate: Date?
    let expectedDepartureDate: Date?
    let expectedArrivalDate: Date?
    let isTimeAware: Bool
    let transitItineraries: [TransitItinerary]
    let sourceLabel: String

    init(
        durationMinutes: Int,
        mode: MKDirectionsTransportType,
        arrivalDate: Date? = nil,
        expectedDepartureDate: Date? = nil,
        expectedArrivalDate: Date? = nil,
        isTimeAware: Bool = false,
        transitItineraries: [TransitItinerary] = [],
        sourceLabel: String = "Estimated route"
    ) {
        self.durationMinutes = max(1, durationMinutes)
        self.mode = mode
        self.arrivalDate = arrivalDate
        self.expectedDepartureDate = expectedDepartureDate
        self.expectedArrivalDate = expectedArrivalDate
        self.isTimeAware = isTimeAware
        self.transitItineraries = transitItineraries
        self.sourceLabel = sourceLabel
    }
}

struct TravelPreview: Sendable, Equatable {
    let drivingEstimate: TravelEstimate?
    let transitEstimate: TravelEstimate?

    var isEmpty: Bool {
        drivingEstimate == nil && transitEstimate == nil
    }
}
