import SwiftUI
import AppKit
import AIUsageCore

struct DashboardView: View {
    @Bindable var viewModel: UsageViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var expandedProviderIDs: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    heroSummaryCard

                    if hasDailyChartData {
                        SevenDaySpendChart(points: viewModel.report.combinedSevenDayHistory)
                    }

                    if viewModel.availableCategories.count > 1 {
                        categoryFilterBar
                    }

                    if viewModel.filteredSnapshots.isEmpty {
                        emptyStateCard
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(viewModel.filteredSnapshots) { snapshot in
                                ProviderCardView(
                                    snapshot: snapshot,
                                    metricStyle: viewModel.config.primaryMetricStyle,
                                    dailyBudgetUSD: viewModel.config.dailyBudgetUSD,
                                    isExpanded: expandedProviderIDs.contains(snapshot.id),
                                    isManualEditable: viewModel.isManualEditable(snapshotId: snapshot.id),
                                    onToggleExpand: {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            if expandedProviderIDs.contains(snapshot.id) {
                                                expandedProviderIDs.remove(snapshot.id)
                                            } else {
                                                expandedProviderIDs.insert(snapshot.id)
                                            }
                                        }
                                    },
                                    onAdjustManual: { delta in
                                        viewModel.adjustSubscriptionUsage(snapshotId: snapshot.id, delta: delta)
                                    },
                                    onResetManual: {
                                        viewModel.resetSubscriptionUsage(snapshotId: snapshot.id)
                                    }
                                )
                            }
                        }
                    }
                }
                .padding(12)
            }
            .frame(maxHeight: 490)

            Divider()
            footerBar
        }
        .onAppear {
            Task {
                await viewModel.refreshIfStale()
            }
        }
    }

    private var hasDailyChartData: Bool {
        viewModel.report.combinedSevenDayHistory.contains { $0.costUSD > 0 }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            BrandIconView(brand: viewModel.activeBrand, size: 18)

            Text("AI 用量监控")
                .font(.system(size: 14, weight: .semibold))

            Spacer()

            // Quick switch between Amount ($), Percentage (%), or Both
            HStack(spacing: 2) {
                ForEach(PrimaryMetricStyle.allCases) { style in
                    Button {
                        viewModel.setMetricStyle(style)
                    } label: {
                        Text(style.shortLabel)
                            .font(.system(size: 10, weight: viewModel.config.primaryMetricStyle == style ? .bold : .medium, design: .rounded))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule().fill(
                                    viewModel.config.primaryMetricStyle == style
                                        ? Color.accentColor.opacity(0.2)
                                        : Color.clear
                                )
                            )
                            .foregroundStyle(viewModel.config.primaryMetricStyle == style ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(style.displayName)
                }
            }
            .padding(2)
            .background(Capsule().fill(Color.primary.opacity(0.06)))

            Button {
                Task { await viewModel.refreshNow() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
                    .rotationEffect(.degrees(viewModel.isRefreshing ? 360 : 0))
                    .animation(
                        viewModel.isRefreshing ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default,
                        value: viewModel.isRefreshing
                    )
            }
            .buttonStyle(.borderless)
            .help("立即刷新")

            Button {
                openSettingsWindow()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(.borderless)
            .help("打开设置")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var heroSummaryCard: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("今日总消耗")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(UsageFormatter.currency(viewModel.report.totalTodayCostUSD))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if viewModel.report.totalTodayTokens > 0 {
                        Text("\(UsageFormatter.tokens(viewModel.report.totalTodayTokens)) tokens")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("本月累计 \(UsageFormatter.currency(viewModel.report.totalMonthCostUSD))")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    if let quota = viewModel.report.primaryQuota {
                        HStack(spacing: 4) {
                            WindowBadgePill(quota: quota)
                            Text("主套餐剩余")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        Text(UsageFormatter.percent(quota.remainingFraction))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(progressColor(for: quota.usedFraction))
                        Text(quota.label)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else if viewModel.config.dailyBudgetUSD > 0 && viewModel.config.primaryMetricStyle != .amount {
                        let rem = max(0, 1.0 - (viewModel.report.totalTodayCostUSD / viewModel.config.dailyBudgetUSD))
                        Text("今日预算剩余")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(UsageFormatter.percent(rem))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(progressColor(for: 1.0 - rem))
                        Text("日预算 \(UsageFormatter.currency(viewModel.config.dailyBudgetUSD))")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    } else if let balance = viewModel.report.totalRemainingBalanceUSD {
                        Text("聚合/中转余额")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(UsageFormatter.currency(balance))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.green)
                        Text("可用余额总计")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("本月累计")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(UsageFormatter.currency(viewModel.report.totalMonthCostUSD))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("已启用 \(viewModel.report.snapshots.count) 项")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if viewModel.config.dailyBudgetUSD > 0 {
                let fraction = min(viewModel.report.totalTodayCostUSD / viewModel.config.dailyBudgetUSD, 1.0)
                VStack(spacing: 4) {
                    HStack {
                        Text("今日预算进度")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(UsageFormatter.currency(viewModel.report.totalTodayCostUSD)) / \(UsageFormatter.currency(viewModel.config.dailyBudgetUSD))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    UsageProgressBar(fraction: fraction, tint: progressColor(for: fraction))
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.7)
        )
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                FilterChip(title: "全部", isSelected: viewModel.selectedCategory == nil) {
                    viewModel.selectedCategory = nil
                }
                ForEach(viewModel.availableCategories) { category in
                    FilterChip(title: category.displayName, isSelected: viewModel.selectedCategory == category) {
                        viewModel.selectedCategory = category
                    }
                }
            }
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
            Text("暂无监控项")
                .font(.system(size: 13, weight: .medium))
            Text("点击右上角设置图标，启用本地 CLI、官方 API、中转站或订阅套餐。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("前往配置") {
                openSettingsWindow()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    private var footerBar: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(viewModel.config.autoSyncEnabled ? Color.green : Color.secondary)
                .frame(width: 6, height: 6)
            Text("\(viewModel.autoSyncSummaryText) · \(timeString(viewModel.report.updatedAt))")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            Button("展示管理") {
                openSettingsWindow(tab: .display)
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11, weight: .medium))

            Text("·")
                .foregroundStyle(.quaternary)

            Button("设置") {
                openSettingsWindow(tab: .general)
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11))

            Text("·")
                .foregroundStyle(.quaternary)

            Button("退出") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func openSettingsWindow(tab: SettingsTab = .display) {
        dismiss()
        DispatchQueue.main.async {
            SettingsWindowController.shared.show(viewModel: viewModel, initialTab: tab)
        }
    }

    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}

struct ProviderCardView: View {
    let snapshot: ProviderUsageSnapshot
    let metricStyle: PrimaryMetricStyle
    let dailyBudgetUSD: Double
    let isExpanded: Bool
    let isManualEditable: Bool
    let onToggleExpand: () -> Void
    let onAdjustManual: (Double) -> Void
    let onResetManual: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onToggleExpand) {
                HStack(spacing: 10) {
                    BrandIconView(brand: snapshot.brand, size: 30)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(snapshot.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if !snapshot.status.isHealthy {
                                Text(snapshot.status.badgeText)
                                    .font(.system(size: 9, weight: .medium))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(statusBadgeColor.opacity(0.15), in: Capsule())
                                    .foregroundStyle(statusBadgeColor)
                            }
                        }

                        if let subtitle = snapshot.subtitle {
                            Text(subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(primaryMetricValue)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        Text(primaryMetricCaption)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Status notice if error / unconfigured / noData
            switch snapshot.status {
            case .ready:
                EmptyView()
            case .notConfigured(let msg), .noData(let msg), .error(let msg):
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundStyle(statusBadgeColor)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Quota bars with explicit 5h / Weekly window badges
            if !snapshot.quotas.isEmpty {
                VStack(spacing: 7) {
                    ForEach(snapshot.quotas) { quota in
                        VStack(spacing: 3.5) {
                            HStack(spacing: 6) {
                                WindowBadgePill(quota: quota)
                                Text(quota.label)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .lineLimit(1)
                                Spacer()
                                Text(quotaDetailText(quota))
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            UsageProgressBar(
                                fraction: quota.usedFraction,
                                tint: progressColor(for: quota.usedFraction)
                            )
                            if let resetsAt = quota.resetsAt {
                                HStack {
                                    Spacer()
                                    Text(UsageFormatter.relativeReset(resetsAt))
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                }
            }

            // Quick manual adjustment buttons for custom subscriptions / manual Cursor mode
            if isManualEditable && snapshot.status.isHealthy {
                HStack(spacing: 6) {
                    Text("快捷计数:")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Button("-1") { onAdjustManual(-1) }
                        .controlSize(.mini)
                    Button("+1") { onAdjustManual(1) }
                        .controlSize(.mini)
                    Button("+10") { onAdjustManual(10) }
                        .controlSize(.mini)
                    Spacer()
                    Button("清零") { onResetManual() }
                        .controlSize(.mini)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.bordered)
            }

            // Expanded breakdown
            if isExpanded {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    if let todayTokens = snapshot.todayTokens, todayTokens.totalTokens > 0 {
                        HStack {
                            Text("今日 Token")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("入 \(UsageFormatter.tokens(todayTokens.inputTokens)) · 出 \(UsageFormatter.tokens(todayTokens.outputTokens)) · 缓存 \(UsageFormatter.tokens(todayTokens.cacheReadTokens + todayTokens.cacheCreationTokens))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }

                    if !snapshot.modelsToday.isEmpty {
                        Text("今日模型明细")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        ForEach(snapshot.modelsToday.prefix(5)) { item in
                            HStack {
                                Text(item.modelName)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(UsageFormatter.tokens(item.tokens.totalTokens))")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Text(UsageFormatter.currency(item.costUSD))
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .frame(width: 56, alignment: .trailing)
                            }
                        }
                    }

                    if let balance = snapshot.remainingBalanceUSD, let total = snapshot.totalCreditUSD {
                        HStack {
                            Text("额度总览")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("剩余 \(UsageFormatter.currency(balance)) / 总额 \(UsageFormatter.currency(total))")
                                .font(.system(size: 10.5, design: .monospaced))
                        }
                    }

                    if let footnote = snapshot.footnote {
                        Text(footnote)
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.07), lineWidth: 0.6)
        )
    }

    private var resolvedPercentFraction: Double? {
        if let quota = snapshot.primaryQuota {
            return quota.remainingFraction
        }
        if let bal = snapshot.remainingBalanceUSD, let total = snapshot.totalCreditUSD, total > 0 {
            return min(max(bal / total, 0), 1)
        }
        if let today = snapshot.todayCostUSD, dailyBudgetUSD > 0 {
            return max(0, 1.0 - (today / dailyBudgetUSD))
        }
        return nil
    }

    private var resolvedAmountText: String? {
        if snapshot.category == .aggregatorRelay, let bal = snapshot.remainingBalanceUSD {
            return UsageFormatter.currency(bal)
        }
        if let today = snapshot.todayCostUSD {
            return UsageFormatter.currency(today)
        }
        if let bal = snapshot.remainingBalanceUSD {
            return UsageFormatter.currency(bal)
        }
        return nil
    }

    private var primaryMetricValue: String {
        if !snapshot.status.isHealthy {
            return "--"
        }
        switch metricStyle {
        case .percentage:
            if let pct = resolvedPercentFraction {
                return UsageFormatter.percent(pct)
            }
            return resolvedAmountText ?? "--"
        case .amount:
            if let amount = resolvedAmountText {
                return amount
            }
            if let pct = resolvedPercentFraction {
                return UsageFormatter.percent(pct)
            }
            return "--"
        case .both:
            if let amount = resolvedAmountText, let pct = resolvedPercentFraction {
                return "\(amount) · \(UsageFormatter.percent(pct))"
            }
            if let amount = resolvedAmountText {
                return amount
            }
            if let pct = resolvedPercentFraction {
                return UsageFormatter.percent(pct)
            }
            return "--"
        }
    }

    private var primaryMetricCaption: String {
        if !snapshot.status.isHealthy {
            return snapshot.status.badgeText
        }
        switch metricStyle {
        case .percentage:
            if let q = snapshot.primaryQuota {
                return "\(q.displayWindowBadge)剩余"
            }
            if snapshot.totalCreditUSD != nil {
                return "剩余额度"
            }
            if snapshot.todayCostUSD != nil && dailyBudgetUSD > 0 {
                return "日预算剩余"
            }
            return "状态"
        case .amount:
            if snapshot.category == .aggregatorRelay && snapshot.remainingBalanceUSD != nil {
                return "剩余余额"
            }
            if snapshot.todayCostUSD != nil {
                return "今日消耗"
            }
            if let q = snapshot.primaryQuota {
                return "\(q.displayWindowBadge)剩余"
            }
            return "状态"
        case .both:
            if snapshot.category == .aggregatorRelay && snapshot.remainingBalanceUSD != nil {
                return "余额 · 剩余%"
            }
            if snapshot.todayCostUSD != nil {
                return "今日 · 剩余%"
            }
            if let q = snapshot.primaryQuota {
                return "\(q.displayWindowBadge)剩余"
            }
            return "剩余额度"
        }
    }

    private var statusBadgeColor: Color {
        switch snapshot.status {
        case .ready: return .green
        case .notConfigured: return .orange
        case .noData: return .secondary
        case .error: return .red
        }
    }

    private func quotaDetailText(_ q: QuotaWindow) -> String {
        if q.unit == "%" {
            return String(format: "已用 %.0f%% · 剩余 %.0f%%", q.usedPercent, q.remainingPercent)
        }
        if q.unit == "USD" {
            return "\(UsageFormatter.currency(q.used)) / \(UsageFormatter.currency(q.limit))"
        }
        return "\(Int(q.used)) / \(Int(q.limit)) \(q.unit) (\(UsageFormatter.percent(q.usedFraction)))"
    }
}

struct SevenDaySpendChart: View {
    let points: [DailySpendPoint]

    private var maxCost: Double {
        max(points.map(\.costUSD).max() ?? 0, 0.01)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("近 7 天消耗趋势")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                let total = points.reduce(0) { $0 + $1.costUSD }
                Text("7日合计 \(UsageFormatter.currency(total))")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(points) { point in
                    VStack(spacing: 4) {
                        GeometryReader { geo in
                            let ratio = point.costUSD / maxCost
                            let barHeight = max(point.costUSD > 0 ? 4 : 2, geo.size.height * ratio)
                            VStack {
                                Spacer()
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(point.dateKey == points.last?.dateKey ? Color.accentColor : Color.accentColor.opacity(0.45))
                                    .frame(height: barHeight)
                            }
                        }
                        .frame(height: 44)
                        .help("\(point.dateKey): \(UsageFormatter.currency(point.costUSD))")

                        Text(shortDayLabel(point.date))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.07), lineWidth: 0.6)
        )
    }

    private func shortDayLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return f.string(from: date)
    }
}

struct WindowBadgePill: View {
    let quota: QuotaWindow

    private var tintColor: Color {
        if quota.isFiveHourWindow { return Color(hex: "#0EA5E9") }
        if quota.isWeeklyWindow { return Color(hex: "#8B5CF6") }
        if quota.shortWindowTag == "日" { return .green }
        if quota.shortWindowTag == "月" { return .orange }
        return .secondary
    }

    var body: some View {
        Text(quota.displayWindowBadge)
            .font(.system(size: 9, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(tintColor.opacity(0.16)))
            .foregroundStyle(tintColor)
    }
}

struct UsageProgressBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.10))
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, geo.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 5.5)
    }
}

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(isSelected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05))
                )
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
        }
        .buttonStyle(.plain)
    }
}

func progressColor(for usedFraction: Double) -> Color {
    if usedFraction >= 0.95 { return .red }
    if usedFraction >= 0.80 { return .orange }
    return .accentColor
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
