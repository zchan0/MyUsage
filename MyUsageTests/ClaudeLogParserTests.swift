import Testing
import Foundation
@testable import MyUsage

@Suite("ClaudeLogParser Tests")
struct ClaudeLogParserTests {

    @Test("Non-existent root yields empty local usage report")
    func nonexistentRoot() {
        let fake = URL(fileURLWithPath: "/tmp/__nope_\(UUID().uuidString)__")
        let report = ClaudeLogParser.scanLocalUsage(roots: [fake], now: .now)
        #expect(report.summary30d.totalTokens == 0)
        #expect(report.orderedModelNames.isEmpty)
        #expect(!report.hasReportedCost)
    }

    @Test("Skips malformed lines, non-assistant rows, and zero-token rows")
    func skipsMalformedAndNoise() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("claude-local-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let now = ISO8601DateFormatter().date(from: "2026-11-25T15:00:00Z")!

        let jsonl = """
        {"type":"user","timestamp":"2026-11-25T14:00:00Z","message":{"model":"claude-sonnet-4-5","usage":{"input_tokens":1000,"output_tokens":2000}}}
        {"type":"progress"}
        {not json
        {"type":"assistant","timestamp":"2026-11-25T14:00:00Z","message":{"model":"claude-sonnet-4-5","usage":{"input_tokens":0,"output_tokens":0}}}
        {"type":"assistant","timestamp":"2026-11-25T14:10:00Z","message":{"model":"claude-sonnet-4-5","usage":{"input_tokens":10,"output_tokens":5}}}
        {"type":"assistant","timestamp":"2026-11-25T14:20:00Z","message":{"model":"CLAUDE-SONNET-4-5","usage":{"input_tokens":20,"output_tokens":10}}}
        """
        let file = root.appendingPathComponent("session.jsonl")
        try jsonl.write(to: file, atomically: true, encoding: .utf8)
        try fm.setAttributes([.modificationDate: now], ofItemAtPath: file.path)

        let report = ClaudeLogParser.scanLocalUsage(roots: [root], now: now, calendar: cal)
        #expect(report.orderedModelNames == ["Sonnet 4.5"])
        #expect(report.summaryToday.totalTokens == 45)
        #expect(report.hours[14].totalTokens == 45)
    }

    @Test func mergesStreamedRowsAndSkipsCopiesAcrossFiles() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("claude-local-\(UUID())", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try #require(ISO8601DateFormatter().date(from: "2026-11-25T15:00:00Z"))
        let main = """
        {"type":"assistant","timestamp":"2026-11-25T11:00:00Z","requestId":"request-a","message":{"id":"message-a","model":"claude-sonnet-4-5","usage":{"input_tokens":10}}}
        {"type":"assistant","timestamp":"2026-11-25T12:00:00Z","requestId":"request-a","costUSD":0.75,"message":{"id":"message-a","usage":"malformed"}}
        {"type":"assistant","requestId":"request-a","message":{"id":"message-a","model":"claude-sonnet-4-5","usage":{"input_tokens":30,"output_tokens":10}}}
        {"type":"assistant","timestamp":"2026-11-25T13:00:00Z","requestId":"request-a","message":{"id":"message-a","model":"claude-sonnet-4-5","usage":{"input_tokens":35,"output_tokens":5}}}
        {"type":"assistant","timestamp":"2026-11-25T14:00:00Z","requestId":"request-b","message":{"id":"message-a","model":"claude-sonnet-4-5","usage":{"input_tokens":20}}}
        {"type":"assistant","requestId":"request-a","message":{"id":"message-a","model":"claude-sonnet-4-5","usage":{"input_tokens":1}}}
        {"type":"assistant","timestamp":"malformed","requestId":"request-a","message":{"id":"message-a","model":"claude-sonnet-4-5","usage":{"input_tokens":1}}}
        {"type":"assistant","message":{"id":"","model":"claude-unpriced-model","usage":{"input_tokens":3}}}
        {"type":"assistant","message":{"id":"","model":"claude-unpriced-model","usage":{"input_tokens":3}}}
        """
        let copy = """
        {"type":"assistant","timestamp":"2026-11-25T11:00:00Z","requestId":"request-a","costUSD":9,"message":{"id":"message-a","model":"claude-sonnet-4-5","usage":{"input_tokens":99}}}
        """
        for (name, rows) in [("a.jsonl", main), ("b.jsonl", copy)] {
            let file = root.appendingPathComponent(name)
            try Data(rows.utf8).write(to: file)
            try fm.setAttributes([.modificationDate: now], ofItemAtPath: file.path)
        }
        let pricing = ModelPricingCatalog(tables: [.anthropic: [
            "claude-sonnet-4-5": .init(inputPerMillion: 2, outputPerMillion: 8)
        ]])
        let report = ClaudeLogParser.scanLocalUsage(roots: [root], now: now, calendar: calendar, pricing: pricing)
        #expect(report.hours[11].totalTokens == 0)
        #expect(report.hours[12].totalTokens == 0)
        #expect(report.hours[13].combinedTokens == TokenUsage(input: 35, output: 5))
        #expect(report.hours[13].reportedCostUSD == 0.75)
        #expect(report.hours[13].estimatedCostUSD == 0)
        #expect(report.hours[14].totalTokens == 26)
        #expect(report.hours[14].estimatedCostUSD == 0.00004)
        #expect(report.hours[14].hasUnpricedTokens)
        #expect(report.summaryToday.totalTokens == 66)
    }
}
