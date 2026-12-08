import Foundation

actor AntigravityCLIUsageFetcher {
    static let shared = AntigravityCLIUsageFetcher()

    enum FetchError: LocalizedError, Equatable {
        case unavailable, unsupportedVersion, apiKeySignIn, timedOut, commandFailed

        var errorDescription: String? {
            switch self {
            case .unavailable: "Antigravity CLI (agy) was not found. Install it or open Antigravity."
            case .unsupportedVersion: "Antigravity quota requires agy 1.1.11 or later. Update agy and retry."
            case .apiKeySignIn: "Antigravity reports quota only for Google sign-in. API key billing has no subscription quota."
            case .timedOut: "Antigravity CLI timed out. Check your connection and retry."
            case .commandFailed: "Antigravity CLI could not read quota. Check Google sign-in in agy and retry."
            }
        }
    }

    struct Version: Comparable {
        let major: Int
        let minor: Int
        let patch: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
        }
    }

    private struct BinaryIdentity: Equatable {
        let modified: Date
        let size: UInt64
        let inode: UInt64

        init(_ path: String) throws {
            let attrs = try FileManager.default.attributesOfItem(atPath: path)
            guard let modified = attrs[.modificationDate] as? Date,
                  let size = attrs[.size] as? NSNumber,
                  let inode = attrs[.systemFileNumber] as? NSNumber else { throw FetchError.unavailable }
            self.modified = modified
            self.size = size.uint64Value
            self.inode = inode.uint64Value
        }
    }

    private var versionCache: [String: (identity: BinaryIdentity, supported: Bool)] = [:]

    static func resolveBinary(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL? {
        let preferred = environment["ANTIGRAVITY_CLI_BIN"].flatMap { $0.isEmpty ? nil : $0 }
        let paths = [preferred, home.appendingPathComponent(".local/bin/agy").path,
                     "/opt/homebrew/bin/agy", "/usr/local/bin/agy"].compactMap { $0 }
            + (environment["PATH"] ?? "").split(separator: ":").map { "\($0)/agy" }
        return paths.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath() }.first { candidate in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory)
                && !isDirectory.boolValue && FileManager.default.isExecutableFile(atPath: candidate.path)
        }
    }

    static func parseVersion(_ output: String) -> Version? {
        for line in output.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if let match = text.wholeMatch(of: /(?:(?:agy|Antigravity CLI) (?:version )?)?v?([0-9]+)\.([0-9]+)\.([0-9]+)(?: \([^()]+\))?/),
               let major = Int(match.1), let minor = Int(match.2), let patch = Int(match.3) {
                return Version(major: major, minor: minor, patch: patch)
            }
        }
        return nil
    }

    func fetch(
        now: @Sendable () -> Date,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) async throws -> UsageSnapshot {
        guard let binary = Self.resolveBinary(environment: environment) else { throw FetchError.unavailable }
        let directory = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }

        let stub = Data("#!/bin/sh\nexit 1\n".utf8)
        for name in ["open", "xdg-open"] {
            guard FileManager.default.createFile(atPath: directory.appendingPathComponent(name).path,
                                                 contents: stub, attributes: [.posixPermissions: 0o700])
            else { throw FetchError.commandFailed }
        }
        var childEnvironment = environment
        childEnvironment["PATH"] = directory.path + ":" + (environment["PATH"] ?? "/usr/bin:/bin")
        childEnvironment["BROWSER"] = directory.appendingPathComponent("open").path

        do {
            let identity = try BinaryIdentity(binary.path)
            let supported: Bool
            if let cached = versionCache[binary.path], cached.identity == identity {
                supported = cached.supported
            } else {
                let output = try await ProcessHelper.runExecutable(binary, arguments: ["--version"],
                                                                   environment: childEnvironment,
                                                                   directory: directory, timeout: 3)
                guard output.status == 0,
                      let version = Self.parseVersion(String(decoding: output.stdout, as: UTF8.self))
                else { throw FetchError.unsupportedVersion }
                supported = version >= Version(major: 1, minor: 1, patch: 11)
                versionCache[binary.path] = (identity, supported)
            }
            guard supported, try BinaryIdentity(binary.path) == identity else { throw FetchError.unsupportedVersion }

            let output = try await ProcessHelper.runExecutable(
                binary, arguments: ["-p", "/usage", "--output-format", "json", "--print-timeout", "90s"],
                environment: childEnvironment, directory: directory, timeout: 18
            )
            // A signed-out or API-key session can report structured errors with a nonzero exit status.
            let snapshot = try Self.parseResponse(output.stdout, now: now())
            guard output.status == 0 else { throw FetchError.commandFailed }
            return snapshot
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as FetchError {
            throw error
        } catch ProcessHelper.ExecutionError.timedOut {
            throw FetchError.timedOut
        } catch {
            throw FetchError.commandFailed
        }
    }

    static func parseResponse(_ data: Data, now: Date) throws -> UsageSnapshot {
        struct Envelope: Decodable {
            let status: String
            let error: String?
            let response: String?
        }
        struct Usage: Decodable {
            let command: Command
            struct Command: Decodable {
                let name: String
                let data: Groups
            }
            struct Groups: Decodable {
                let groups: [AntigravityQuotaGroup]
            }
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let envelope = try? decoder.decode(Envelope.self, from: data) else { throw FetchError.commandFailed }
        guard envelope.status == "SUCCESS" else {
            let message = envelope.error ?? envelope.response ?? ""
            if message.range(of: "GEMINI_API_KEY|api[ _-]?key", options: [.regularExpression, .caseInsensitive]) != nil {
                throw FetchError.apiKeySignIn
            }
            throw FetchError.commandFailed
        }
        guard let usage = try? decoder.decode(Usage.self, from: data), usage.command.name == "usage" else {
            throw FetchError.commandFailed
        }
        var snapshot = UsageSnapshot()
        snapshot.modelQuotas = AntigravityProvider.mapQuotaGroups(usage.command.data.groups, omittedFractionAt: now)
        guard !snapshot.modelQuotas.isEmpty else { throw FetchError.commandFailed }
        snapshot.lastRefreshed = now
        return snapshot
    }
}

struct AntigravityQuotaCacheStore: Sendable {
    var directory = AntigravityStatuslineStore.defaultDirectory.deletingLastPathComponent()

    private struct Quota: Codable {
        let modelQuotas: [ModelQuota]
        let lastRefreshed: Date
    }

    private var file: URL { directory.appendingPathComponent("antigravity-quota-cache.json") }

    func load() -> UsageSnapshot? {
        guard let data = try? ClaudePrivateFiles.read(file),
              let quota = try? JSONDecoder().decode(Quota.self, from: data), !quota.modelQuotas.isEmpty
        else { return nil }
        var snapshot = UsageSnapshot()
        snapshot.modelQuotas = quota.modelQuotas
        snapshot.lastRefreshed = quota.lastRefreshed
        return snapshot
    }

    func save(_ snapshot: UsageSnapshot) throws {
        let quota = Quota(modelQuotas: snapshot.modelQuotas, lastRefreshed: snapshot.lastRefreshed)
        try ClaudePrivateFiles.directory(directory, excludeFromBackup: false)
        try ClaudePrivateFiles.atomicWrite(JSONEncoder().encode(quota), to: file)
    }
}
