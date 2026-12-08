import Foundation

@MainActor
struct ClaudeNetworkGuardSettings {
    static let defaultRegions = "US, JP, SG, GB, CA, AU, DE, FR, NL, KR, TW"
    private static let enabledKey = "claude.networkGuard.enabled"
    private static let regionsKey = "claude.networkGuard.allowedRegions"

    var isEnabled: Bool
    var allowedRegionsRaw: String

    init(defaults: UserDefaults) {
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
        allowedRegionsRaw = defaults.string(forKey: Self.regionsKey) ?? Self.defaultRegions
    }

    func save(to defaults: UserDefaults) {
        defaults.set(isEnabled, forKey: Self.enabledKey)
        defaults.set(allowedRegionsRaw, forKey: Self.regionsKey)
    }

    nonisolated static func normalizeRegions(_ raw: String) -> Set<String> {
        Set(raw.split { $0 == "," || $0 == ";" || $0.isWhitespace }
            .compactMap { ClaudeNetworkPreflight.asciiCode(String($0), length: 2) }
            .filter { Locale.Region.isoRegions.contains(Locale.Region($0)) })
    }
}

struct ClaudeNetworkPreflight {
    struct Result: Sendable, Equatable {
        let loc: String
        let colo: String?
        let checkedAt: Date
        let allowed: Bool

        var route: String { loc + (colo.map { " (\($0))" } ?? "") }
        var blockedMessage: String {
            "Blocked: api.anthropic.com routed via \(route). Switch proxy node and retry."
        }
    }

    static let failureMessage = "Network check failed; skipped Claude request."

    static func check(using session: URLSession, allowedRegions: Set<String>,
                      now: @escaping @Sendable () -> Date, send: @escaping ClaudeOAuthClient.Transport) async throws -> Result {
        let url = URL(string: "https://api.anthropic.com/cdn-cgi/trace")!
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        return try await withThrowingTaskGroup(of: Result.self) { group in
            group.addTask {
                let (data, response) = try await send(session, request)
                guard response.statusCode == 200,
                      let trace = parse(data, allowedRegions: allowedRegions, checkedAt: now()) else {
                    throw URLError(.badServerResponse)
                }
                return trace
            }
            // The request timeout bounds idle time. Bound the whole preflight separately
            // because the shared session also serves the longer OAuth request.
            group.addTask {
                try await Task.sleep(for: .seconds(5))
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw CancellationError() }
            return result
        }
    }

    static func parse(_ data: Data, allowedRegions: Set<String>, checkedAt: Date) -> Result? {
        guard data.count <= 16_384, let text = String(data: data, encoding: .utf8) else { return nil }
        var loc: String?
        var colo: String?
        for line in text.split(whereSeparator: \.isNewline) {
            let pair = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2 else { continue }
            let value = pair[1].trimmingCharacters(in: .whitespaces)
            switch pair[0] {
            case "loc": loc = asciiCode(value, length: 2)
            case "colo": colo = asciiCode(value, length: 3)
            default: break
            }
        }
        guard let loc else { return nil }
        return Result(loc: loc, colo: colo, checkedAt: checkedAt, allowed: allowedRegions.contains(loc))
    }

    fileprivate static func asciiCode(_ raw: String, length: Int) -> String? {
        guard raw.utf8.count == length, raw.utf8.allSatisfy({
            (65...90).contains($0) || (97...122).contains($0)
        }) else { return nil }
        return raw.uppercased()
    }
}
