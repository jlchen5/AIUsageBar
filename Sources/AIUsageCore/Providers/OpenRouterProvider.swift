import Foundation

public struct OpenRouterProvider: UsageProvider {
    public let id = "openrouter"
    public let name = "OpenRouter"
    public let category: ProviderCategory = .aggregatorRelay

    private let apiKey: String?
    private let httpClient: HTTPFetching

    public init(apiKey: String?, httpClient: HTTPFetching = URLSessionHTTPClient()) {
        self.apiKey = apiKey
        self.httpClient = httpClient
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        guard let key = apiKey, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "point.3.connected.trianglepath.dotted",
                accentHex: "#6366F1",
                status: .notConfigured("请在设置中填入 OpenRouter API Key (sk-or-...)"),
                updatedAt: now,
                subtitle: "聚合平台余额"
            )
        }

        do {
            let keyData = try await fetchEndpoint("https://openrouter.ai/api/v1/auth/key", apiKey: key)
            let creditsData = try? await fetchEndpoint("https://openrouter.ai/api/v1/credits", apiKey: key)
            return try parseResponses(keyData: keyData, creditsData: creditsData, now: now)
        } catch let err as OpenRouterError {
            return errorSnapshot(err.localizedDescription, now: now)
        } catch {
            return errorSnapshot("网络错误：\(error.localizedDescription)", now: now)
        }
    }

    public func parseResponses(keyData: Data, creditsData: Data?, now: Date) throws -> ProviderUsageSnapshot {
        let keyJSON = try JSONSerialization.jsonObject(with: keyData) as? [String: Any]
        let keyInfo = keyJSON?["data"] as? [String: Any] ?? [:]

        let usageTotal = Self.doubleValue(keyInfo["usage"]) ?? 0.0
        let usageDaily = Self.doubleValue(keyInfo["usage_daily"]) ?? 0.0
        let usageMonthly = Self.doubleValue(keyInfo["usage_monthly"]) ?? usageTotal
        let keyLimit = Self.doubleValue(keyInfo["limit"])
        let keyLimitRemaining = Self.doubleValue(keyInfo["limit_remaining"])

        var totalCredits: Double?
        var remainingBalance: Double?

        if let creditsData,
           let creditsJSON = try? JSONSerialization.jsonObject(with: creditsData) as? [String: Any],
           let creditsInfo = creditsJSON["data"] as? [String: Any],
           let total = Self.doubleValue(creditsInfo["total_credits"]),
           let used = Self.doubleValue(creditsInfo["total_usage"]) {
            totalCredits = total
            remainingBalance = max(0, total - used)
        } else if let keyLimitRemaining {
            remainingBalance = max(0, keyLimitRemaining)
            totalCredits = keyLimit
        }

        var quotas: [QuotaWindow] = []
        if let total = totalCredits, total > 0, let rem = remainingBalance {
            quotas.append(QuotaWindow(
                id: "openrouter_credits",
                label: "账户余额消耗",
                used: max(0, total - rem),
                limit: total,
                unit: "USD"
            ))
        } else if let limit = keyLimit, limit > 0 {
            let used = max(0, limit - (keyLimitRemaining ?? max(0, limit - usageTotal)))
            quotas.append(QuotaWindow(
                id: "openrouter_key_limit",
                label: "Key 限额",
                used: used,
                limit: limit,
                unit: "USD"
            ))
        }

        let subtitle: String
        if let rem = remainingBalance {
            subtitle = "剩余 \(UsageFormatter.currency(rem)) · 本月 \(UsageFormatter.currency(usageMonthly))"
        } else {
            subtitle = "本月已用 \(UsageFormatter.currency(usageMonthly))"
        }

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "point.3.connected.trianglepath.dotted",
            accentHex: "#6366F1",
            status: .ready,
            updatedAt: now,
            todayCostUSD: usageDaily,
            monthCostUSD: usageMonthly,
            remainingBalanceUSD: remainingBalance,
            totalCreditUSD: totalCredits,
            quotas: quotas,
            subtitle: subtitle,
            footnote: "累计消耗 \(UsageFormatter.currency(usageTotal))"
        )
    }

    private func fetchEndpoint(_ urlString: String, apiKey: String) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw OpenRouterError.message("无效 URL")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await httpClient.data(for: req)
        guard (200...299).contains(response.statusCode) else {
            if response.statusCode == 401 || response.statusCode == 403 {
                throw OpenRouterError.message("API Key 无效或已过期")
            }
            throw OpenRouterError.message("HTTP \(response.statusCode)")
        }
        return data
    }

    private func errorSnapshot(_ message: String, now: Date) -> ProviderUsageSnapshot {
        ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "point.3.connected.trianglepath.dotted",
            accentHex: "#6366F1",
            status: .error(message),
            updatedAt: now,
            subtitle: "聚合平台余额"
        )
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let v = raw as? Double { return v }
        if let v = raw as? Int { return Double(v) }
        if let v = raw as? NSNumber { return v.doubleValue }
        if let v = raw as? String { return Double(v) }
        return nil
    }

    private enum OpenRouterError: LocalizedError {
        case message(String)
        var errorDescription: String? {
            if case .message(let m) = self { return m }
            return nil
        }
    }
}
