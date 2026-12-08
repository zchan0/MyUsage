import Foundation
import Testing
@testable import MyUsage

struct ClaudeNetworkPreflightTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func normalizesISOAlpha2Allowlist() {
        #expect(ClaudeNetworkGuardSettings.normalizeRegions(" us; jp, SG\tgb\nsg; USA, H1, XX, ıT ")
                == ["US", "JP", "SG", "GB"])
        #expect(ClaudeNetworkGuardSettings.normalizeRegions(" ; , \n").isEmpty)
    }

    @Test func evaluatesOnlyRegionAndEdge() throws {
        let data = Data("loc=us\r\ncolo=LAX\r\nip=192.0.2.1\r\n".utf8)
        let result = try #require(ClaudeNetworkPreflight.parse(data, allowedRegions: ["US"], checkedAt: now))
        #expect(result == .init(loc: "US", colo: "LAX", checkedAt: now, allowed: true))
        let blocked = try #require(ClaudeNetworkPreflight.parse(data, allowedRegions: [], checkedAt: now))
        #expect(!blocked.allowed)
        #expect(blocked.blockedMessage == "Blocked: api.anthropic.com routed via US (LAX). Switch proxy node and retry.")
        let optional = ClaudeNetworkPreflight.parse(Data("loc=HK\ncolo=??".utf8),
                                                     allowedRegions: ["US"], checkedAt: now)
        #expect(optional?.colo == nil)
        #expect(optional?.allowed == false)
    }

    @Test(arguments: ["", "colo=LAX", "loc=USA", "loc=U1", "loc=éS"])
    func rejectsInvalidTrace(_ body: String) {
        #expect(ClaudeNetworkPreflight.parse(Data(body.utf8), allowedRegions: ["US"], checkedAt: now) == nil)
    }

    @Test func sendsUnauthenticatedTraceAndRejectsHTTPFailure() async {
        let session = ClaudeOAuthClient.makeSession()
        defer { session.invalidateAndCancel() }
        #expect(session.configuration.urlCache == nil)
        #expect(session.configuration.httpCookieStorage == nil)
        #expect(!session.configuration.httpShouldSetCookies)
        await #expect(throws: URLError.self) {
            try await ClaudeNetworkPreflight.check(using: session, allowedRegions: ["US"], now: { now }) { _, request in
                #expect(request.url?.absoluteString == "https://api.anthropic.com/cdn-cgi/trace")
                #expect(request.timeoutInterval == 5)
                for header in ["Authorization", "Cookie", "anthropic-beta"] {
                    #expect(request.value(forHTTPHeaderField: header) == nil)
                }
                return claudeTestResponse(request, status: 503, body: "loc=US")
            }
        }
    }
}

func claudeTestResponse(_ request: URLRequest, status: Int = 200, body: String,
                        headers: [String: String]? = nil) -> (Data, HTTPURLResponse) {
    (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status,
                                     httpVersion: "HTTP/1.1", headerFields: headers)!)
}
