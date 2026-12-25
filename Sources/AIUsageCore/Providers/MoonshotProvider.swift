import Foundation

/// Queries Moonshot / Kimi official API balance (`GET https://api.moonshot.cn/v1/users/me/balance`).
public struct MoonshotProvider: UsageProvider {
    public let id = "moonshot_api"
    public let name = "Moonshot / Kimi"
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
                symbolName: "moon.stars.fill",
                accentHex: "#1E293B",
                status: .notConfigured("请在设置中填入 Moonshot / Kimi API Key (sk-...)"),
                updatedAt: now,
                subtitle: "官方账户余额"
            )
        }

        guard let url = URL(string: "https://api.moonshot.cn/v1/users/me/balance") else {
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
        let info = json["data"] as? [String: Any] ?? json

        let availableCNY = Self.doubleValue(info["available_balance"]) ?? 0
        let cashCNY = Self.doubleValue(info["cash_balance"]) ?? 0
        let voucherCNY = Self.doubleValue(info["voucher_balance"]) ?? 0

        let approxUSD = availableCNY / 7.2

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "moon.stars.fill",
            accentHex: "#64748B",
            status: .ready,
            updatedAt: now,
            remainingBalanceUSD: approxUSD,
            subtitle: String(format: "可用 ¥%.2f (现金¥%.2f + 代金券¥%.2f)", availableCNY, cashCNY, voucherCNY),
            footnote: "数据来源：Moonshot Balance API（折算美元汇率按 7.2 估算）"
        )
    }

    private func errorSnapshot(_ message: String, now: Date) -> ProviderUsageSnapshot {
        ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "moon.stars.fill",
            accentHex: "#64748B",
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
