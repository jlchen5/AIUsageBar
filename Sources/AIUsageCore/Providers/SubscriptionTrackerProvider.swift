import Foundation

public struct SubscriptionTrackerProvider: UsageProvider {
    public let id: String
    public let name: String
    public let category: ProviderCategory = .subscription

    private let plan: SubscriptionPlanConfig
    private let calendar: Calendar

    public init(plan: SubscriptionPlanConfig, calendar: Calendar = .current) {
        self.id = "sub_\(plan.id)"
        self.name = plan.name.isEmpty ? "自定义订阅" : plan.name
        self.plan = plan
        self.calendar = calendar
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        let limit = max(plan.quotaLimit, 1)
        let used = max(0, plan.usedCount)
        let resetsAt = plan.cycle.nextResetDate(from: plan.cycleAnchorDate, now: now, calendar: calendar)

        let quota = QuotaWindow(
            id: "\(id)_cycle",
            label: "\(plan.cycle.displayName)额度",
            used: used,
            limit: limit,
            unit: plan.unit,
            resetsAt: resetsAt
        )

        let usedDisplay = plan.unit == "%" ? "\(Int(used))%" : "\(Int(used)) / \(Int(limit)) \(plan.unit)"

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "gauge.with.dots.needle.67percent",
            accentHex: "#8B5CF6",
            status: .ready,
            updatedAt: now,
            quotas: [quota],
            subtitle: "\(plan.providerLabel) · 已用 \(usedDisplay)",
            footnote: UsageFormatter.relativeReset(resetsAt, now: now)
        )
    }
}
