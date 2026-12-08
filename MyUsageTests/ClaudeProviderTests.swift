import Foundation
import os
import Testing
@testable import MyUsage

struct ClaudeProviderTests {
    @Test func mapsOnlyActiveResetCreditsAndSortsByExpiryThenID() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let receivedAt = now.addingTimeInterval(-60)
        let input = Data("""
        {"session_id":"synthetic-session","version":"2.1.synthetic","cedar_ember":{"grants":[
            {"id":"no-expiry","resets_left":1,"label":"Anytime"},
            {"id":"later","resets_left":2,"ends_at":1800000600},
            {"id":"early-b","resets_left":1,"ends_at":1800000300},
            {"id":"early-a","resets_left":3,"ends_at":1800000300,"label":"  Weekly boost  "},
            {"id":"zero","resets_left":0,"ends_at":1800000100},
            {"id":"unusable","resets_left":2,"usable_now":false},
            {"id":"expired","resets_left":5,"ends_at":1800000000}
        ]}}
        """.utf8)
        let receipt = try ClaudeStatuslineSnapshot.capture(input, receivedAt: receivedAt)
        let inventory = try #require(ClaudeProvider.mapToSnapshot(receipt, now: now).resetCredits)
        #expect(inventory.reportedAvailableCount == 7)
        #expect(inventory.availableCredits.map(\.id) == ["early-a", "early-b", "later", "no-expiry"])
        #expect(inventory.availableCredits.map(\.label) == ["Weekly boost", nil, nil, "Anytime"])
        let grants = try #require(receipt.resetCredits)
        let countsByID = Dictionary(uniqueKeysWithValues: grants.map { ($0.id, $0.resetsLeft) })
        #expect(inventory.availableCredits.allSatisfy { $0.count == countsByID[$0.id] })
        #expect(inventory.availableCredits.allSatisfy { $0.grantedAt == nil })
        #expect(inventory.availableCredits.last?.expiresAt == nil)
        #expect(inventory.earliestExpiration == now.addingTimeInterval(300))
        #expect(inventory.fetchedAt == receivedAt)
    }

    @Test func omitsInventoryWithoutActiveGrants() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let variants: [[ClaudeStatuslineSnapshot.ResetCreditGrant]?] = [
            nil,
            [.init(id: "expired", label: nil, resetsLeft: 1, endsAt: now.timeIntervalSince1970, usableNow: true)]
        ]
        for grants in variants {
            let receipt = ClaudeStatuslineSnapshot(schemaVersion: 1, receivedAt: now.timeIntervalSince1970,
                sessionID: "synthetic-session", claudeCodeVersion: "2.1.synthetic",
                rateLimits: .init(fiveHour: nil, sevenDay: nil), resetCredits: grants)
            #expect(ClaudeProvider.mapToSnapshot(receipt, now: now).resetCredits == nil)
        }
    }

    @Test @MainActor
    func localUsageScanPopulatesReportedAndEstimatedCostsWithoutAccountIdentity() async throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        let date = Date.now
        let logs = f.root.appendingPathComponent("synthetic-logs")
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        let rows = (0..<2).map { i in
            let timestamp = ISO8601DateFormatter().string(from: date.addingTimeInterval(Double(-86400 * i)))
            return """
            {"type":"assistant","timestamp":"\(timestamp)","costUSD":2,"message":{"model":"claude-sonnet-4-5","usage":{"input_tokens":10,"output_tokens":1}}}
            """
        }
        let timestamp = ISO8601DateFormatter().string(from: date)
        let estimatedRow = """
        {"type":"assistant","timestamp":"\(timestamp)","message":{"model":"claude-sonnet-4-5","usage":{"input_tokens":10,"output_tokens":1}}}
        """
        let transcript = (rows + [estimatedRow]).joined(separator: "\n")
        try Data(transcript.utf8).write(to: logs.appendingPathComponent("session.jsonl"))
        let pricing = ModelPricingCatalog(tables: [.anthropic: [
            "claude-sonnet-4-5": .init(inputPerMillion: 30, outputPerMillion: 200)
        ]])
        let provider = ClaudeProvider(directory: f.directory, logRoots: [logs],
                                      accountURL: f.accountURL, pricingProvider: { pricing })
        await provider.refresh(trigger: .automatic)
        #expect(provider.snapshot?.localUsage?.summary30d.reportedCostUSD == 4)
        #expect(provider.snapshot?.localUsage?.summary30d.estimatedCostUSD == 0.0005)
        #expect(provider.snapshot?.localUsage?.summary30d.totalTokens == 33)
        #expect(provider.snapshot?.email == nil)
        #expect(provider.snapshot?.planName == nil)
    }
}

extension ClaudeProviderTests {
    @Test(arguments: [false, true])
    @MainActor
    func detectsLocalInstallationBeforeFirstRefresh(installed: Bool) throws {
        let fixture = try ClaudeStatuslineFixture()
        defer { fixture.cleanup() }
        let provider = ClaudeProvider(directory: fixture.directory, logRoots: [], accountURL: fixture.accountURL,
                                      client: ClaudeOAuthClient(loadCredentials: {
            Issue.record("Installation detection must skip credential reads")
            return nil
        }), makeSession: {
            Issue.record("Installation detection must skip session creation")
            return ClaudeOAuthClient.makeSession()
        }, hasLocalInstallation: { installed })

        #expect(provider.snapshot == nil)
        #expect(provider.localAccount == nil)
        #expect(provider.isAvailable == installed)
    }

    @Test @MainActor
    func automaticRefreshUsesOnlyLocalInputsAndKeepsExpiredQuota() async throws {
        let fixture = try ClaudeStatuslineFixture()
        defer { fixture.cleanup() }
        let date = fixture.now.addingTimeInterval(700_000)
        try fixture.store.write(fixture.input(), now: fixture.now)
        let provider = ClaudeProvider(directory: fixture.directory, logRoots: [],
                                      accountURL: fixture.accountURL, now: { date },
                                      client: ClaudeOAuthClient(loadCredentials: {
            Issue.record("Automatic refresh must skip credential reads")
            return nil
        }, send: { _, _ in
            Issue.record("Automatic refresh must skip HTTP")
            throw URLError(.badServerResponse)
        }), makeSession: {
            Issue.record("Automatic refresh must skip session creation")
            return ClaudeOAuthClient.makeSession()
        })

        await provider.refresh(trigger: .automatic)
        #expect(provider.snapshot?.lastRefreshed == fixture.now)
        #expect(provider.snapshot?.sessionUsage?.percentUsed == 23.5)
        #expect(provider.snapshot?.weeklyUsage?.percentUsed == 41.2)
        #expect(!provider.isNotificationEligible)
        #expect(!FileManager.default.fileExists(atPath: fixture.settings.path))
    }

    @Test(arguments: [200, 503, -1])
    @MainActor
    func blockedAndFailedPreflightKeepCachedBars(status: Int) async throws {
        let fixture = try ClaudeStatuslineFixture()
        defer { fixture.cleanup() }
        let now = fixture.now
        try fixture.store.write(fixture.input(), now: now)
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let client = ClaudeOAuthClient(loadCredentials: {
            Issue.record("Failed preflight must skip credential reads")
            return nil
        }, send: { _, request in
            #expect(request.url?.path == "/cdn-cgi/trace")
            if status == -1 { throw URLError(.timedOut) }
            return claudeTestResponse(request, status: status, body: "loc=HK\ncolo=HKG\nip=192.0.2.1")
        })
        let provider = ClaudeProvider(directory: fixture.directory, logRoots: [], accountURL: fixture.accountURL,
                                      now: { now }, defaults: defaults, client: client)
        await provider.refresh(trigger: .manual)
        if status == 200 {
            #expect(provider.lastPreflight?.loc == "HK")
            #expect(provider.error == "Blocked: api.anthropic.com routed via HK (HKG). Switch proxy node and retry.")
        } else {
            #expect(provider.lastPreflight == nil)
            #expect(provider.preflightFailed)
            #expect(provider.error == ClaudeNetworkPreflight.failureMessage)
        }
        #expect(provider.snapshot?.sessionUsage?.percentUsed == 23.5)
        #expect(!provider.isNotificationEligible)
    }

    @Test @MainActor
    func manualRefreshUsesOneSessionAndRestoresOAuthCacheOnRelaunch() async throws {
        let fixture = try ClaudeStatuslineFixture()
        defer { fixture.cleanup() }
        let now = fixture.now
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let paths = OSAllocatedUnfairLock(initialState: [String]())
        let session = ClaudeOAuthClient.makeSession()
        let client = ClaudeOAuthClient(loadCredentials: {
            #expect(paths.withLock { $0 } == ["/cdn-cgi/trace"])
            return .init(accessToken: "synthetic", expiresAt: nil, subscriptionType: "max", rateLimitTier: "max_5x")
        }, version: { "2.1.0" }, send: { usedSession, request in
            #expect(session === usedSession)
            let path = request.url?.path ?? ""
            paths.withLock { $0.append(path) }
            if path == "/cdn-cgi/trace" { return claudeTestResponse(request, body: "loc=US\ncolo=LAX") }
            return claudeTestResponse(request, body: #"{"seven_day_fable":{"utilization":72,"resets_at":1800000100}}"#)
        })
        let provider = ClaudeProvider(directory: fixture.directory, logRoots: [], accountURL: fixture.accountURL,
                                      now: { now }, defaults: defaults, client: client, makeSession: { session })
        provider.allowedRegionsText = "US; JP"
        await provider.refresh(trigger: .manual)
        #expect(paths.withLock { $0 } == ["/cdn-cgi/trace", "/api/oauth/usage"])
        #expect(provider.error == nil)
        #expect(provider.lastPreflight?.allowed == true)
        #expect(provider.snapshot?.planName == "Max 5x")
        #expect(provider.isNotificationEligible)
        provider.networkGuardEnabled = false

        try fixture.store.write(fixture.input(), now: now.addingTimeInterval(1800))
        let relaunched = ClaudeProvider(directory: fixture.directory, logRoots: [], accountURL: fixture.accountURL,
                                        now: { now.addingTimeInterval(1800) }, defaults: defaults, client: client,
                                        makeSession: {
            Issue.record("Cache restoration must skip network setup")
            return ClaudeOAuthClient.makeSession()
        })
        #expect(relaunched.allowedRegionsText == "US; JP")
        #expect(!relaunched.networkGuardEnabled)
        #expect(relaunched.snapshot?.weeklyByModel.first?.percent == 72)
        await relaunched.refresh()
        #expect(relaunched.snapshot?.lastRefreshed == now)
        #expect(relaunched.snapshot?.sessionUsage == nil)
        #expect(relaunched.snapshot?.weeklyByModel.first?.percent == 72)
        #expect(!relaunched.isNotificationEligible)
        let manager = UsageManager(providers: [relaunched], backgroundServicesEnabled: false, defaults: defaults)
        #expect(manager.menuBarText(for: .claude) == "Fable · 72%")
    }

    @Test @MainActor
    func disabledGuardStillChecksExpiryAndCooldownBeforeHTTP() async throws {
        let fixture = try ClaudeStatuslineFixture()
        defer { fixture.cleanup() }
        let now = fixture.now
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try fixture.store.write(fixture.input(), now: now)
        let count = OSAllocatedUnfairLock(initialState: 0)
        let client = ClaudeOAuthClient(loadCredentials: {
            let read = count.withLock { value in
                value += 1
                return value
            }
            return .init(accessToken: "synthetic", expiresAt: read == 1 ? now.timeIntervalSince1970 * 1000 : nil,
                         subscriptionType: nil, rateLimitTier: nil)
        }, version: { "2.1.0" }, send: { _, request in
            #expect(request.url?.path == "/api/oauth/usage")
            count.withLock { $0 += 1 }
            return claudeTestResponse(request, status: 429, body: "{}", headers: ["Retry-After": "1"])
        })
        let provider = ClaudeProvider(directory: fixture.directory, logRoots: [], accountURL: fixture.accountURL,
                                      now: { now }, defaults: defaults, client: client)
        provider.networkGuardEnabled = false
        await provider.refresh(trigger: .manual)
        #expect(provider.error == ClaudeOAuthClient.FetchError.tokenExpired.localizedDescription)
        #expect(count.withLock { $0 } == 1)
        await provider.refresh(trigger: .manual)
        #expect(provider.error?.hasPrefix("Rate limited by Claude. Try again after ") == true)
        await provider.refresh(trigger: .manual)
        #expect(count.withLock { $0 } == 3)
        #expect(provider.snapshot?.weeklyUsage?.percentUsed == 41.2)
    }

    @Test(arguments: [401, 403])
    @MainActor
    func unauthorizedRefreshKeepsCachedQuotaAndDisablesNotifications(status: Int) async throws {
        let fixture = try ClaudeStatuslineFixture()
        defer { fixture.cleanup() }
        let now = fixture.now
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let quotaRequests = OSAllocatedUnfairLock(initialState: 0)
        let client = ClaudeOAuthClient(loadCredentials: {
            .init(accessToken: "synthetic", expiresAt: nil, subscriptionType: nil, rateLimitTier: nil)
        }, version: { "2.1.0" }, send: { _, request in
            if request.url?.path == "/cdn-cgi/trace" {
                return claudeTestResponse(request, body: "loc=US")
            }
            let attempt = quotaRequests.withLock { count in
                count += 1
                return count
            }
            if attempt == 1 {
                return claudeTestResponse(request, body: #"{"five_hour":{"utilization":62,"resets_at":1800000100}}"#)
            }
            return claudeTestResponse(request, status: status, body: "{}")
        })
        let provider = ClaudeProvider(directory: fixture.directory, logRoots: [], accountURL: fixture.accountURL,
                                      now: { now }, defaults: defaults, client: client, hasLocalInstallation: { false })

        await provider.refresh(trigger: .manual)
        #expect(provider.isNotificationEligible)
        await provider.refresh(trigger: .manual)
        #expect(quotaRequests.withLock { $0 } == (status == 401 ? 2 : 3))
        #expect(provider.error == "Claude OAuth unauthorized. Run `claude` to re-authenticate.")
        #expect(provider.snapshot?.sessionUsage?.percentUsed == 62)
        #expect(provider.snapshot?.lastRefreshed == now)
        #expect(!provider.isNotificationEligible)
    }
}
