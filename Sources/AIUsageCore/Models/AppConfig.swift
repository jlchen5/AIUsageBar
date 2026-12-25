import Foundation

public enum QuotaWindowDisplayPreference: String, Codable, CaseIterable, Sendable, Identifiable {
    case both = "both"
    case fiveHourOnly = "5h"
    case weeklyOnly = "weekly"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .both: return "同时显示 5h 与本周（推荐）"
        case .fiveHourOnly: return "仅显示 5 小时内 (5h)"
        case .weeklyOnly: return "仅显示本周 (周)"
        }
    }
}

public enum MenuBarLayoutMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case allSelected = "all_selected"
    case compactSummary = "compact_summary"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .allSelected: return "并排展示所有已选 AI 用量（推荐）"
        case .compactSummary: return "紧凑汇总（单图标 + 总计）"
        }
    }
}

public enum PrimaryMetricStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case amount = "amount"
    case percentage = "percentage"
    case both = "both"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .amount: return "显示金额 ($)"
        case .percentage: return "显示百分比 (%)"
        case .both: return "金额 + 百分比"
        }
    }

    public var shortLabel: String {
        switch self {
        case .amount: return "$"
        case .percentage: return "%"
        case .both: return "$·%"
        }
    }
}

public enum MenuBarDisplayMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case smartCostOrQuota = "smart"
    case todayCost = "today_cost"
    case primaryQuotaRemaining = "quota_remaining"
    case costAndQuota = "cost_and_quota"
    case remainingBalance = "remaining_balance"
    case todayTokens = "today_tokens"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .smartCostOrQuota: return "智能显示（今日费用 / 额度%）"
        case .todayCost: return "今日费用 ($)"
        case .primaryQuotaRemaining: return "主套餐剩余额度 (%)"
        case .costAndQuota: return "今日费用 + 剩余额度"
        case .remainingBalance: return "账户总余额 ($)"
        case .todayTokens: return "今日 Token 总量"
        }
    }
}

public enum SubscriptionCycle: String, Codable, CaseIterable, Sendable, Identifiable {
    case fiveHours = "5h"
    case daily = "daily"
    case weekly = "weekly"
    case monthly = "monthly"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fiveHours: return "每 5 小时"
        case .daily: return "每日"
        case .weekly: return "每周"
        case .monthly: return "每月"
        }
    }

    public func nextResetDate(from anchor: Date, now: Date = Date(), calendar: Calendar = .current) -> Date {
        switch self {
        case .fiveHours:
            var next = anchor.addingTimeInterval(5 * 3600)
            while next <= now {
                next = next.addingTimeInterval(5 * 3600)
            }
            return next
        case .daily:
            return calendar.nextDate(
                after: now,
                matching: DateComponents(hour: 0, minute: 0, second: 0),
                matchingPolicy: .nextTime
            ) ?? now.addingTimeInterval(24 * 3600)
        case .weekly:
            var next = anchor
            while next <= now {
                next = calendar.date(byAdding: .day, value: 7, to: next) ?? next.addingTimeInterval(7 * 86400)
            }
            return next
        case .monthly:
            let day = calendar.component(.day, from: anchor)
            let clampedDay = min(max(day, 1), 28)
            var comps = calendar.dateComponents([.year, .month], from: now)
            comps.day = clampedDay
            comps.hour = 0
            comps.minute = 0
            comps.second = 0
            if let candidate = calendar.date(from: comps), candidate > now {
                return candidate
            }
            if let nextMonth = calendar.date(byAdding: .month, value: 1, to: calendar.date(from: comps) ?? now) {
                return nextMonth
            }
            return now.addingTimeInterval(30 * 86400)
        }
    }
}

public struct RelayConfig: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var baseURL: String
    public var userId: String // Optional, needed by some New API /api/user/self deployments
    public var quotaPerDollar: Double // Standard One API / New API = 500_000
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        name: String = "中转站 (New API)",
        baseURL: String = "",
        userId: String = "",
        quotaPerDollar: Double = 500_000,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.userId = userId
        self.quotaPerDollar = quotaPerDollar
        self.isEnabled = isEnabled
    }

    public var keychainAccount: String {
        "relay_api_key_\(id)"
    }
}

public struct SubscriptionPlanConfig: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var providerLabel: String
    public var cycle: SubscriptionCycle
    public var quotaLimit: Double
    public var usedCount: Double
    public var unit: String
    public var cycleAnchorDate: Date
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        providerLabel: String = "订阅套餐",
        cycle: SubscriptionCycle = .monthly,
        quotaLimit: Double = 500,
        usedCount: Double = 0,
        unit: String = "次",
        cycleAnchorDate: Date = Date(),
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.providerLabel = providerLabel
        self.cycle = cycle
        self.quotaLimit = quotaLimit
        self.usedCount = usedCount
        self.unit = unit
        self.cycleAnchorDate = cycleAnchorDate
        self.isEnabled = isEnabled
    }
}

public struct AppConfig: Codable, Equatable, Sendable {
    // Menu bar & general settings
    public var hasPerformedInitialAutoDetect: Bool = false
    public var primaryMetricStyle: PrimaryMetricStyle = .amount
    public var quotaWindowDisplay: QuotaWindowDisplayPreference = .both
    public var menuBarLayoutMode: MenuBarLayoutMode = .allSelected
    public var menuBarDisplayMode: MenuBarDisplayMode = .smartCostOrQuota
    /// "auto" follows the active primary provider, "default" uses generic AIUsageBar icon, or a specific provider ID
    public var menuBarIconSource: String = "auto"
    public var autoSyncEnabled: Bool = true
    public var autoSyncLocalAPIs: Bool = true
    public var refreshIntervalSeconds: Int = 60
    public var refreshIntervalMinutes: Int = 1
    public var dailyBudgetUSD: Double = 20.0
    public var showZeroActivityProviders: Bool = true
    /// Provider IDs hidden from the top macOS menu bar strip (still visible inside the dropdown panel)
    public var hiddenFromMenuBarIDs: [String] = []
    /// Custom left-to-right display order for providers
    public var providerDisplayOrder: [String] = []
    /// Provider IDs or normalized relay base URLs explicitly disabled/deleted by the user,
    /// so background LocalAPIDiscovery never re-enables or re-adds them.
    public var ignoredAutoSyncKeys: [String] = []

    // Local CLI toggles
    public var enableClaudeCode: Bool = true
    public var claudeProjectsPath: String = "~/.claude/projects"
    public var enableCodexCLI: Bool = true
    public var codexSessionsPath: String = "~/.codex/sessions"
    public var enableGeminiCLI: Bool = true
    public var geminiSessionsPath: String = "~/.gemini/tmp"
    public var enableAntigravityCLI: Bool = true
    public var antigravityCLIPath: String = ""

    // Official API billing / balance toggles
    public var enableOpenAIBilling: Bool = false
    public var openAIMonthlyBudgetUSD: Double = 100.0
    public var enableAnthropicBilling: Bool = false
    public var anthropicMonthlyBudgetUSD: Double = 100.0
    public var enableGeminiAPI: Bool = false
    public var geminiGCPProjectId: String = ""
    public var geminiUseGcloudAuth: Bool = true
    public var geminiDailyRequestLimit: Int = 1500
    public var enableDeepSeek: Bool = false
    public var enableMoonshot: Bool = false

    // Aggregators & relays
    public var enableOpenRouter: Bool = false
    public var relays: [RelayConfig] = []

    // Cursor & custom subscription plans
    public var enableCursor: Bool = false
    public var cursorManualUsedRequests: Int = 0
    public var cursorManualMaxRequests: Int = 500
    public var customSubscriptions: [SubscriptionPlanConfig] = []

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case hasPerformedInitialAutoDetect
        case primaryMetricStyle
        case quotaWindowDisplay
        case menuBarLayoutMode
        case menuBarDisplayMode
        case menuBarIconSource
        case autoSyncEnabled
        case autoSyncLocalAPIs
        case refreshIntervalSeconds
        case refreshIntervalMinutes
        case dailyBudgetUSD
        case showZeroActivityProviders
        case hiddenFromMenuBarIDs
        case providerDisplayOrder
        case ignoredAutoSyncKeys
        case enableClaudeCode
        case claudeProjectsPath
        case enableCodexCLI
        case codexSessionsPath
        case enableGeminiCLI
        case geminiSessionsPath
        case enableAntigravityCLI
        case antigravityCLIPath
        case enableOpenAIBilling
        case openAIMonthlyBudgetUSD
        case enableAnthropicBilling
        case anthropicMonthlyBudgetUSD
        case enableGeminiAPI
        case geminiGCPProjectId
        case geminiUseGcloudAuth
        case geminiDailyRequestLimit
        case enableDeepSeek
        case enableMoonshot
        case enableOpenRouter
        case relays
        case enableCursor
        case cursorManualUsedRequests
        case cursorManualMaxRequests
        case customSubscriptions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.hasPerformedInitialAutoDetect = try c.decodeIfPresent(Bool.self, forKey: .hasPerformedInitialAutoDetect) ?? false
        self.primaryMetricStyle = try c.decodeIfPresent(PrimaryMetricStyle.self, forKey: .primaryMetricStyle) ?? .amount
        self.quotaWindowDisplay = try c.decodeIfPresent(QuotaWindowDisplayPreference.self, forKey: .quotaWindowDisplay) ?? .both
        self.menuBarLayoutMode = try c.decodeIfPresent(MenuBarLayoutMode.self, forKey: .menuBarLayoutMode) ?? .allSelected
        self.menuBarDisplayMode = try c.decodeIfPresent(MenuBarDisplayMode.self, forKey: .menuBarDisplayMode) ?? .smartCostOrQuota
        self.menuBarIconSource = try c.decodeIfPresent(String.self, forKey: .menuBarIconSource) ?? "auto"
        self.autoSyncEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoSyncEnabled) ?? true
        self.autoSyncLocalAPIs = try c.decodeIfPresent(Bool.self, forKey: .autoSyncLocalAPIs) ?? true
        let decodedMinutes = try c.decodeIfPresent(Int.self, forKey: .refreshIntervalMinutes) ?? 1
        self.refreshIntervalMinutes = decodedMinutes
        if let decodedSeconds = try c.decodeIfPresent(Int.self, forKey: .refreshIntervalSeconds) {
            self.refreshIntervalSeconds = decodedSeconds
        } else {
            self.refreshIntervalSeconds = decodedMinutes > 0 ? decodedMinutes * 60 : 60
        }
        self.dailyBudgetUSD = try c.decodeIfPresent(Double.self, forKey: .dailyBudgetUSD) ?? 20.0
        self.showZeroActivityProviders = try c.decodeIfPresent(Bool.self, forKey: .showZeroActivityProviders) ?? true
        self.hiddenFromMenuBarIDs = try c.decodeIfPresent([String].self, forKey: .hiddenFromMenuBarIDs) ?? []
        self.providerDisplayOrder = try c.decodeIfPresent([String].self, forKey: .providerDisplayOrder) ?? []
        self.ignoredAutoSyncKeys = try c.decodeIfPresent([String].self, forKey: .ignoredAutoSyncKeys) ?? []
        self.enableClaudeCode = try c.decodeIfPresent(Bool.self, forKey: .enableClaudeCode) ?? true
        self.claudeProjectsPath = try c.decodeIfPresent(String.self, forKey: .claudeProjectsPath) ?? "~/.claude/projects"
        self.enableCodexCLI = try c.decodeIfPresent(Bool.self, forKey: .enableCodexCLI) ?? true
        self.codexSessionsPath = try c.decodeIfPresent(String.self, forKey: .codexSessionsPath) ?? "~/.codex/sessions"
        self.enableGeminiCLI = try c.decodeIfPresent(Bool.self, forKey: .enableGeminiCLI) ?? true
        self.geminiSessionsPath = try c.decodeIfPresent(String.self, forKey: .geminiSessionsPath) ?? "~/.gemini/tmp"
        self.enableAntigravityCLI = try c.decodeIfPresent(Bool.self, forKey: .enableAntigravityCLI) ?? true
        self.antigravityCLIPath = try c.decodeIfPresent(String.self, forKey: .antigravityCLIPath) ?? ""
        self.enableOpenAIBilling = try c.decodeIfPresent(Bool.self, forKey: .enableOpenAIBilling) ?? false
        self.openAIMonthlyBudgetUSD = try c.decodeIfPresent(Double.self, forKey: .openAIMonthlyBudgetUSD) ?? 100.0
        self.enableAnthropicBilling = try c.decodeIfPresent(Bool.self, forKey: .enableAnthropicBilling) ?? false
        self.anthropicMonthlyBudgetUSD = try c.decodeIfPresent(Double.self, forKey: .anthropicMonthlyBudgetUSD) ?? 100.0
        self.enableGeminiAPI = try c.decodeIfPresent(Bool.self, forKey: .enableGeminiAPI) ?? false
        self.geminiGCPProjectId = try c.decodeIfPresent(String.self, forKey: .geminiGCPProjectId) ?? ""
        self.geminiUseGcloudAuth = try c.decodeIfPresent(Bool.self, forKey: .geminiUseGcloudAuth) ?? true
        self.geminiDailyRequestLimit = try c.decodeIfPresent(Int.self, forKey: .geminiDailyRequestLimit) ?? 1500
        self.enableDeepSeek = try c.decodeIfPresent(Bool.self, forKey: .enableDeepSeek) ?? false
        self.enableMoonshot = try c.decodeIfPresent(Bool.self, forKey: .enableMoonshot) ?? false
        self.enableOpenRouter = try c.decodeIfPresent(Bool.self, forKey: .enableOpenRouter) ?? false
        self.relays = try c.decodeIfPresent([RelayConfig].self, forKey: .relays) ?? []
        self.enableCursor = try c.decodeIfPresent(Bool.self, forKey: .enableCursor) ?? false
        self.cursorManualUsedRequests = try c.decodeIfPresent(Int.self, forKey: .cursorManualUsedRequests) ?? 0
        self.cursorManualMaxRequests = try c.decodeIfPresent(Int.self, forKey: .cursorManualMaxRequests) ?? 500
        self.customSubscriptions = try c.decodeIfPresent([SubscriptionPlanConfig].self, forKey: .customSubscriptions) ?? []
    }

    public static let defaultKeychainOpenAIAdminKey = "openai_admin_api_key"
    public static let defaultKeychainAnthropicAdminKey = "anthropic_admin_api_key"
    public static let defaultKeychainGeminiAPIKey = "gemini_api_key"
    public static let defaultKeychainGeminiGCPToken = "gemini_gcp_access_token"
    public static let defaultKeychainDeepSeekKey = "deepseek_api_key"
    public static let defaultKeychainMoonshotKey = "moonshot_api_key"
    public static let defaultKeychainOpenRouterKey = "openrouter_api_key"
    public static let defaultKeychainCursorCookie = "cursor_session_cookie"
}

public final class ConfigStore: Sendable {
    private let defaultsKey = "com.aiusagebar.config.v1"

    public init() {}

    public func load() -> AppConfig {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let config = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return AppConfig()
        }
        return config
    }

    public func save(_ config: AppConfig) {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}
