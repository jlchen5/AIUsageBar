import Foundation

public struct CursorProvider: UsageProvider {
    public let id = "cursor"
    public let name = "Cursor"
    public let category: ProviderCategory = .subscription

    private let sessionCookie: String?
    private let manualUsedRequests: Int
    private let manualMaxRequests: Int
    private let httpClient: HTTPFetching
    private let calendar: Calendar

    public init(
        sessionCookie: String?,
        manualUsedRequests: Int = 0,
        manualMaxRequests: Int = 500,
        httpClient: HTTPFetching = URLSessionHTTPClient(),
        calendar: Calendar = .current
    ) {
        self.sessionCookie = sessionCookie
        self.manualUsedRequests = manualUsedRequests
        self.manualMaxRequests = manualMaxRequests
        self.httpClient = httpClient
        self.calendar = calendar
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        if let rawCookie = sessionCookie?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawCookie.isEmpty {
            return await fetchLiveUsage(cookie: rawCookie, now: now)
        }

        // Manual fallback mode when user hasn't pasted WorkosCursorSessionToken
        let limit = max(1, manualMaxRequests)
        let used = max(0, manualUsedRequests)
        let quota = QuotaWindow(
            id: "cursor_manual_fast",
            label: "快速请求额度（手动记录）",
            used: Double(used),
            limit: Double(limit),
            unit: "次"
        )

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "cursorarrow.rays",
            accentHex: "#3B82F6",
            status: .ready,
            updatedAt: now,
            quotas: [quota],
            subtitle: "已用 \(used) / \(limit) 次 · 剩余 \(UsageFormatter.percent(quota.remainingFraction))",
            footnote: "在设置中填入 WorkosCursorSessionToken 可自动同步实时额度"
        )
    }

    private func fetchLiveUsage(cookie: String, now: Date) async -> ProviderUsageSnapshot {
        let normalizedCookie = Self.normalizeCookieValue(cookie)
        guard let userId = Self.extractUserId(from: normalizedCookie) else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "cursorarrow.rays",
                accentHex: "#3B82F6",
                status: .error("Session Token 格式无效，应包含 user_xxx::... 或 user_xxx%3A%3A..."),
                updatedAt: now,
                subtitle: "订阅套餐额度"
            )
        }

        var components = URLComponents(string: "https://www.cursor.com/api/usage")!
        components.queryItems = [URLQueryItem(name: "user", value: userId)]

        guard let url = components.url else {
            return errorSnapshot("URL 构造失败", now: now)
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("WorkosCursorSessionToken=\(normalizedCookie)", forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await httpClient.data(for: req)
            guard (200...299).contains(response.statusCode) else {
                if response.statusCode == 401 || response.statusCode == 403 {
                    return errorSnapshot("Cursor 会话已过期，请更新 WorkosCursorSessionToken", now: now)
                }
                return errorSnapshot("请求失败 (HTTP \(response.statusCode))", now: now)
            }
            return try parseUsageResponse(data, now: now)
        } catch {
            return errorSnapshot("网络错误：\(error.localizedDescription)", now: now)
        }
    }

    public func parseUsageResponse(_ data: Data, now: Date) throws -> ProviderUsageSnapshot {
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]

        var nextResetDate: Date?
        if let startStr = json["startOfMonth"] as? String,
           let startDate = DateParsing.parseISO8601(startStr) {
            nextResetDate = calendar.date(byAdding: .month, value: 1, to: startDate)
        }

        var quotas: [QuotaWindow] = []
        var totalTokens = 0

        if let gpt4 = json["gpt-4"] as? [String: Any] {
            let used = Self.doubleValue(gpt4["numRequests"]) ?? 0
            let limit = Self.doubleValue(gpt4["maxRequestUsage"]) ?? 500
            totalTokens += Self.intValue(gpt4["numTokens"])
            quotas.append(QuotaWindow(
                id: "cursor_fast_requests",
                label: "高级快速请求 (Premium)",
                used: used,
                limit: max(limit, 1),
                unit: "次",
                resetsAt: nextResetDate
            ))
        }

        if let gpt35 = json["gpt-3.5-turbo"] as? [String: Any] {
            let used = Self.doubleValue(gpt35["numRequests"]) ?? 0
            let limit = Self.doubleValue(gpt35["maxRequestUsage"]) ?? 0
            totalTokens += Self.intValue(gpt35["numTokens"])
            if limit > 0 {
                quotas.append(QuotaWindow(
                    id: "cursor_standard_requests",
                    label: "基础模型请求",
                    used: used,
                    limit: limit,
                    unit: "次",
                    resetsAt: nextResetDate
                ))
            }
        }

        guard let primary = quotas.first else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "cursorarrow.rays",
                accentHex: "#3B82F6",
                status: .noData("未解析到 Cursor 套餐请求统计"),
                updatedAt: now,
                subtitle: "订阅套餐额度"
            )
        }

        let subtitle = "已用 \(Int(primary.used)) / \(Int(primary.limit)) 次 · 剩余 \(UsageFormatter.percent(primary.remainingFraction))"
        let footnote = totalTokens > 0 ? "本周期累计约 \(UsageFormatter.tokens(totalTokens)) tokens" : "同步自 cursor.com"

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "cursorarrow.rays",
            accentHex: "#3B82F6",
            status: .ready,
            updatedAt: now,
            quotas: quotas,
            subtitle: subtitle,
            footnote: footnote
        )
    }

    public static func normalizeCookieValue(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "WorkosCursorSessionToken="
        if trimmed.hasPrefix(prefix) {
            return String(trimmed.dropFirst(prefix.count))
        }
        return trimmed
    }

    public static func extractUserId(from cookieValue: String) -> String? {
        if let range = cookieValue.range(of: "%3A%3A") {
            let userId = String(cookieValue[..<range.lowerBound])
            return userId.isEmpty ? nil : userId
        }
        if let range = cookieValue.range(of: "::") {
            let userId = String(cookieValue[..<range.lowerBound])
            return userId.isEmpty ? nil : userId
        }
        return nil
    }

    private func errorSnapshot(_ message: String, now: Date) -> ProviderUsageSnapshot {
        ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "cursorarrow.rays",
            accentHex: "#3B82F6",
            status: .error(message),
            updatedAt: now,
            subtitle: "订阅套餐额度"
        )
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let v = raw as? Double { return v }
        if let v = raw as? Int { return Double(v) }
        if let v = raw as? NSNumber { return v.doubleValue }
        return nil
    }

    private static func intValue(_ raw: Any?) -> Int {
        if let v = raw as? Int { return v }
        if let v = raw as? NSNumber { return v.intValue }
        return 0
    }
}
