import CoreLocation
import Foundation

protocol TransitRoutingClient: Sendable {
    func itineraries(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        arriveBy arrivalDate: Date,
        limit: Int
    ) async throws -> [TransitItinerary]
}

struct UnavailableTransitRoutingClient: TransitRoutingClient {
    func itineraries(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        arriveBy arrivalDate: Date,
        limit: Int
    ) async throws -> [TransitItinerary] {
        []
    }
}

final class TransitousTransitClient: TransitRoutingClient, @unchecked Sendable {
    private let session: URLSession
    private let baseURL: URL
    private let userAgent: String

    init(
        session: URLSession = .shared,
        baseURL: URL = URL(string: "https://api.transitous.org/api/v5/plan")!,
        userAgent: String = "GetReady/1.0 (https://github.com/Benjo1313/GetReady)"
    ) {
        self.session = session
        self.baseURL = baseURL
        self.userAgent = userAgent
    }

    func itineraries(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        arriveBy arrivalDate: Date,
        limit: Int = 4
    ) async throws -> [TransitItinerary] {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return []
        }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        components.queryItems = [
            URLQueryItem(name: "fromPlace", value: "\(origin.latitude),\(origin.longitude)"),
            URLQueryItem(name: "toPlace", value: "\(destination.latitude),\(destination.longitude)"),
            URLQueryItem(name: "time", value: formatter.string(from: arrivalDate)),
            URLQueryItem(name: "arriveBy", value: "true"),
            URLQueryItem(name: "numItineraries", value: "\(max(limit + 2, 6))"),
        ]

        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return []
        }

        return try Self.decodeItineraries(from: data, arriveBy: arrivalDate, limit: limit)
    }

    static func decodeItineraries(
        from data: Data,
        arriveBy arrivalDate: Date,
        limit: Int = 4
    ) throws -> [TransitItinerary] {
        let payload = try JSONDecoder().decode(MotisPlanResponse.self, from: data)
        let parserWithFractional = ISO8601DateFormatter()
        parserWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let parserBasic = ISO8601DateFormatter()
        parserBasic.formatOptions = [.withInternetDateTime]

        func parseDate(_ raw: String?) -> Date? {
            guard let raw else { return nil }
            return parserWithFractional.date(from: raw) ?? parserBasic.date(from: raw)
        }

        var decoded: [TransitItinerary] = []
        var seenKeys: Set<String> = []

        for (index, item) in payload.itineraries.enumerated() {
            guard let start = parseDate(item.startTime),
                  let end = parseDate(item.endTime) else {
                continue
            }

            let legs: [TransitLeg] = item.legs.enumerated().compactMap { legIndex, leg in
                guard let legStart = parseDate(leg.startTime),
                      let legEnd = parseDate(leg.endTime) else {
                    return nil
                }

                return TransitLeg(
                    id: "\(index)-\(legIndex)-\(leg.mode)-\(Int(legStart.timeIntervalSince1970))",
                    mode: TransitMode(motisMode: leg.mode),
                    agencyName: leg.agencyName,
                    routeShortName: leg.routeShortName,
                    routeLongName: leg.routeLongName,
                    routeColorHex: leg.routeColor,
                    routeTextColorHex: leg.routeTextColor,
                    headsign: leg.headsign,
                    fromName: leg.from?.name,
                    toName: leg.to?.name,
                    startTime: legStart,
                    endTime: legEnd,
                    isRealTime: leg.realTime ?? false
                )
            }

            let hasTransit = legs.contains { $0.mode != .walk }
            guard hasTransit else { continue }

            let durationSeconds = item.duration ?? Int(end.timeIntervalSince(start))
            let durationMinutes = max(1, Int(ceil(Double(durationSeconds) / 60.0)))

            let routeSignature = legs
                .filter { $0.mode != .walk }
                .map(\.badgeLabel)
                .joined(separator: ">")
            let dedupeKey = "\(routeSignature)-\(Int(start.timeIntervalSince1970 / 60))"
            guard seenKeys.insert(dedupeKey).inserted else { continue }

            decoded.append(
                TransitItinerary(
                    id: dedupeKey,
                    startTime: start,
                    endTime: end,
                    durationMinutes: durationMinutes,
                    legs: legs
                )
            )
        }

        let graceDeadline = arrivalDate.addingTimeInterval(120)
        let onTime = decoded
            .filter { $0.endTime <= graceDeadline }
            .sorted { lhs, rhs in
                if lhs.startTime != rhs.startTime {
                    return lhs.startTime > rhs.startTime
                }
                return lhs.durationMinutes < rhs.durationMinutes
            }

        if !onTime.isEmpty {
            return Array(onTime.prefix(max(1, limit)))
        }

        let fallback = decoded.sorted { lhs, rhs in
            abs(lhs.endTime.timeIntervalSince(arrivalDate)) < abs(rhs.endTime.timeIntervalSince(arrivalDate))
        }
        return Array(fallback.prefix(max(1, limit)))
    }
}

// MARK: - MOTIS v5 Wire Format

private struct MotisPlanResponse: Decodable {
    let itineraries: [MotisItinerary]

    private enum CodingKeys: String, CodingKey {
        case itineraries
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.itineraries = try container.decodeIfPresent([MotisItinerary].self, forKey: .itineraries) ?? []
    }
}

private struct MotisItinerary: Decodable {
    let duration: Int?
    let startTime: String?
    let endTime: String?
    let legs: [MotisLeg]

    private enum CodingKeys: String, CodingKey {
        case duration, startTime, endTime, legs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.duration = try container.decodeIfPresent(Int.self, forKey: .duration)
        self.startTime = try container.decodeIfPresent(String.self, forKey: .startTime)
        self.endTime = try container.decodeIfPresent(String.self, forKey: .endTime)
        self.legs = try container.decodeIfPresent([MotisLeg].self, forKey: .legs) ?? []
    }
}

private struct MotisLeg: Decodable {
    let mode: String
    let agencyName: String?
    let routeShortName: String?
    let routeLongName: String?
    let routeColor: String?
    let routeTextColor: String?
    let headsign: String?
    let from: MotisPlace?
    let to: MotisPlace?
    let startTime: String?
    let endTime: String?
    let realTime: Bool?
}

private struct MotisPlace: Decodable {
    let name: String?
}
