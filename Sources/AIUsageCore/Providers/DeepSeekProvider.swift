import Foundation

/// Queries DeepSeek official API account balance (`GET https://api.deepseek.com/user/balance`).
public struct DeepSeekProvider: UsageProvider {
    public let id = "deepseek_api"
    public let name = "DeepSeek API"
    public let category: ProviderCategory = .officialAPI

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
                symbolName: "water.waves",
                accentHex: "#4D6BFE",
                status: .notConfigured("请在设置中填入 DeepSeek API Key (sk-...)"),
                updatedAt: now,
                subtitle: "官方账户余额"
            )
        }

        guard let url = URL(string: "https://api.deepseek.com/user/balance") else {
            return errorSnapshot("URL 无效", now: now)
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await httpClient.data(for: req)
            guard (200...299).contains(response.statusCode) else {
                if response.statusCode == 401 || response.statusCode == 403 {
                    return errorSnapshot("API Key 无效或已过期", now: now)
                }
                return errorSnapshot("请求失败 (HTTP \(response.statusCode))", now: now)
            }
            return try parseBalanceResponse(data, now: now)
        } catch {
            return errorSnapshot("网络错误：\(error.localizedDescription)", now: now)
        }
    }

    public func parseBalanceResponse(_ data: Data, now: Date) throws -> ProviderUsageSnapshot {
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        let infos = json["balance_infos"] as? [[String: Any]] ?? []

        // Prefer USD balance if present; otherwise convert CNY (~7.2) or display directly
        var usdBalance: Double?
        var summaryParts: [String] = []

        for info in infos {
            let currency = (info["currency"] as? String ?? "USD").uppercased()
            let total = Self.doubleValue(info["total_balance"]) ?? 0
            let granted = Self.doubleValue(info["granted_balance"]) ?? 0
            let toppedUp = Self.doubleValue(info["topped_up_balance"]) ?? 0

            if currency == "USD" {
                usdBalance = total
                summaryParts.append(String(format: "USD $%.2f", total))
            } else if currency == "CNY" {
                if usdBalance == nil {
                    usdBalance = total / 7.2
                }
                summaryParts.append(String(format: "CNY ¥%.2f (充值¥%.2f + 赠金¥%.2f)", total, toppedUp, granted))
            } else {
                summaryParts.append(String(format: "%@ %.2f", currency, total))
            }
        }

        let subtitle = summaryParts.isEmpty ? "账户余额正常" : summaryParts.joined(separator: " · ")

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "water.waves",
            accentHex: "#4D6BFE",
            status: .ready,
            updatedAt: now,
            remainingBalanceUSD: usdBalance,
            subtitle: subtitle,
            footnote: "数据来源：DeepSeek Balance API"
        )
    }

    private func errorSnapshot(_ message: String, now: Date) -> ProviderUsageSnapshot {
        ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "water.waves",
            accentHex: "#4D6BFE",
            status: .error(message),
            updatedAt: now,
            subtitle: "官方账户余额"
        )
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let v = raw as? Double { return v }
        if let v = raw as? NSNumber { return v.doubleValue }
        if let v = raw as? String { return Double(v) }
        return nil
    }
}
