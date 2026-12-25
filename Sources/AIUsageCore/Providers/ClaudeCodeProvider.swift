import Foundation

public struct ClaudeCodeProvider: UsageProvider {
    public let id = "claude_code"
    public let name = "Claude Code"
    public let category: ProviderCategory = .localCLI

    private let projectsPath: String
    private let calendar: Calendar

    public init(projectsPath: String = "~/.claude/projects", calendar: Calendar = .current) {
        self.projectsPath = projectsPath
        self.calendar = calendar
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        let resolvedPaths = candidateDirectories()
        let fm = FileManager.default
        let existingDirs = resolvedPaths.filter { dir in
            var isDir: ObjCBool = false
            return fm.fileExists(atPath: dir, isDirectory: &isDir) && isDir.boolValue
        }

        guard !existingDirs.isEmpty else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "terminal.fill",
                accentHex: "#D97757",
                status: .noData("未检测到 Claude Code 本地日志目录 (\(projectsPath))"),
                updatedAt: now,
                subtitle: "本地 CLI 日志"
            )
        }

        let cutoffDate = calendar.date(byAdding: .day, value: -31, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(-31 * 86400)
        let files = collectRecentJSONLFiles(in: existingDirs, modifiedAfter: cutoffDate)

        guard !files.isEmpty else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "terminal.fill",
                accentHex: "#D97757",
                status: .noData("近 30 天暂无 Claude Code 使用记录"),
                updatedAt: now,
                todayCostUSD: 0,
                monthCostUSD: 0,
                todayTokens: TokenBreakdown(),
                monthTokens: TokenBreakdown(),
                dailyHistory: Self.emptySevenDayHistory(now: now, calendar: calendar),
                subtitle: "本地 CLI 日志"
            )
        }

        return parseFiles(files, now: now)
    }

    // Internal/public helper for unit testing with synthetic JSONL files
    public func parseFiles(_ files: [URL], now: Date = Date()) -> ProviderUsageSnapshot {
        let startOfToday = calendar.startOfDay(for: now)
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -29, to: startOfToday) ?? startOfToday

        struct ParsedRecord {
            let timestamp: Date
            let model: String
            let tokens: TokenBreakdown
            let explicitCostUSD: Double?
        }

        // Deduplicate streamed chunks by message/request ID
        var deduplicated: [String: ParsedRecord] = [:]
        var anonymousRecords: [ParsedRecord] = []

        for fileURL in files {
            guard let data = try? Data(contentsOf: fileURL),
                  let content = String(data: data, encoding: .utf8) else {
                continue
            }

            let fileModDate = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? now

            for rawLine in content.split(whereSeparator: \.isNewline) {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                guard line.first == "{", line.contains("usage") else { continue }
                guard let lineData = line.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                    continue
                }

                let message = json["message"] as? [String: Any]
                let usage = (message?["usage"] as? [String: Any]) ?? (json["usage"] as? [String: Any])
                guard let usage else { continue }

                let input = Self.intValue(usage["input_tokens"])
                let output = Self.intValue(usage["output_tokens"])
                let cacheCreation = Self.intValue(usage["cache_creation_input_tokens"])
                let cacheRead = Self.intValue(usage["cache_read_input_tokens"])

                let tokens = TokenBreakdown(
                    inputTokens: input,
                    outputTokens: output,
                    cacheCreationTokens: cacheCreation,
                    cacheReadTokens: cacheRead
                )
                guard tokens.totalTokens > 0 else { continue }

                let timestamp: Date
                if let tsString = json["timestamp"] as? String, let parsed = DateParsing.parseISO8601(tsString) {
                    timestamp = parsed
                } else {
                    timestamp = fileModDate
                }
                guard timestamp >= thirtyDaysAgo else { continue }

                let model = (message?["model"] as? String)
                    ?? (json["model"] as? String)
                    ?? "claude-sonnet"

                // Skip synthetic placeholder messages
                if model.lowercased().contains("synthetic") { continue }

                let explicitCost = Self.doubleValue(json["costUSD"]) ?? Self.doubleValue(json["cost_usd"])
                let record = ParsedRecord(
                    timestamp: timestamp,
                    model: model,
                    tokens: tokens,
                    explicitCostUSD: explicitCost
                )

                let dedupKey = (message?["id"] as? String) ?? (json["requestId"] as? String)
                if let key = dedupKey, !key.isEmpty {
                    if let existing = deduplicated[key] {
                        if record.tokens.outputTokens >= existing.tokens.outputTokens &&
                           record.tokens.totalTokens >= existing.tokens.totalTokens {
                            deduplicated[key] = record
                        }
                    } else {
                        deduplicated[key] = record
                    }
                } else {
                    anonymousRecords.append(record)
                }
            }
        }

        let allRecords = Array(deduplicated.values) + anonymousRecords

        var todayCost = 0.0
        var monthCost = 0.0
        var todayTokens = TokenBreakdown()
        var monthTokens = TokenBreakdown()

        var modelsTodayMap: [String: (tokens: TokenBreakdown, cost: Double, count: Int)] = [:]
        var dailyCostMap: [String: (cost: Double, tokens: Int)] = [:]

        for record in allRecords {
            let cost = record.explicitCostUSD ?? ModelPricing.estimateCost(model: record.model, tokens: record.tokens)
            monthCost += cost
            monthTokens = monthTokens + record.tokens

            let dayKey = UsageFormatter.dayKey(for: record.timestamp, calendar: calendar)
            let prevDay = dailyCostMap[dayKey] ?? (0.0, 0)
            dailyCostMap[dayKey] = (prevDay.cost + cost, prevDay.tokens + record.tokens.totalTokens)

            if record.timestamp >= startOfToday {
                todayCost += cost
                todayTokens = todayTokens + record.tokens
                let prevModel = modelsTodayMap[record.model] ?? (TokenBreakdown(), 0.0, 0)
                modelsTodayMap[record.model] = (
                    prevModel.tokens + record.tokens,
                    prevModel.cost + cost,
                    prevModel.count + 1
                )
            }
        }

        let modelsToday = modelsTodayMap
            .map { ModelUsageItem(modelName: $0.key, tokens: $0.value.tokens, costUSD: $0.value.cost, requestCount: $0.value.count) }
            .sorted { $0.costUSD > $1.costUSD }

        let dailyHistory = Self.buildSevenDayHistory(from: dailyCostMap, now: now, calendar: calendar)

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "terminal.fill",
            accentHex: "#D97757",
            status: .ready,
            updatedAt: now,
            todayCostUSD: todayCost,
            monthCostUSD: monthCost,
            todayTokens: todayTokens,
            monthTokens: monthTokens,
            modelsToday: modelsToday,
            dailyHistory: dailyHistory,
            subtitle: "本地日志 · 30天 \(UsageFormatter.currency(monthCost))",
            footnote: "基于本地 JSONL 日志估算，不含订阅折扣"
        )
    }

    private func candidateDirectories() -> [String] {
        let primary = DateParsing.expandTilde(projectsPath)
        var candidates = [primary]
        let alt = DateParsing.expandTilde("~/.config/claude/projects")
        if alt != primary {
            candidates.append(alt)
        }
        return candidates
    }

    private func collectRecentJSONLFiles(in directories: [String], modifiedAfter cutoff: Date) -> [URL] {
        let fm = FileManager.default
        var result: [URL] = []
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]

        for dir in directories {
            let rootURL = URL(fileURLWithPath: dir)
            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for case let fileURL as URL in enumerator {
                guard fileURL.pathExtension == "jsonl" else { continue }
                if let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                   values.isRegularFile == true {
                    if let modDate = values.contentModificationDate, modDate < cutoff {
                        continue
                    }
                    result.append(fileURL)
                }
            }
        }
        return result
    }

    static func emptySevenDayHistory(now: Date, calendar: Calendar) -> [DailySpendPoint] {
        buildSevenDayHistory(from: [:], now: now, calendar: calendar)
    }

    static func buildSevenDayHistory(
        from dailyMap: [String: (cost: Double, tokens: Int)],
        now: Date,
        calendar: Calendar
    ) -> [DailySpendPoint] {
        let startOfToday = calendar.startOfDay(for: now)
        return (0..<7).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: startOfToday) else { return nil }
            let key = UsageFormatter.dayKey(for: date, calendar: calendar)
            let entry = dailyMap[key] ?? (0.0, 0)
            return DailySpendPoint(dateKey: key, date: date, costUSD: entry.cost, tokens: entry.tokens)
        }
    }

    private static func intValue(_ raw: Any?) -> Int {
        if let v = raw as? Int { return v }
        if let v = raw as? NSNumber { return v.intValue }
        return 0
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let v = raw as? Double { return v }
        if let v = raw as? NSNumber { return v.doubleValue }
        return nil
    }
}
