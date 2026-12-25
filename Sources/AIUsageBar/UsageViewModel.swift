import Foundation
import AppKit
import Observation
import ServiceManagement
import AIUsageCore

@MainActor
@Observable
public final class UsageViewModel {
    public var config: AppConfig
    public var report: AggregatedUsageReport
    public var isRefreshing: Bool = false
    public var showingSettings: Bool = false
    public var selectedCategory: ProviderCategory? = nil
    public var launchAtLoginEnabled: Bool = false
    public var statusMessage: String? = nil
    public var detectedTools: [DetectedAITool] = []

    private let configStore: ConfigStore
    private let secretStore: SecretStoring
    private let engine: UsageEngine
    private var refreshTask: Task<AggregatedUsageReport, Never>?
    private var timerTask: Task<Void, Never>?

    public init(
        configStore: ConfigStore = ConfigStore(),
        secretStore: SecretStoring = KeychainStore()
    ) {
        self.configStore = configStore
        self.secretStore = secretStore
        self.engine = UsageEngine(secretStore: secretStore)
        self.config = configStore.load()
        self.report = AggregatedUsageReport(snapshots: [])
        self.launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)

        scanLocalAITools(applyAutoEnable: !config.hasPerformedInitialAutoDetect)
        startAutoRefreshLoop()
        Task {
            await refreshNow()
        }
    }

    // MARK: - Local AI Auto-Discovery

    public func scanLocalAITools(applyAutoEnable: Bool = false) {
        let found = LocalAIDiscovery.scan()
        self.detectedTools = found
        let ids = Set(found.map(\.id))

        if applyAutoEnable {
            config.hasPerformedInitialAutoDetect = true
            // Automatically enable detected local CLIs (and hide missing CLIs so the panel stays clean)
            if !found.isEmpty {
                config.enableClaudeCode = ids.contains("claude_code")
                config.enableCodexCLI = ids.contains("codex_cli")
                config.enableGeminiCLI = ids.contains("gemini_cli")
                if ids.contains("cursor") {
                    config.enableCursor = true
                }
            }
            configStore.save(config)
            statusMessage = "已智能扫描到 \(found.count) 个本机 AI 工具"
        }
    }

    public func autoEnableAllDetectedTools() {
        scanLocalAITools(applyAutoEnable: false)
        let ids = Set(detectedTools.map(\.id))
        if ids.contains("claude_code") { config.enableClaudeCode = true }
        if ids.contains("codex_cli") { config.enableCodexCLI = true }
        if ids.contains("gemini_cli") { config.enableGeminiCLI = true }
        if ids.contains("cursor") { config.enableCursor = true }

        // Add subscription trackers for detected desktop apps if not already present
        for tool in detectedTools where tool.kind == .desktopIDEOrApp && tool.id != "cursor" {
            if !isToolEnabled(tool) {
                enableDetectedTool(tool, refreshImmediately: false)
            }
        }
        config.hasPerformedInitialAutoDetect = true
        statusMessage = "已一键启用所有已检测到的本机 AI 监控"
        saveConfigAndRefresh()
    }

    public func isToolEnabled(_ tool: DetectedAITool) -> Bool {
        switch tool.id {
        case "claude_code": return config.enableClaudeCode
        case "codex_cli": return config.enableCodexCLI
        case "gemini_cli": return config.enableGeminiCLI
        case "cursor": return config.enableCursor
        case "antigravity":
            return config.customSubscriptions.contains { $0.name.localizedCaseInsensitiveContains("antigravity") || $0.name.localizedCaseInsensitiveContains("gemini") }
        case "claude_desktop":
            return config.customSubscriptions.contains { $0.name.localizedCaseInsensitiveContains("claude") }
        case "chatgpt_desktop":
            return config.customSubscriptions.contains { $0.name.localizedCaseInsensitiveContains("chatgpt") }
        case "windsurf":
            return config.customSubscriptions.contains { $0.name.localizedCaseInsensitiveContains("windsurf") }
        case "trae":
            return config.customSubscriptions.contains { $0.name.localizedCaseInsensitiveContains("trae") }
        case "github_copilot":
            return config.customSubscriptions.contains { $0.name.localizedCaseInsensitiveContains("copilot") }
        default:
            return false
        }
    }

    public func enableDetectedTool(_ tool: DetectedAITool, refreshImmediately: Bool = true) {
        switch tool.id {
        case "claude_code":
            config.enableClaudeCode = true
        case "codex_cli":
            config.enableCodexCLI = true
        case "gemini_cli":
            config.enableGeminiCLI = true
        case "cursor":
            config.enableCursor = true
        case "antigravity":
            config.customSubscriptions.append(SubscriptionPlanConfig(
                name: "Antigravity / Gemini",
                providerLabel: "Google",
                cycle: .fiveHours,
                quotaLimit: 100,
                usedCount: 0,
                unit: "%"
            ))
        case "claude_desktop":
            config.customSubscriptions.append(SubscriptionPlanConfig(
                name: "Claude Pro",
                providerLabel: "Anthropic",
                cycle: .fiveHours,
                quotaLimit: 45,
                usedCount: 0,
                unit: "次"
            ))
        case "chatgpt_desktop":
            config.customSubscriptions.append(SubscriptionPlanConfig(
                name: "ChatGPT Plus",
                providerLabel: "OpenAI",
                cycle: .fiveHours,
                quotaLimit: 80,
                usedCount: 0,
                unit: "次"
            ))
        case "windsurf":
            config.customSubscriptions.append(SubscriptionPlanConfig(
                name: "Windsurf",
                providerLabel: "Codeium",
                cycle: .monthly,
                quotaLimit: 500,
                usedCount: 0,
                unit: "次"
            ))
        case "trae":
            config.customSubscriptions.append(SubscriptionPlanConfig(
                name: "Trae",
                providerLabel: "ByteDance",
                cycle: .monthly,
                quotaLimit: 600,
                usedCount: 0,
                unit: "次"
            ))
        case "github_copilot":
            config.customSubscriptions.append(SubscriptionPlanConfig(
                name: "GitHub Copilot",
                providerLabel: "GitHub",
                cycle: .monthly,
                quotaLimit: 300,
                usedCount: 0,
                unit: "次"
            ))
        default:
            break
        }
        statusMessage = "已启用 \(tool.name) 监控"
        if refreshImmediately {
            saveConfigAndRefresh()
        } else {
            configStore.save(config)
        }
    }

    public var menuBarText: String {
        if isRefreshing && report.snapshots.isEmpty {
            return "..."
        }
        return report.menuBarText(
            style: config.primaryMetricStyle,
            mode: config.menuBarDisplayMode,
            dailyBudgetUSD: config.dailyBudgetUSD
        )
    }

    public func setMetricStyle(_ style: PrimaryMetricStyle) {
        config.primaryMetricStyle = style
        // Keep menu bar responsive immediately when switching between $ / % / $·%
        if config.menuBarDisplayMode == .todayCost || config.menuBarDisplayMode == .primaryQuotaRemaining || config.menuBarDisplayMode == .costAndQuota {
            config.menuBarDisplayMode = .smartCostOrQuota
        }
        configStore.save(config)
    }

    public var alertLevel: UsageAlertLevel {
        report.alertLevel(dailyBudgetUSD: config.dailyBudgetUSD)
    }

    public var activeBrand: BrandIdentity {
        report.activeBrand(
            style: config.primaryMetricStyle,
            mode: config.menuBarDisplayMode,
            iconSource: config.menuBarIconSource
        )
    }

    public var menuBarIcon: NSImage {
        BrandIconRenderer.shared.menuBarIcon(for: activeBrand, alertLevel: alertLevel)
    }

    public var filteredSnapshots: [ProviderUsageSnapshot] {
        let base = report.snapshots
        guard let selectedCategory else { return base }
        return base.filter { $0.category == selectedCategory }
    }

    public var availableCategories: [ProviderCategory] {
        let present = Set(report.snapshots.map(\.category))
        return ProviderCategory.allCases.filter { present.contains($0) }
    }

    public func refreshNow() async {
        refreshTask?.cancel()
        isRefreshing = true
        let currentConfig = config
        let task = Task {
            await engine.refresh(config: currentConfig, now: Date())
        }
        refreshTask = task
        let newReport = await task.value
        if !Task.isCancelled {
            self.report = newReport
            self.isRefreshing = false
        }
    }

    public func saveConfigAndRefresh() {
        configStore.save(config)
        startAutoRefreshLoop()
        Task {
            await refreshNow()
        }
    }

    public func startAutoRefreshLoop() {
        timerTask?.cancel()
        let minutes = config.refreshIntervalMinutes
        guard minutes > 0 else { return }
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(minutes * 60))
                if Task.isCancelled { break }
                await self?.refreshNow()
            }
        }
    }

    // MARK: - Keychain helpers

    public func hasSecret(account: String) -> Bool {
        secretStore.load(account: account) != nil
    }

    public func loadSecret(account: String) -> String {
        secretStore.load(account: account) ?? ""
    }

    public func saveSecret(_ value: String, account: String) {
        do {
            try secretStore.save(secret: value, for: account)
            statusMessage = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "已清除密钥" : "已安全保存至钥匙串"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Relays & Subscriptions management

    public func addRelay() -> RelayConfig {
        let relay = RelayConfig(
            name: "中转站 \(config.relays.count + 1)",
            baseURL: "https://",
            userId: "",
            quotaPerDollar: 500_000,
            isEnabled: true
        )
        config.relays.append(relay)
        configStore.save(config)
        return relay
    }

    public func removeRelay(id: String) {
        if let relay = config.relays.first(where: { $0.id == id }) {
            secretStore.delete(account: relay.keychainAccount)
        }
        config.relays.removeAll { $0.id == id }
        saveConfigAndRefresh()
    }

    public func addSubscriptionPreset(name: String, provider: String, cycle: SubscriptionCycle, limit: Double, unit: String) {
        let plan = SubscriptionPlanConfig(
            name: name,
            providerLabel: provider,
            cycle: cycle,
            quotaLimit: limit,
            usedCount: 0,
            unit: unit,
            cycleAnchorDate: Date(),
            isEnabled: true
        )
        config.customSubscriptions.append(plan)
        saveConfigAndRefresh()
    }

    public func removeSubscription(id: String) {
        config.customSubscriptions.removeAll { $0.id == id }
        saveConfigAndRefresh()
    }

    public func adjustSubscriptionUsage(snapshotId: String, delta: Double) {
        if snapshotId == "cursor" {
            let next = max(0, config.cursorManualUsedRequests + Int(delta))
            config.cursorManualUsedRequests = next
            saveConfigAndRefresh()
            return
        }
        let prefix = "sub_"
        guard snapshotId.hasPrefix(prefix) else { return }
        let planId = String(snapshotId.dropFirst(prefix.count))
        guard let idx = config.customSubscriptions.firstIndex(where: { $0.id == planId }) else { return }
        config.customSubscriptions[idx].usedCount = max(0, config.customSubscriptions[idx].usedCount + delta)
        saveConfigAndRefresh()
    }

    public func resetSubscriptionUsage(snapshotId: String) {
        if snapshotId == "cursor" {
            config.cursorManualUsedRequests = 0
            saveConfigAndRefresh()
            return
        }
        let prefix = "sub_"
        guard snapshotId.hasPrefix(prefix) else { return }
        let planId = String(snapshotId.dropFirst(prefix.count))
        guard let idx = config.customSubscriptions.firstIndex(where: { $0.id == planId }) else { return }
        config.customSubscriptions[idx].usedCount = 0
        config.customSubscriptions[idx].cycleAnchorDate = Date()
        saveConfigAndRefresh()
    }

    public func isManualEditable(snapshotId: String) -> Bool {
        if snapshotId == "cursor" {
            return !hasSecret(account: AppConfig.defaultKeychainCursorCookie)
        }
        return snapshotId.hasPrefix("sub_")
    }

    // MARK: - Launch at Login

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
            statusMessage = enabled ? "已开启开机自启" : "已关闭开机自启"
        } catch {
            launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
            statusMessage = "请先将打包后的 AIUsageBar.app 放入 /Applications 再开启开机自启"
        }
    }
}
