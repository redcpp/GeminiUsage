import AppKit
import Combine
import Foundation

@MainActor
public final class UsageStore: ObservableObject {
    private static let preferencesDefaultsKey = "io.github.gemini-usage.app.preferences.v1"

    @Published public var preferences: AppPreferences {
        didSet {
            savePreferences()
            onVisualStateChanged?()
        }
    }

    @Published public private(set) var snapshot: QuotaSnapshot? {
        didSet {
            onVisualStateChanged?()
        }
    }

    @Published public private(set) var telemetry: LocalTelemetrySummary = .empty
    @Published public private(set) var isRefreshing: Bool = false
    @Published public private(set) var lastError: String? = nil
    @Published public private(set) var now: Date = Date()

    public let keepAwake = KeepAwakeManager()
    public var onVisualStateChanged: (() -> Void)?

    private let quotaService = AgyQuotaService()
    private let transcriptScanner = LocalTranscriptScanner()

    private var heartbeatTimer: Timer?
    private var lastQuotaFetchDate: Date?
    private var lastObservedTranscriptMtime: Date?
    private var pendingActivityQuotaTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    public init() {
        if let data = UserDefaults.standard.data(forKey: Self.preferencesDefaultsKey),
           let decoded = try? JSONDecoder().decode(AppPreferences.self, from: data) {
            self.preferences = decoded
        } else {
            self.preferences = AppPreferences()
        }

        keepAwake.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    public func start() {
        Task {
            if let cached = await quotaService.loadCachedSnapshot() {
                self.snapshot = cached
            }
            await refreshAll(forceQuota: true)
        }

        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.handleHeartbeat()
            }
        }
    }

    public func stop() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        pendingActivityQuotaTask?.cancel()
        keepAwake.setKeepAwake(false)
    }

    public var resolvedAgyPath: String {
        guard let fullPath = AgyQuotaService.resolveAgyBinaryPath(customPath: preferences.customAgyPath) else {
            return "~/.local/bin/agy (not found)"
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if fullPath.hasPrefix(home) {
            return "~" + fullPath.dropFirst(home.count)
        }
        return fullPath
    }

    public var primaryMenuBarBucket: QuotaBucket? {
        guard let snapshot else { return nil }
        let weekly = snapshot.geminiWeeklyBucket
        let fiveHour = snapshot.geminiFiveHourBucket

        switch preferences.menuBarMetric {
        case .weekly:
            return weekly ?? fiveHour
        case .fiveHour:
            return fiveHour ?? weekly
        case .autoHighest:
            if let w = weekly, let f = fiveHour {
                return f.usedFraction >= w.usedFraction ? f : w
            }
            return weekly ?? fiveHour
        case .dual:
            return fiveHour ?? weekly
        }
    }

    public var secondaryMenuBarBucket: QuotaBucket? {
        guard let snapshot else { return nil }
        let weekly = snapshot.geminiWeeklyBucket
        let fiveHour = snapshot.geminiFiveHourBucket

        switch preferences.menuBarMetric {
        case .dual:
            return weekly ?? fiveHour
        case .weekly:
            return fiveHour
        case .fiveHour:
            return weekly
        case .autoHighest:
            if primaryMenuBarBucket?.id == fiveHour?.id {
                return weekly
            }
            return fiveHour
        }
    }

    public var statusSubtitle: String {
        if let lastError, snapshot == nil {
            return lastError
        }
        if isRefreshing {
            return "Syncing local usage…"
        }
        if keepAwake.isKeepingAwake {
            return "All Systems Operational · Awake"
        }
        return "All Systems Operational"
    }

    public var isStatusHealthy: Bool {
        lastError == nil || snapshot != nil
    }

    public func refreshAll(forceQuota: Bool = true) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        now = Date()

        async let scannedTelemetry = transcriptScanner.scanAll(now: now)

        if forceQuota {
            do {
                let freshSnapshot = try await quotaService.fetchQuotaSnapshot(
                    customPath: preferences.customAgyPath
                )
                self.snapshot = freshSnapshot
                self.lastQuotaFetchDate = Date()
                self.lastError = nil
            } catch {
                self.lastError = error.localizedDescription
            }
        }

        self.telemetry = await scannedTelemetry
        self.lastObservedTranscriptMtime = LocalTranscriptScanner.latestTranscriptModificationDate()
        self.now = Date()
        self.isRefreshing = false
        self.onVisualStateChanged?()
    }

    private func handleHeartbeat() async {
        let currentNow = Date()
        self.now = currentNow
        onVisualStateChanged?()

        // 1. Detect local transcript writes (Desktop App or agy CLI)
        if let newestMtime = LocalTranscriptScanner.latestTranscriptModificationDate() {
            let changed: Bool
            if let prev = lastObservedTranscriptMtime {
                changed = newestMtime > prev
            } else {
                changed = true
            }

            if changed {
                lastObservedTranscriptMtime = newestMtime
                self.telemetry = await transcriptScanner.scanAll(now: currentNow)

                // Debounce official `agy usage --json` call after active turns settle (min 90s gap)
                let secondsSinceQuota = lastQuotaFetchDate.map { currentNow.timeIntervalSince($0) } ?? .infinity
                if secondsSinceQuota >= 90 {
                    scheduleDebouncedQuotaRefresh()
                }
            }
        }

        // 2. Refresh immediately if an active reset timestamp just elapsed
        if let snapshot {
            let expiredReset = snapshot.groups
                .flatMap(\.buckets)
                .compactMap(\.resetDate)
                .contains { $0 <= currentNow && currentNow.timeIntervalSince($0) < 120 }
            if expiredReset {
                await refreshAll(forceQuota: true)
                return
            }
        }

        // 3. Scheduled polite background interval
        let intervalSeconds = Double(max(1, preferences.refreshIntervalMinutes)) * 60.0
        let elapsedSinceQuota = lastQuotaFetchDate.map { currentNow.timeIntervalSince($0) } ?? .infinity
        if elapsedSinceQuota >= intervalSeconds {
            await refreshAll(forceQuota: true)
        }
    }

    private func scheduleDebouncedQuotaRefresh() {
        pendingActivityQuotaTask?.cancel()
        pendingActivityQuotaTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.refreshAll(forceQuota: true)
        }
    }

    private func savePreferences() {
        if let encoded = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(encoded, forKey: Self.preferencesDefaultsKey)
        }
    }

    /// Populates 100% synthetic demo data for generating public documentation screenshots without personal telemetry.
    public func applySyntheticDemoState(referenceDate: Date = Date()) {
        self.now = referenceDate
        let iso = ISO8601DateFormatter()
        let weeklyReset = iso.string(from: referenceDate.addingTimeInterval(4.4 * 24 * 3600))
        let sessionReset = iso.string(from: referenceDate.addingTimeInterval(2.35 * 3600))

        let geminiGroup = AgyQuotaGroup(
            name: "Gemini Models",
            description: "Gemini 4 Carbon, Gemini 4 Neon, Gemini 4 Hydrogen",
            buckets: [
                QuotaBucket(
                    id: "gemini-weekly",
                    name: "Weekly Limit Remaining",
                    window: "weekly",
                    remainingFraction: 0.62,
                    resetTime: weeklyReset
                ),
                QuotaBucket(
                    id: "gemini-5h",
                    name: "Five Hour Limit Remaining",
                    window: "5h",
                    remainingFraction: 0.76,
                    resetTime: sessionReset
                )
            ]
        )

        self.snapshot = QuotaSnapshot(
            fetchedAt: referenceDate,
            groups: [geminiGroup],
            sourceBinaryPath: "~/.local/bin/agy"
        )

        let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let sampleTokens = [1_400_000, 2_100_000, 1_850_000, 2_900_000, 2_400_000, 1_150_000, 2_600_000]
        let sampleTurns = [42, 64, 55, 88, 74, 35, 82]
        let daily: [DailyUsagePoint] = (0..<7).map { idx in
            let dayDate = referenceDate.addingTimeInterval(Double(idx - 6) * 86_400)
            return DailyUsagePoint(
                dayKey: "day-\(idx)",
                shortWeekday: weekdays[idx],
                date: dayDate,
                turns: sampleTurns[idx],
                activeTokens: sampleTokens[idx]
            )
        }

        self.telemetry = LocalTelemetrySummary(
            scannedAt: referenceDate,
            sessionTurns: 48,
            sessionActiveTokens: 1_850_000,
            weeklyTurns: 440,
            weeklyActiveTokens: 14_400_000,
            desktopWeeklyTurns: 185,
            cliWeeklyTurns: 255,
            modelStatsWeekly: [
                ModelUsageStat(family: .carbon, turns: 124, inputTokens: 4_100_000, cacheReadTokens: 0, outputTokens: 800_000),
                ModelUsageStat(family: .neon, turns: 268, inputTokens: 7_200_000, cacheReadTokens: 0, outputTokens: 1_200_000),
                ModelUsageStat(family: .hydrogen, turns: 48, inputTokens: 950_000, cacheReadTokens: 0, outputTokens: 150_000)
            ],
            lastSevenDays: daily
        )
        self.lastError = nil
        self.isRefreshing = false
    }
}
