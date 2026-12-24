import Foundation

// MARK: - Official `agy usage --json` Wire Schema

public struct AgyUsageEnvelope: Codable, Sendable {
    public let status: String
    public let response: String?
    public let command: AgyCommandPayload?
}

public struct AgyCommandPayload: Codable, Sendable {
    public let name: String
    public let data: AgyUsageData?
}

public struct AgyUsageData: Codable, Sendable {
    public let description: String?
    public let groups: [AgyQuotaGroup]
}

public struct AgyQuotaGroup: Codable, Sendable, Equatable, Identifiable {
    public var id: String { name }
    public let name: String
    public let description: String?
    public let buckets: [QuotaBucket]

    public init(name: String, description: String?, buckets: [QuotaBucket]) {
        self.name = name
        self.description = description
        self.buckets = buckets
    }
}

public struct QuotaBucket: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String?
    public let window: String // "weekly" or "5h"
    public let remainingFraction: Double
    public let resetTime: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case window
        case remainingFraction = "remaining_fraction"
        case resetTime = "reset_time"
    }

    public init(
        id: String,
        name: String,
        description: String? = nil,
        window: String,
        remainingFraction: Double,
        resetTime: String? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.window = window
        self.remainingFraction = remainingFraction
        self.resetTime = resetTime
    }

    public var clampedRemainingFraction: Double {
        min(1.0, max(0.0, remainingFraction))
    }

    public var usedFraction: Double {
        min(1.0, max(0.0, 1.0 - clampedRemainingFraction))
    }

    public var usedPercentInt: Int {
        Int((usedFraction * 100.0).rounded())
    }

    public var remainingPercentInt: Int {
        Int((clampedRemainingFraction * 100.0).rounded())
    }

    public var isWeekly: Bool {
        window.lowercased().contains("week")
    }

    public var isFiveHour: Bool {
        window.lowercased() == "5h" || window.lowercased().contains("hour")
    }

    public var windowBadgeTitle: String {
        if isWeekly { return "Weekly" }
        if isFiveHour { return "5h" }
        return window
    }

    public var menuBarShortLabel: String {
        if isWeekly { return "Week" }
        if isFiveHour { return "5h" }
        return window
    }

    public var windowDurationSeconds: TimeInterval {
        if isWeekly { return 7.0 * 24.0 * 3600.0 }
        return 5.0 * 3600.0
    }

    public var resetDate: Date? {
        guard let resetTime, !resetTime.isEmpty else { return nil }
        let isoFractional = ISO8601DateFormatter()
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFractional.date(from: resetTime) {
            return d
        }
        let isoStandard = ISO8601DateFormatter()
        isoStandard.formatOptions = [.withInternetDateTime]
        return isoStandard.date(from: resetTime)
    }

    /// Elapsed time fraction (0.0 ... 1.0) inside the current rolling window for the pacing tick mark.
    public func elapsedWindowFraction(relativeTo now: Date = Date()) -> Double? {
        guard let reset = resetDate else { return nil }
        let remainingTime = reset.timeIntervalSince(now)
        guard remainingTime > 0 else { return nil }
        let duration = windowDurationSeconds
        let elapsed = duration - remainingTime
        guard elapsed >= 0 else { return 0.0 }
        return min(1.0, max(0.0, elapsed / duration))
    }

    public func severity(relativeTo now: Date = Date()) -> UsageSeverity {
        let used = usedFraction
        if used >= 0.85 {
            return .critical
        }
        if used >= 0.60 {
            return .warning
        }
        if let elapsed = elapsedWindowFraction(relativeTo: now),
           used >= 0.35,
           (used - elapsed) >= 0.22 {
            return .warning
        }
        return .healthy
    }

    /// Formats reset date like "Resets Tomorrow 9:59a.m.", "Resets Today 11:20p.m.", or "Resets Sat 10:35p.m."
    public func formattedResetText(relativeTo now: Date = Date()) -> String {
        guard let reset = resetDate else {
            return usedFraction <= 0.001 ? "Full quota available" : "Rolling window active"
        }
        let remaining = reset.timeIntervalSince(now)
        if remaining <= 0 {
            return "Refreshing now…"
        }

        let calendar = Calendar.current
        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.dateFormat = "h:mma"
        let rawTime = timeFormatter.string(from: reset).lowercased()
        let formattedTime = rawTime
            .replacingOccurrences(of: "am", with: "a.m.")
            .replacingOccurrences(of: "pm", with: "p.m.")

        if isFiveHour && remaining < 5 * 3600 {
            let hours = Int(remaining) / 3600
            let mins = (Int(remaining) % 3600) / 60
            let countdown = hours > 0 ? "\(hours)h \(mins)m" : "\(max(1, mins))m"
            if calendar.isDateInToday(reset) {
                return "Resets in \(countdown) (\(formattedTime))"
            } else if calendar.isDateInTomorrow(reset) {
                return "Resets in \(countdown) (Tomorrow \(formattedTime))"
            }
        }

        if calendar.isDateInToday(reset) {
            return "Resets Today \(formattedTime)"
        } else if calendar.isDateInTomorrow(reset) {
            return "Resets Tomorrow \(formattedTime)"
        } else {
            let dayFormatter = DateFormatter()
            dayFormatter.locale = Locale(identifier: "en_US_POSIX")
            dayFormatter.dateFormat = "EEE"
            let dayName = dayFormatter.string(from: reset)
            return "Resets \(dayName) \(formattedTime)"
        }
    }
}

public enum UsageSeverity: String, Codable, Sendable, Equatable {
    case healthy
    case warning
    case critical
}

// MARK: - Quota Snapshot (Cached & Live)

public struct QuotaSnapshot: Codable, Sendable, Equatable {
    public let fetchedAt: Date
    public let groups: [AgyQuotaGroup]
    public let sourceBinaryPath: String

    public init(fetchedAt: Date, groups: [AgyQuotaGroup], sourceBinaryPath: String) {
        self.fetchedAt = fetchedAt
        self.groups = groups
        self.sourceBinaryPath = sourceBinaryPath
    }

    public var geminiGroup: AgyQuotaGroup? {
        groups.first { $0.name.localizedCaseInsensitiveContains("Gemini") } ?? groups.first
    }

    public var thirdPartyGroup: AgyQuotaGroup? {
        groups.first {
            $0.name.localizedCaseInsensitiveContains("Claude") ||
            $0.name.localizedCaseInsensitiveContains("GPT")
        }
    }

    public var geminiFiveHourBucket: QuotaBucket? {
        geminiGroup?.buckets.first { $0.isFiveHour }
    }

    public var geminiWeeklyBucket: QuotaBucket? {
        geminiGroup?.buckets.first { $0.isWeekly }
    }

    public var thirdPartyFiveHourBucket: QuotaBucket? {
        thirdPartyGroup?.buckets.first { $0.isFiveHour }
    }

    public var thirdPartyWeeklyBucket: QuotaBucket? {
        thirdPartyGroup?.buckets.first { $0.isWeekly }
    }
}

// MARK: - Local Read-Only Transcript Telemetry (Desktop App + agy CLI)

public enum TranscriptSourceKind: String, Codable, Sendable, CaseIterable {
    case desktopApp = "Desktop App"
    case agyCLI = "agy CLI"
}

public enum ModelFamily: String, Codable, Sendable, CaseIterable, Identifiable {
    case carbon = "Carbon"
    case neon = "Neon"
    case hydrogen = "Hydrogen"
    case other = "Other"

    public var id: String { rawValue }

    public static func classify(_ rawModel: String) -> ModelFamily {
        let lower = rawModel.lowercased()
        if lower.contains("carbon") || lower.contains("pro") || lower.contains("argon") {
            return .carbon
        }
        if lower.contains("neon") || lower.contains("flash") {
            return .neon
        }
        if lower.contains("hydrogen") || lower.contains("lite") {
            return .hydrogen
        }
        return .other
    }
}

public struct ModelUsageStat: Codable, Sendable, Equatable, Identifiable {
    public var id: String { family.rawValue }
    public let family: ModelFamily
    public var turns: Int
    public var inputTokens: Int
    public var cacheReadTokens: Int
    public var outputTokens: Int

    public var totalTokens: Int {
        inputTokens + cacheReadTokens + outputTokens
    }

    public var activeTokens: Int {
        inputTokens + outputTokens
    }

    public init(
        family: ModelFamily,
        turns: Int = 0,
        inputTokens: Int = 0,
        cacheReadTokens: Int = 0,
        outputTokens: Int = 0
    ) {
        self.family = family
        self.turns = turns
        self.inputTokens = inputTokens
        self.cacheReadTokens = cacheReadTokens
        self.outputTokens = outputTokens
    }
}

public struct DailyUsagePoint: Codable, Sendable, Equatable, Identifiable {
    public var id: String { dayKey }
    public let dayKey: String       // "2026-12-13"
    public let shortWeekday: String // "Sun", "Mon", etc.
    public let date: Date
    public var turns: Int
    public var activeTokens: Int

    public init(dayKey: String, shortWeekday: String, date: Date, turns: Int, activeTokens: Int) {
        self.dayKey = dayKey
        self.shortWeekday = shortWeekday
        self.date = date
        self.turns = turns
        self.activeTokens = activeTokens
    }
}

public struct LocalTelemetrySummary: Codable, Sendable, Equatable {
    public let scannedAt: Date
    public let sessionTurns: Int
    public let sessionActiveTokens: Int
    public let weeklyTurns: Int
    public let weeklyActiveTokens: Int
    public let desktopWeeklyTurns: Int
    public let cliWeeklyTurns: Int
    public let modelStatsWeekly: [ModelUsageStat]
    public let lastSevenDays: [DailyUsagePoint]

    public init(
        scannedAt: Date = Date(),
        sessionTurns: Int = 0,
        sessionActiveTokens: Int = 0,
        weeklyTurns: Int = 0,
        weeklyActiveTokens: Int = 0,
        desktopWeeklyTurns: Int = 0,
        cliWeeklyTurns: Int = 0,
        modelStatsWeekly: [ModelUsageStat] = [],
        lastSevenDays: [DailyUsagePoint] = []
    ) {
        self.scannedAt = scannedAt
        self.sessionTurns = sessionTurns
        self.sessionActiveTokens = sessionActiveTokens
        self.weeklyTurns = weeklyTurns
        self.weeklyActiveTokens = weeklyActiveTokens
        self.desktopWeeklyTurns = desktopWeeklyTurns
        self.cliWeeklyTurns = cliWeeklyTurns
        self.modelStatsWeekly = modelStatsWeekly
        self.lastSevenDays = lastSevenDays
    }

    public static let empty = LocalTelemetrySummary()
}

// MARK: - User Preferences & Menu Bar Styles

public enum MenuBarMetricChoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case weekly = "weekly"
    case fiveHour = "fiveHour"
    case autoHighest = "autoHighest"
    case dual = "dual"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .weekly: return "Weekly (Week)"
        case .fiveHour: return "Session (5h)"
        case .autoHighest: return "Auto (Highest %)"
        case .dual: return "Dual (5h + Week)"
        }
    }
}

public enum MenuBarVisualStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case batteryWithLabel = "batteryWithLabel"
    case batteryWithPercent = "batteryWithPercent"
    case ringWithPercent = "ringWithPercent"
    case compactPercent = "compactPercent"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .batteryWithLabel: return "Battery + Label (Claude Style)"
        case .batteryWithPercent: return "Battery + Percentage"
        case .ringWithPercent: return "Ring Gauge + Percentage"
        case .compactPercent: return "Compact Text Only"
        }
    }
}

public enum PercentageDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case used = "used"
    case remaining = "remaining"

    public var id: String { rawValue }

    public var suffixLabel: String {
        switch self {
        case .used: return "Used"
        case .remaining: return "Left"
        }
    }
}

public enum ProfileScopeFilter: String, Codable, CaseIterable, Identifiable, Sendable {
    case allSources = "All Sources (App + agy CLI)"
    case geminiOnly = "Gemini Models Only"

    public var id: String { rawValue }
}

public enum MenuBarLabelPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case agyLower = "agy"
    case agyUpper = "AGY"
    case capitalA = "A"
    case lowerA = "a"
    case gem = "Gem"
    case windowName = "window"

    public var id: String { rawValue }

    public var menuTitle: String {
        switch self {
        case .agyLower: return "agy (Antigravity)"
        case .agyUpper: return "AGY (Antigravity Upper)"
        case .capitalA: return "A (Antigravity)"
        case .lowerA: return "a (Minimal)"
        case .gem: return "Gem (Gemini)"
        case .windowName: return "Week / 5h (Window)"
        }
    }

    public func resolvedText(for bucket: QuotaBucket?) -> String {
        switch self {
        case .agyLower: return "agy"
        case .agyUpper: return "AGY"
        case .capitalA: return "A"
        case .lowerA: return "a"
        case .gem: return "Gem"
        case .windowName: return bucket?.menuBarShortLabel ?? "Week"
        }
    }
}

public struct AppPreferences: Codable, Equatable, Sendable {
    public var menuBarMetric: MenuBarMetricChoice
    public var menuBarStyle: MenuBarVisualStyle
    public var menuBarLabel: MenuBarLabelPreset
    public var percentageMode: PercentageDisplayMode
    public var showThirdPartyPool: Bool
    public var showLocalTelemetry: Bool
    public var refreshIntervalMinutes: Int
    public var customAgyPath: String
    public var scopeFilter: ProfileScopeFilter

    public init(
        menuBarMetric: MenuBarMetricChoice = .weekly,
        menuBarStyle: MenuBarVisualStyle = .batteryWithLabel,
        menuBarLabel: MenuBarLabelPreset = .agyLower,
        percentageMode: PercentageDisplayMode = .used,
        showThirdPartyPool: Bool = false,
        showLocalTelemetry: Bool = true,
        refreshIntervalMinutes: Int = 5,
        customAgyPath: String = "",
        scopeFilter: ProfileScopeFilter = .allSources
    ) {
        self.menuBarMetric = menuBarMetric
        self.menuBarStyle = menuBarStyle
        self.menuBarLabel = menuBarLabel
        self.percentageMode = percentageMode
        self.showThirdPartyPool = showThirdPartyPool
        self.showLocalTelemetry = showLocalTelemetry
        self.refreshIntervalMinutes = refreshIntervalMinutes
        self.customAgyPath = customAgyPath
        self.scopeFilter = scopeFilter
    }

    enum CodingKeys: String, CodingKey {
        case menuBarMetric
        case menuBarStyle
        case menuBarLabel
        case percentageMode
        case showThirdPartyPool
        case showLocalTelemetry
        case refreshIntervalMinutes
        case customAgyPath
        case scopeFilter
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.menuBarMetric = try container.decodeIfPresent(MenuBarMetricChoice.self, forKey: .menuBarMetric) ?? .weekly
        self.menuBarStyle = try container.decodeIfPresent(MenuBarVisualStyle.self, forKey: .menuBarStyle) ?? .batteryWithLabel
        self.menuBarLabel = try container.decodeIfPresent(MenuBarLabelPreset.self, forKey: .menuBarLabel) ?? .agyLower
        self.percentageMode = try container.decodeIfPresent(PercentageDisplayMode.self, forKey: .percentageMode) ?? .used
        self.showThirdPartyPool = try container.decodeIfPresent(Bool.self, forKey: .showThirdPartyPool) ?? false
        self.showLocalTelemetry = try container.decodeIfPresent(Bool.self, forKey: .showLocalTelemetry) ?? true
        self.refreshIntervalMinutes = try container.decodeIfPresent(Int.self, forKey: .refreshIntervalMinutes) ?? 5
        self.customAgyPath = try container.decodeIfPresent(String.self, forKey: .customAgyPath) ?? ""
        self.scopeFilter = try container.decodeIfPresent(ProfileScopeFilter.self, forKey: .scopeFilter) ?? .allSources
    }
}

// MARK: - Compact Token Formatting Helper

public enum TokenFormatters {
    public static func compact(_ count: Int) -> String {
        if count >= 10_000_000 {
            return String(format: "%.0fM", Double(count) / 1_000_000.0)
        } else if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000.0)
        } else if count >= 10_000 {
            return String(format: "%.0fK", Double(count) / 1_000.0)
        } else if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000.0)
        }
        return "\(count)"
    }
}
