import Foundation
import Testing
@testable import MyUsage

@Suite("Claude statusline snapshots")
struct ClaudeStatuslineSnapshotTests {
    @Test func roundTripAllowlistAndPermissions() throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        try f.store.write(f.input(), now: f.now)
        let read = try f.store.read()
        let receipt = try #require(read.latest)
        #expect(!read.hasInvalidFiles)
        #expect(receipt.rateLimits.fiveHour?.usedPercentage == 23.5)
        #expect(receipt.rateLimits.sevenDay?.resetsAt == 1_800_500_000)
        let files = try FileManager.default.contentsOfDirectory(at: f.store.snapshotsDirectory, includingPropertiesForKeys: nil)
        let file = try #require(files.first { $0.pathExtension == "json" })
        let text = try String(contentsOf: file, encoding: .utf8)
        for value in ["do-not-save", "cwd", "transcript_path", "token", "message"] { #expect(!text.contains(value)) }
        let keys = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        #expect(Set(keys.keys) == ["schemaVersion", "receivedAt", "sessionID", "claudeCodeVersion", "rateLimits"])
        let limits = try #require(keys["rateLimits"] as? [String: Any])
        #expect(Set(limits.keys) == ["five_hour", "seven_day"])
        for url in [f.directory, f.store.snapshotsDirectory] + files {
            let mode = try #require(FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
            #expect(mode == (url.pathExtension == "json" || url.pathExtension == "lock" ? 0o600 : 0o700))
        }
    }

    @Test func modelLimitsUseAllowlistedSourcesInPriorityOrder() throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        let data = Data(#"""
        {"session_id":"synthetic-session","version":"2.1.synthetic","rate_limits":{
          "model_scoped":[null,{"display_name":"Boolean","used_percentage":true},
            {"display_name":"Bad\nLabel","percent":10},{"display_name":"Negative","percent":-1},
            {"display_name":"Bad Reset","percent":1,"resets_at":false},
            {"display_name":"  Fable  ","utilization":0}],
          "limits":[{"kind":"weekly_scoped","is_active":true,"percent":90,"resets_at":1800003600000,
                     "scope":{"model":{"display_name":"Opus","id":"OPUS_custom","extra":"ignore-me"}}},
                    {"kind":"weekly_scoped","is_active":null,"percent":0,"scope":{"model":{"display_name":"Custom"}}},
                    {"kind":"weekly_scoped","percent":10,"scope":{"model":{"display_name":"FABLE"}}},
                    {"kind":"weekly_scoped","percent":10,"is_active":1,"scope":{"model":{"display_name":"Numeric"}}},
                    {"kind":"weekly_scoped","percent":10,"is_active":false,"scope":{"model":{"display_name":"Inactive"}}}],
          "seven_day_opus":{"percent":52},"seven_day_haiku":{"used_percentage":45,"resets_at":1800003600}},
         "limits":[{"kind":"weekly_scoped","utilization":32,"resets_at":"2027-01-01T00:00:00.125Z",
                    "scope":{"model":{"display_name":"Sonnet"}}}]}
        """#.utf8)
        try f.store.write(data, now: f.now)
        let receipt = try #require(f.store.read().latest)
        #expect(receipt.rateLimits.modelLimits == [
            .init(id: "fable", label: "Fable", usedPercentage: 0, resetsAt: nil),
            .init(id: "opus-custom", label: "Opus", usedPercentage: 90, resetsAt: 1_800_003_600),
            .init(id: "custom", label: "Custom", usedPercentage: 0, resetsAt: nil),
            .init(id: "sonnet", label: "Sonnet", usedPercentage: 32, resetsAt: 1_798_761_600.125),
            .init(id: "haiku", label: "Haiku", usedPercentage: 45, resetsAt: 1_800_003_600)
        ])
        let files = try FileManager.default.contentsOfDirectory(at: f.store.snapshotsDirectory, includingPropertiesForKeys: nil)
        let file = try #require(files.first { $0.pathExtension == "json" })
        let persisted = try String(contentsOf: file, encoding: .utf8)
        #expect(persisted.contains("model_limits"))
        for field in ["ignore-me", "model_scoped", "seven_day_haiku", "display_name"] {
            #expect(!persisted.contains(field))
        }
    }

    @Test func capsModelLimitsAndRejectsOversizedPersistedLists() throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        let entries = (0..<17).map { #"{"display_name":"Model \#($0)","percent":0}"# }.joined(separator: ",")
        let snapshot = try ClaudeStatuslineSnapshot.capture(
            f.input(limits: #""model_scoped":[\#(entries)]"#), receivedAt: f.now
        )
        let limits = try #require(snapshot.rateLimits.modelLimits)
        #expect(limits.count == 16)
        #expect(limits.last?.id == "model-15")
        let oversized = ClaudeStatuslineSnapshot(
            schemaVersion: 1, receivedAt: snapshot.receivedAt, sessionID: snapshot.sessionID,
            claudeCodeVersion: snapshot.claudeCodeVersion,
            rateLimits: .init(fiveHour: nil, sevenDay: nil, modelLimits: limits + [limits[0]])
        )
        #expect(!oversized.isValid)
    }

    @Test func missingCorruptAndUnsupportedSchema() throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        #expect(try f.store.read().latest == nil)
        try f.store.write(f.input(), now: f.now)
        let file = try #require(FileManager.default.contentsOfDirectory(at: f.store.snapshotsDirectory, includingPropertiesForKeys: nil).first { $0.pathExtension == "json" })
        let good = try Data(contentsOf: file)
        for data in [Data(), Data("{".utf8), Data(String(decoding: good, as: UTF8.self).replacingOccurrences(of: "\"schemaVersion\":1", with: "\"schemaVersion\":9").utf8)] {
            try ClaudePrivateFiles.atomicWrite(data, to: file)
            #expect(try f.store.read().latest == nil)
            #expect(try f.store.read().hasInvalidFiles)
        }
    }

    @Test func partialAbsentAndInvalidWindows() throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        for raw in ["", "\"five_hour\":null", "\"five_hour\":{\"used_percentage\":101,\"resets_at\":1800003600}", "\"five_hour\":{\"used_percentage\":-1,\"resets_at\":1800003600}", "\"five_hour\":{\"used_percentage\":50}", "\"five_hour\":{\"used_percentage\":true,\"resets_at\":1800003600}"] {
            let value = try ClaudeStatuslineSnapshot.capture(f.input(limits: raw), receivedAt: f.now)
            #expect(value.rateLimits.fiveHour == nil)
            #expect(value.rateLimits.sevenDay == nil)
        }
        #expect(throws: (any Error).self) { try f.store.write(Data("{}".utf8), now: f.now) }
        #expect(throws: (any Error).self) { try f.store.write(Data("broken".utf8), now: f.now) }
        #expect(throws: (any Error).self) { try f.store.write(Data(repeating: 32, count: 1_048_577), now: f.now) }
    }

    @Test func capturesAndPersistsAllowlistedResetCreditGrants() throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        let input = Data("""
        {"session_id":"synthetic-session","version":"2.1.synthetic",
         "cedar_ember":{"grants":[
            null,
            {"id":"","resets_left":1},
            {"id":"missing-count"},
            {"id":"boolean-count","resets_left":true},
            {"id":"fractional-count","resets_left":1.5},
            {"id":"negative-count","resets_left":-1},
            {"id":"oversized-count","resets_left":101},
            {"id":"bad-expiry","resets_left":1,"expiresAt":"invalid"},
            {"id":"week-boost","label":"  Weekly boost  ","resets_left":3,"ends_at":1800003600000,"usable_now":true,"extra":"ignored"},
            {"id":"inactive","resetsLeft":0,"expires_at":"2027-01-01T00:00:00.125Z","usableNow":false},
            {"id":"optional-fields","remaining":1,"label":"   "}
         ]},
         "reset_credits":[{"id":"fallback","resets_left":1}]}
        """.utf8)

        try f.store.write(input, now: f.now)
        let read = try f.store.read()
        let grants = try #require(read.latest?.resetCredits)
        #expect(!read.hasInvalidFiles)
        #expect(grants == [
            .init(id: "week-boost", label: "Weekly boost", resetsLeft: 3, endsAt: 1_800_003_600, usableNow: true),
            .init(id: "inactive", label: nil, resetsLeft: 0, endsAt: 1_798_761_600.125, usableNow: false),
            .init(id: "optional-fields", label: nil, resetsLeft: 1, endsAt: nil, usableNow: nil)
        ])
        let files = try FileManager.default.contentsOfDirectory(at: f.store.snapshotsDirectory, includingPropertiesForKeys: nil)
        let file = try #require(files.first { $0.pathExtension == "json" })
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(!text.contains("cedar_ember"))
        #expect(!text.contains("ignored"))
    }

    @Test func capturesAlternateLocationsAndCapsValidResetCredits() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let grants = (0..<33).map { #"{"id":"grant-\#($0)","remaining":1}"# }.joined(separator: ",")
        let field = #""reset_credits":[{},\#(grants)]"#
        for input in [field, #""rate_limits":{\#(field)}"#] {
            let raw = Data(#"{"session_id":"synthetic-session","version":"2.1.synthetic",\#(input)}"#.utf8)
            let snapshot = try ClaudeStatuslineSnapshot.capture(raw, receivedAt: now)
            #expect(snapshot.resetCredits?.count == 32)
            #expect(snapshot.resetCredits?.last?.id == "grant-31")
        }
    }

    @Test func decodesSchemaOneWithoutResetCredits() throws {
        let raw = Data("""
        {"schemaVersion":1,"receivedAt":1800000000,"sessionID":"synthetic-session",
         "claudeCodeVersion":"2.1.synthetic","rateLimits":{}}
        """.utf8)
        let snapshot = try JSONDecoder().decode(ClaudeStatuslineSnapshot.self, from: raw)
        #expect(snapshot.isValid)
        #expect(snapshot.resetCredits == nil)
        #expect(snapshot.rateLimits.modelLimits == nil)
    }

    @Test func concurrentSessionsAndOutOfOrderWriters() async throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for i in 0..<80 {
                group.addTask {
                    try f.store.write(f.input(session: "session-\(i % 8)"), now: f.now.addingTimeInterval(Double(i)))
                    let read = try f.store.read()
                    #expect(!read.hasInvalidFiles)
                }
            }
            try await group.waitForAll()
        }
        let files = try FileManager.default.contentsOfDirectory(at: f.store.snapshotsDirectory, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        #expect(files.count == 8)
        for file in files {
            let value = try JSONDecoder().decode(ClaudeStatuslineSnapshot.self, from: ClaudePrivateFiles.read(file))
            #expect(value.receivedAt >= f.now.timeIntervalSince1970 + 72)
        }
        #expect(try f.store.read().latest?.sessionID == "session-7")
        // Latest incomplete session is authoritative; do not borrow windows from another session.
        try f.store.write(f.input(session: "new-empty-session", limits: ""), now: f.now.addingTimeInterval(100))
        #expect(try f.store.read().latest?.rateLimits.fiveHour == nil)
    }

    @Test func rejectsRedirectedDirectoriesAndWorldReadableFiles() throws {
        let f = try ClaudeStatuslineFixture()
        defer { f.cleanup() }
        try f.store.write(f.input(), now: f.now)
        let file = try #require(FileManager.default.contentsOfDirectory(at: f.store.snapshotsDirectory, includingPropertiesForKeys: nil).first { $0.pathExtension == "json" })
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(try f.store.read().hasInvalidFiles)
        try FileManager.default.removeItem(at: f.store.snapshotsDirectory)
        let other = f.root.appendingPathComponent("other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: f.store.snapshotsDirectory, withDestinationURL: other)
        #expect(throws: (any Error).self) { try f.store.read() }
        #expect(throws: (any Error).self) { try f.store.write(f.input(), now: f.now) }
    }
}
