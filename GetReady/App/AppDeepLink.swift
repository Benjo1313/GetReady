import Foundation

enum AppDeepLink: Equatable, Sendable, Identifiable {
    case groupInvite(token: String)

    var id: String {
        switch self {
        case .groupInvite(let token):
            "groupInvite-\(token)"
        }
    }

    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        let pathParts = components.path
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        let host = components.host?.lowercased()

        let token: String?
        if ["http", "https"].contains(components.scheme?.lowercased()), host == "getready.app" {
            token = Self.inviteToken(from: pathParts)
        } else if components.scheme?.lowercased() == "getready" {
            token = Self.inviteToken(from: [host].compactMap { $0 } + pathParts)
        } else {
            token = nil
        }

        guard let token, !token.isEmpty else { return nil }
        self = .groupInvite(token: token)
    }

    private static func inviteToken(from pathParts: [String]) -> String? {
        guard pathParts.count == 2, pathParts[0].lowercased() == "invite" else {
            return nil
        }

        let token = pathParts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }
}
