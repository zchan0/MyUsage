import Foundation
import os

@Observable
@MainActor
final class ClaudeProvider: BuiltinUsageProvider {
    let kind = ProviderKind.claude
    var isAvailable: Bool {
        localAccount != nil || oauthSnapshot != nil || receipt != nil || localUsage != nil || hasLocalInstallation()
    }
    var isEnabled = true
    private(set) var isLoading = false
    private(set) var error: String?
    private(set) var localAccount: ClaudeLocalAccount?
    private(set) var lastPreflight: ClaudeNetworkPreflight.Result?
    private(set) var preflightFailed = false

    private var guardSettings: ClaudeNetworkGuardSettings
    private var oauthSnapshot: UsageSnapshot?
    private var receipt: ClaudeStatuslineSnapshot?
    private var localUsage: LocalUsageReport?
    private var lastLocalScanAt: Date?
    private var hasFreshQuota = false
    private var rateLimit = ClaudeOAuthRateLimitGate()

    private let defaults: UserDefaults
    private let store: ClaudeStatuslineStore
    private let cache: ClaudeQuotaCacheStore
    private let client: ClaudeOAuthClient
    private let makeSession: @Sendable () -> URLSession
    private let logRoots: [URL]
    private let accountURL: URL
    private let hasLocalInstallation: @Sendable () -> Bool
    private let now: @Sendable () -> Date
    private let pricingProvider: @Sendable () async -> ModelPricingCatalog

    init(
        directory: URL = ClaudeStatuslineStore.defaultDirectory,
        cacheDirectory: URL? = nil,
        logRoots: [URL]? = nil,
        accountURL: URL = ClaudeLocalAccount.defaultURL(),
        now: @escaping @Sendable () -> Date = { .now },
        pricingProvider: (@Sendable () async -> ModelPricingCatalog)? = nil,
        defaults: UserDefaults = .standard,
        client: ClaudeOAuthClient = ClaudeOAuthClient(),
        makeSession: @escaping @Sendable () -> URLSession = { ClaudeOAuthClient.makeSession() },
        hasLocalInstallation: (@Sendable () -> Bool)? = nil
    ) {
        self.defaults = defaults
        self.guardSettings = ClaudeNetworkGuardSettings(defaults: defaults)
        self.store = ClaudeStatuslineStore(directory: directory)
        self.cache = ClaudeQuotaCacheStore(directory: cacheDirectory ?? directory.deletingLastPathComponent())
        self.client = client
        self.makeSession = makeSession
        self.logRoots = logRoots ?? ClaudeLogParser.defaultRoots()
        self.accountURL = accountURL
        self.hasLocalInstallation = hasLocalInstallation ?? {
            let configDirectory = ClaudeOAuthClient.configDirectory()
            let fileManager = FileManager.default
            var isDirectory: ObjCBool = false
            return fileManager.fileExists(atPath: accountURL.path)
                || (fileManager.fileExists(atPath: configDirectory.path, isDirectory: &isDirectory)
                    && isDirectory.boolValue)
        }
        self.now = now
        self.pricingProvider = pricingProvider ?? { await ModelPricingStore.shared.localCatalog() }
        readLocalQuota()
    }

    var networkGuardEnabled: Bool {
        get { guardSettings.isEnabled }
        set {
            guardSettings.isEnabled = newValue
            guardSettings.save(to: defaults)
        }
    }

    var allowedRegionsText: String {
        get { guardSettings.allowedRegionsRaw }
        set {
            guardSettings.allowedRegionsRaw = newValue
            guardSettings.save(to: defaults)
        }
    }

    var isNotificationEligible: Bool { isEnabled && hasFreshQuota && error == nil }

    var snapshot: UsageSnapshot? {
        let quota = oauthSnapshot ?? receipt.map { Self.mapToSnapshot($0, now: now()) }
        guard quota != nil || localUsage != nil else { return nil }
        var result = quota ?? UsageSnapshot()
        if let inventory = result.resetCredits {
            let date = now()
            let active = inventory.availableCredits.filter { $0.expiresAt.map { $0 > date } ?? true }
            result.resetCredits = active.isEmpty ? nil : ResetCreditInventory(
                reportedAvailableCount: active.reduce(0) { $0 + $1.count },
                availableCredits: active, fetchedAt: inventory.fetchedAt
            )
        }
        if quota == nil, let lastLocalScanAt { result.lastRefreshed = lastLocalScanAt }
        result.localUsage = localUsage
        return result
    }

    func refresh() async { await refresh(trigger: .automatic) }

    func refresh(trigger: UsageRefreshTrigger) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        readLocalQuota()
        let scanDate = now()
        async let report = Self.scanLocalUsage(roots: logRoots, date: scanDate, pricingProvider: pricingProvider)
        if trigger == .manual, !Task.isCancelled {
            await refreshOAuth()
        }

        let scanned = await report
        localUsage = scanned.summary30d.totalTokens > 0 ? scanned : nil
        lastLocalScanAt = scanDate
    }

    @concurrent
    private nonisolated static func scanLocalUsage(
        roots: [URL], date: Date, pricingProvider: @Sendable () async -> ModelPricingCatalog
    ) async -> LocalUsageReport {
        let pricing: ModelPricingCatalog = roots.isEmpty ? .bundledFallback : await pricingProvider()
        return ClaudeLogParser.scanLocalUsage(roots: roots, now: date, pricing: pricing)
    }

    private func readLocalQuota() {
        localAccount = ClaudeLocalAccount.read(from: accountURL)
        if oauthSnapshot == nil { oauthSnapshot = cache.load() }
        if oauthSnapshot == nil, let latest = (try? store.read())?.latest { receipt = latest }
    }

    private func refreshOAuth() async {
        hasFreshQuota = false
        if let retry = rateLimit.retryDate(now: now()) {
            error = Self.cooldownMessage(retry)
            return
        }

        let session = makeSession()
        defer { session.invalidateAndCancel() }
        if networkGuardEnabled {
            let allowed = ClaudeNetworkGuardSettings.normalizeRegions(allowedRegionsText)
            do {
                let result = try await ClaudeNetworkPreflight.check(using: session, allowedRegions: allowed, now: now, send: client.send)
                lastPreflight = result
                preflightFailed = false
                guard result.allowed else {
                    error = result.blockedMessage
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }
                lastPreflight = nil
                preflightFailed = true
                self.error = ClaudeNetworkPreflight.failureMessage
                return
            }
        }

        guard !Task.isCancelled else { return }
        guard let credentials = await client.loadCredentials() else {
            error = ClaudeOAuthClient.FetchError.credentialsMissing.localizedDescription
            return
        }
        guard !Task.isCancelled else { return }
        if let expiresAt = credentials.expiresAt, expiresAt <= now().timeIntervalSince1970 * 1000 {
            error = ClaudeOAuthClient.FetchError.tokenExpired.localizedDescription
            return
        }

        do {
            let response = try await client.fetch(using: session, credentials: credentials)
            let date = now()
            switch response.status {
            case 200:
                rateLimit.recordSuccess()
                let snapshot = try ClaudeOAuthClient.decodeUsage(response.data, planName: credentials.planName, now: date)
                oauthSnapshot = snapshot
                receipt = nil
                hasFreshQuota = true
                error = nil
                do {
                    try cache.save(snapshot)
                } catch {
                    Logger.claude.error("Could not save the Claude quota cache.")
                }
            case 401, 403:
                error = ClaudeOAuthClient.FetchError.unauthorized.localizedDescription
            case 429:
                error = Self.cooldownMessage(rateLimit.recordRateLimit(retryAfter: response.retryAfter, now: date))
            default:
                throw ClaudeOAuthClient.FetchError.http(response.status)
            }
        } catch {
            guard !Task.isCancelled else { return }
            self.error = (error as? ClaudeOAuthClient.FetchError ?? .network).localizedDescription
        }
    }

    private static func cooldownMessage(_ retry: Date) -> String {
        "Rate limited by Claude. Try again after \(retry.formatted(date: .omitted, time: .shortened))."
    }

    nonisolated static func mapToSnapshot(_ receipt: ClaudeStatuslineSnapshot, now: Date = .now) -> UsageSnapshot {
        func window(_ value: ClaudeStatuslineSnapshot.Window?, duration: TimeInterval) -> UsageWindow? {
            guard let value, value.isValid else { return nil }
            return UsageWindow(percentUsed: value.usedPercentage,
                               resetsAt: Date(timeIntervalSince1970: value.resetsAt), windowDuration: duration)
        }
        var snapshot = UsageSnapshot()
        snapshot.sessionUsage = window(receipt.rateLimits.fiveHour, duration: 5 * 3600)
        snapshot.weeklyUsage = window(receipt.rateLimits.sevenDay, duration: 7 * 86400)
        snapshot.lastRefreshed = Date(timeIntervalSince1970: receipt.receivedAt)
        let limits = receipt.rateLimits.modelLimits?.filter(\.isValid) ?? []
        snapshot.weeklyByModel = limits.map { limit in
            WeeklyModelUsage(id: limit.id, label: limit.label, percent: limit.usedPercentage,
                             resetsAt: limit.resetsAt.map { Date(timeIntervalSince1970: $0) }, scope: .model)
        }.sorted { left, right in
            if left.percent != right.percent { return left.percent > right.percent }
            if left.label != right.label { return left.label < right.label }
            return left.id < right.id
        }
        if let grants = receipt.resetCredits {
            let active = grants.filter { grant in
                grant.isValid && grant.resetsLeft > 0 && grant.usableNow != false
                    && (grant.endsAt.map { $0 > now.timeIntervalSince1970 } ?? true)
            }
            if !active.isEmpty {
                let sorted = active.sorted { left, right in
                    switch (left.endsAt, right.endsAt) {
                    case let (a?, b?) where a != b: return a < b
                    case (_?, nil): return true
                    case (nil, _?): return false
                    default: return left.id < right.id
                    }
                }
                snapshot.resetCredits = ResetCreditInventory(
                    reportedAvailableCount: active.reduce(0) { $0 + $1.resetsLeft },
                    availableCredits: sorted.map { grant in
                        ResetCredit(
                            id: grant.id,
                            label: grant.label,
                            count: grant.resetsLeft,
                            expiresAt: grant.endsAt.map { Date(timeIntervalSince1970: $0) }
                        )
                    },
                    fetchedAt: snapshot.lastRefreshed
                )
            }
        }
        return snapshot
    }
}
