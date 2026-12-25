import Foundation

public enum ProviderCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case localCLI = "local_cli"
    case officialAPI = "official_api"
    case aggregatorRelay = "aggregator_relay"
    case subscription = "subscription"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .localCLI: return "本地 CLI"
        case .officialAPI: return "官方 API"
        case .aggregatorRelay: return "聚合 / 中转站"
        case .subscription: return "订阅套餐"
        }
    }

    public var symbolName: String {
        switch self {
        case .localCLI: return "terminal"
        case .officialAPI: return "key.horizontal"
        case .aggregatorRelay: return "arrow.triangle.branch"
        case .subscription: return "gauge.with.dots.needle.67percent"
        }
    }
}

public enum ProviderStatus: Equatable, Sendable {
    case ready
    case notConfigured(String)
    case noData(String)
    case error(String)

    public var isHealthy: Bool {
        if case .ready = self { return true }
        return false
    }

    public var badgeText: String {
        switch self {
        case .ready: return "正常"
        case .notConfigured: return "待配置"
        case .noData: return "暂无数据"
        case .error: return "异常"
        }
    }
}

public struct TokenBreakdown: Equatable, Sendable, Codable {
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationTokens: Int
    public var cacheReadTokens: Int

    public init(
        inputTokens: Int = 0,
        outputTokens: Int = 0,
        cacheCreationTokens: Int = 0,
        cacheReadTokens: Int = 0
    ) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.cacheReadTokens = cacheReadTokens
    }

    public var totalTokens: Int {
        inputTokens + outputTokens + cacheCreationTokens + cacheReadTokens
    }

    public static func + (lhs: TokenBreakdown, rhs: TokenBreakdown) -> TokenBreakdown {
        TokenBreakdown(
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens,
            cacheCreationTokens: lhs.cacheCreationTokens + rhs.cacheCreationTokens,
            cacheReadTokens: lhs.cacheReadTokens + rhs.cacheReadTokens
        )
    }
}

public struct ModelUsageItem: Identifiable, Equatable, Sendable {
    public var id: String { modelName }
    public let modelName: String
    public let tokens: TokenBreakdown
    public let costUSD: Double
    public let requestCount: Int

    public init(modelName: String, tokens: TokenBreakdown, costUSD: Double, requestCount: Int) {
        self.modelName = modelName
        self.tokens = tokens
        self.costUSD = costUSD
        self.requestCount = requestCount
    }
}

public struct DailySpendPoint: Identifiable, Equatable, Sendable {
    public var id: String { dateKey }
    public let dateKey: String // yyyy-MM-dd
    public let date: Date
    public let costUSD: Double
    public let tokens: Int

    public init(dateKey: String, date: Date, costUSD: Double, tokens: Int = 0) {
        self.dateKey = dateKey
        self.date = date
        self.costUSD = costUSD
        self.tokens = tokens
    }
}

public struct QuotaWindow: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let used: Double
    public let limit: Double
    public let unit: String // e.g., "%", "次", "USD"
    public let resetsAt: Date?

    public init(id: String, label: String, used: Double, limit: Double, unit: String, resetsAt: Date? = nil) {
        self.id = id
        self.label = label
        self.used = used
        self.limit = limit
        self.unit = unit
        self.resetsAt = resetsAt
    }

    public var usedFraction: Double {
        guard limit > 0 else { return 0 }
        return min(max(used / limit, 0), 1)
    }

    public var remainingFraction: Double {
        max(0, 1.0 - usedFraction)
    }

    public var remainingPercent: Double {
        remainingFraction * 100.0
    }

    public var usedPercent: Double {
        usedFraction * 100.0
    }
}

public struct ProviderUsageSnapshot: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let category: ProviderCategory
    public let symbolName: String
    public let accentHex: String
    public let status: ProviderStatus
    public let updatedAt: Date

    // Spend metrics (in USD)
    public let todayCostUSD: Double?
    public let monthCostUSD: Double?
    public let remainingBalanceUSD: Double?
    public let totalCreditUSD: Double?

    // Token metrics
    public let todayTokens: TokenBreakdown?
    public let monthTokens: TokenBreakdown?

    // Quota / rate-limit bars (e.g. 5h window, monthly fast requests, budget cap)
    public let quotas: [QuotaWindow]

    // Breakdown details
    public let modelsToday: [ModelUsageItem]
    public let dailyHistory: [DailySpendPoint]
    public let subtitle: String?
    public let footnote: String?

    public init(
        id: String,
        name: String,
        category: ProviderCategory,
        symbolName: String,
        accentHex: String,
        status: ProviderStatus,
        updatedAt: Date = Date(),
        todayCostUSD: Double? = nil,
        monthCostUSD: Double? = nil,
        remainingBalanceUSD: Double? = nil,
        totalCreditUSD: Double? = nil,
        todayTokens: TokenBreakdown? = nil,
        monthTokens: TokenBreakdown? = nil,
        quotas: [QuotaWindow] = [],
        modelsToday: [ModelUsageItem] = [],
        dailyHistory: [DailySpendPoint] = [],
        subtitle: String? = nil,
        footnote: String? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.status = status
        self.updatedAt = updatedAt
        self.todayCostUSD = todayCostUSD
        self.monthCostUSD = monthCostUSD
        self.remainingBalanceUSD = remainingBalanceUSD
        self.totalCreditUSD = totalCreditUSD
        self.todayTokens = todayTokens
        self.monthTokens = monthTokens
        self.quotas = quotas
        self.modelsToday = modelsToday
        self.dailyHistory = dailyHistory
        self.subtitle = subtitle
        self.footnote = footnote
    }

    public var primaryQuota: QuotaWindow? {
        quotas.first
    }
}

public enum UsageFormatter {
    public static func currency(_ value: Double) -> String {
        if value == 0 {
            return "$0.00"
        }
        if value < 0.01 && value > 0 {
            return String(format: "$%.4f", value)
        }
        if value >= 1000 {
            return String(format: "$%.0f", value)
        }
        return String(format: "$%.2f", value)
    }

    public static func compactCurrency(_ value: Double) -> String {
        if value >= 100 {
            return String(format: "$%.0f", value)
        }
        return String(format: "$%.2f", value)
    }

    public static func tokens(_ count: Int) -> String {
        let absCount = Double(abs(count))
        if absCount >= 1_000_000_000 {
            return String(format: "%.2fB", Double(count) / 1_000_000_000)
        }
        if absCount >= 1_000_000 {
            return String(format: "%.2fM", Double(count) / 1_000_000)
        }
        if absCount >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000)
        }
        return "\(count)"
    }

    public static func percent(_ fraction: Double) -> String {
        String(format: "%.0f%%", min(max(fraction * 100.0, 0), 100))
    }

    public static func relativeReset(_ date: Date, now: Date = Date()) -> String {
        let diff = date.timeIntervalSince(now)
        if diff <= 0 {
            return "即将重置"
        }
        let hours = Int(diff) / 3600
        let minutes = (Int(diff) % 3600) / 60
        if hours >= 24 {
            let days = hours / 24
            let remHours = hours % 24
            return "\(days)天\(remHours)小时后重置"
        }
        if hours > 0 {
            return "\(hours)小时\(minutes)分钟后重置"
        }
        return "\(max(1, minutes))分钟后重置"
    }

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }
}
