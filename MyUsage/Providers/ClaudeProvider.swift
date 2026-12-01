import Foundation
import os

/// Claude quota comes from local statusline receipts and the CLI's model quota cache.
@Observable
@MainActor
final class ClaudeProvider: BuiltinUsageProvider {
    typealias DataState = StatuslineDataState

    let kind = ProviderKind.claude
    var isAvailable: Bool { connected || receipt != nil }
    var isEnabled = true
    private(set) var isLoading = false
    private(set) var receipt: ClaudeStatuslineSnapshot?
    private(set) var localAccount: ClaudeLocalAccount?
    private(set) var cachedLimits: ClaudeLocalCachedLimits?
    private var readIssue: String?
    private var connected = false
    private(set) var bridgeState: StatuslineBridgeState = .notInstalled
    private var localUsage: LocalUsageReport?
    private var timeRevision = 0
    @ObservationIgnored private var transitionTask: Task<Void, Never>?
    private let store: ClaudeStatuslineStore
    let bridge: ClaudeStatuslineBridge
    private let logRoots: [URL]
    private let accountURL: URL
    private let now: @Sendable () -> Date
    private let pricingProvider: @Sendable () async -> ModelPricingCatalog

    /// An age policy for local receipts, never a claim about server freshness.
    nonisolated static let staleAfter: TimeInterval = 15 * 60

    init(
        directory: URL = ClaudeStatuslineStore.defaultDirectory,
        bridge: ClaudeStatuslineBridge? = nil,
        logRoots: [URL]? = nil,
        accountURL: URL = ClaudeLocalAccount.defaultURL(),
        now: @escaping @Sendable () -> Date = { .now },
        pricingProvider: (@Sendable () async -> ModelPricingCatalog)? = nil
    ) {
        self.store = ClaudeStatuslineStore(directory: directory)
        self.bridge = bridge ?? ClaudeStatuslineBridge(directory: directory)
        self.logRoots = logRoots ?? ClaudeLogParser.defaultRoots()
        self.accountURL = accountURL
        self.now = now
        self.pricingProvider = pricingProvider ?? { await ModelPricingStore.shared.catalog() }
        readLocalQuota()
    }

    var dataState: DataState {
        _ = timeRevision
        if readIssue != nil { return .invalid }
        guard connected else { return .notConnected }
        guard let receipt else { return .waiting }
        let pooledResets = [receipt.rateLimits.fiveHour?.resetsAt, receipt.rateLimits.sevenDay?.resetsAt].compactMap { $0 }
        let modelLimits = receipt.rateLimits.modelLimits ?? []
        guard !pooledResets.isEmpty || !modelLimits.isEmpty else { return .waiting }
        let date = now().timeIntervalSince1970
        let age = date - receipt.receivedAt
        let resets = pooledResets + modelLimits.compactMap(\.resetsAt)
        if age < -60 || age > Self.staleAfter || resets.contains(where: { $0 <= date }) {
            return .stale
        }
        return .valid
    }

    var statuslineIssue: String? { readIssue }

    var stateLabel: String {
        switch dataState {
        case .notConnected: "Statusline not connected"
        case .waiting: "Waiting for first quota data"
        case .valid: "Local statusline snapshot"
        case .stale: "Old statusline snapshot"
        case .invalid: "Statusline data unavailable"
        }
    }

    var sourceMessage: String {
        var message = stateLabel + ". "
        if let receipt {
            let date = Date(timeIntervalSince1970: receipt.receivedAt)
            message += "Received locally \(date.formatted(date: .abbreviated, time: .standard)). "
        }
        if let readIssue { message += readIssue + " " }
        switch dataState {
        case .notConnected: message += "Enable in Settings → Providers. "
        case .waiting: message += "Rate limits appear only for eligible subscriptions after the first API response. "
        case .stale: message += "No new quota data; expired windows are hidden. "
        case .valid, .invalid: break
        }
        message += "Server sample time is not provided. Refreshing quota reads local files only."
        return message
    }

    var error: String? {
        dataState == .valid ? nil : sourceMessage
    }

    /// Re-evaluate resets at read time so an expired window cannot remain a current limit.
    var snapshot: UsageSnapshot? {
        _ = timeRevision
        var result = Self.mapToSnapshot(receipt, cachedLimits: cachedLimits, now: now())
        result.localUsage = localUsage
        return result
    }

    func refresh() async { await refresh(trigger: .automatic) }

    func refresh(trigger: UsageRefreshTrigger) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        readLocalQuota()
        let roots = logRoots
        let date = now()
        let fetchPricing = pricingProvider
        localUsage = await Task.detached(priority: .utility) {
            let pricing: ModelPricingCatalog = roots.isEmpty ? .bundledFallback : await fetchPricing()
            return ClaudeLogParser.scanLocalUsage(roots: roots, now: date, pricing: pricing)
        }.value
    }

    private func readLocalQuota() {
        defer { scheduleTimeTransition() }
        let profile = ClaudeLocalAccount.readProfileAndLimits(from: accountURL)
        localAccount = profile.account
        cachedLimits = profile.cachedLimits
        let state = bridge.integrationState
        bridgeState = state
        connected = (state == .installed || state == .appMoved)
        readIssue = state == .modifiedExternally
            ? "The configured statusline no longer matches MyUsage. Your configuration was preserved." : nil
        do {
            let read = try store.read()
            receipt = read.latest
            if read.hasInvalidFiles { readIssue = "Some local snapshots are damaged or unsupported." }
        } catch {
            receipt = nil
            readIssue = error.localizedDescription
        }
    }

    /// Expire UI/menu-bar values even with automatic polling disabled. This only advances local state.
    private func scheduleTimeTransition() {
        transitionTask?.cancel()
        let date = now().timeIntervalSince1970
        var boundaries: [Double] = []
        if let receipt {
            boundaries = [receipt.rateLimits.fiveHour?.resetsAt, receipt.rateLimits.sevenDay?.resetsAt,
                          receipt.receivedAt + Self.staleAfter + 0.01, receipt.receivedAt - 60].compactMap { $0 }
            boundaries += receipt.rateLimits.modelLimits?.compactMap(\.resetsAt) ?? []
            boundaries += receipt.resetCredits?.compactMap(\.endsAt) ?? []
        }
        if let cachedLimits {
            let fetchedAt = cachedLimits.fetchedAt.timeIntervalSince1970
            boundaries += [fetchedAt + ClaudeLocalCachedLimits.maxAge + 0.01, fetchedAt - 60]
            boundaries += cachedLimits.limits.compactMap(\.resetsAt)
        }
        guard let next = boundaries.filter({ $0 > date }).min() else { return }
        transitionTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(next - date)) } catch { return }
            guard let self else { return }
            self.timeRevision += 1
            self.scheduleTimeTransition()
        }
    }

    deinit { transitionTask?.cancel() }

    nonisolated static func mapToSnapshot(_ receipt: ClaudeStatuslineSnapshot, now: Date = .now) -> UsageSnapshot {
        mapToSnapshot(receipt, cachedLimits: nil, now: now)
    }

    nonisolated static func mapToSnapshot(
        _ receipt: ClaudeStatuslineSnapshot?, cachedLimits: ClaudeLocalCachedLimits? = nil, now: Date = .now
    ) -> UsageSnapshot {
        let timestamp = now.timeIntervalSince1970
        func window(_ value: ClaudeStatuslineSnapshot.Window?, duration: TimeInterval) -> UsageWindow? {
            guard let value, value.isValid, value.resetsAt > timestamp else { return nil }
            return UsageWindow(percentUsed: value.usedPercentage,
                               resetsAt: Date(timeIntervalSince1970: value.resetsAt), windowDuration: duration)
        }
        var snapshot = UsageSnapshot()
        snapshot.sessionUsage = window(receipt?.rateLimits.fiveHour, duration: 5 * 3600)
        snapshot.weeklyUsage = window(receipt?.rateLimits.sevenDay, duration: 7 * 86400)
        if let receipt { snapshot.lastRefreshed = Date(timeIntervalSince1970: receipt.receivedAt) }
        let statuslineLimits = receipt?.rateLimits.modelLimits?.filter { limit in
            limit.isValid && (limit.resetsAt.map { $0 > timestamp } ?? true)
        } ?? []
        let limits = statuslineLimits.isEmpty ? (cachedLimits?.activeLimits(at: now) ?? []) : statuslineLimits
        snapshot.weeklyByModel = limits.map { limit in
            WeeklyModelUsage(id: limit.id, label: limit.label, percent: limit.usedPercentage,
                             resetsAt: limit.resetsAt.map { Date(timeIntervalSince1970: $0) }, scope: .model)
        }.sorted { left, right in
            if left.percent != right.percent { return left.percent > right.percent }
            if left.label != right.label { return left.label < right.label }
            return left.id < right.id
        }
        if let grants = receipt?.resetCredits {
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
        // Keep cached profile details separate from the quota receipt.
        return snapshot
    }
}
