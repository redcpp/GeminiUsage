import Foundation

/// Read-only, zero-network scanner for local Antigravity Desktop & agy CLI conversation transcripts.
/// Never creates, modifies, locks, or deletes files, and never inspects credential or OAuth files.
public actor LocalTranscriptScanner {
    private struct TranscriptRoot: Sendable {
        let path: String
        let source: TranscriptSourceKind

        var url: URL {
            URL(fileURLWithPath: path, isDirectory: true)
        }
    }

    private struct ParsedTurnEvent: Sendable {
        let timestamp: Date
        let family: ModelFamily
        let source: TranscriptSourceKind
        let inputTokens: Int
        let cacheReadTokens: Int
        let outputTokens: Int
    }

    private struct CachedFileRecord: Sendable {
        let fileSize: UInt64
        let modificationDate: Date
        let events: [ParsedTurnEvent]
    }

    private struct TranscriptLineDTO: Decodable {
        let source: String?
        let type: String?
        let created_at: String?
        let model: String?
        let input_tokens: Int?
        let cache_read_tokens: Int?
        let output_tokens: Int?
    }

    private var fileCache: [String: CachedFileRecord] = [:]
    private let jsonDecoder = JSONDecoder()

    private let isoFractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private let isoStandardFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    public init() {}

    private static var transcriptRoots: [TranscriptRoot] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            TranscriptRoot(
                path: home + "/.gemini/antigravity/brain",
                source: .desktopApp
            ),
            TranscriptRoot(
                path: home + "/.gemini/antigravity-cli/brain",
                source: .agyCLI
            )
        ]
    }

    /// Cheaply inspects modification dates of both `brain` roots and their immediate conversation
    /// `transcript.jsonl` files without reading file contents.
    public nonisolated static func latestTranscriptModificationDate() -> Date? {
        let fileManager = FileManager.default
        var newestDate: Date?

        for root in transcriptRoots {
            let rootURL = root.url
            guard let rootValues = try? rootURL.resourceValues(
                forKeys: [.isDirectoryKey, .contentModificationDateKey]
            ), rootValues.isDirectory == true else {
                continue
            }

            if let rootMtime = rootValues.contentModificationDate {
                if newestDate == nil || rootMtime > newestDate! {
                    newestDate = rootMtime
                }
            }

            guard let conversationDirs = try? fileManager.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for convURL in conversationDirs {
                guard (try? convURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
                    continue
                }
                let transcriptURL = convURL.appendingPathComponent(
                    ".system_generated/logs/transcript.jsonl",
                    isDirectory: false
                )
                guard let fileValues = try? transcriptURL.resourceValues(
                    forKeys: [.isRegularFileKey, .contentModificationDateKey]
                ), fileValues.isRegularFile == true,
                let modDate = fileValues.contentModificationDate else {
                    continue
                }

                if newestDate == nil || modDate > newestDate! {
                    newestDate = modDate
                }
            }
        }

        return newestDate
    }

    /// Scans local transcript files across Desktop App and agy CLI roots and aggregates
    /// 5-hour session, rolling 7-day weekly, model family, and 7-day daily chart metrics.
    public func scanAll(now: Date = Date()) -> LocalTelemetrySummary {
        let fileManager = FileManager.default
        let eightDaysCutoff = now.addingTimeInterval(-8 * 24 * 3600)

        var seenPaths = Set<String>()
        var allEvents: [ParsedTurnEvent] = []

        for root in Self.transcriptRoots {
            let rootURL = root.url
            guard let conversationDirs = try? fileManager.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for convURL in conversationDirs {
                guard (try? convURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
                    continue
                }

                let transcriptURL = convURL.appendingPathComponent(
                    ".system_generated/logs/transcript.jsonl",
                    isDirectory: false
                )
                let filePath = transcriptURL.path

                guard let values = try? transcriptURL.resourceValues(
                    forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
                ),
                values.isRegularFile == true,
                let modDate = values.contentModificationDate else {
                    continue
                }

                let fileSize = UInt64(max(0, values.fileSize ?? 0))

                if let cached = fileCache[filePath] {
                    seenPaths.insert(filePath)
                    if cached.fileSize == fileSize && cached.modificationDate == modDate {
                        allEvents.append(contentsOf: cached.events)
                    } else if let parsed = parseTranscriptFile(at: transcriptURL, source: root.source) {
                        fileCache[filePath] = CachedFileRecord(
                            fileSize: fileSize,
                            modificationDate: modDate,
                            events: parsed
                        )
                        allEvents.append(contentsOf: parsed)
                    } else {
                        allEvents.append(contentsOf: cached.events)
                    }
                } else {
                    guard modDate >= eightDaysCutoff else {
                        continue
                    }
                    seenPaths.insert(filePath)
                    if let parsed = parseTranscriptFile(at: transcriptURL, source: root.source) {
                        fileCache[filePath] = CachedFileRecord(
                            fileSize: fileSize,
                            modificationDate: modDate,
                            events: parsed
                        )
                        allEvents.append(contentsOf: parsed)
                    }
                }
            }
        }

        // Evict entries for transcript files that no longer exist on disk.
        if !fileCache.isEmpty {
            fileCache = fileCache.filter { seenPaths.contains($0.key) }
        }

        let calendar = Calendar.current
        let fiveHourCutoff = now.addingTimeInterval(-5 * 3600)
        let weeklyCutoff = now.addingTimeInterval(-7 * 24 * 3600)
        let sevenDayChartCutoff = calendar.startOfDay(for: now.addingTimeInterval(-6 * 24 * 3600))

        let dayKeyFormatter = DateFormatter()
        dayKeyFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayKeyFormatter.timeZone = calendar.timeZone
        dayKeyFormatter.dateFormat = "yyyy-MM-dd"

        let weekdayFormatter = DateFormatter()
        weekdayFormatter.locale = Locale(identifier: "en_US_POSIX")
        weekdayFormatter.timeZone = calendar.timeZone
        weekdayFormatter.dateFormat = "EEE"

        let todayStart = calendar.startOfDay(for: now)
        var dailyPoints: [DailyUsagePoint] = []
        dailyPoints.reserveCapacity(7)
        var dayIndexByKey: [String: Int] = [:]

        for offset in (-6...0) {
            let dayDate = calendar.date(byAdding: .day, value: offset, to: todayStart)
                ?? todayStart.addingTimeInterval(Double(offset) * 24 * 3600)
            let dayKey = dayKeyFormatter.string(from: dayDate)
            let shortWeekday = weekdayFormatter.string(from: dayDate)
            dayIndexByKey[dayKey] = dailyPoints.count
            dailyPoints.append(
                DailyUsagePoint(
                    dayKey: dayKey,
                    shortWeekday: shortWeekday,
                    date: dayDate,
                    turns: 0,
                    activeTokens: 0
                )
            )
        }

        var sessionTurns = 0
        var sessionActiveTokens = 0
        var weeklyTurns = 0
        var weeklyActiveTokens = 0
        var desktopWeeklyTurns = 0
        var cliWeeklyTurns = 0
        var modelStatsMap: [ModelFamily: ModelUsageStat] = [:]

        for event in allEvents {
            let activeTokens = event.inputTokens + event.outputTokens

            if event.timestamp >= fiveHourCutoff {
                sessionTurns += 1
                sessionActiveTokens += activeTokens
            }

            if event.timestamp >= weeklyCutoff {
                weeklyTurns += 1
                weeklyActiveTokens += activeTokens

                switch event.source {
                case .desktopApp:
                    desktopWeeklyTurns += 1
                case .agyCLI:
                    cliWeeklyTurns += 1
                }

                var stat = modelStatsMap[event.family] ?? ModelUsageStat(family: event.family)
                stat.turns += 1
                stat.inputTokens += event.inputTokens
                stat.cacheReadTokens += event.cacheReadTokens
                stat.outputTokens += event.outputTokens
                modelStatsMap[event.family] = stat
            }

            if event.timestamp >= sevenDayChartCutoff {
                let key = dayKeyFormatter.string(from: event.timestamp)
                if let index = dayIndexByKey[key] {
                    dailyPoints[index].turns += 1
                    dailyPoints[index].activeTokens += activeTokens
                }
            }
        }

        let familyOrder: [ModelFamily] = [.carbon, .neon, .hydrogen, .other]
        let modelStatsWeekly = familyOrder.compactMap { family -> ModelUsageStat? in
            guard let stat = modelStatsMap[family], stat.turns > 0 else { return nil }
            return stat
        }

        return LocalTelemetrySummary(
            scannedAt: now,
            sessionTurns: sessionTurns,
            sessionActiveTokens: sessionActiveTokens,
            weeklyTurns: weeklyTurns,
            weeklyActiveTokens: weeklyActiveTokens,
            desktopWeeklyTurns: desktopWeeklyTurns,
            cliWeeklyTurns: cliWeeklyTurns,
            modelStatsWeekly: modelStatsWeekly,
            lastSevenDays: dailyPoints
        )
    }

    private func parseTranscriptFile(at url: URL, source: TranscriptSourceKind) -> [ParsedTurnEvent]? {
        guard let data = try? Data(contentsOf: url) else {
            return nil
        }

        let text = String(decoding: data, as: UTF8.self)
        var events: [ParsedTurnEvent] = []

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: true) {
            guard rawLine.contains("PLANNER_RESPONSE") else {
                continue
            }
            guard let lineData = rawLine.data(using: .utf8),
                  let dto = try? jsonDecoder.decode(TranscriptLineDTO.self, from: lineData) else {
                continue
            }
            guard dto.source == "MODEL",
                  dto.type == "PLANNER_RESPONSE",
                  let createdAt = dto.created_at,
                  let timestamp = parseISO8601Date(createdAt) else {
                continue
            }

            let family = ModelFamily.classify(dto.model ?? "")
            events.append(
                ParsedTurnEvent(
                    timestamp: timestamp,
                    family: family,
                    source: source,
                    inputTokens: max(0, dto.input_tokens ?? 0),
                    cacheReadTokens: max(0, dto.cache_read_tokens ?? 0),
                    outputTokens: max(0, dto.output_tokens ?? 0)
                )
            )
        }

        return events
    }

    private func parseISO8601Date(_ value: String) -> Date? {
        if let date = isoFractionalFormatter.date(from: value) {
            return date
        }
        return isoStandardFormatter.date(from: value)
    }
}
