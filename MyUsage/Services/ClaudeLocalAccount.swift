import Darwin
import Foundation

/// Display-only CLI profile cache. It cannot identify the owner of a statusline receipt.
struct ClaudeLocalAccount: Sendable, Equatable {
    let email: String?
    let planName: String?
    let cachedAt: Date?

    static func defaultURL(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        let root = environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) } ?? home
        return root.appendingPathComponent(".claude.json")
    }

    /// Read one bounded, user-owned regular file without following a symlink or changing it.
    static func read(from url: URL) -> Self? {
        readData(from: url).flatMap(parse)
    }

    static func readProfileAndLimits(from url: URL) -> (account: Self?, cachedLimits: ClaudeLocalCachedLimits?) {
        guard let data = readData(from: url) else { return (nil, nil) }
        return (parse(data), ClaudeLocalCachedLimits.parse(data))
    }

    private static func readData(from url: URL) -> Data? {
        guard url.isFileURL else { return nil }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        let maxBytes = 4 * 1_048_576
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_uid == getuid(), info.st_size <= maxBytes,
              let data = try? handle.read(upToCount: maxBytes + 1), data.count <= maxBytes else { return nil }
        return data
    }

    static func parse(_ data: Data) -> Self? {
        // Decode only these profile fields; do not retain the document or other configuration.
        struct Document: Decodable {
            let oauthAccount: Profile?
        }
        struct Profile: Decodable {
            let emailAddress: String?
            let organizationType: String?
            let profileFetchedAt: Double?
        }
        guard let profile = try? JSONDecoder().decode(Document.self, from: data).oauthAccount else { return nil }
        let email = profile.emailAddress?.trimmingCharacters(in: .whitespacesAndNewlines)
        let validEmail = email.flatMap {
            !$0.isEmpty && $0.utf8.count <= 320 && $0.contains("@")
                && !$0.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.union(.controlCharacters).contains($0) })
                ? $0 : nil
        }
        let plan: String? = switch profile.organizationType {
        case "claude_pro": "Pro"
        case "claude_max": "Max"
        case "claude_ultra": "Ultra"
        case "claude_team": "Team"
        case "claude_enterprise": "Enterprise"
        case "claude_free": "Free"
        default: nil
        }
        guard validEmail != nil || plan != nil else { return nil }
        let cachedAt = profile.profileFetchedAt.flatMap {
            $0.isFinite && $0 > 0 && $0 <= 253_402_300_799_000 ? Date(timeIntervalSince1970: $0 / 1000) : nil
        }
        return Self(email: validEmail, planName: plan, cachedAt: cachedAt)
    }

    var helpText: String {
        var text = "Account details cached locally by Claude Code."
        if let cachedAt { text += " Cached \(cachedAt.formatted(date: .abbreviated, time: .standard))." }
        return text + " May be outdated."
    }
}

struct ClaudeLocalCachedLimits: Sendable, Equatable {
    typealias ModelLimit = ClaudeStatuslineSnapshot.ModelLimit

    let fetchedAt: Date
    let limits: [ModelLimit]
    static let maxAge: TimeInterval = 3600

    func activeLimits(at now: Date) -> [ModelLimit] {
        let age = now.timeIntervalSince(fetchedAt)
        guard age >= -60 && age <= Self.maxAge else { return [] }
        return limits.filter { limit in
            limit.isValid && (limit.resetsAt.map { $0 > now.timeIntervalSince1970 } ?? true)
        }
    }

    fileprivate static func parse(_ data: Data) -> Self? {
        guard let document = try? JSONDecoder().decode(Document.self, from: data),
              let cache = document.cachedUsageUtilization,
              cache.fetchedAtMs.isFinite, cache.fetchedAtMs > 0, cache.fetchedAtMs <= 253_402_300_799_000
        else { return nil }

        if let account = document.oauthAccount?.accountUuid, !account.isEmpty,
           let cachedAccount = cache.accountUuid, !cachedAccount.isEmpty, account != cachedAccount {
            return nil
        }
        guard !cache.utilization.limits.isEmpty else { return nil }
        return Self(fetchedAt: Date(timeIntervalSince1970: cache.fetchedAtMs / 1000),
                    limits: cache.utilization.limits)
    }

    private struct Document: Decodable {
        let oauthAccount: Identity?
        let cachedUsageUtilization: Cache?
    }

    private struct Identity: Decodable {
        let accountUuid: String?
    }

    private struct Cache: Decodable {
        let fetchedAtMs: Double
        let accountUuid: String?
        let utilization: Utilization
    }

    private struct Utilization: Decodable {
        let limits: [ModelLimit]
        private enum CodingKeys: String, CodingKey { case limits }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            let structured = (try? fields.decode([WeeklyEntry].self, forKey: .limits)) ?? []
            let flatFields = try decoder.container(keyedBy: ModelLimit.FlatModel.self)
            let flat = ModelLimit.FlatModel.allCases.compactMap { field -> ModelLimit? in
                guard let entry = try? flatFields.decode(FlatEntry.self, forKey: field) else { return nil }
                return ModelLimit.normalized(label: field.label, percent: entry.utilization,
                                             resetsAt: entry.resetsAt?.seconds)
            }
            limits = ModelLimit.collect(structured.compactMap(\.limit) + flat)
        }
    }

    private struct WeeklyEntry: Decodable {
        let limit: ModelLimit?
        private enum CodingKeys: String, CodingKey {
            case kind, scope, percent
            case resetsAt = "resets_at"
        }

        private struct Scope: Decodable {
            let model: Model

            struct Model: Decodable {
                let id: String?
                let displayName: String
                private enum CodingKeys: String, CodingKey {
                    case id, displayName = "display_name"
                }
            }
        }

        init(from decoder: Decoder) {
            limit = try? Self.decodeLimit(from: decoder)
        }

        private static func decodeLimit(from decoder: Decoder) throws -> ModelLimit? {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            guard try fields.decode(String.self, forKey: .kind) == "weekly_scoped" else { return nil }
            // `is_active` only marks the server's single headline pick across `limits[]`;
            // non-headline scoped rows carry `is_active: false` and are still real quotas.
            let model = try fields.decode(Scope.self, forKey: .scope).model
            let percent = try fields.decode(Double.self, forKey: .percent)
            let reset = try fields.decodeIfPresent(ResetTimestamp.self, forKey: .resetsAt)
            return ModelLimit.normalized(label: model.displayName, id: model.id,
                                         percent: percent, resetsAt: reset?.seconds)
        }
    }

    private struct FlatEntry: Decodable {
        let utilization: Double
        let resetsAt: ResetTimestamp?
        private enum CodingKeys: String, CodingKey {
            case utilization, resetsAt = "resets_at"
        }
    }

    private struct ResetTimestamp: Decodable {
        let seconds: Double

        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            let raw: Any
            if let number = try? value.decode(Double.self) {
                raw = number
            } else {
                raw = try value.decode(String.self)
            }
            guard let timestamp = ClaudeStatuslineSnapshot.parseResetTimestamp(raw) else {
                throw DecodingError.dataCorruptedError(in: value, debugDescription: "Invalid reset timestamp")
            }
            seconds = timestamp
        }
    }
}
