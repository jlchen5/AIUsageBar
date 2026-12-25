import Foundation

/// Supports One API, New API, and OpenAI-compatible third-party relay sites.
public struct RelayAPIProvider: UsageProvider {
    public let id: String
    public let name: String
    public let category: ProviderCategory = .aggregatorRelay

    private let config: RelayConfig
    private let apiKey: String?
    private let httpClient: HTTPFetching
    private let calendar: Calendar

    public init(
        config: RelayConfig,
        apiKey: String?,
        httpClient: HTTPFetching = URLSessionHTTPClient(),
        calendar: Calendar = .current
    ) {
        self.id = "relay_\(config.id)"
        self.name = config.name.isEmpty ? "中转站" : config.name
        self.config = config
        self.apiKey = apiKey
        self.httpClient = httpClient
        self.calendar = calendar
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        let base = Self.normalizeBaseURL(config.baseURL)
        guard !base.isEmpty, URL(string: base) != nil else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "server.rack",
                accentHex: "#0EA5E9",
                status: .notConfigured("请配置有效的中转站 Base URL"),
                updatedAt: now,
                subtitle: "One API / New API"
            )
        }

        guard let key = apiKey, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "server.rack",
                accentHex: "#0EA5E9",
                status: .notConfigured("请在设置中填入该中转站的 API Key 或访问令牌"),
                updatedAt: now,
                subtitle: base
            )
        }

        // Strategy 1: If userId is supplied, try New API / One API `/api/user/self`
        if !config.userId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let snapshot = await fetchNewAPIUserSelf(baseURL: base, token: key, userId: config.userId, now: now) {
                return snapshot
            }
        }

        // Strategy 2: Standard One API / New API `/v1/dashboard/billing/subscription` + `/usage`
        return await fetchDashboardBilling(baseURL: base, apiKey: key, now: now)
    }

    private func fetchNewAPIUserSelf(baseURL: String, token: String, userId: String, now: Date) async -> ProviderUsageSnapshot? {
        guard let url = URL(string: "\(baseURL)/api/user/self") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(userId.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "New-Api-User")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await httpClient.data(for: req)
            guard (200...299).contains(response.statusCode) else { return nil }
            return parseNewAPIUserSelf(data, baseURL: baseURL, now: now)
        } catch {
            return nil
        }
    }

    public func parseNewAPIUserSelf(_ data: Data, baseURL: String, now: Date) -> ProviderUsageSnapshot? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["success"] as? Bool) != false,
              let userData = json["data"] as? [String: Any] else {
            return nil
        }

        let unit = config.quotaPerDollar > 0 ? config.quotaPerDollar : 500_000.0
        let remainingQuota = Self.doubleValue(userData["quota"]) ?? 0
        let usedQuota = Self.doubleValue(userData["used_quota"]) ?? 0

        let remainingUSD = remainingQuota / unit
        let usedUSD = usedQuota / unit
        let totalUSD = remainingUSD + usedUSD

        var quotas: [QuotaWindow] = []
        if totalUSD > 0 {
            quotas.append(QuotaWindow(
                id: "\(id)_quota",
                label: "额度使用进度",
                used: usedUSD,
                limit: totalUSD,
                unit: "USD"
            ))
        }

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "server.rack",
            accentHex: "#0EA5E9",
            status: .ready,
            updatedAt: now,
            monthCostUSD: usedUSD,
            remainingBalanceUSD: remainingUSD,
            totalCreditUSD: totalUSD,
            quotas: quotas,
            subtitle: "剩余 \(UsageFormatter.currency(remainingUSD)) · 已用 \(UsageFormatter.currency(usedUSD))",
            footnote: baseURL
        )
    }

    private func fetchDashboardBilling(baseURL: String, apiKey: String, now: Date) async -> ProviderUsageSnapshot {
        guard let subURL = URL(string: "\(baseURL)/v1/dashboard/billing/subscription") else {
            return errorSnapshot("无效的 Base URL", now: now)
        }

        var subReq = URLRequest(url: subURL)
        subReq.httpMethod = "GET"
        subReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let todayKey = UsageFormatter.dayKey(for: now, calendar: calendar)
        let tomorrowDate = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(86400)
        let tomorrowKey = UsageFormatter.dayKey(for: tomorrowDate, calendar: calendar)
        let ninetyDaysAgo = calendar.date(byAdding: .day, value: -99, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(-99 * 86400)
        let startKey = UsageFormatter.dayKey(for: ninetyDaysAgo, calendar: calendar)

        guard let totalUsageURL = URL(string: "\(baseURL)/v1/dashboard/billing/usage?start_date=\(startKey)&end_date=\(tomorrowKey)"),
              let todayUsageURL = URL(string: "\(baseURL)/v1/dashboard/billing/usage?start_date=\(todayKey)&end_date=\(tomorrowKey)") else {
            return errorSnapshot("URL 构造失败", now: now)
        }

        var totalUsageReq = URLRequest(url: totalUsageURL)
        totalUsageReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        var todayUsageReq = URLRequest(url: todayUsageURL)
        todayUsageReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        do {
            let (subData, subResp) = try await httpClient.data(for: subReq)
            guard (200...299).contains(subResp.statusCode) else {
                if subResp.statusCode == 401 || subResp.statusCode == 403 {
                    return errorSnapshot("鉴权失败：请检查中转站 API Key 或开启令牌查询权限", now: now)
                }
                return errorSnapshot("查询订阅额度失败 (HTTP \(subResp.statusCode))", now: now)
            }

            let (totalData, totalResp) = try await httpClient.data(for: totalUsageReq)
            guard (200...299).contains(totalResp.statusCode) else {
                return errorSnapshot("查询已用额度失败 (HTTP \(totalResp.statusCode))", now: now)
            }

            let todayData: Data? = try? await {
                let (d, r) = try await httpClient.data(for: todayUsageReq)
                return (200...299).contains(r.statusCode) ? d : nil
            }()

            return try parseDashboardBilling(
                subscriptionData: subData,
                totalUsageData: totalData,
                todayUsageData: todayData,
                baseURL: baseURL,
                now: now
            )
        } catch {
            return errorSnapshot("网络错误：\(error.localizedDescription)", now: now)
        }
    }

    public func parseDashboardBilling(
        subscriptionData: Data,
        totalUsageData: Data,
        todayUsageData: Data?,
        baseURL: String,
        now: Date
    ) throws -> ProviderUsageSnapshot {
        let subJSON = try JSONSerialization.jsonObject(with: subscriptionData) as? [String: Any] ?? [:]
        let totalJSON = try JSONSerialization.jsonObject(with: totalUsageData) as? [String: Any] ?? [:]

        let hardLimit = Self.doubleValue(subJSON["hard_limit_usd"])
            ?? Self.doubleValue(subJSON["system_hard_limit_usd"])
            ?? 0.0

        // OpenAI / One API dashboard billing returns total_usage in cents
        let totalUsedUSD = (Self.doubleValue(totalJSON["total_usage"]) ?? 0.0) / 100.0
        let remainingUSD = max(0, hardLimit - totalUsedUSD)

        var todayUsedUSD: Double?
        if let todayUsageData,
           let todayJSON = try? JSONSerialization.jsonObject(with: todayUsageData) as? [String: Any],
           let cents = Self.doubleValue(todayJSON["total_usage"]) {
            // Some One API forks ignore start_date and return total_usage identically;
            // only treat as distinct today spend when <= totalUsedUSD
            todayUsedUSD = cents / 100.0
        }

        var quotas: [QuotaWindow] = []
        if hardLimit > 0 {
            quotas.append(QuotaWindow(
                id: "\(id)_balance",
                label: "总额度消耗",
                used: totalUsedUSD,
                limit: hardLimit,
                unit: "USD"
            ))
        }

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "server.rack",
            accentHex: "#0EA5E9",
            status: .ready,
            updatedAt: now,
            todayCostUSD: todayUsedUSD,
            monthCostUSD: totalUsedUSD,
            remainingBalanceUSD: remainingUSD,
            totalCreditUSD: hardLimit,
            quotas: quotas,
            subtitle: "剩余 \(UsageFormatter.currency(remainingUSD)) / 总额 \(UsageFormatter.currency(hardLimit))",
            footnote: baseURL
        )
    }

    public static func normalizeBaseURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        if trimmed.hasSuffix("/v1") {
            trimmed.removeLast(3)
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    private func errorSnapshot(_ message: String, now: Date) -> ProviderUsageSnapshot {
        ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "server.rack",
            accentHex: "#0EA5E9",
            status: .error(message),
            updatedAt: now,
            subtitle: config.baseURL
        )
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let v = raw as? Double { return v }
        if let v = raw as? Int { return Double(v) }
        if let v = raw as? NSNumber { return v.doubleValue }
        if let v = raw as? String { return Double(v) }
        return nil
    }
}
