import Darwin
import Foundation
import os

/// Discovered Antigravity language server process metadata.
struct AntigravityProcessInfo: Sendable, Equatable {
    let pid: Int
    /// CSRF token from the arguments or same-user launch environment.
    let csrfToken: String?
    /// Explicit HTTPS port when passed via `--https_server_port` (> 0).
    let httpsPort: Int?
    /// Explicit HTTP / extension server port when passed (> 0).
    let httpPort: Int?
    /// Reported IDE/app version when passed via `--override_ide_version`.
    let ideVersion: String?
    /// True when the process reads its bridge token from stdin rather than CLI args.
    let usesStdinBridgeToken: Bool

    init(
        pid: Int,
        csrfToken: String?,
        httpsPort: Int? = nil,
        httpPort: Int? = nil,
        ideVersion: String? = nil,
        usesStdinBridgeToken: Bool = false
    ) {
        self.pid = pid
        self.csrfToken = csrfToken
        self.httpsPort = httpsPort
        self.httpPort = httpPort
        self.ideVersion = ideVersion
        self.usesStdinBridgeToken = usesStdinBridgeToken
    }

    var hasCSRFToken: Bool {
        guard let csrfToken else { return false }
        return !csrfToken.isEmpty
    }
}

/// Shell command helpers for process discovery (Antigravity).
enum ProcessHelper {

    /// Run a shell command and return stdout — runs off main thread.
    /// Reads pipe data before waitUntilExit to avoid pipe buffer deadlock.
    static func run(_ command: String) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", command]

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                // Read ALL data BEFORE waitUntilExit — prevents pipe buffer deadlock
                // when stdout exceeds 64KB (e.g. `ps -axww`).
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()

                continuation.resume(returning: String(data: data, encoding: .utf8))
            }
        }
    }

    /// Find all running Antigravity language server processes (desktop 2.0, IDE, or CLI).
    static func findAntigravityProcesses() async -> [AntigravityProcessInfo] {
        guard let output = await run("ps -axww -o pid=,command=") else { return [] }
        return fillingAntigravityEnvironmentTokens(in: parseAntigravityProcesses(from: output))
    }

    static func fillingAntigravityEnvironmentTokens(
        in processes: [AntigravityProcessInfo],
        readEnvironment: (Int, Set<String>) -> [String: String]? = readProcessEnvironment
    ) -> [AntigravityProcessInfo] {
        let name = "ANTIGRAVITY_SERVER_CSRF_TOKEN"
        return processes.map { process in
            guard process.csrfToken == nil,
                  let token = readEnvironment(process.pid, [name])?[name], !token.isEmpty else { return process }
            return AntigravityProcessInfo(pid: process.pid, csrfToken: token, httpsPort: process.httpsPort,
                                          httpPort: process.httpPort, ideVersion: process.ideVersion,
                                          usesStdinBridgeToken: process.usesStdinBridgeToken)
        }
    }

    static func parseProcArgs2Environment(_ data: Data, names: Set<String>) -> [String: String] {
        let bytes = Array(data)
        guard bytes.count > MemoryLayout<Int32>.size else { return [:] }
        let argc = Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        guard argc >= 0, argc < bytes.count else { return [:] }
        var index = MemoryLayout<Int32>.size

        func nextString() -> ArraySlice<UInt8>? {
            guard index < bytes.count, let end = bytes[index...].firstIndex(of: 0) else { return nil }
            let value = bytes[index..<end]
            index = end + 1
            return value
        }

        guard let executable = nextString(), !executable.isEmpty else { return [:] }
        while index < bytes.count, bytes[index] == 0 {
            index += 1
        }
        for _ in 0..<argc {
            guard nextString() != nil else { return [:] }
        }

        var result: [String: String] = [:]
        while let entry = nextString(), !entry.isEmpty {
            guard let equals = entry.firstIndex(of: 61),
                  let key = String(bytes: entry[..<equals], encoding: .utf8),
                  names.contains(key), result[key] == nil,
                  let value = String(bytes: entry[(equals + 1)...], encoding: .utf8) else { continue }
            result[key] = value
        }
        return result
    }

    static func readProcessEnvironment(pid: Int, names: Set<String>) -> [String: String]? {
        guard let pid = Int32(exactly: pid), pid > 0, !names.isEmpty else { return nil }
        func identity() -> proc_bsdinfo? {
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
                  info.pbi_uid == geteuid() else { return nil }
            return info
        }
        guard let before = identity() else { return nil }
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var length = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &length, nil, 0) == 0,
              (1...1_048_576).contains(length) else { return nil }
        var data = Data(count: length)
        let result = data.withUnsafeMutableBytes { sysctl(&mib, UInt32(mib.count), $0.baseAddress, &length, nil, 0) }
        guard result == 0, length <= data.count, let after = identity(),
              before.pbi_start_tvsec == after.pbi_start_tvsec,
              before.pbi_start_tvusec == after.pbi_start_tvusec else { return nil }
        return parseProcArgs2Environment(data.prefix(length), names: names)
    }

    /// Find the first Antigravity language server process.
    static func findAntigravityProcess() async -> AntigravityProcessInfo? {
        await findAntigravityProcesses().first
    }

    /// Pure parser for `ps -axww -o pid=,command=` output.
    /// Matches both legacy IDE (`language_server_macos*` + `--app_data_dir antigravity`)
    /// and Antigravity 2.0 (`Antigravity.app/Contents/Resources/bin/language_server`,
    /// `~/.gemini/antigravity`, `agy` CLI) case-insensitively.
    static func parseAntigravityProcesses(from output: String) -> [AntigravityProcessInfo] {
        var results: [AntigravityProcessInfo] = []

        for line in output.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            guard trimmed.contains("language_server") else { continue }

            let isAntigravity = trimmed.localizedCaseInsensitiveContains("antigravity")
                || trimmed.contains("/agy/")
                || trimmed.contains("agy-cli")
            guard isAntigravity else { continue }

            // Extract PID
            let parts = trimmed.split(separator: " ", maxSplits: 1)
            guard let pidStr = parts.first, let pid = Int(pidStr) else { continue }

            // Extract optional CSRF token (--csrf_token VALUE or --csrf_token=VALUE).
            // Antigravity 2.34+ desktop standalone servers omit this flag and use
            // `--read_host_bridge_token_from_stdin` instead.
            let rawToken = extractFlag(from: trimmed, flags: ["--csrf_token", "-csrf_token"])
            let csrfToken = (rawToken?.isEmpty == false) ? rawToken : nil
            let ideVersion = extractFlag(from: trimmed, flags: ["--override_ide_version", "-override_ide_version"])
            let usesStdinBridgeToken = trimmed.contains("--read_host_bridge_token_from_stdin")

            // Extract explicit ports (ignore 0, which requests a dynamic OS port)
            let httpsPort = extractPositivePort(
                from: trimmed,
                flags: ["--https_server_port", "-https_server_port"]
            )
            let httpPort = extractPositivePort(
                from: trimmed,
                flags: [
                    "--extension_server_port", "-extension_server_port",
                    "--http_server_port", "-http_server_port"
                ]
            )

            results.append(AntigravityProcessInfo(
                pid: pid,
                csrfToken: csrfToken,
                httpsPort: httpsPort,
                httpPort: httpPort,
                ideVersion: ideVersion,
                usesStdinBridgeToken: usesStdinBridgeToken
            ))
        }

        // Prioritize processes that expose a CLI CSRF token ahead of hardened stdin-only ones.
        return results.sorted { lhs, rhs in
            if lhs.hasCSRFToken != rhs.hasCSRFToken {
                return lhs.hasCSRFToken && !rhs.hasCSRFToken
            }
            return false
        }
    }

    /// Find listening TCP ports for a given PID.
    static func findListeningPorts(pid: Int) async -> [Int] {
        guard let output = await run("lsof -nP -iTCP -sTCP:LISTEN -a -p \(pid)") else { return [] }
        return parseListeningPorts(from: output)
    }

    /// Pure parser for `lsof -nP -iTCP -sTCP:LISTEN` output.
    static func parseListeningPorts(from output: String) -> [Int] {
        var ports = Set<Int>()
        for line in output.components(separatedBy: "\n") {
            guard line.contains("LISTEN") else { continue }
            if let colonRange = line.range(of: ":", options: .backwards),
               let portEnd = line[colonRange.upperBound...].split(separator: " ").first,
               let port = Int(portEnd), port > 0 {
                ports.insert(port)
            }
        }
        return ports.sorted()
    }

    // MARK: - Helpers

    static func extractFlag(from line: String, flags: [String]) -> String? {
        let tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
        for (index, token) in tokens.enumerated() {
            for flag in flags {
                if token == flag, index + 1 < tokens.count {
                    let value = tokens[index + 1].trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                    if !value.hasPrefix("-") { return value }
                } else if token.hasPrefix(flag + "=") {
                    let value = String(token.dropFirst(flag.count + 1))
                        .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                    if !value.isEmpty { return value }
                }
            }
        }
        return nil
    }

    private static func extractPositivePort(from line: String, flags: [String]) -> Int? {
        guard let raw = extractFlag(from: line, flags: flags),
              let port = Int(raw), port > 0 else {
            return nil
        }
        return port
    }
}

extension ProcessHelper {
    struct ExecutableOutput: Sendable {
        let status: Int32
        let stdout: Data
    }

    enum ExecutionError: Error {
        case timedOut, unreadableOutput, outputTooLarge
    }

    /// Drain bounded stdout off the main thread. Discard stderr, which may contain private CLI diagnostics.
    static func runExecutable(
        _ executable: URL, arguments: [String], environment: [String: String]? = nil,
        directory: URL? = nil, timeout: TimeInterval
    ) async throws -> ExecutableOutput {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(with: Result {
                        try runExecutable(executable, arguments: arguments, environment: environment,
                                          directory: directory, timeout: timeout, cancelled: cancelled)
                    })
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    private static func runExecutable(
        _ executable: URL, arguments: [String], environment: [String: String]?,
        directory: URL?, timeout: TimeInterval, cancelled: OSAllocatedUnfairLock<Bool>
    ) throws -> ExecutableOutput {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = directory
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let fd = pipe.fileHandleForReading.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) != -1 else { throw ExecutionError.unreadableOutput }
        if cancelled.withLock({ $0 }) { throw CancellationError() }
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(timeout)
        try process.run()
        defer {
            if process.isRunning {
                process.terminate()
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
            process.waitUntilExit()
        }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while true {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            guard clock.now < deadline else { throw ExecutionError.timedOut }

            let exited = !process.isRunning
            let count = read(fd, &buffer, buffer.count)
            if count > 0 {
                guard data.count + count <= 2 * 1_048_576 else { throw ExecutionError.outputTooLarge }
                data.append(contentsOf: buffer.prefix(count))
            } else if count < 0, errno != EAGAIN && errno != EINTR {
                throw ExecutionError.unreadableOutput
            } else if exited {
                return ExecutableOutput(status: process.terminationStatus, stdout: data)
            } else {
                // An exited or silent child cannot block cancellation or the deadline.
                Thread.sleep(forTimeInterval: 0.025)
            }
        }
    }
}
