import Foundation
import Testing
@testable import GetReady

@Suite("App deep links")
struct AppDeepLinkTests {
    @Test("parses universal invite links")
    func parsesUniversalInviteLinks() {
        let link = AppDeepLink(url: URL(string: "https://getready.app/invite/raw-token")!)

        #expect(link == .groupInvite(token: "raw-token"))
    }

    @Test("parses custom scheme invite links")
    func parsesCustomSchemeInviteLinks() {
        let link = AppDeepLink(url: URL(string: "getready://invite/raw-token")!)

        #expect(link == .groupInvite(token: "raw-token"))
    }

    @Test("rejects unsupported invite link shapes")
    func rejectsUnsupportedLinks() {
        #expect(AppDeepLink(url: URL(string: "https://example.com/invite/raw-token")!) == nil)
        #expect(AppDeepLink(url: URL(string: "https://getready.app/events/raw-token")!) == nil)
        #expect(AppDeepLink(url: URL(string: "https://getready.app/invite")!) == nil)
        #expect(AppDeepLink(url: URL(string: "https://getready.app/invite/raw-token/extra")!) == nil)
    }
}
