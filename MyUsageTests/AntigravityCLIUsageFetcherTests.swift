import Foundation
import Testing
@testable import MyUsage

struct AntigravityCLIUsageFetcherTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func mapsGroupedBucketsAndDropsEpochSentinel() throws {
        let data = Data("""
        {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[
          {"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.7392,"reset_time":"1970-01-01T00:00:00Z"},
          {"id":"gemini-5h","window":"5h","remaining_fraction":0.45,"reset_time":"2027-01-16T08:12:31Z"},
          {"id":"missing-and-unset","reset_time":"1970-01-01T00:00:00Z"},
          {"id":"disabled","remaining_fraction":0.7,"disabled":true},
          {"id":"omitted-zero","window":"weekly","reset_time":"2027-01-16T08:12:31Z"},
          {"id":"already-reset","remaining_fraction":0.2,"reset_time":"2026-12-13T08:12:31Z"}
        ]}]}}}
        """.utf8)
        let snapshot = try AntigravityCLIUsageFetcher.parseResponse(data, now: now)
        #expect(snapshot.lastRefreshed == now)
        #expect(snapshot.modelQuotas.map(\.bucketId) == ["gemini-5h", "gemini-weekly", "omitted-zero", "already-reset"])
        #expect(snapshot.modelQuotas[0].label == "Gemini Models · 5h")
        #expect(snapshot.modelQuotas[1].label == "Gemini Models · 7d")
        #expect(snapshot.modelQuotas[1].remainingFraction == 0.7392)
        #expect(snapshot.modelQuotas[1].resetsAt == nil)
        #expect(snapshot.modelQuotas[2].remainingFraction == 0)
        #expect(snapshot.modelQuotas[3].resetsAt.map { $0 < now } == true)
    }

    @Test(arguments: [
        #"{"status":"ERROR","error":"Using GEMINI_API_KEY"}"#,
        #"{"status":"FAILURE","response":"API-key sessions use separate billing"}"#
    ])
    func reportsAPIKeySignIn(_ body: String) {
        #expect(throws: AntigravityCLIUsageFetcher.FetchError.apiKeySignIn) {
            try AntigravityCLIUsageFetcher.parseResponse(Data(body.utf8), now: now)
        }
    }

    @Test func rejectsMissingUsagePayloadAndGenericFailure() {
        for body in [#"{"status":"ERROR","error":"signed out"}"#, #"{"status":"SUCCESS","response":"text"}"#] {
            #expect(throws: AntigravityCLIUsageFetcher.FetchError.commandFailed) {
                try AntigravityCLIUsageFetcher.parseResponse(Data(body.utf8), now: now)
            }
        }
    }

    @Test func parsesVersionsAndRejectsUnsupportedOutput() {
        typealias Version = AntigravityCLIUsageFetcher.Version
        #expect(AntigravityCLIUsageFetcher.parseVersion("agy 1.5.26\n") == Version(major: 1, minor: 5, patch: 26))
        #expect(AntigravityCLIUsageFetcher.parseVersion("v1.1.11\n") == Version(major: 1, minor: 1, patch: 11))
        #expect(AntigravityCLIUsageFetcher.parseVersion("v1.1.11-beta") == nil)
        #expect(AntigravityCLIUsageFetcher.parseVersion("1.1") == nil)
        #expect(AntigravityCLIUsageFetcher.parseVersion("Node runtime 22.1.0\nagy version 1.1.10")
                == Version(major: 1, minor: 1, patch: 10))
    }

    @Test func versionGateTracksBinaryReplacementAndUsageRunsWithBrowserStubs() async throws {
        let fixture = try AntigravityStatuslineFixture()
        defer { fixture.cleanup() }
        let executable = fixture.root.appendingPathComponent("agy")
        let counter = fixture.root.appendingPathComponent("version-checks")
        let exitCode = fixture.root.appendingPathComponent("usage-exit")
        let environment = ["ANTIGRAVITY_CLI_BIN": executable.path, "TEST_COUNTER": counter.path,
                           "TEST_EXIT": exitCode.path, "PATH": "/usr/bin:/bin"]
        let fetcher = AntigravityCLIUsageFetcher()
        func writeExecutable(version: String) throws {
            try Data("""
            #!/bin/sh
            if [ "$1" = "--version" ]; then
                printf x >> "$TEST_COUNTER"
                echo 'agy \(version)'
                exit 0
            fi
            trap 'printf "%s" "$?" > "$TEST_EXIT"' EXIT
            [ "$*" = "-p /usage --output-format json --print-timeout 90s" ] || exit 2
            [ "$(command -v open)" -ef ./open ] || exit 3
            [ "$(command -v xdg-open)" -ef ./xdg-open ] || exit 4
            [ "$BROWSER" -ef ./open ] || exit 5
            open && exit 6
            xdg-open && exit 7
            read -r input && exit 8
            cat <<'JSON'
            {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
              {"name":"Test","buckets":[{"id":"weekly","remaining_fraction":0.5}]}
            ]}}}
            JSON
            """.utf8).write(to: executable, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        }

        try writeExecutable(version: "1.1.10")
        await #expect(throws: AntigravityCLIUsageFetcher.FetchError.unsupportedVersion) {
            try await fetcher.fetch(now: { now }, environment: environment)
        }
        #expect(try String(contentsOf: counter, encoding: .utf8) == "x")
        try writeExecutable(version: "1.1.11")
        for _ in 0..<2 {
            do {
                let snapshot = try await fetcher.fetch(now: { now }, environment: environment)
                #expect(snapshot.modelQuotas.first?.remainingFraction == 0.5)
            } catch {
                let status = try? String(contentsOf: exitCode, encoding: .utf8)
                Issue.record("Synthetic usage script exit: \(status ?? "missing")")
                throw error
            }
        }
        #expect(try String(contentsOf: counter, encoding: .utf8) == "xx")
        try writeExecutable(version: "1.1.9")
        await #expect(throws: AntigravityCLIUsageFetcher.FetchError.unsupportedVersion) {
            try await fetcher.fetch(now: { now }, environment: environment)
        }
        #expect(try String(contentsOf: counter, encoding: .utf8) == "xxx")
    }

    @Test func subprocessDrainsOutputAndTerminatesAtDeadline() async throws {
        let output = try await ProcessHelper.runExecutable(URL(fileURLWithPath: "/bin/sh"), arguments: [
            "-c", "head -c 131072 /dev/zero >&2; head -c 131072 /dev/zero"
        ], timeout: 3)
        #expect(output.stdout.count == 131_072)
        await #expect(throws: ProcessHelper.ExecutionError.timedOut) {
            try await ProcessHelper.runExecutable(URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"], timeout: 0.1)
        }
        let task = Task {
            try await ProcessHelper.runExecutable(URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"], timeout: 5)
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func parsesOnlyRequestedEnvironmentAfterAllArguments() {
        let name = "ANTIGRAVITY_SERVER_CSRF_TOKEN"
        var argc: Int32 = 3
        var data = Data(bytes: &argc, count: MemoryLayout<Int32>.size)
        data.append(Data(("/synthetic/language_server\0\0\0language_server\0\(name)=argv-decoy\0\0"
            + "OTHER=ignored\0\(name)=value=with=equals\0EMPTY=\0\0AFTER=ignored\0").utf8))
        #expect(ProcessHelper.parseProcArgs2Environment(data, names: [name, "EMPTY", "AFTER"])
                == [name: "value=with=equals", "EMPTY": ""])
        #expect(ProcessHelper.parseProcArgs2Environment(data.prefix(8), names: [name]).isEmpty)
        var negative: Int32 = -1
        var malformed = Data(bytes: &negative, count: MemoryLayout<Int32>.size)
        malformed.append(data.dropFirst(4))
        #expect(ProcessHelper.parseProcArgs2Environment(malformed, names: [name]).isEmpty)
    }
}
