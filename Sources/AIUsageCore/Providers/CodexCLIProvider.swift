import Foundation

public struct CodexCLIProvider: UsageProvider {
    public let id = "codex_cli"
    public let name = "OpenAI Codex CLI"
    public let category: ProviderCategory = .localCLI

    private let sessionsPath: String
    private let calendar: Calendar

    public init(sessionsPath: String = "~/.codex/sessions", calendar: Calendar = .current) {
        self.sessionsPath = sessionsPath
        self.calendar = calendar
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        let expanded = DateParsing.expandTilde(sessionsPath)
        let fm = FileManager.default
        var isDir: ObjCBool = false

        guard fm.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "chevron.left.forwardslash.chevron.right",
                accentHex: "#10A37F",
                status: .noData("未检测到 Codex CLI 本地会话目录 (\(sessionsPath))"),
                updatedAt: now,
                subtitle: "本地 CLI 日志"
            )
        }

        let cutoffDate = calendar.date(byAdding: .day, value: -31, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(-31 * 86400)
        let files = collectRecentJSONLFiles(in: expanded, modifiedAfter: cutoffDate)

        guard !files.isEmpty else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "chevron.left.forwardslash.chevron.right",
                accentHex: "#10A37F",
                status: .noData("近 30 天暂无 Codex CLI 使用记录"),
                updatedAt: now,
                todayCostUSD: 0,
                monthCostUSD: 0,
                todayTokens: TokenBreakdown(),
                monthTokens: TokenBreakdown(),
                dailyHistory: ClaudeCodeProvider.emptySevenDayHistory(now: now, calendar: calendar),
                subtitle: "本地 CLI 日志"
            )
        }

        return parseFiles(files, now: now)
    }

    public func parseFiles(_ files: [URL], now: Date = Date()) -> ProviderUsageSnapshot {
        let startOfToday = calendar.startOfDay(for: now)
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -29, to: startOfToday) ?? startOfToday

        var todayCost = 0.0
        var monthCost = 0.0
        var todayTokens = TokenBreakdown()
        var monthTokens = TokenBreakdown()

        var modelsTodayMap: [String: (tokens: TokenBreakdown, cost: Double, count: Int)] = [:]
        var dailyCostMap: [String: (cost: Double, tokens: Int)] = [:]

        // Track newest rate_limits snapshot across all sessions
        var latestRateLimitTimestamp: Date = .distantPast
        var latestQuotas: [QuotaWindow] = []

        for fileURL in files {
            guard let data = try? Data(contentsOf: fileURL),
                  let content = String(data: data, encoding: .utf8) else {
                continue
            }

            let fileModDate = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? now
            var currentModel = "gpt-5-codex"
            var previousTotal: (input: Int, cached: Int, output: Int)? = nil

            for rawLine in content.split(whereSeparator: \.isNewline) {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                guard line.first == "{" else { continue }
                guard let lineData = line.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                    continue
                }

                let eventType = json["type"] as? String ?? ""
                let payload = json["payload"] as? [String: Any]

                if eventType == "turn_context" || eventType == "session_meta" {
                    if let m = payload?["model"] as? String, !m.isEmpty {
                        currentModel = m
                    }
                    continue
                }

                guard eventType == "event_msg",
                      let payload,
                      (payload["type"] as? String) == "token_count" else {
                    continue
                }

                let timestamp: Date
                if let ts = json["timestamp"] as? String, let parsed = DateParsing.parseISO8601(ts) {
                    timestamp = parsed
                } else {
                    timestamp = fileModDate
                }

                // Capture latest subscription rate limits if present
                if let rateLimits = payload["rate_limits"] as? [String: Any], timestamp >= latestRateLimitTimestamp {
                    let parsedQuotas = Self.parseRateLimits(rateLimits)
                    if !parsedQuotas.isEmpty {
                        latestRateLimitTimestamp = timestamp
                        latestQuotas = parsedQuotas
                    }
                }

                guard timestamp >= thirtyDaysAgo else { continue }
                guard let info = payload["info"] as? [String: Any] else { continue }

                var deltaTokens: TokenBreakdown?
                if let totalUsage = info["total_token_usage"] as? [String: Any] {
                    let inputTotal = Self.intValue(totalUsage["input_tokens"])
                    let cachedTotal = Self.intValue(totalUsage["cached_input_tokens"])
                    let outputTotal = Self.intValue(totalUsage["output_tokens"])

                    if let prev = previousTotal {
                        let dInput = max(0, inputTotal - prev.input)
                        let dCached = max(0, cachedTotal - prev.cached)
                        let dOutput = max(0, outputTotal - prev.output)
                        if dInput + dOutput > 0 {
                            let billableInput = max(0, dInput - dCached)
                            deltaTokens = TokenBreakdown(
                                inputTokens: billableInput,
                                outputTokens: dOutput,
                                cacheCreationTokens: 0,
                                cacheReadTokens: dCached
                            )
                        }
                    } else if inputTotal + outputTotal > 0 {
                        let billableInput = max(0, inputTotal - cachedTotal)
                        deltaTokens = TokenBreakdown(
                            inputTokens: billableInput,
                            outputTokens: outputTotal,
                            cacheCreationTokens: 0,
                            cacheReadTokens: cachedTotal
                        )
                    }
                    previousTotal = (inputTotal, cachedTotal, outputTotal)
                } else if let lastUsage = info["last_token_usage"] as? [String: Any] {
                    let input = Self.intValue(lastUsage["input_tokens"])
                    let cached = Self.intValue(lastUsage["cached_input_tokens"])
                    let output = Self.intValue(lastUsage["output_tokens"])
                    if input + output > 0 {
                        deltaTokens = TokenBreakdown(
                            inputTokens: max(0, input - cached),
                            outputTokens: output,
                            cacheCreationTokens: 0,
                            cacheReadTokens: cached
                        )
                    }
                }

                guard let tokens = deltaTokens, tokens.totalTokens > 0 else { continue }

                let cost = ModelPricing.estimateCost(model: currentModel, tokens: tokens)
                monthCost += cost
                monthTokens = monthTokens + tokens

                let dayKey = UsageFormatter.dayKey(for: timestamp, calendar: calendar)
                let prevDay = dailyCostMap[dayKey] ?? (0.0, 0)
                dailyCostMap[dayKey] = (prevDay.cost + cost, prevDay.tokens + tokens.totalTokens)

                if timestamp >= startOfToday {
                    todayCost += cost
                    todayTokens = todayTokens + tokens
                    let prevModel = modelsTodayMap[currentModel] ?? (TokenBreakdown(), 0.0, 0)
                    modelsTodayMap[currentModel] = (
                        prevModel.tokens + tokens,
                        prevModel.cost + cost,
                        prevModel.count + 1
                    )
                }
            }
        }

        let modelsToday = modelsTodayMap
            .map { ModelUsageItem(modelName: $0.key, tokens: $0.value.tokens, costUSD: $0.value.cost, requestCount: $0.value.count) }
            .sorted { $0.costUSD > $1.costUSD }

        let dailyHistory = ClaudeCodeProvider.buildSevenDayHistory(from: dailyCostMap, now: now, calendar: calendar)

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "chevron.left.forwardslash.chevron.right",
            accentHex: "#10A37F",
            status: .ready,
            updatedAt: now,
            todayCostUSD: todayCost,
            monthCostUSD: monthCost,
            todayTokens: todayTokens,
            monthTokens: monthTokens,
            quotas: latestQuotas,
            modelsToday: modelsToday,
            dailyHistory: dailyHistory,
            subtitle: "本地日志 · 30天 \(UsageFormatter.currency(monthCost))",
            footnote: latestQuotas.isEmpty ? "基于本地会话日志估算" : "额度进度自动读取自最新 Codex 会话"
        )
    }

    private static func parseRateLimits(_ dict: [String: Any]) -> [QuotaWindow] {
        var windows: [QuotaWindow] = []
        if let primary = dict["primary"] as? [String: Any],
           let usedPercent = doubleValue(primary["used_percent"]) {
            let windowMinutes = intValue(primary["window_minutes"])
            let label = windowMinutes > 0 ? "\(max(1, windowMinutes / 60))小时窗口" : "短期窗口"
            let resetsAt = parseEpoch(primary["resets_at"])
            windows.append(QuotaWindow(
                id: "codex_primary",
                label: label,
                used: usedPercent,
                limit: 100.0,
                unit: "%",
                resetsAt: resetsAt
            ))
        }
        if let secondary = dict["secondary"] as? [String: Any],
           let usedPercent = doubleValue(secondary["used_percent"]) {
            let windowMinutes = intValue(secondary["window_minutes"])
            let label = windowMinutes >= 1440 ? "\(windowMinutes / 1440)天窗口" : "周期窗口"
            let resetsAt = parseEpoch(secondary["resets_at"])
            windows.append(QuotaWindow(
                id: "codex_secondary",
                label: label,
                used: usedPercent,
                limit: 100.0,
                unit: "%",
                resetsAt: resetsAt
            ))
        }
        return windows
    }

    private func collectRecentJSONLFiles(in directory: String, modifiedAfter cutoff: Date) -> [URL] {
        let fm = FileManager.default
        var result: [URL] = []
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        let rootURL = URL(fileURLWithPath: directory)

        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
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
        return result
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

    private static func parseEpoch(_ raw: Any?) -> Date? {
        if let v = doubleValue(raw), v > 0 {
            return Date(timeIntervalSince1970: v)
        }
        if let str = raw as? String {
            return DateParsing.parseISO8601(str)
        }
        return nil
    }
}
