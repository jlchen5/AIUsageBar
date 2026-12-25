import Foundation

public struct OpenAIBillingProvider: UsageProvider {
    public let id = "openai_billing"
    public let name = "OpenAI API"
    public let category: ProviderCategory = .officialAPI

    private let apiKey: String?
    private let monthlyBudgetUSD: Double
    private let httpClient: HTTPFetching
    private let calendar: Calendar

    public init(
        apiKey: String?,
        monthlyBudgetUSD: Double = 100.0,
        httpClient: HTTPFetching = URLSessionHTTPClient(),
        calendar: Calendar = .current
    ) {
        self.apiKey = apiKey
        self.monthlyBudgetUSD = monthlyBudgetUSD
        self.httpClient = httpClient
        self.calendar = calendar
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        guard let key = apiKey, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "sparkles",
                accentHex: "#10A37F",
                status: .notConfigured("请在设置中填入 OpenAI Admin API Key (sk-admin-...)"),
                updatedAt: now,
                subtitle: "官方账单 API"
            )
        }

        let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now.addingTimeInterval(-30 * 86400)
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? startOfMonth
        let queryStart = min(startOfMonth, sevenDaysAgo)
        let startEpoch = Int(queryStart.timeIntervalSince1970)
        let endEpoch = Int(now.timeIntervalSince1970) + 3600

        var components = URLComponents(string: "https://api.openai.com/v1/organization/costs")!
        components.queryItems = [
            URLQueryItem(name: "start_time", value: "\(startEpoch)"),
            URLQueryItem(name: "end_time", value: "\(endEpoch)"),
            URLQueryItem(name: "bucket_width", value: "1d"),
            URLQueryItem(name: "limit", value: "31")
        ]

        guard let url = components.url else {
            return errorSnapshot("URL 构造失败", now: now)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await httpClient.data(for: request)
            guard (200...299).contains(response.statusCode) else {
                let message = Self.extractErrorMessage(from: data) ?? "HTTP \(response.statusCode)"
                if response.statusCode == 401 || response.statusCode == 403 {
                    return errorSnapshot("鉴权失败：需要组织级 Admin Key (sk-admin-...)", now: now)
                }
                return errorSnapshot("请求失败：\(message)", now: now)
            }
            return try parseCostsResponse(data, now: now, startOfMonth: startOfMonth)
        } catch {
            return errorSnapshot("网络错误：\(error.localizedDescription)", now: now)
        }
    }

    public func parseCostsResponse(_ data: Data, now: Date, startOfMonth: Date? = nil) throws -> ProviderUsageSnapshot {
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let buckets = json?["data"] as? [[String: Any]] ?? []

        let startOfToday = calendar.startOfDay(for: now)
        let monthStart = startOfMonth ?? (calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? startOfToday)
        let todayKey = UsageFormatter.dayKey(for: now, calendar: calendar)

        var todayCost = 0.0
        var monthCost = 0.0
        var dailyMap: [String: (cost: Double, tokens: Int)] = [:]

        for bucket in buckets {
            guard let startTime = Self.doubleValue(bucket["start_time"]) else { continue }
            let bucketDate = Date(timeIntervalSince1970: startTime)
            let dayKey = UsageFormatter.dayKey(for: bucketDate, calendar: calendar)

            let results = bucket["results"] as? [[String: Any]] ?? []
            var bucketCost = 0.0
            for item in results {
                if let amount = item["amount"] as? [String: Any],
                   let val = Self.doubleValue(amount["value"]) {
                    bucketCost += val
                }
            }

            let prev = dailyMap[dayKey] ?? (0.0, 0)
            dailyMap[dayKey] = (prev.cost + bucketCost, prev.tokens)

            if dayKey == todayKey {
                todayCost += bucketCost
            }
            if bucketDate >= monthStart {
                monthCost += bucketCost
            }
        }

        let dailyHistory = ClaudeCodeProvider.buildSevenDayHistory(from: dailyMap, now: now, calendar: calendar)
        var quotas: [QuotaWindow] = []
        if monthlyBudgetUSD > 0 {
            let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart)
            quotas.append(QuotaWindow(
                id: "openai_monthly_budget",
                label: "本月预算",
                used: monthCost,
                limit: monthlyBudgetUSD,
                unit: "USD",
                resetsAt: nextMonth
            ))
        }

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkles",
            accentHex: "#10A37F",
            status: .ready,
            updatedAt: now,
            todayCostUSD: todayCost,
            monthCostUSD: monthCost,
            quotas: quotas,
            dailyHistory: dailyHistory,
            subtitle: "本月实际账单 \(UsageFormatter.currency(monthCost))",
            footnote: "数据来源：OpenAI Organization Costs API"
        )
    }

    private func errorSnapshot(_ message: String, now: Date) -> ProviderUsageSnapshot {
        ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkles",
            accentHex: "#10A37F",
            status: .error(message),
            updatedAt: now,
            subtitle: "官方账单 API"
        )
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let v = raw as? Double { return v }
        if let v = raw as? Int { return Double(v) }
        if let v = raw as? NSNumber { return v.doubleValue }
        if let v = raw as? String { return Double(v) }
        return nil
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let err = json["error"] as? [String: Any],
              let msg = err["message"] as? String else {
            return nil
        }
        return msg
    }
}
