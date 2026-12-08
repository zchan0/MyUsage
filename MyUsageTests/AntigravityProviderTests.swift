import Testing
import Foundation
import os
@testable import MyUsage

@Suite("AntigravityProvider Tests")
struct AntigravityProviderTests {

    // MARK: - UserStatus Response Parsing

    @Test("Parse full GetUserStatus response")
    func parseUserStatus() throws {
        let json = """
        {
            "userStatus": {
                "planStatus": {
                    "planInfo": {
                        "planName": "Pro"
                    }
                },
                "cascadeModelConfigData": {
                    "clientModelConfigs": [
                        {
                            "label": "Gemini 3 Pro (High)",
                            "quotaInfo": {
                                "remainingFraction": 0.75,
                                "resetTime": "2026-04-14T20:00:00Z"
                            }
                        },
                        {
                            "label": "Claude Sonnet 4.5",
                            "quotaInfo": {
                                "remainingFraction": 0.2,
                                "resetTime": "2026-04-14T20:00:00Z"
                            }
                        }
                    ]
                },
                "accountEmail": "user@example.com"
            }
        }
        """
        let data = json.data(using: .utf8)!
        let response = try JSONDecoder().decode(AntigravityUserStatusResponse.self, from: data)

        #expect(response.userStatus?.planStatus?.planInfo?.planName == "Pro")
        #expect(response.userStatus?.cascadeModelConfigData?.clientModelConfigs?.count == 2)
        #expect(response.userStatus?.accountEmail == "user@example.com")
    }

    // MARK: - Snapshot Mapping

    @Test("Map UserStatus response to snapshot")
    func mapUserStatusSnapshot() {
        let response = AntigravityUserStatusResponse(
            userStatus: .init(
                planStatus: .init(planInfo: .init(planName: "Pro")),
                cascadeModelConfigData: .init(clientModelConfigs: [
                    .init(label: "Gemini 3 Pro", quotaInfo: .init(remainingFraction: 0.75, resetTime: "2026-04-14T20:00:00Z")),
                    .init(label: "Claude Sonnet 4.5", quotaInfo: .init(remainingFraction: 0.2, resetTime: "2026-04-14T20:00:00Z")),
                    .init(label: "GPT-OSS 120B", quotaInfo: .init(remainingFraction: 1.0, resetTime: nil)),
                ]),
                accountEmail: "user@test.com"
            )
        )

        let snapshot = AntigravityProvider.mapToSnapshot(response)

        #expect(snapshot.planName == "Pro")
        #expect(snapshot.email == "user@test.com")
        #expect(snapshot.modelQuotas.count == 3)
        #expect(snapshot.modelQuotas[0].label == "Gemini 3 Pro")
        #expect(snapshot.modelQuotas[0].remainingFraction == 0.75)
        #expect(snapshot.modelQuotas[0].percentUsed == 25.0)  // 1 - 0.75 = 0.25 → 25%
        #expect(snapshot.modelQuotas[1].percentUsed == 80.0)  // 1 - 0.2 = 0.8 → 80%
        #expect(snapshot.modelQuotas[2].percentUsed == 0.0)   // 1 - 1.0 = 0 → 0%
    }

    @Test("Map fallback model configs response")
    func mapModelConfigsFallback() {
        let response = AntigravityModelConfigsResponse(
            clientModelConfigs: [
                .init(label: "Model A", quotaInfo: .init(remainingFraction: 0.5, resetTime: nil)),
                .init(label: "Model B", quotaInfo: .init(remainingFraction: 0.9, resetTime: nil)),
            ]
        )

        let snapshot = AntigravityProvider.mapConfigsToSnapshot(response)

        #expect(snapshot.planName == nil)
        #expect(snapshot.email == nil)
        #expect(snapshot.modelQuotas.count == 2)
        #expect(snapshot.modelQuotas[0].percentUsed == 50.0)
        #expect(abs(snapshot.modelQuotas[1].percentUsed - 10.0) < 0.01)
    }

    @Test("Skip models with missing quota info")
    func skipMissingQuota() {
        let response = AntigravityUserStatusResponse(
            userStatus: .init(
                planStatus: nil,
                cascadeModelConfigData: .init(clientModelConfigs: [
                    .init(label: "Good Model", quotaInfo: .init(remainingFraction: 0.6, resetTime: nil)),
                    .init(label: nil, quotaInfo: .init(remainingFraction: 0.5, resetTime: nil)),  // missing label
                    .init(label: "No Quota", quotaInfo: nil),  // missing quota
                ]),
                accountEmail: nil
            )
        )

        let snapshot = AntigravityProvider.mapToSnapshot(response)
        #expect(snapshot.modelQuotas.count == 1)
        #expect(snapshot.modelQuotas[0].label == "Good Model")
    }

    @Test("Worst usage from model quotas")
    func worstUsageFromQuotas() {
        let response = AntigravityUserStatusResponse(
            userStatus: .init(
                planStatus: nil,
                cascadeModelConfigData: .init(clientModelConfigs: [
                    .init(label: "A", quotaInfo: .init(remainingFraction: 0.1, resetTime: nil)),  // 90% used
                    .init(label: "B", quotaInfo: .init(remainingFraction: 0.5, resetTime: nil)),  // 50% used
                ]),
                accountEmail: nil
            )
        )

        let snapshot = AntigravityProvider.mapToSnapshot(response)
        #expect(snapshot.worstUsagePercent == 90.0)
    }

    // MARK: - RetrieveUserQuotaSummary (Antigravity 2.0+)

    @Test("Parse envelope RetrieveUserQuotaSummary response with Gemini and 3P groups")
    func parseEnvelopeQuotaSummary() throws {
        let json = """
        {
            "response": {
                "groups": [
                    {
                        "displayName": "Gemini Models",
                        "buckets": [
                            {
                                "bucketId": "gemini-5h",
                                "window": "5h",
                                "remainingFraction": 0.98,
                                "resetTime": "2026-11-24T14:00:00Z"
                            },
                            {
                                "bucketId": "gemini-weekly",
                                "window": "weekly",
                                "remainingFraction": 0.99,
                                "resetTime": "2026-12-01T09:00:00Z"
                            }
                        ]
                    },
                    {
                        "displayName": "Claude and GPT models",
                        "buckets": [
                            {
                                "bucketId": "3p-weekly",
                                "window": "weekly",
                                "remainingFraction": 0.97,
                                "resetTime": "2026-11-27T14:24:00Z"
                            },
                            {
                                "bucketId": "3p-5h",
                                "window": "5h",
                                "remainingFraction": 1.0,
                                "resetTime": "2026-11-24T14:09:00Z"
                            }
                        ]
                    }
                ]
            }
        }
        """
        let summary = try JSONDecoder().decode(
            AntigravityQuotaSummaryResponse.self,
            from: Data(json.utf8)
        )
        let status = AntigravityUserStatusResponse(
            userStatus: .init(
                userTier: .init(id: "ultra", name: "Google AI Ultra"),
                email: "dev@example.com"
            )
        )

        let snapshot = AntigravityProvider.mapToSnapshot(quotaSummary: summary, userStatus: status)

        #expect(snapshot.planName == "Google AI Ultra")
        #expect(snapshot.email == "dev@example.com")
        #expect(snapshot.modelQuotas.count == 4)

        // 5h is ordered above 7d within each group even when API returned 7d first.
        #expect(snapshot.modelQuotas[0].groupName == "Gemini Models")
        #expect(snapshot.modelQuotas[0].windowLabel == "5h")
        #expect(snapshot.modelQuotas[0].windowDuration == TimeInterval(5 * 3_600))
        #expect(snapshot.modelQuotas[0].bucketId == "gemini-5h")
        #expect(abs(snapshot.modelQuotas[0].percentUsed - 2.0) < 0.01)

        #expect(snapshot.modelQuotas[1].groupName == "Gemini Models")
        #expect(snapshot.modelQuotas[1].windowLabel == "7d")
        #expect(snapshot.modelQuotas[1].windowDuration == TimeInterval(7 * 86_400))
        #expect(snapshot.modelQuotas[1].bucketId == "gemini-weekly")
        #expect(abs(snapshot.modelQuotas[1].percentUsed - 1.0) < 0.01)

        #expect(snapshot.modelQuotas[2].groupName == "Claude and GPT models")
        #expect(snapshot.modelQuotas[2].windowLabel == "5h")
        #expect(snapshot.modelQuotas[2].percentUsed == 0.0)

        #expect(snapshot.modelQuotas[3].groupName == "Claude and GPT models")
        #expect(snapshot.modelQuotas[3].windowLabel == "7d")
        #expect(abs(snapshot.modelQuotas[3].percentUsed - 3.0) < 0.01)

        #expect(snapshot.worstUsage.label == "7d")
        #expect(abs(snapshot.worstUsage.percent - 3.0) < 0.01)
    }

    @Test("Direct quotaGroups handles proto3 omitted zero remainingFraction and skips disabled buckets")
    func parseDirectQuotaSummaryEdgeCases() throws {
        let json = """
        {
            "groups": [
                {
                    "displayName": "Gemini Models",
                    "buckets": [
                        {
                            "bucketId": "gemini-5h",
                            "displayName": "Five Hour Limit Remaining",
                            "resetTime": "2026-11-24T18:00:00Z"
                        },
                        {
                            "bucketId": "disabled-bucket",
                            "window": "weekly",
                            "remainingFraction": 0.5,
                            "disabled": true
                        }
                    ]
                }
            ]
        }
        """
        let summary = try JSONDecoder().decode(
            AntigravityQuotaSummaryResponse.self,
            from: Data(json.utf8)
        )
        let snapshot = AntigravityProvider.mapQuotaSummaryToSnapshot(summary)

        #expect(snapshot.modelQuotas.count == 1)
        #expect(snapshot.modelQuotas[0].bucketId == "gemini-5h")
        #expect(snapshot.modelQuotas[0].windowLabel == "5h")
        #expect(snapshot.modelQuotas[0].remainingFraction == 0.0)
        #expect(snapshot.modelQuotas[0].percentUsed == 100.0)
    }

    // MARK: - Process & Port Parsing

    @Test("Parse Antigravity 2.0 and legacy IDE processes while ignoring Windsurf")
    func parseAntigravityProcesses() {
        let psOutput = """
          101 /Applications/Windsurf.app/Contents/Resources/bin/language_server_macos_arm64 --csrf_token windsurf-tok --extension_server_port 50001
          202 /Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token=ag2-token-abc --https_server_port 0
          303 /Users/dev/Antigravity/language_server_macos_arm64 --app_data_dir antigravity --csrf_token legacy-tok --extension_server_port 42100 --https_server_port 42101
          404 /Applications/Antigravity.app/Contents/MacOS/Antigravity
        """

        let processes = ProcessHelper.parseAntigravityProcesses(from: psOutput)
        #expect(processes.count == 2)

        #expect(processes[0] == AntigravityProcessInfo(
            pid: 202,
            csrfToken: "ag2-token-abc",
            httpsPort: nil,
            httpPort: nil
        ))
        #expect(processes[1] == AntigravityProcessInfo(
            pid: 303,
            csrfToken: "legacy-tok",
            httpsPort: 42101,
            httpPort: 42100
        ))
    }

    @Test("Detect hardened Antigravity 2.34+ standalone server without CLI csrf_token and prioritize tokenized ones")
    func parseHardenedStandaloneAntigravityProcess() {
        let psOutput = """
          990 /Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone --override_ide_name antigravity --subclient_type hub --override_ide_version 2.35.1 --https_server_port 0 --app_data_dir antigravity --read_host_bridge_token_from_stdin
          303 /Users/dev/Antigravity/language_server_macos_arm64 --app_data_dir antigravity --csrf_token legacy-tok --extension_server_port 42100
        """

        let processes = ProcessHelper.parseAntigravityProcesses(from: psOutput)
        #expect(processes.count == 2)

        // Tokenized process is prioritized first for live Connect-RPC probing.
        #expect(processes[0].pid == 303)
        #expect(processes[0].hasCSRFToken)

        // Hardened 2.35.1 standalone process is still detected so UI doesn't falsely say "not running".
        #expect(processes[1] == AntigravityProcessInfo(
            pid: 990,
            csrfToken: nil,
            httpsPort: nil,
            httpPort: nil,
            ideVersion: "2.35.1",
            usesStdinBridgeToken: true
        ))
        #expect(!processes[1].hasCSRFToken)

    }

    @Test("Parse lsof listening ports deduplicated and sorted")
    func parseListeningPorts() {
        let lsofOutput = """
        COMMAND     PID USER   FD   TYPE DEVICE SIZE/OFF NODE NAME
        language_s  202 dev   10u  IPv4 0x1234      0t0  TCP 127.0.0.1:53210 (LISTEN)
        language_s  202 dev   11u  IPv6 0x1235      0t0  TCP [::1]:53210 (LISTEN)
        language_s  202 dev   12u  IPv4 0x1236      0t0  TCP 127.0.0.1:51100 (LISTEN)
        language_s  202 dev   13u  IPv4 0x1237      0t0  TCP 127.0.0.1:51100->127.0.0.1:60000 (ESTABLISHED)
        """

        #expect(ProcessHelper.parseListeningPorts(from: lsofOutput) == [51100, 53210])
    }

    @Test("Menu bar text is nil when Antigravity snapshot has local usage only (no live quotas)")
    @MainActor
    func menuBarTextOmittedWithoutLiveQuotas() throws {
        final class StubAntigravityProvider: BuiltinUsageProvider {
            let kind: ProviderKind = .antigravity
            var isAvailable = true
            var isEnabled = true
            var snapshot: UsageSnapshot?
            var error: String?
            var isLoading = false
            func refresh() async {}
        }

        let suiteName = "AntigravityMenuBarText-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let provider = StubAntigravityProvider()
        var localOnly = UsageSnapshot()
        localOnly.planName = "Antigravity 2.35.1"
        provider.snapshot = localOnly

        let manager = UsageManager(providers: [provider], backgroundServicesEnabled: false, defaults: defaults)
        #expect(manager.menuBarText(for: .antigravity) == nil)

        var withQuotas = UsageSnapshot()
        withQuotas.modelQuotas = [
            ModelQuota(label: "Gemini", remainingFraction: 0.26, resetsAt: nil)
        ]
        provider.snapshot = withQuotas
        #expect(manager.menuBarText(for: .antigravity) == "74%")
    }

}

extension AntigravityProviderTests {
    @Test @MainActor
    func environmentTokenEnablesDesktopAndCLIOnlyRunsWhenDesktopFails() async throws {
        let fixture = try AntigravityStatuslineFixture()
        defer { fixture.cleanup() }
        let time = fixture.now
        let counters = OSAllocatedUnfairLock(initialState: (desktop: 0, cli: 0))
        let provider = AntigravityProvider(
            directory: fixture.directory, logRoots: [], now: { time },
            processFinder: {
                ProcessHelper.fillingAntigravityEnvironmentTokens(in: [
                    .init(pid: 123, csrfToken: nil, httpsPort: 8001, usesStdinBridgeToken: true),
                    .init(pid: 124, csrfToken: "synthetic-args")
                ]) { pid, names in
                    #expect(pid == 123)
                    #expect(names == ["ANTIGRAVITY_SERVER_CSRF_TOKEN"])
                    return ["ANTIGRAVITY_SERVER_CSRF_TOKEN": "synthetic-env"]
                }
            }, hasLocalInstallation: { false }, hasCLIBinary: { false },
            cliFetcher: {
                counters.withLock { $0.cli += 1 }
                return Self.sampleQuota(at: time, remaining: 0.75)
            }, desktopFetcher: { processes in
                #expect(processes.map(\.csrfToken) == ["synthetic-env", "synthetic-args"])
                #expect(processes.first?.httpsPort == 8001)
                let attempt = counters.withLock { counts in
                    counts.desktop += 1
                    return counts.desktop
                }
                return attempt == 1 ? Self.sampleQuota(at: time, remaining: 0.25) : nil
            }
        )
        #expect(!provider.isAvailable)
        await provider.refresh(trigger: .automatic)
        #expect(provider.quotaSource == .liveProcess)
        #expect(provider.snapshot?.modelQuotas.first?.remainingFraction == 0.25)
        #expect(provider.isAvailable)
        #expect(counters.withLock { $0.cli } == 0)
        await provider.refresh(trigger: .automatic)
        #expect(provider.quotaSource == .cli)
        #expect(provider.snapshot?.modelQuotas.first?.remainingFraction == 0.75)
        #expect(counters.withLock { $0.cli } == 1)
    }

    @Test @MainActor
    func cooldownAndManualRetryRetainLastQuotaAcrossFailuresAndRelaunch() async throws {
        let f = try AntigravityStatuslineFixture()
        defer { f.cleanup() }
        let clock = OSAllocatedUnfairLock(initialState: f.now)
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let provider = AntigravityProvider(
            directory: f.directory, logRoots: [], now: { clock.withLock { $0 } },
            processFinder: { [] }, hasLocalInstallation: { false }, hasCLIBinary: { true },
            cliFetcher: {
                let attempt = calls.withLock { count in
                    count += 1
                    return count
                }
                if attempt == 2 { throw AntigravityCLIUsageFetcher.FetchError.apiKeySignIn }
                return Self.sampleQuota(at: clock.withLock { $0 })
            }
        )
        #expect(provider.isAvailable)
        await provider.refresh(trigger: .automatic)
        #expect(provider.isNotificationEligible)
        clock.withLock { $0 = $0.addingTimeInterval(100) }
        await provider.refresh(trigger: .automatic)
        #expect(calls.withLock { $0 } == 1)
        await provider.refresh(trigger: .manual)
        #expect(calls.withLock { $0 } == 2)
        #expect(provider.error == AntigravityCLIUsageFetcher.FetchError.apiKeySignIn.localizedDescription)
        #expect(provider.snapshot?.lastRefreshed == f.now)
        #expect(!provider.isNotificationEligible)
        await provider.refresh(trigger: .automatic)
        #expect(calls.withLock { $0 } == 2)
        #expect(provider.error == AntigravityCLIUsageFetcher.FetchError.apiKeySignIn.localizedDescription)
        #expect(!provider.isNotificationEligible)
        clock.withLock { $0 = $0.addingTimeInterval(899) }
        await provider.refresh(trigger: .automatic)
        #expect(calls.withLock { $0 } == 2)
        clock.withLock { $0 = $0.addingTimeInterval(1) }
        await provider.refresh(trigger: .automatic)
        #expect(calls.withLock { $0 } == 3)
        #expect(provider.error == nil)
        #expect(provider.isNotificationEligible)
        #expect(provider.snapshot?.lastRefreshed == clock.withLock { $0 })

        let relaunched = AntigravityProvider(
            directory: f.directory, logRoots: [], now: { clock.withLock { $0.addingTimeInterval(86_400) } },
            processFinder: { [] }, hasLocalInstallation: { false }, hasCLIBinary: { false },
            cliFetcher: { throw AntigravityCLIUsageFetcher.FetchError.unavailable }
        )
        #expect(relaunched.isAvailable)
        #expect(relaunched.quotaSource == .cached)
        #expect(relaunched.snapshot?.lastRefreshed == provider.snapshot?.lastRefreshed)
        #expect(relaunched.snapshot?.modelQuotas.count == 1)
        #expect(relaunched.snapshot?.email == nil)
        let file = f.directory.deletingLastPathComponent().appendingPathComponent("antigravity-quota-cache.json")
        let attrs = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect(!relaunched.isNotificationEligible)
        await relaunched.refresh(trigger: .automatic)
        #expect(relaunched.snapshot?.modelQuotas.count == 1)
        #expect(relaunched.error == AntigravityCLIUsageFetcher.FetchError.unavailable.localizedDescription)
    }

    @Test(arguments: [60.0, 900.0, 700_000.0])
    @MainActor
    func passiveQuotaRemainsVisibleAndOnlyRecentReceiptDefersAutomaticCLI(age: TimeInterval) async throws {
        let f = try AntigravityStatuslineFixture()
        defer { f.cleanup() }
        try f.store.write(f.input(), now: f.now)
        let date = f.now.addingTimeInterval(age)
        let count = OSAllocatedUnfairLock(initialState: 0)
        let provider = AntigravityProvider(
            directory: f.directory, logRoots: [], now: { date },
            processFinder: { [] }, hasLocalInstallation: { false }, hasCLIBinary: { false },
            cliFetcher: {
                count.withLock { $0 += 1 }
                throw AntigravityCLIUsageFetcher.FetchError.unavailable
            }
        )
        #expect(provider.isAvailable)
        #expect(provider.quotaSource == .statusline)
        #expect(provider.snapshot?.modelQuotas.map(\.windowLabel) == ["5h", "7d", "5h", "7d"])
        #expect(provider.snapshot?.lastRefreshed == f.now)
        await provider.refresh(trigger: .automatic)
        #expect(count.withLock { $0 } == (age < 900 ? 0 : 1))
        #expect(provider.snapshot?.modelQuotas.count == 4)
        #expect(!provider.isNotificationEligible)
        await provider.refresh(trigger: .manual)
        #expect(count.withLock { $0 } == (age < 900 ? 1 : 2))
        #expect(provider.snapshot?.modelQuotas.count == 4)
        #expect(!FileManager.default.fileExists(atPath: f.settings.path))
    }

    private static func sampleQuota(at time: Date, remaining: Double = 0.50) -> UsageSnapshot {
        var snapshot = UsageSnapshot()
        snapshot.lastRefreshed = time
        snapshot.email = "synthetic@example.invalid"
        snapshot.modelQuotas = [
            ModelQuota(label: "Gemini · 5h", remainingFraction: remaining, resetsAt: time.addingTimeInterval(60),
                       windowLabel: "5h", bucketId: "gemini-5h")
        ]
        return snapshot
    }
}
