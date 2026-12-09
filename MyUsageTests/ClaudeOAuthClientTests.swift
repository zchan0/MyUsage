import Foundation
import os
import Testing
@testable import MyUsage

struct ClaudeOAuthClientTests {
    @Test func resolvesKeychainServiceAndAccountBeforeFile() throws {
        let data = Data("""
        {"claudeAiOauth":{"accessToken":"synthetic","expiresAt":1800003600000,
                          "subscriptionType":"claude_max","rateLimitTier":"default_claude_max_5x"}}
        """.utf8)
        let base = "Claude Code-credentials"
        #expect(ClaudeOAuthClient.keychainService(environment: ["CLAUDE_CONFIG_DIR": "abc"]) == base + "-ba7816bf")
        #expect(ClaudeOAuthClient.keychainService(environment: [
            "CLAUDE_CONFIG_DIR": "abc", "CLAUDE_SECURESTORAGE_CONFIG_DIR": ""
        ]) == base)
        #expect(ClaudeOAuthClient.keychainService(environment: ["CLAUDE_CONFIG_DIR": "e\u{301}"])
                == ClaudeOAuthClient.keychainService(environment: ["CLAUDE_SECURESTORAGE_CONFIG_DIR": "é"]))
        var calls: [String?] = []
        let keychain = ClaudeOAuthClient.resolveCredentials(environment: ["USER": "runner.valid"], keychain: { service, account in
            #expect(service == base)
            calls.append(account)
            return account == nil ? data : Data("malformed".utf8)
        }, readFile: { _ in
            Issue.record("Keychain match must take precedence")
            return nil
        })
        #expect(calls == ["runner.valid", nil])
        #expect(keychain?.planName == "Max 5x")
        #expect(keychain?.expiresAt == 1_800_003_600_000)

        calls.removeAll()
        let file = ClaudeOAuthClient.resolveCredentials(environment: ["USER": "bad user", "CLAUDE_CONFIG_DIR": "/fixture"],
                                                          keychain: { _, account in
            calls.append(account)
            return nil
        }, readFile: { url in
            #expect(url.path == "/fixture/.credentials.json")
            return data
        })
        #expect(calls == ["claude-code-user", nil])
        #expect(file?.accessToken == "synthetic")
        let missing = ClaudeOAuthClient.resolveCredentials(environment: [:], home: URL(fileURLWithPath: "/fixture"),
                                                              userName: "fallback", keychain: { _, _ in nil },
                                                              readFile: { url in
            #expect(url.path == "/fixture/.claude/.credentials.json")
            return nil
        })
        #expect(missing == nil)
    }

    @Test func resolvesHexEncodedKeychainCredentials() {
        let json = Data("""
        {"claudeAiOauth": {
            "accessToken": "synthetic", "expiresAt": 1800003600000,
            "subscriptionType": "pro", "rateLimitTier": "synthetic-é"
        }}
        """.utf8)
        let hex = json.map { String(format: "%02x", $0) }.joined()
        for encoded in [hex, hex.uppercased()] {
            let credentials = ClaudeOAuthClient.resolveCredentials(environment: ["USER": "fixture"], keychain: { _, account in
                #expect(account == "fixture")
                return Data(encoded.utf8)
            }, readFile: { _ in
                Issue.record("Hex-encoded Keychain credentials should take precedence")
                return nil
            })
            #expect(credentials?.accessToken == "synthetic")
            #expect(credentials?.expiresAt == 1_800_003_600_000)
            #expect(credentials?.planName == "Pro")
            #expect(credentials?.rateLimitTier == "synthetic-é")
        }

        for malformed in [hex + "f", "+1" + hex] {
            let credentials = ClaudeOAuthClient.resolveCredentials(environment: [:], keychain: { _, _ in
                Data(malformed.utf8)
            }, readFile: { _ in nil })
            #expect(credentials == nil)
        }
    }

    @Test(arguments: [400, 403, 429, 200])
    func retriesOnlyEligibleHTTPResponses(status: Int) async throws {
        let session = ClaudeOAuthClient.makeSession()
        defer { session.invalidateAndCancel() }
        let queries = OSAllocatedUnfairLock(initialState: [String?]())
        let client = ClaudeOAuthClient(version: { "2.1.25" }, send: { usedSession, request in
            #expect(usedSession === session)
            #expect(request.url?.path == "/api/oauth/usage")
            #expect(request.httpMethod == "GET")
            #expect(request.timeoutInterval == 15)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic")
            #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
            #expect(request.value(forHTTPHeaderField: "User-Agent") == "claude-cli/2.1.25 (external, cli)")
            #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "oauth-2025-04-20")
            let query = request.url?.query
            queries.withLock { $0.append(query) }
            return claudeTestResponse(request, status: query == nil ? 200 : status, body: "{}",
                                      headers: ["Retry-After": "300"])
        })
        let response = try await client.fetch(using: session, credentials: .init(
            accessToken: "synthetic", expiresAt: nil, subscriptionType: nil, rateLimitTier: nil))
        let retries = status == 400 || status == 403
        #expect(response.status == (retries ? 200 : status))
        #expect(response.retryAfter == "300")
        #expect(queries.withLock { $0 } == (retries ? ["cedar_ember=1", nil] : ["cedar_ember=1"]))
    }

    @Test func profileScope403DoesNotRetry() async throws {
        let session = ClaudeOAuthClient.makeSession()
        defer { session.invalidateAndCancel() }
        let client = ClaudeOAuthClient(version: { "2.1.0" }, send: { _, request in
            #expect(request.url?.query == "cedar_ember=1")
            return claudeTestResponse(request, status: 403, body: #"{"error":"Missing user:profile"}"#)
        })
        let response = try await client.fetch(using: session, credentials: .init(
            accessToken: "synthetic", expiresAt: nil, subscriptionType: nil, rateLimitTier: nil))
        #expect(response.status == 403)
    }

    @Test func decodesAndReconcilesQuotaWindowsAndCredits() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let data = Data("""
        {"five_hour":{"utilization":20,"resets_at":1800001000},
         "seven_day":{"utilization":40,"resets_at":"2027-01-16T00:00:00Z"},
         "seven_day_sonnet":{"utilization":10,"resets_at":1800003000000},
         "seven_day_fable":{"utilization":32,"resets_at":1800004000},
         "seven_day_omelette":{"utilization":11},
         "seven_day_haiku":{"utilization":18},
         "seven_day_opus":{"utilization":19},
         "limits":[null,42,{"kind":"unknown"}, {"kind":"weekly_scoped","percent":true,
                      "scope":{"model":{"id":"bad"}}},
                   {"kind":"weekly_scoped","percent":80,"resets_at":null,
                      "scope":{"model":{"id":"claude-sonnet","display_name":"Sonnet"}}},
                   {"kind":"weekly_scoped","percent":99,"scope":{"model":{"id":"sonnet"}}},
                   {"kind":"weekly_scoped","percent":null,"resets_at":1800005000,
                      "scope":{"model":{"id":"fable"}}},
                   {"kind":"weekly_scoped","utilization":80,
                      "scope":{"surface":{"id":"routines","display_name":"Daily Routines"}}}],
         "reset_status":{"grants":[{"id":"active","remaining":2,"expires_at":1800001000},
                                   {"id":"expired","resets_left":1,"ends_at":1800000000}]}}
        """.utf8)
        let snapshot = try ClaudeOAuthClient.decodeUsage(data, planName: "Pro", now: now)
        #expect(snapshot.sessionUsage?.windowDuration == 18_000)
        #expect(snapshot.sessionUsage?.resetsAt == now.addingTimeInterval(1000))
        #expect(snapshot.weeklyUsage?.windowDuration == 604_800)
        #expect(snapshot.weeklyUsage?.resetsAt == Date(timeIntervalSince1970: 1_800_057_600))
        #expect(snapshot.weeklyByModel.map(\.id) == ["surface-routines", "sonnet", "fable", "opus", "haiku", "omelette"])
        #expect(snapshot.weeklyByModel.map(\.percent) == [80, 80, 32, 19, 18, 11])
        #expect(snapshot.weeklyByModel.first?.scope == .product)
        #expect(snapshot.weeklyByModel.first { $0.id == "sonnet" }?.resetsAt == now.addingTimeInterval(3000))
        #expect(snapshot.weeklyByModel.first { $0.id == "fable" }?.resetsAt == now.addingTimeInterval(5000))
        #expect(snapshot.resetCredits?.availableCredits.map(\.id) == ["active"])
        #expect(snapshot.resetCredits?.reportedAvailableCount == 2)
        #expect(snapshot.planName == "Pro")
    }

    @Test func keepsNonHeadlineWeeklyScopedModelLimitsWhenIsActiveIsFalse() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let data = Data("""
        {"five_hour":{"utilization":38,"resets_at":"2026-12-08T15:00:00.384517+00:00"},
         "seven_day":{"utilization":6,"resets_at":"2026-12-11T20:00:00.384541+00:00"},
         "limits":[
           {"kind":"session","group":"session","percent":38,"severity":"normal",
            "resets_at":"2026-12-08T15:00:00.384517+00:00","scope":null,"is_active":true},
           {"kind":"weekly_all","group":"weekly","percent":6,"severity":"normal",
            "resets_at":"2026-12-11T20:00:00.384541+00:00","scope":null,"is_active":false},
           {"kind":"weekly_scoped","group":"weekly","percent":14,"severity":"normal",
            "resets_at":"2026-12-11T20:00:00.384541+00:00",
            "scope":{"model":{"display_name":"Fable"}},"is_active":false}
         ]}
        """.utf8)
        let snapshot = try ClaudeOAuthClient.decodeUsage(data, planName: "Pro", now: now)
        let fable = try #require(snapshot.weeklyByModel.first)
        #expect(snapshot.weeklyByModel.count == 1)
        #expect(fable.id == "fable")
        #expect(fable.label == "Fable")
        #expect(fable.percent == 14)
        #expect(fable.scope == .model)
        #expect(fable.resetsAt != nil)
    }

    @Test func rateLimitEscalatesCapsAndResets() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var gate = ClaudeOAuthRateLimitGate()
        for (retryAfter, expected) in [(nil, 300), ("1000", 1000), ("60", 1800), (nil, 3600), ("7200", 3600)] {
            let date = gate.recordRateLimit(retryAfter: retryAfter, now: now)
            #expect(date == now.addingTimeInterval(Double(expected)))
            #expect(gate.retryDate(now: now) == date)
            #expect(gate.retryDate(now: date) == nil)
        }
        gate.recordSuccess()
        #expect(gate.retryDate(now: now) == nil)
        #expect(gate.recordRateLimit(retryAfter: nil, now: now) == now.addingTimeInterval(300))
    }

    @Test func cachePersistsOnlyQuotaFieldsWithPrivatePermissions() throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        let directory = f.root.appendingPathComponent("quota")
        let store = ClaudeQuotaCacheStore(directory: directory)
        #expect(store.load() == nil)
        var snapshot = try ClaudeOAuthClient.decodeUsage(
            Data(#"{"five_hour":{"utilization":25,"resets_at":1800000000}}"#.utf8), planName: "Pro", now: f.now)
        snapshot.email = "fixture@example.invalid"
        try store.save(snapshot)
        let file = directory.appendingPathComponent("claude-quota-cache.json")
        let attrs = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let dirAttrs = try FileManager.default.attributesOfItem(atPath: directory.path)
        #expect((dirAttrs[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        #expect(store.load()?.lastRefreshed == f.now)
        #expect(store.load()?.sessionUsage?.percentUsed == 25)
        #expect(store.load()?.planName == "Pro")
        #expect(store.load()?.email == nil)
    }
}
