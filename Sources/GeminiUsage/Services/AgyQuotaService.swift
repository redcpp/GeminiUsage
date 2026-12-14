import Foundation

public enum AgyQuotaError: LocalizedError, Sendable {
    case binaryNotFound(checkedPaths: [String])
    case executionFailed(exitCode: Int32, stderr: String)
    case invalidJSON(String)
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .binaryNotFound(let checkedPaths):
            return "Could not locate the `agy` binary. Checked: \(checkedPaths.joined(separator: ", "))."
        case .executionFailed(let exitCode, let stderr):
            let trimmed = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "`agy usage --json` failed with exit code \(exitCode)."
            }
            return "`agy usage --json` failed (exit code \(exitCode)): \(trimmed)"
        case .invalidJSON(let detail):
            return "Invalid JSON payload from `agy usage --json`: \(detail)"
        case .timedOut:
            return "`agy usage --json` timed out after 15 seconds."
        }
    }
}

public actor AgyQuotaService {
    private static let commandTimeoutSeconds: TimeInterval = 15.0

    public init() {}

    public static func resolveAgyBinaryPath(customPath: String = "") -> String? {
        let paths = candidatePaths(customPath: customPath)
        return paths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    public func fetchQuotaSnapshot(customPath: String = "") async throws -> QuotaSnapshot {
        let checkedPaths = Self.candidatePaths(customPath: customPath)
        guard let binaryPath = Self.resolveAgyBinaryPath(customPath: customPath) else {
            throw AgyQuotaError.binaryNotFound(checkedPaths: checkedPaths)
        }

        let output = try await Self.runAgyUsageProcess(
            binaryPath: binaryPath,
            timeoutSeconds: Self.commandTimeoutSeconds
        )

        if output.exitCode != 0 {
            let stderrText = String(data: output.stderrData, encoding: .utf8) ?? ""
            throw AgyQuotaError.executionFailed(exitCode: output.exitCode, stderr: stderrText)
        }

        guard let stdoutText = String(data: output.stdoutData, encoding: .utf8) else {
            throw AgyQuotaError.invalidJSON("Command output is not valid UTF-8.")
        }

        guard let firstBrace = stdoutText.firstIndex(of: "{"),
              let lastBrace = stdoutText.lastIndex(of: "}"),
              firstBrace <= lastBrace else {
            throw AgyQuotaError.invalidJSON("No JSON object found in command output.")
        }

        let jsonPayload = String(stdoutText[firstBrace...lastBrace])
        let jsonData = Data(jsonPayload.utf8)

        let envelope: AgyUsageEnvelope
        do {
            envelope = try JSONDecoder().decode(AgyUsageEnvelope.self, from: jsonData)
        } catch {
            throw AgyQuotaError.invalidJSON(error.localizedDescription)
        }

        guard envelope.status == "SUCCESS" else {
            throw AgyQuotaError.invalidJSON("Unexpected status '\(envelope.status)'.")
        }

        let groups = envelope.command?.data?.groups ?? []
        guard !groups.isEmpty else {
            throw AgyQuotaError.invalidJSON("Missing or empty quota groups.")
        }

        let snapshot = QuotaSnapshot(
            fetchedAt: Date(),
            groups: groups,
            sourceBinaryPath: binaryPath
        )
        saveCachedSnapshot(snapshot)
        return snapshot
    }

    public func loadCachedSnapshot() -> QuotaSnapshot? {
        let url = Self.cacheFileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(QuotaSnapshot.self, from: data)
        } catch {
            return nil
        }
    }

    public func saveCachedSnapshot(_ snapshot: QuotaSnapshot) {
        let url = Self.cacheFileURL
        let directoryURL = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            try data.write(to: url, options: [.atomic])
        } catch {
            // Cache persistence is best-effort; ignore disk write errors.
        }
    }

    // MARK: - Helpers

    private static func candidatePaths(customPath: String) -> [String] {
        var candidates: [String] = []
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        let trimmed = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let expanded = NSString(string: trimmed).expandingTildeInPath
            candidates.append(expanded)
        }

        if let envPath = ProcessInfo.processInfo.environment["PATH"], !envPath.isEmpty {
            for dir in envPath.split(separator: ":") {
                let candidate = String(dir) + "/agy"
                if !candidates.contains(candidate) {
                    candidates.append(candidate)
                }
            }
        }

        let standardPaths = [
            home + "/.local/bin/agy",
            home + "/bin/agy",
            home + "/.antigravity/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "/Applications/Antigravity.app/Contents/Resources/app/bin/agy"
        ]

        for path in standardPaths where !candidates.contains(path) {
            candidates.append(path)
        }

        return candidates
    }

    private static var cacheFileURL: URL {
        let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupportURL
            .appendingPathComponent("GeminiUsage", isDirectory: true)
            .appendingPathComponent("latest_quota_snapshot.json", isDirectory: false)
    }

    private static func runAgyUsageProcess(
        binaryPath: String,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let box = ProcessExecutionBox()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: binaryPath)
                    process.arguments = ["usage", "--json"]
                    process.standardInput = FileHandle.nullDevice

                    let stdoutPipe = Pipe()
                    let stderrPipe = Pipe()
                    process.standardOutput = stdoutPipe
                    process.standardError = stderrPipe

                    let timeoutWorkItem = DispatchWorkItem {
                        box.terminateIfRunning(with: AgyQuotaError.timedOut)
                    }

                    guard box.launchAndAttach(
                        process: process,
                        timeoutWorkItem: timeoutWorkItem,
                        continuation: continuation
                    ) else {
                        return
                    }

                    DispatchQueue.global(qos: .userInitiated).asyncAfter(
                        deadline: .now() + timeoutSeconds,
                        execute: timeoutWorkItem
                    )

                    let ioGroup = DispatchGroup()
                    let dataBox = PipeDataBox()

                    ioGroup.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                        dataBox.setStdout(data)
                        ioGroup.leave()
                    }

                    ioGroup.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                        dataBox.setStderr(data)
                        ioGroup.leave()
                    }

                    ioGroup.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        process.waitUntilExit()
                        ioGroup.leave()
                    }

                    ioGroup.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                        let (stdoutData, stderrData) = dataBox.snapshot()
                        box.complete(with: .success(ProcessOutput(
                            stdoutData: stdoutData,
                            stderrData: stderrData,
                            exitCode: process.terminationStatus
                        )))
                    }
                }
            }
        } onCancel: {
            box.terminateIfRunning(with: CancellationError())
        }
    }
}

// MARK: - Concurrency Helpers

private struct ProcessOutput: Sendable {
    let stdoutData: Data
    let stderrData: Data
    let exitCode: Int32
}

private final class PipeDataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stdout = Data()
    private var stderr = Data()

    func setStdout(_ data: Data) {
        lock.lock()
        stdout = data
        lock.unlock()
    }

    func setStderr(_ data: Data) {
        lock.lock()
        stderr = data
        lock.unlock()
    }

    func snapshot() -> (Data, Data) {
        lock.lock()
        let result = (stdout, stderr)
        lock.unlock()
        return result
    }
}

private final class ProcessExecutionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var isCompleted = false
    private var pendingError: Error?
    private var process: Process?
    private var timeoutWorkItem: DispatchWorkItem?
    private var continuation: CheckedContinuation<ProcessOutput, Error>?

    func launchAndAttach(
        process: Process,
        timeoutWorkItem: DispatchWorkItem,
        continuation: CheckedContinuation<ProcessOutput, Error>
    ) -> Bool {
        lock.lock()
        if isCompleted {
            let error = pendingError ?? CancellationError()
            lock.unlock()
            continuation.resume(throwing: error)
            return false
        }

        if Task.isCancelled {
            isCompleted = true
            lock.unlock()
            continuation.resume(throwing: CancellationError())
            return false
        }

        do {
            try process.run()
        } catch {
            isCompleted = true
            lock.unlock()
            continuation.resume(throwing: AgyQuotaError.executionFailed(
                exitCode: -1,
                stderr: error.localizedDescription
            ))
            return false
        }

        self.process = process
        self.timeoutWorkItem = timeoutWorkItem
        self.continuation = continuation
        lock.unlock()
        return true
    }

    func complete(with result: Result<ProcessOutput, Error>) {
        lock.lock()
        guard !isCompleted else {
            lock.unlock()
            return
        }
        isCompleted = true
        let cont = continuation
        let workItem = timeoutWorkItem
        continuation = nil
        timeoutWorkItem = nil
        process = nil
        lock.unlock()

        workItem?.cancel()
        switch result {
        case .success(let output):
            cont?.resume(returning: output)
        case .failure(let error):
            cont?.resume(throwing: error)
        }
    }

    func terminateIfRunning(with error: Error) {
        lock.lock()
        guard !isCompleted else {
            lock.unlock()
            return
        }
        isCompleted = true
        pendingError = error
        let proc = process
        let cont = continuation
        let workItem = timeoutWorkItem
        process = nil
        continuation = nil
        timeoutWorkItem = nil
        lock.unlock()

        workItem?.cancel()
        if let proc, proc.isRunning {
            proc.terminate()
        }
        cont?.resume(throwing: error)
    }
}
