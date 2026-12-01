import Foundation

/// Parses Claude Code's local JSONL session logs to build `LocalUsageReport`
/// (token activity, prompt-cache hit rates, and per-turn costs).
///
/// Log location: `~/.claude/projects/**/*.jsonl` (legacy) or
/// `~/.config/claude/projects/**/*.jsonl` (Claude Code v1.0.30+).
enum ClaudeLogParser {

    // MARK: - Decoded shape (lenient)

    private struct LocalUsageRow: Decodable {
        let type: String?
        let timestamp: String?
        let message: Message?
        let costUSD: Double?
        let requestId: String?

        enum CodingKeys: String, CodingKey {
            case type, timestamp, message, costUSD, requestId
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            type = try? values.decode(String.self, forKey: .type)
            timestamp = type == "cost-state" ? nil : try? values.decode(String.self, forKey: .timestamp)
            message = type == "assistant" ? try? values.decode(Message.self, forKey: .message) : nil
            costUSD = type == "assistant" ? try? values.decode(Double.self, forKey: .costUSD) : nil
            requestId = type == "assistant" ? try? values.decode(String.self, forKey: .requestId) : nil
        }

        struct Message: Decodable {
            let id: String?
            let model: String?
            let usage: Usage?

            private enum CodingKeys: String, CodingKey { case id, model, usage }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                id = try? values.decode(String.self, forKey: .id)
                model = try? values.decode(String.self, forKey: .model)
                usage = try? values.decode(Usage.self, forKey: .usage)
            }
        }

        struct Usage: Decodable {
            let inputTokens: Int?
            let outputTokens: Int?
            let cacheCreationInputTokens: Int?
            let cacheReadInputTokens: Int?
            let cacheCreation: CacheCreation?

            enum CodingKeys: String, CodingKey {
                case inputTokens = "input_tokens"
                case outputTokens = "output_tokens"
                case cacheCreationInputTokens = "cache_creation_input_tokens"
                case cacheReadInputTokens = "cache_read_input_tokens"
                case cacheCreation = "cache_creation"
            }

            struct CacheCreation: Decodable {
                let ephemeral5mInputTokens: Int?
                let ephemeral1hInputTokens: Int?

                enum CodingKeys: String, CodingKey {
                    case ephemeral5mInputTokens = "ephemeral_5m_input_tokens"
                    case ephemeral1hInputTokens = "ephemeral_1h_input_tokens"
                }
            }

            var cacheWriteByTTL: (fiveMinute: Int, oneHour: Int) {
                guard let cacheCreation,
                      cacheCreation.ephemeral5mInputTokens != nil
                        || cacheCreation.ephemeral1hInputTokens != nil
                else {
                    return (cacheCreationInputTokens ?? 0, 0)
                }
                return (
                    cacheCreation.ephemeral5mInputTokens ?? 0,
                    cacheCreation.ephemeral1hInputTokens ?? 0
                )
            }

            var tokens: TokenUsage {
                let cacheWrite = cacheWriteByTTL
                return TokenUsage(
                    input: inputTokens ?? 0,
                    output: outputTokens ?? 0,
                    cacheWrite5m: cacheWrite.fiveMinute,
                    cacheWrite1h: cacheWrite.oneHour,
                    cacheRead: cacheReadInputTokens ?? 0
                )
            }
        }
    }

    private struct DedupKey: Hashable {
        let messageID: String
        let requestID: String?
    }

    private struct Turn {
        let key: DedupKey?
        var usage: (rawModel: String, displayModel: String, tokens: TokenUsage)?
        var reportedCost: Double
        var time: Date?

        init(row: LocalUsageRow, time: Date?) {
            if let id = row.message?.id, !id.isEmpty {
                key = DedupKey(messageID: id, requestID: row.requestId)
            } else {
                key = nil
            }
            if let raw = row.message?.model, let model = normalizeDisplayModel(raw), let usage = row.message?.usage {
                self.usage = (raw, model, usage.tokens)
            }
            let cost = row.costUSD ?? 0
            reportedCost = cost.isFinite && cost > 0 ? cost : 0
            self.time = time
        }

        mutating func merge(_ turn: Self, timestamp: String?) {
            if let candidate = turn.usage, usage.map({ candidate.tokens.total >= $0.tokens.total }) ?? true {
                usage = candidate
            }
            if turn.reportedCost > 0 { reportedCost = turn.reportedCost }
            // An undated stream update can inherit a timestamp from another turn in the file.
            if let timestamp,
               let date = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(timestamp))
                    ?? (try? Date.ISO8601FormatStyle().parse(timestamp)) {
                time = date
            } else if time == nil {
                time = turn.time
            }
        }
    }

    // MARK: - Default roots

    /// Default search roots, in priority order. Non-existent paths are OK.
    static func defaultRoots() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent(".claude/projects"),
            home.appendingPathComponent(".config/claude/projects")
        ]
    }

    // MARK: - Public API

    /// Keep the display version while dropping dated releases and tags.
    static func normalizeDisplayModel(_ raw: String) -> String? {
        let lowercased = raw.lowercased()
        let prefix = "claude-"
        guard lowercased.hasPrefix(prefix) else { return nil }
        let parts = lowercased.dropFirst(prefix.count).split(separator: "-", omittingEmptySubsequences: false)
        guard let family = parts.first, !family.isEmpty else { return nil }
        let digits = UInt8(ascii: "0")...UInt8(ascii: "9")
        let version = parts.dropFirst().filter { (1...2).contains($0.utf8.count) && $0.utf8.allSatisfy(digits.contains) }
        return version.isEmpty ? family.capitalized : "\(family.capitalized) \(version.joined(separator: "."))"
    }

    static func scanLocalUsage(
        roots: [URL] = defaultRoots(),
        now: Date = .now,
        calendar: Calendar = .current,
        pricing: ModelPricingCatalog = .bundledFallback
    ) -> LocalUsageReport {
        var scan = LocalUsageLogScan(now: now, calendar: calendar)
        let decoder = JSONDecoder()
        let today = calendar.startOfDay(for: now)
        var seenMessageKeys: Set<DedupKey> = []
        for file in scan.files(in: roots) {
            var turns: [Turn] = []
            var indices: [DedupKey: Int] = [:]
            LocalUsageLogScan.readRows(in: file, decoder: decoder, timestamp: \LocalUsageRow.timestamp) { row, time in
                guard row.type == "assistant" else { return }
                let turn = Turn(row: row, time: time)
                if let key = turn.key {
                    guard !seenMessageKeys.contains(key) else { return }
                    if let index = indices[key] {
                        turns[index].merge(turn, timestamp: row.timestamp)
                        return
                    }
                    indices[key] = turns.count
                }
                turns.append(turn)
            }
            for turn in turns {
                guard let time = turn.time, time >= scan.windowStart, calendar.startOfDay(for: time) <= today,
                      let usage = turn.usage, !usage.tokens.isEmpty || turn.reportedCost > 0 else { continue }
                if let key = turn.key { seenMessageKeys.insert(key) }
                let metrics: LocalUsageReport.ModelMetrics
                if turn.reportedCost > 0 {
                    metrics = .init(tokens: usage.tokens, reportedCostUSD: turn.reportedCost)
                } else {
                    let estimated = pricing.estimateCost(for: usage.tokens, rawModel: usage.rawModel,
                                                         preferredVendor: .anthropic)
                    metrics = .init(tokens: usage.tokens, estimatedCostUSD: estimated ?? 0,
                                    hasUnpricedTokens: estimated == nil)
                }
                scan.add(metrics, for: usage.displayModel, at: time)
            }
        }
        return scan.report()
    }
}
