import Foundation

public enum UsageAlertLevel: Equatable, Sendable {
    case normal
    case warning
    case critical
}

public struct MenuBarProviderItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let brand: BrandIdentity
    public let valueText: String
    public let alertLevel: UsageAlertLevel

    public init(id: String, name: String, brand: BrandIdentity, valueText: String, alertLevel: UsageAlertLevel) {
        self.id = id
        self.name = name
        self.brand = brand
        self.valueText = valueText
        self.alertLevel = alertLevel
    }
}

public struct AggregatedUsageReport: Equatable, Sendable {
    public let snapshots: [ProviderUsageSnapshot]
    public let updatedAt: Date
    public let totalTodayCostUSD: Double
    public let totalMonthCostUSD: Double
    public let totalRemainingBalanceUSD: Double?
    public let totalTodayTokens: Int
    public let combinedSevenDayHistory: [DailySpendPoint]
    public let primaryQuota: QuotaWindow?

    public init(
        snapshots: [ProviderUsageSnapshot],
        updatedAt: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.snapshots = snapshots
        self.updatedAt = updatedAt

        var todayCost = 0.0
        var monthCost = 0.0
        var balanceSum = 0.0
        var hasBalance = false
        var todayTokens = 0

        var dailyMap: [String: (cost: Double, tokens: Int)] = [:]
        var chosenQuota: QuotaWindow?

        for snap in snapshots {
            guard snap.status.isHealthy else { continue }
            if let c = snap.todayCostUSD {
                todayCost += c
            }
            if let m = snap.monthCostUSD {
                monthCost += m
            }
            if let b = snap.remainingBalanceUSD {
                balanceSum += b
                hasBalance = true
            }
            if let t = snap.todayTokens {
                todayTokens += t.totalTokens
            }

            for point in snap.dailyHistory {
                let prev = dailyMap[point.dateKey] ?? (0.0, 0)
                dailyMap[point.dateKey] = (prev.cost + point.costUSD, prev.tokens + point.tokens)
            }

            // Prefer subscription or rate-limit quotas first as the menu bar primary quota
            if chosenQuota == nil, let q = snap.primaryQuota, snap.category == .subscription || snap.id == "codex_cli" {
                chosenQuota = q
            }
        }

        if chosenQuota == nil {
            chosenQuota = snapshots.first(where: { $0.status.isHealthy && $0.primaryQuota != nil })?.primaryQuota
        }

        self.totalTodayCostUSD = todayCost
        self.totalMonthCostUSD = monthCost
        self.totalRemainingBalanceUSD = hasBalance ? balanceSum : nil
        self.totalTodayTokens = todayTokens
        self.combinedSevenDayHistory = ClaudeCodeProvider.buildSevenDayHistory(from: dailyMap, now: updatedAt, calendar: calendar)
        self.primaryQuota = chosenQuota
    }

    public func remainingPercentValue(dailyBudgetUSD: Double) -> Double? {
        if let quota = primaryQuota {
            return quota.remainingFraction
        }
        if dailyBudgetUSD > 0 {
            return max(0, 1.0 - (totalTodayCostUSD / dailyBudgetUSD))
        }
        return nil
    }

    public func menuBarText(
        style: PrimaryMetricStyle,
        mode: MenuBarDisplayMode = .smartCostOrQuota,
        dailyBudgetUSD: Double = 20.0
    ) -> String {
        // Explicit secondary modes override primary style when selected
        switch mode {
        case .remainingBalance:
            if let bal = totalRemainingBalanceUSD {
                return UsageFormatter.compactCurrency(bal)
            }
            return "$--"
        case .todayTokens:
            return UsageFormatter.tokens(totalTodayTokens)
        case .todayCost:
            return UsageFormatter.compactCurrency(totalTodayCostUSD)
        case .primaryQuotaRemaining:
            if let rem = remainingPercentValue(dailyBudgetUSD: dailyBudgetUSD) {
                return UsageFormatter.percent(rem)
            }
            return "--%"
        case .costAndQuota:
            let costStr = UsageFormatter.compactCurrency(totalTodayCostUSD)
            if let rem = remainingPercentValue(dailyBudgetUSD: dailyBudgetUSD) {
                return "\(costStr) · \(UsageFormatter.percent(rem))"
            }
            return costStr
        case .smartCostOrQuota:
            let costStr = UsageFormatter.compactCurrency(totalTodayCostUSD)
            let pctStr = remainingPercentValue(dailyBudgetUSD: dailyBudgetUSD).map { UsageFormatter.percent($0) }
            switch style {
            case .amount:
                if totalTodayCostUSD > 0 { return costStr }
                if let bal = totalRemainingBalanceUSD { return UsageFormatter.compactCurrency(bal) }
                return costStr
            case .percentage:
                return pctStr ?? "--%"
            case .both:
                if let pctStr {
                    return "\(costStr) · \(pctStr)"
                }
                return costStr
            }
        }
    }

    public func menuBarText(mode: MenuBarDisplayMode, dailyBudgetUSD: Double = 20.0) -> String {
        switch mode {
        case .smartCostOrQuota:
            if totalTodayCostUSD > 0 {
                return UsageFormatter.compactCurrency(totalTodayCostUSD)
            }
            if let quota = primaryQuota {
                return UsageFormatter.percent(quota.remainingFraction)
            }
            if let bal = totalRemainingBalanceUSD {
                return UsageFormatter.compactCurrency(bal)
            }
            return "$0.00"

        case .todayCost:
            return UsageFormatter.compactCurrency(totalTodayCostUSD)

        case .primaryQuotaRemaining:
            if let rem = remainingPercentValue(dailyBudgetUSD: dailyBudgetUSD) {
                return UsageFormatter.percent(rem)
            }
            return "--%"

        case .costAndQuota:
            let costStr = UsageFormatter.compactCurrency(totalTodayCostUSD)
            if let rem = remainingPercentValue(dailyBudgetUSD: dailyBudgetUSD) {
                return "\(costStr) · \(UsageFormatter.percent(rem))"
            }
            return costStr

        case .remainingBalance:
            if let bal = totalRemainingBalanceUSD {
                return UsageFormatter.compactCurrency(bal)
            }
            return "$--"

        case .todayTokens:
            return UsageFormatter.tokens(totalTodayTokens)
        }
    }

    public func activeBrand(
        style: PrimaryMetricStyle,
        mode: MenuBarDisplayMode,
        iconSource: String = "auto"
    ) -> BrandIdentity {
        if iconSource == "default" {
            return .generic
        }
        if iconSource != "auto" {
            if let pinned = snapshots.first(where: { $0.id == iconSource }) {
                return pinned.brand
            }
            if let byBrand = BrandIdentity(rawValue: iconSource) {
                return byBrand
            }
        }

        let healthy = snapshots.filter { $0.status.isHealthy }
        let pool = healthy.isEmpty ? snapshots : healthy

        // Match the provider that actually supplies the metric shown in the menu bar
        if mode == .primaryQuotaRemaining || (mode == .smartCostOrQuota && style == .percentage) {
            if let qSnap = pool.first(where: { $0.primaryQuota != nil && ($0.category == .subscription || $0.id == "codex_cli") }) {
                return qSnap.brand
            }
            if let qSnap = pool.first(where: { $0.primaryQuota != nil }) {
                return qSnap.brand
            }
        }

        if mode == .remainingBalance {
            if let balSnap = pool.max(by: { ($0.remainingBalanceUSD ?? -1) < ($1.remainingBalanceUSD ?? -1) }),
               balSnap.remainingBalanceUSD != nil {
                return balSnap.brand
            }
        }

        if mode == .todayTokens {
            if let tokSnap = pool.max(by: { ($0.todayTokens?.totalTokens ?? 0) < ($1.todayTokens?.totalTokens ?? 0) }),
               (tokSnap.todayTokens?.totalTokens ?? 0) > 0 {
                return tokSnap.brand
            }
        }

        // Default: provider with highest today spend, else highest 30-day spend, else first healthy provider
        if let topToday = pool.max(by: { ($0.todayCostUSD ?? 0) < ($1.todayCostUSD ?? 0) }),
           (topToday.todayCostUSD ?? 0) > 0 {
            return topToday.brand
        }
        if let topMonth = pool.max(by: { ($0.monthCostUSD ?? 0) < ($1.monthCostUSD ?? 0) }),
           (topMonth.monthCostUSD ?? 0) > 0 {
            return topMonth.brand
        }
        if let firstQuota = pool.first(where: { $0.primaryQuota != nil }) {
            return firstQuota.brand
        }
        if let firstHealthy = healthy.first {
            return firstHealthy.brand
        }
        if let firstAny = snapshots.first {
            return firstAny.brand
        }
        return .generic
    }

    public func orderedSnapshots(customOrder: [String]) -> [ProviderUsageSnapshot] {
        guard !customOrder.isEmpty else { return snapshots }
        let orderIndex = Dictionary(uniqueKeysWithValues: customOrder.enumerated().map { ($0.element, $0.offset) })
        return snapshots.enumerated().sorted { lhs, rhs in
            let lRank = orderIndex[lhs.element.id] ?? (customOrder.count + lhs.offset)
            let rRank = orderIndex[rhs.element.id] ?? (customOrder.count + rhs.offset)
            return lRank < rRank
        }.map(\.element)
    }

    public func menuBarItems(
        style: PrimaryMetricStyle,
        dailyBudgetUSD: Double,
        quotaWindowDisplay: QuotaWindowDisplayPreference = .both,
        hiddenIDs: Set<String> = [],
        customOrder: [String] = []
    ) -> [MenuBarProviderItem] {
        let ordered = orderedSnapshots(customOrder: customOrder)
        let visible = ordered.filter { snap in
            if hiddenIDs.contains(snap.id) { return false }
            if snap.id.hasPrefix("antigravity_") && hiddenIDs.contains("antigravity_cli") {
                return false
            }
            return true
        }

        return visible.map { snap in
            let text = Self.compactMetricText(
                for: snap,
                style: style,
                dailyBudgetUSD: dailyBudgetUSD,
                quotaWindowDisplay: quotaWindowDisplay
            )
            let alert = Self.snapshotAlertLevel(for: snap, dailyBudgetUSD: dailyBudgetUSD)
            return MenuBarProviderItem(
                id: snap.id,
                name: snap.name,
                brand: snap.brand,
                valueText: text,
                alertLevel: alert
            )
        }
    }

    public static func compactMetricText(
        for snap: ProviderUsageSnapshot,
        style: PrimaryMetricStyle,
        dailyBudgetUSD: Double,
        quotaWindowDisplay: QuotaWindowDisplayPreference = .both
    ) -> String {
        switch snap.status {
        case .notConfigured:
            return "未配"
        case .error:
            return "!"
        case .noData:
            return style == .percentage ? "--" : "$0"
        case .ready:
            break
        }

        // Format explicit 5h / Weekly quota labels when time-windowed quotas exist
        let fiveHourQuota = snap.quotas.first(where: \.isFiveHourWindow)
        let weeklyQuota = snap.quotas.first(where: \.isWeeklyWindow)
        let explicitQuotaText: String? = {
            if let q5 = fiveHourQuota, let qw = weeklyQuota {
                switch quotaWindowDisplay {
                case .both:
                    return "5h \(UsageFormatter.percent(q5.remainingFraction))·周 \(UsageFormatter.percent(qw.remainingFraction))"
                case .fiveHourOnly:
                    return "5h \(UsageFormatter.percent(q5.remainingFraction))"
                case .weeklyOnly:
                    return "周 \(UsageFormatter.percent(qw.remainingFraction))"
                }
            }
            if let q = snap.primaryQuota {
                let tag = q.shortWindowTag
                let pct = UsageFormatter.percent(q.remainingFraction)
                return tag.isEmpty ? pct : "\(tag) \(pct)"
            }
            return nil
        }()

        let pctFraction: Double? = {
            if let q = snap.primaryQuota { return q.remainingFraction }
            if let bal = snap.remainingBalanceUSD, let total = snap.totalCreditUSD, total > 0 {
                return min(max(bal / total, 0), 1)
            }
            if let today = snap.todayCostUSD, dailyBudgetUSD > 0 {
                return max(0, 1.0 - (today / dailyBudgetUSD))
            }
            return nil
        }()

        let amountStr: String? = {
            if snap.category == .aggregatorRelay, let bal = snap.remainingBalanceUSD {
                return UsageFormatter.compactCurrency(bal)
            }
            if let today = snap.todayCostUSD {
                return UsageFormatter.compactCurrency(today)
            }
            if let bal = snap.remainingBalanceUSD {
                return UsageFormatter.compactCurrency(bal)
            }
            return nil
        }()

        switch style {
        case .amount:
            if let amountStr { return amountStr }
            if let explicitQuotaText { return explicitQuotaText }
            if let pctFraction { return UsageFormatter.percent(pctFraction) }
            return "OK"
        case .percentage:
            if let explicitQuotaText { return explicitQuotaText }
            if let pctFraction { return UsageFormatter.percent(pctFraction) }
            if let amountStr { return amountStr }
            return "OK"
        case .both:
            if let amountStr, let explicitQuotaText {
                return "\(amountStr)·\(explicitQuotaText)"
            }
            if let amountStr, let pctFraction {
                return "\(amountStr)·\(UsageFormatter.percent(pctFraction))"
            }
            if let explicitQuotaText { return explicitQuotaText }
            if let amountStr { return amountStr }
            if let pctFraction { return UsageFormatter.percent(pctFraction) }
            return "OK"
        }
    }

    private static func snapshotAlertLevel(for snap: ProviderUsageSnapshot, dailyBudgetUSD: Double) -> UsageAlertLevel {
        if case .error = snap.status { return .critical }
        var usedFraction = 0.0
        if let q = snap.primaryQuota {
            usedFraction = max(usedFraction, q.usedFraction)
        }
        if let today = snap.todayCostUSD, dailyBudgetUSD > 0 {
            usedFraction = max(usedFraction, today / dailyBudgetUSD)
        }
        if usedFraction >= 0.95 { return .critical }
        if usedFraction >= 0.80 { return .warning }
        return .normal
    }

    public func alertLevel(dailyBudgetUSD: Double) -> UsageAlertLevel {
        var maxUsageFraction = 0.0
        if dailyBudgetUSD > 0 {
            maxUsageFraction = max(maxUsageFraction, totalTodayCostUSD / dailyBudgetUSD)
        }
        if let quota = primaryQuota {
            maxUsageFraction = max(maxUsageFraction, quota.usedFraction)
        }
        if maxUsageFraction >= 0.95 {
            return .critical
        }
        if maxUsageFraction >= 0.80 {
            return .warning
        }
        return .normal
    }
}

public final class UsageEngine: Sendable {
    private let secretStore: SecretStoring
    private let httpClient: HTTPFetching

    public init(
        secretStore: SecretStoring = KeychainStore(),
        httpClient: HTTPFetching = URLSessionHTTPClient()
    ) {
        self.secretStore = secretStore
        self.httpClient = httpClient
    }

    public func buildProviders(from config: AppConfig) -> [any UsageProvider] {
        var providers: [any UsageProvider] = []

        if config.enableClaudeCode {
            providers.append(ClaudeCodeProvider(projectsPath: config.claudeProjectsPath))
        }
        if config.enableCodexCLI {
            providers.append(CodexCLIProvider(sessionsPath: config.codexSessionsPath))
        }
        if config.enableGeminiCLI {
            providers.append(GeminiCLIProvider(sessionsRootPath: config.geminiSessionsPath))
        }
        if config.enableAntigravityCLI {
            providers.append(AntigravityCLIProvider(customBinaryPath: config.antigravityCLIPath))
        }
        if config.enableOpenAIBilling {
            let key = secretStore.load(account: AppConfig.defaultKeychainOpenAIAdminKey)
            providers.append(OpenAIBillingProvider(
                apiKey: key,
                monthlyBudgetUSD: config.openAIMonthlyBudgetUSD,
                httpClient: httpClient
            ))
        }
        if config.enableAnthropicBilling {
            let key = secretStore.load(account: AppConfig.defaultKeychainAnthropicAdminKey)
            providers.append(AnthropicBillingProvider(
                adminKey: key,
                monthlyBudgetUSD: config.anthropicMonthlyBudgetUSD,
                httpClient: httpClient
            ))
        }
        if config.enableGeminiAPI {
            let key = secretStore.load(account: AppConfig.defaultKeychainGeminiAPIKey)
            let token = secretStore.load(account: AppConfig.defaultKeychainGeminiGCPToken)
            providers.append(GeminiAPIProvider(
                apiKey: key,
                gcpProjectId: config.geminiGCPProjectId,
                gcpAccessToken: token,
                useGcloudCLIAuth: config.geminiUseGcloudAuth,
                dailyRequestLimit: config.geminiDailyRequestLimit,
                httpClient: httpClient
            ))
        }
        if config.enableDeepSeek {
            let key = secretStore.load(account: AppConfig.defaultKeychainDeepSeekKey)
            providers.append(DeepSeekProvider(apiKey: key, httpClient: httpClient))
        }
        if config.enableMoonshot {
            let key = secretStore.load(account: AppConfig.defaultKeychainMoonshotKey)
            providers.append(MoonshotProvider(apiKey: key, httpClient: httpClient))
        }
        if config.enableOpenRouter {
            let key = secretStore.load(account: AppConfig.defaultKeychainOpenRouterKey)
            providers.append(OpenRouterProvider(apiKey: key, httpClient: httpClient))
        }
        for relay in config.relays where relay.isEnabled {
            let key = secretStore.load(account: relay.keychainAccount)
            providers.append(RelayAPIProvider(config: relay, apiKey: key, httpClient: httpClient))
        }
        if config.enableCursor {
            let cookie = secretStore.load(account: AppConfig.defaultKeychainCursorCookie)
            providers.append(CursorProvider(
                sessionCookie: cookie,
                manualUsedRequests: config.cursorManualUsedRequests,
                manualMaxRequests: config.cursorManualMaxRequests,
                httpClient: httpClient
            ))
        }
        for plan in config.customSubscriptions where plan.isEnabled {
            providers.append(SubscriptionTrackerProvider(plan: plan))
        }

        return providers
    }

    public func refresh(config: AppConfig, now: Date = Date()) async -> AggregatedUsageReport {
        let providers = buildProviders(from: config)
        guard !providers.isEmpty else {
            return AggregatedUsageReport(snapshots: [], updatedAt: now)
        }

        let orderedResults: [(Int, ProviderUsageSnapshot)] = await withTaskGroup(of: (Int, ProviderUsageSnapshot).self) { group in
            for (index, provider) in providers.enumerated() {
                group.addTask {
                    let snapshot = await provider.fetchUsage(now: now)
                    return (index, snapshot)
                }
            }
            var collected: [(Int, ProviderUsageSnapshot)] = []
            for await item in group {
                collected.append(item)
            }
            return collected.sorted { $0.0 < $1.0 }
        }

        return AggregatedUsageReport(
            snapshots: orderedResults.map(\.1),
            updatedAt: now
        )
    }
}
