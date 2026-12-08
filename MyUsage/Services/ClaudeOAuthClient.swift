import CoreFoundation
import CryptoKit
import Darwin
import Foundation

struct ClaudeOAuthRateLimitGate {
    private var strikes = 0
    private(set) var blockedUntil: Date?

    func retryDate(now: Date) -> Date? {
        blockedUntil.flatMap { $0 > now ? $0 : nil }
    }

    mutating func recordRateLimit(retryAfter: String?, now: Date) -> Date {
        let floors: [TimeInterval] = [300, 900, 1800, 3600]
        let floor = floors[strikes]
        strikes = min(strikes + 1, floors.count - 1)
        let requested = retryAfter.flatMap { RetryAfterParser.seconds(from: $0, now: now) } ?? 0
        let date = now.addingTimeInterval(min(3600, max(floor, requested)))
        blockedUntil = date
        return date
    }

    mutating func recordSuccess() {
        strikes = 0
        blockedUntil = nil
    }
}

struct ClaudeOAuthClient: Sendable {
    struct Credentials: Decodable, Sendable {
        let accessToken: String
        let expiresAt: Double?
        let subscriptionType: String?
        let rateLimitTier: String?

        var planName: String? {
            switch subscriptionType?.lowercased() {
            case "claude_max", "max":
                let multiplier = rateLimitTier?.lowercased().split(separator: "_").last
                if let multiplier, multiplier.wholeMatch(of: /[1-9][0-9]*x/) != nil {
                    return "Max \(multiplier)"
                }
                return "Max"
            case "claude_pro", "pro": return "Pro"
            case "claude_team", "team": return "Team"
            case "claude_enterprise", "enterprise": return "Enterprise"
            case "claude_ultra", "ultra": return "Ultra"
            case "claude_free", "free": return "Free"
            default: return nil
            }
        }
    }

    enum FetchError: LocalizedError {
        case credentialsMissing, tokenExpired, unauthorized, network, invalidResponse, http(Int)

        var errorDescription: String? {
            switch self {
            case .credentialsMissing: "Claude Code credentials not found. Sign in with `claude` first."
            case .tokenExpired: "Claude OAuth token expired. Run `claude` to refresh login."
            case .unauthorized: "Claude OAuth unauthorized. Run `claude` to re-authenticate."
            case .network: "Could not reach Claude. Check your connection and retry."
            case .invalidResponse: "Claude returned invalid quota data."
            case .http(let status): "Claude quota request failed (HTTP \(status))."
            }
        }
    }

    struct Response: Sendable {
        let status: Int
        let retryAfter: String?
        let data: Data
    }

    var loadCredentials: @Sendable () async -> Credentials? = {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: resolveCredentials())
            }
        }
    }
    var version: @Sendable () async -> String = { await ClaudeCLIVersion.shared.version() }

    typealias Transport = @Sendable (URLSession, URLRequest) async throws -> (Data, HTTPURLResponse)

    var send: Transport = { session, request in
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw FetchError.invalidResponse }
        return (data, http)
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    func fetch(using session: URLSession, credentials: Credentials) async throws -> Response {
        let userAgent = "claude-cli/\(await version()) (external, cli)"
        let baseURL = "https://api.anthropic.com/api/oauth/usage"
        func request(_ url: String) async throws -> Response {
            var request = URLRequest(url: URL(string: url)!, cachePolicy: .reloadIgnoringLocalCacheData,
                                     timeoutInterval: 15)
            request.setValue("Bearer \(credentials.accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            let (data, http) = try await send(session, request)
            return Response(status: http.statusCode, retryAfter: http.value(forHTTPHeaderField: "Retry-After"),
                            data: data)
        }
        let first = try await request(baseURL + "?cedar_ember=1")
        if first.status == 400 || (first.status == 403 && !String(decoding: first.data, as: UTF8.self)
            .localizedCaseInsensitiveContains("user:profile")) {
            return try await request(baseURL)
        }
        return first
    }

    static func keychainService(environment: [String: String]) -> String {
        let base = "Claude Code-credentials"
        guard let dir = environment["CLAUDE_SECURESTORAGE_CONFIG_DIR"] ?? environment["CLAUDE_CONFIG_DIR"],
              !dir.isEmpty else { return base }
        let prefix = SHA256.hash(data: Data(dir.precomposedStringWithCanonicalMapping.utf8))
            .prefix(4).map { String(format: "%02x", $0) }.joined()
        return "\(base)-\(prefix)"
    }

    static func resolveCredentials(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        userName: String = NSUserName(),
        keychain: (String, String?) -> Data? = { SecurityToolKeychain.readGenericPassword(service: $0, account: $1) },
        readFile: (URL) -> Data? = readCredentialFile
    ) -> Credentials? {
        let service = keychainService(environment: environment)
        let user = environment["USER"] ?? userName
        let account = user.wholeMatch(of: /[a-zA-Z0-9._-]+/) == nil ? "claude-code-user" : user
        if let credentials = keychain(service, account).flatMap(decodeCredentials) { return credentials }
        if let credentials = keychain(service, nil).flatMap(decodeCredentials) { return credentials }
        let dir = configDirectory(environment: environment, home: home)
        return readFile(dir.appendingPathComponent(".credentials.json")).flatMap(decodeCredentials)
    }

    static func configDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        environment["CLAUDE_CONFIG_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
            ?? home.appendingPathComponent(".claude", isDirectory: true)
    }

    private static func decodeCredentials(_ data: Data) -> Credentials? {
        struct Document: Decodable { let claudeAiOauth: Credentials }
        let decoder = JSONDecoder()
        let document = (try? decoder.decode(Document.self, from: data))
            ?? decodeHex(data).flatMap { try? decoder.decode(Document.self, from: $0) }
        guard let value = document?.claudeAiOauth,
              !value.accessToken.isEmpty,
              value.accessToken.utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        return value
    }

    /// The macOS security tool can print a password as ASCII hex.
    private static func decodeHex(_ data: Data) -> Data? {
        guard !data.isEmpty, data.count.isMultiple(of: 2) else { return nil }
        func nibble(_ byte: UInt8) -> UInt8? {
            switch byte {
            case 48...57: byte - 48
            case 65...70: byte - 65 + 10
            case 97...102: byte - 97 + 10
            default: nil
            }
        }

        var decoded = Data(capacity: data.count / 2)
        var bytes = data.makeIterator()
        while let first = bytes.next(), let second = bytes.next() {
            guard let upper = nibble(first), let lower = nibble(second) else { return nil }
            decoded.append((upper << 4) | lower)
        }
        return decoded
    }

    private static func readCredentialFile(_ url: URL) -> Data? {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        let maxBytes = 65_536
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == geteuid(),
              info.st_size <= maxBytes, let data = try? handle.read(upToCount: maxBytes + 1),
              data.count <= maxBytes else { return nil }
        return data
    }

    static func decodeUsage(_ data: Data, planName: String?, now: Date) throws -> UsageSnapshot {
        guard data.count <= 1_048_576,
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw FetchError.invalidResponse
        }
        func window(_ key: String, duration: TimeInterval) -> UsageWindow? {
            guard let row = fields[key] as? [String: Any], let percent = percent(row["utilization"]) else { return nil }
            return UsageWindow(percentUsed: percent, resetsAt: date(row["resets_at"]), windowDuration: duration)
        }
        var snapshot = UsageSnapshot()
        snapshot.sessionUsage = window("five_hour", duration: 5 * 3600)
        snapshot.weeklyUsage = window("seven_day", duration: 7 * 86400)
        snapshot.weeklyByModel = scopedLimits(fields)
        snapshot.resetCredits = resetInventory(fields, now: now)
        snapshot.planName = planName
        snapshot.lastRefreshed = now
        // Accept explicitly empty quota windows for plans without reported limits.
        guard snapshot.sessionUsage != nil || snapshot.weeklyUsage != nil || !snapshot.weeklyByModel.isEmpty
                || snapshot.resetCredits != nil || ["five_hour", "seven_day"].contains(where: { fields[$0] is NSNull })
        else { throw FetchError.invalidResponse }
        return snapshot
    }

    private static func scopedLimits(_ fields: [String: Any]) -> [WeeklyModelUsage] {
        typealias ModelLimit = ClaudeStatuslineSnapshot.ModelLimit
        let names = ModelLimit.FlatModel.allCases.map(\.label) + ["Omelette"]
        var legacy: [String: WeeklyModelUsage] = [:]
        for name in names {
            let id = name.lowercased()
            guard let row = fields["seven_day_" + id] as? [String: Any],
                  let value = percent(row["utilization"]) else { continue }
            legacy[id] = WeeklyModelUsage(id: id, label: name, percent: value, resetsAt: date(row["resets_at"]))
        }

        var structured: [String: WeeklyModelUsage] = [:]
        for value in fields["limits"] as? [Any] ?? [] {
            guard let row = value as? [String: Any], row["kind"] as? String == "weekly_scoped",
                  let scope = row["scope"] as? [String: Any] else { continue }
            if let active = row["is_active"], !(active is NSNull) {
                guard let flag = active as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID(),
                      flag.boolValue else { continue }
            }
            let isModel = scope["model"] != nil && !(scope["model"] is NSNull)
            let rawScope = scope[isModel ? "model" : "surface"]
            let details = rawScope as? [String: Any]
            let rawID = details?["id"] as? String ?? rawScope as? String
            let displayName = (details?["display_name"] as? String ?? details?["label"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let candidate = [displayName, rawID].compactMap({ $0 }).first(where: { !$0.isEmpty }),
                  let normalized = ModelLimit.normalized(label: candidate, id: rawID, percent: 0, resetsAt: nil)
            else { continue }
            let labelID = ModelLimit.normalized(label: candidate, percent: 0, resetsAt: nil)?.id
            let legacyName = isModel ? names.first { name in
                let id = name.lowercased()
                return [id, "claude-" + id, "seven-day-" + id].contains(normalized.id) || id == labelID
            } : nil
            let legacyID = legacyName?.lowercased()
            let fallback = legacyID.flatMap { legacy[$0] }
            let label = displayName.flatMap { $0.isEmpty ? nil : $0 } ?? legacyName ?? normalized.label
            let rawPercent = ["percent", "utilization", "used_percentage"].compactMap { row[$0] }
                .first { !($0 is NSNull) }
            let value: Double?
            if let rawPercent {
                value = percent(rawPercent)
            } else {
                value = fallback?.percent
            }
            guard let value else { continue }
            let id = legacyID ?? (isModel ? normalized.id : "surface-" + normalized.id)
            guard structured[id] == nil else { continue }
            structured[id] = WeeklyModelUsage(id: id, label: label, percent: value,
                                              resetsAt: date(row["resets_at"]) ?? fallback?.resetsAt,
                                              scope: isModel ? .model : .product)
            if let legacyID { legacy.removeValue(forKey: legacyID) }
        }

        return (Array(structured.values) + Array(legacy.values)).sorted {
            if $0.percent != $1.percent { return $0.percent > $1.percent }
            if $0.label != $1.label { return $0.label < $1.label }
            return $0.id < $1.id
        }
    }

    private static func resetInventory(_ fields: [String: Any], now: Date) -> ResetCreditInventory? {
        let status = fields["reset_status"] as? [String: Any]
        let cedar = fields["cedar_ember"] as? [String: Any]
        let grants = status?["grants"] as? [Any] ?? fields["reset_credits"] as? [Any] ?? cedar?["grants"] as? [Any] ?? []
        let active = grants.compactMap { row -> ResetCredit? in
            guard let row = row as? [String: Any], let grant = ClaudeStatuslineSnapshot.parseGrant(row),
                  grant.resetsLeft > 0, grant.usableNow != false else { return nil }
            let end = grant.endsAt.map(Date.init(timeIntervalSince1970:))
            guard end.map({ $0 > now }) ?? true else { return nil }
            return ResetCredit(id: grant.id, label: grant.label, count: grant.resetsLeft, expiresAt: end)
        }.sorted {
            let left = $0.expiresAt ?? .distantFuture
            let right = $1.expiresAt ?? .distantFuture
            return left == right ? $0.id < $1.id : left < right
        }
        guard !active.isEmpty else { return nil }
        return ResetCreditInventory(reportedAvailableCount: active.reduce(0) { $0 + $1.count },
                                    availableCredits: active, fetchedAt: now)
    }

    private static func percent(_ raw: Any?) -> Double? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              (0...100).contains(number.doubleValue) else { return nil }
        return number.doubleValue
    }

    private static func date(_ raw: Any?) -> Date? {
        guard let raw, let seconds = ClaudeStatuslineSnapshot.parseResetTimestamp(raw),
              seconds > 0, seconds <= 253_402_300_799 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
}

private actor ClaudeCLIVersion {
    static let shared = ClaudeCLIVersion()
    private var detection: Task<String, Never>?

    func version() async -> String {
        if let detection { return await detection.value }
        let task = Task {
            let fallback = "2.1.0"
            let environment = ProcessInfo.processInfo.environment
            let home = FileManager.default.homeDirectoryForCurrentUser
            let binDirectories = [home.appendingPathComponent(".local/bin").path, "/opt/homebrew/bin", "/usr/local/bin"]
                + (environment["PATH"] ?? "").split(separator: ":").map(String.init)
            guard let binary = binDirectories.map({ URL(fileURLWithPath: $0).appendingPathComponent("claude") })
                .first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }),
                let output = try? await ProcessHelper.runExecutable(binary, arguments: ["--version"], timeout: 3),
                output.status == 0,
                let match = String(decoding: output.stdout, as: UTF8.self).firstMatch(of: /[0-9]+\.[0-9]+\.[0-9]+/)
            else { return fallback }
            return String(match.0)
        }
        detection = task
        return await task.value
    }
}

struct ClaudeQuotaCacheStore: Sendable {
    var directory = ClaudeStatuslineStore.defaultDirectory.deletingLastPathComponent()

    private struct Quota: Codable {
        let sessionUsage: UsageWindow?
        let weeklyUsage: UsageWindow?
        let weeklyByModel: [WeeklyModelUsage]
        let planName: String?
        let resetCredits: ResetCreditInventory?
        let lastRefreshed: Date
    }

    private var file: URL { directory.appendingPathComponent("claude-quota-cache.json") }

    func load() -> UsageSnapshot? {
        guard let data = try? ClaudePrivateFiles.read(file),
              let quota = try? JSONDecoder().decode(Quota.self, from: data) else { return nil }
        var snapshot = UsageSnapshot()
        snapshot.sessionUsage = quota.sessionUsage
        snapshot.weeklyUsage = quota.weeklyUsage
        snapshot.weeklyByModel = quota.weeklyByModel
        snapshot.planName = quota.planName
        snapshot.resetCredits = quota.resetCredits
        snapshot.lastRefreshed = quota.lastRefreshed
        return snapshot
    }

    func save(_ snapshot: UsageSnapshot) throws {
        let quota = Quota(sessionUsage: snapshot.sessionUsage, weeklyUsage: snapshot.weeklyUsage,
                          weeklyByModel: snapshot.weeklyByModel, planName: snapshot.planName,
                          resetCredits: snapshot.resetCredits, lastRefreshed: snapshot.lastRefreshed)
        try ClaudePrivateFiles.directory(directory, excludeFromBackup: false)
        try ClaudePrivateFiles.atomicWrite(JSONEncoder().encode(quota), to: file)
    }
}
