import Foundation
import AppKit
import Observation
import ServiceManagement
import AIUsageCore

public struct ManagedSoftwareItem: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let shortDescription: String
    public let brand: BrandIdentity
    public let category: ProviderCategory
    public let syncBadge: String
    public let isInstalledLocally: Bool
    public let isEnabled: Bool
    public let isShownInMenuBar: Bool
    public let livePreview: String?
    public let configTabTarget: SettingsTab
}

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
    public var discoveredAPIs: [DiscoveredAPICredential] = []
    public var lastSyncTime: Date = .distantPast
    public var menuBarRevision: Int = 0

    private let configStore: ConfigStore
    private let secretStore: SecretStoring
    private let engine: UsageEngine
    private var refreshTask: Task<AggregatedUsageReport, Never>?
    private var timerTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?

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
        cleanupRedundantAntigravityManualSubscription()
        if config.autoSyncLocalAPIs {
            _ = scanAndSyncLocalAPIs(applyImport: true, refreshAfter: false)
        } else {
            _ = scanAndSyncLocalAPIs(applyImport: false, refreshAfter: false)
        }
        setupWakeAutoSync()
        startAutoRefreshLoop()
        Task {
            await refreshNow()
        }
    }

    // MARK: - Menu Bar Display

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

    public var menuBarItems: [MenuBarProviderItem] {
        guard config.menuBarLayoutMode == .allSelected else { return [] }
        return report.menuBarItems(
            style: config.primaryMetricStyle,
            dailyBudgetUSD: config.dailyBudgetUSD,
            quotaWindowDisplay: config.quotaWindowDisplay,
            hiddenIDs: Set(config.hiddenFromMenuBarIDs),
            customOrder: config.providerDisplayOrder
        )
    }

    public func menuBarStripImage(isDarkMode: Bool) -> NSImage {
        let isCompact = (config.menuBarLayoutMode == .compactSummary)
        let items = isCompact ? [] : menuBarItems
        return MenuBarStripRenderer.render(
            items: items,
            isCompactMode: isCompact,
            fallbackBrand: activeBrand,
            fallbackText: menuBarText,
            fallbackAlert: alertLevel,
            isDarkMode: isDarkMode
        )
    }

    public var autoSyncSummaryText: String {
        guard config.autoSyncEnabled && config.refreshIntervalSeconds > 0 else {
            return "自动同步已暂停"
        }
        let s = config.refreshIntervalSeconds
        if s < 60 {
            return "自动同步 · 每 \(s) 秒"
        }
        return "自动同步 · 每 \(s / 60) 分钟"
    }

    public func setMetricStyle(_ style: PrimaryMetricStyle) {
        config.primaryMetricStyle = style
        if config.menuBarDisplayMode == .todayCost || config.menuBarDisplayMode == .primaryQuotaRemaining || config.menuBarDisplayMode == .costAndQuota {
            config.menuBarDisplayMode = .smartCostOrQuota
        }
        configStore.save(config)
        menuBarRevision += 1
    }

    public var orderedSnapshots: [ProviderUsageSnapshot] {
        report.orderedSnapshots(customOrder: config.providerDisplayOrder)
    }

    public var filteredSnapshots: [ProviderUsageSnapshot] {
        let base = orderedSnapshots
        guard let selectedCategory else { return base }
        return base.filter { $0.category == selectedCategory }
    }

    public var availableCategories: [ProviderCategory] {
        let present = Set(report.snapshots.map(\.category))
        return ProviderCategory.allCases.filter { present.contains($0) }
    }

    // MARK: - Unified Display Management Catalog

    public var managedSoftwareItems: [ManagedSoftwareItem] {
        let detectedIDs = Set(detectedTools.map(\.id))
        let snapshotMap = Dictionary(uniqueKeysWithValues: report.snapshots.map { ($0.id, $0) })

        func preview(for id: String) -> String? {
            guard let snap = snapshotMap[id] else { return nil }
            return AggregatedUsageReport.compactMetricText(
                for: snap,
                style: config.primaryMetricStyle,
                dailyBudgetUSD: config.dailyBudgetUSD,
                quotaWindowDisplay: config.quotaWindowDisplay
            )
        }

        var items: [ManagedSoftwareItem] = [
            ManagedSoftwareItem(
                id: "antigravity_cli",
                name: "Google Antigravity (agy)",
                shortDescription: "实时同步 Antigravity 桌面端 5h / 每周云端剩余配额",
                brand: .antigravity,
                category: .subscription,
                syncBadge: AntigravityCLIProvider.locateAgyBinary(customPath: config.antigravityCLIPath) != nil
                    ? "agy CLI 实时同步"
                    : "需安装 agy CLI",
                isInstalledLocally: detectedIDs.contains("antigravity_cli"),
                isEnabled: config.enableAntigravityCLI,
                isShownInMenuBar: isShownInMenuBar(providerId: "antigravity_cli"),
                livePreview: preview(for: "antigravity_cli"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "claude_code",
                name: "Claude Code",
                shortDescription: "自动统计终端 claude 命令的本地对话 Token 与费用",
                brand: .claude,
                category: .localCLI,
                syncBadge: "免 Key 自动同步",
                isInstalledLocally: detectedIDs.contains("claude_code"),
                isEnabled: config.enableClaudeCode,
                isShownInMenuBar: isShownInMenuBar(providerId: "claude_code"),
                livePreview: preview(for: "claude_code"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "codex_cli",
                name: "OpenAI Codex CLI",
                shortDescription: "自动统计终端 codex 本地日志及 5h / 7d 限流进度",
                brand: .openai,
                category: .localCLI,
                syncBadge: "免 Key 自动同步",
                isInstalledLocally: detectedIDs.contains("codex_cli"),
                isEnabled: config.enableCodexCLI,
                isShownInMenuBar: isShownInMenuBar(providerId: "codex_cli"),
                livePreview: preview(for: "codex_cli"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "gemini_cli",
                name: "Gemini CLI",
                shortDescription: "自动统计终端 gemini 命令的本地会话 Token 与费用",
                brand: .gemini,
                category: .localCLI,
                syncBadge: "免 Key 自动同步",
                isInstalledLocally: detectedIDs.contains("gemini_cli"),
                isEnabled: config.enableGeminiCLI,
                isShownInMenuBar: isShownInMenuBar(providerId: "gemini_cli"),
                livePreview: preview(for: "gemini_cli"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "cursor",
                name: "Cursor",
                shortDescription: "通过 Session Cookie 自动同步快速请求剩余次数",
                brand: .cursor,
                category: .subscription,
                syncBadge: hasSecret(account: AppConfig.defaultKeychainCursorCookie) ? "Cookie 自动同步" : "支持 Cookie 自动同步",
                isInstalledLocally: detectedIDs.contains("cursor"),
                isEnabled: config.enableCursor,
                isShownInMenuBar: isShownInMenuBar(providerId: "cursor"),
                livePreview: preview(for: "cursor"),
                configTabTarget: .subscriptions
            ),
            ManagedSoftwareItem(
                id: "gemini_api",
                name: "Google Gemini API",
                shortDescription: "通过 GCP Monitoring / gcloud 查询开发者接口请求量",
                brand: .gemini,
                category: .officialAPI,
                syncBadge: "GCP / API 自动同步",
                isInstalledLocally: false,
                isEnabled: config.enableGeminiAPI,
                isShownInMenuBar: isShownInMenuBar(providerId: "gemini_api"),
                livePreview: preview(for: "gemini_api"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "openai_billing",
                name: "OpenAI API 账单",
                shortDescription: "通过组织 Admin Key 查询开发者平台真实账单",
                brand: .openai,
                category: .officialAPI,
                syncBadge: "Admin Key 自动同步",
                isInstalledLocally: false,
                isEnabled: config.enableOpenAIBilling,
                isShownInMenuBar: isShownInMenuBar(providerId: "openai_billing"),
                livePreview: preview(for: "openai_billing"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "anthropic_billing",
                name: "Anthropic API 账单",
                shortDescription: "通过组织 Admin Key 查询 Anthropic 平台真实账单",
                brand: .claude,
                category: .officialAPI,
                syncBadge: "Admin Key 自动同步",
                isInstalledLocally: false,
                isEnabled: config.enableAnthropicBilling,
                isShownInMenuBar: isShownInMenuBar(providerId: "anthropic_billing"),
                livePreview: preview(for: "anthropic_billing"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "deepseek_api",
                name: "DeepSeek API 余额",
                shortDescription: "通过 DeepSeek API Key 实时查询账户可用余额",
                brand: .deepseek,
                category: .officialAPI,
                syncBadge: "API Key 自动同步",
                isInstalledLocally: false,
                isEnabled: config.enableDeepSeek,
                isShownInMenuBar: isShownInMenuBar(providerId: "deepseek_api"),
                livePreview: preview(for: "deepseek_api"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "moonshot_api",
                name: "Moonshot / Kimi 余额",
                shortDescription: "通过 Moonshot API Key 实时查询现金与代金券余额",
                brand: .moonshot,
                category: .officialAPI,
                syncBadge: "API Key 自动同步",
                isInstalledLocally: false,
                isEnabled: config.enableMoonshot,
                isShownInMenuBar: isShownInMenuBar(providerId: "moonshot_api"),
                livePreview: preview(for: "moonshot_api"),
                configTabTarget: .providers
            ),
            ManagedSoftwareItem(
                id: "openrouter",
                name: "OpenRouter",
                shortDescription: "实时同步 OpenRouter 今日消耗与账户剩余 Credits",
                brand: .openrouter,
                category: .aggregatorRelay,
                syncBadge: "API Key 自动同步",
                isInstalledLocally: false,
                isEnabled: config.enableOpenRouter,
                isShownInMenuBar: isShownInMenuBar(providerId: "openrouter"),
                livePreview: preview(for: "openrouter"),
                configTabTarget: .providers
            )
        ]

        // User-added relays
        for relay in config.relays {
            let pid = "relay_\(relay.id)"
            items.append(ManagedSoftwareItem(
                id: pid,
                name: relay.name.isEmpty ? "中转站" : relay.name,
                shortDescription: relay.baseURL.isEmpty ? "One API / New API 自定义中转站" : relay.baseURL,
                brand: .relay,
                category: .aggregatorRelay,
                syncBadge: "中转站自动同步",
                isInstalledLocally: false,
                isEnabled: relay.isEnabled,
                isShownInMenuBar: isShownInMenuBar(providerId: pid),
                livePreview: preview(for: pid),
                configTabTarget: .relays
            ))
        }

        // User-added custom subscriptions
        for plan in config.customSubscriptions {
            let pid = "sub_\(plan.id)"
            items.append(ManagedSoftwareItem(
                id: pid,
                name: plan.name.isEmpty ? "自定义订阅" : plan.name,
                shortDescription: "\(plan.providerLabel) · \(plan.cycle.displayName)手动追踪套餐",
                brand: BrandIdentity.infer(id: pid, name: plan.name),
                category: .subscription,
                syncBadge: "周期自动重置",
                isInstalledLocally: detectedIDs.contains(BrandIdentity.infer(id: pid, name: plan.name).rawValue),
                isEnabled: plan.isEnabled,
                isShownInMenuBar: isShownInMenuBar(providerId: pid),
                livePreview: preview(for: pid),
                configTabTarget: .subscriptions
            ))
        }

        // Sort enabled items according to custom providerDisplayOrder first, then installed, then remaining
        let orderIndex = Dictionary(uniqueKeysWithValues: config.providerDisplayOrder.enumerated().map { ($0.element, $0.offset) })
        return items.enumerated().sorted { lhs, rhs in
            if lhs.element.isEnabled != rhs.element.isEnabled {
                return lhs.element.isEnabled
            }
            if lhs.element.isEnabled && rhs.element.isEnabled {
                let lRank = orderIndex[lhs.element.id] ?? (config.providerDisplayOrder.count + lhs.offset)
                let rRank = orderIndex[rhs.element.id] ?? (config.providerDisplayOrder.count + rhs.offset)
                return lRank < rRank
            }
            if lhs.element.isInstalledLocally != rhs.element.isInstalledLocally {
                return lhs.element.isInstalledLocally
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    public func isShownInMenuBar(providerId: String) -> Bool {
        !config.hiddenFromMenuBarIDs.contains(providerId)
    }

    public func setShownInMenuBar(_ shown: Bool, providerId: String) {
        var nextHidden = config.hiddenFromMenuBarIDs
        if shown {
            nextHidden.removeAll { $0 == providerId }
            // Ensure multi-app strip mode is active so individual checkboxes take effect immediately
            if config.menuBarLayoutMode == .compactSummary {
                config.menuBarLayoutMode = .allSelected
            }
        } else if !nextHidden.contains(providerId) {
            nextHidden.append(providerId)
        }
        config.hiddenFromMenuBarIDs = nextHidden
        configStore.save(config)
        menuBarRevision += 1
    }

    public func setSoftwareEnabled(_ enabled: Bool, providerId: String) {
        switch providerId {
        case "antigravity_cli": config.enableAntigravityCLI = enabled
        case "claude_code": config.enableClaudeCode = enabled
        case "codex_cli": config.enableCodexCLI = enabled
        case "gemini_cli": config.enableGeminiCLI = enabled
        case "cursor": config.enableCursor = enabled
        case "gemini_api":
            config.enableGeminiAPI = enabled
            updateIgnoredAutoSyncKey("gemini_api", ignored: !enabled)
        case "openai_billing":
            config.enableOpenAIBilling = enabled
            updateIgnoredAutoSyncKey("openai_billing", ignored: !enabled)
        case "anthropic_billing":
            config.enableAnthropicBilling = enabled
            updateIgnoredAutoSyncKey("anthropic_billing", ignored: !enabled)
        case "deepseek_api":
            config.enableDeepSeek = enabled
            updateIgnoredAutoSyncKey("deepseek_api", ignored: !enabled)
        case "moonshot_api":
            config.enableMoonshot = enabled
            updateIgnoredAutoSyncKey("moonshot_api", ignored: !enabled)
        case "openrouter":
            config.enableOpenRouter = enabled
            updateIgnoredAutoSyncKey("openrouter", ignored: !enabled)
        default:
            if providerId.hasPrefix("relay_") {
                let rid = String(providerId.dropFirst("relay_".count))
                if let idx = config.relays.firstIndex(where: { $0.id == rid }) {
                    config.relays[idx].isEnabled = enabled
                    let normURL = RelayAPIProvider.normalizeBaseURL(config.relays[idx].baseURL)
                    if !normURL.isEmpty {
                        updateIgnoredAutoSyncKey("relay_url:\(normURL)", ignored: !enabled)
                    }
                }
            } else if providerId.hasPrefix("sub_") {
                let sid = String(providerId.dropFirst("sub_".count))
                if let idx = config.customSubscriptions.firstIndex(where: { $0.id == sid }) {
                    config.customSubscriptions[idx].isEnabled = enabled
                }
            }
        }
        if enabled && !config.providerDisplayOrder.contains(providerId) {
            config.providerDisplayOrder.append(providerId)
        }
        saveConfigAndRefresh()
    }

    public func canDeleteSoftware(providerId: String) -> Bool {
        providerId.hasPrefix("relay_") || providerId.hasPrefix("sub_")
    }

    public func deleteSoftware(providerId: String) {
        if providerId.hasPrefix("relay_") {
            removeRelay(id: String(providerId.dropFirst("relay_".count)))
        } else if providerId.hasPrefix("sub_") {
            removeSubscription(id: String(providerId.dropFirst("sub_".count)))
        }
    }

    private func updateIgnoredAutoSyncKey(_ key: String, ignored: Bool) {
        if ignored {
            if !config.ignoredAutoSyncKeys.contains(key) {
                config.ignoredAutoSyncKeys.append(key)
            }
        } else {
            config.ignoredAutoSyncKeys.removeAll { $0 == key }
        }
    }

    private func cleanupRedundantAntigravityManualSubscription() {
        guard config.enableAntigravityCLI,
              AntigravityCLIProvider.locateAgyBinary(customPath: config.antigravityCLIPath) != nil else {
            return
        }
        let before = config.customSubscriptions.count
        config.customSubscriptions.removeAll { plan in
            let lower = plan.name.lowercased()
            return plan.usedCount == 0 && (lower.contains("antigravity") || lower == "gemini / antigravity")
        }
        if config.customSubscriptions.count != before {
            configStore.save(config)
        }
    }

    public func moveProvider(providerId: String, direction: Int) {
        var enabledOrder = managedSoftwareItems.filter(\.isEnabled).map(\.id)
        guard let idx = enabledOrder.firstIndex(of: providerId) else { return }
        let target = idx + direction
        guard target >= 0 && target < enabledOrder.count else { return }
        enabledOrder.swapAt(idx, target)
        config.providerDisplayOrder = enabledOrder
        configStore.save(config)
        menuBarRevision += 1
    }

    public func showAllEnabledInMenuBar() {
        config.hiddenFromMenuBarIDs = []
        config.menuBarLayoutMode = .allSelected
        configStore.save(config)
        menuBarRevision += 1
        statusMessage = "已将所有已启用 AI 展示在顶部工具栏"
    }

    // MARK: - Local API Auto-Discovery & Auto-Sync

    @discardableResult
    public func scanAndSyncLocalAPIs(applyImport: Bool, refreshAfter: Bool = true, respectIgnored: Bool = true) -> Int {
        let found = LocalAPIDiscovery.scan()
        self.discoveredAPIs = found
        guard applyImport else { return 0 }

        var importedCount = 0
        for cred in found where cred.target.canAutoSyncDirectly {
            if respectIgnored && isCredentialIgnored(cred) {
                continue
            }
            if importDiscoveredAPI(cred, refreshImmediately: false, forceEnable: !respectIgnored) {
                importedCount += 1
            }
        }

        if importedCount > 0 {
            configStore.save(config)
            statusMessage = "已自动获取并同步 \(importedCount) 项本机 API 配置"
            if refreshAfter {
                Task { await refreshNow() }
            }
        } else if refreshAfter {
            statusMessage = found.isEmpty
                ? "未在 ~/.zshrc 或本地 CLI 配置中检测到 API Key"
                : "已扫描到 \(found.count) 项本地 API（已全部同步或已被你手动关闭）"
        }
        return importedCount
    }

    private func ignoreKey(for cred: DiscoveredAPICredential) -> String {
        switch cred.target {
        case .openAIAdmin: return "openai_billing"
        case .anthropicAdmin: return "anthropic_billing"
        case .openRouter: return "openrouter"
        case .deepSeek: return "deepseek_api"
        case .moonshot: return "moonshot_api"
        case .geminiAPIKey, .geminiGCPProject: return "gemini_api"
        case .customRelay:
            let base = RelayAPIProvider.normalizeBaseURL(cred.baseURL ?? "")
            return "relay_url:\(base)"
        case .openAIStandardKeyNote, .anthropicStandardKeyNote:
            return cred.id
        }
    }

    private func isCredentialIgnored(_ cred: DiscoveredAPICredential) -> Bool {
        config.ignoredAutoSyncKeys.contains(ignoreKey(for: cred))
    }

    @discardableResult
    public func importDiscoveredAPI(_ cred: DiscoveredAPICredential, refreshImmediately: Bool = true, forceEnable: Bool = true) -> Bool {
        guard cred.target.canAutoSyncDirectly else { return false }
        if forceEnable {
            updateIgnoredAutoSyncKey(ignoreKey(for: cred), ignored: false)
        }
        var changed = false

        switch cred.target {
        case .openAIAdmin:
            let existing = secretStore.load(account: AppConfig.defaultKeychainOpenAIAdminKey)
            if existing != cred.secretValue {
                try? secretStore.save(secret: cred.secretValue, for: AppConfig.defaultKeychainOpenAIAdminKey)
                changed = true
            }
            if !config.enableOpenAIBilling && (forceEnable || existing == nil) {
                config.enableOpenAIBilling = true
                changed = true
            }

        case .anthropicAdmin:
            let existing = secretStore.load(account: AppConfig.defaultKeychainAnthropicAdminKey)
            if existing != cred.secretValue {
                try? secretStore.save(secret: cred.secretValue, for: AppConfig.defaultKeychainAnthropicAdminKey)
                changed = true
            }
            if !config.enableAnthropicBilling && (forceEnable || existing == nil) {
                config.enableAnthropicBilling = true
                changed = true
            }

        case .openRouter:
            let existing = secretStore.load(account: AppConfig.defaultKeychainOpenRouterKey)
            if existing != cred.secretValue {
                try? secretStore.save(secret: cred.secretValue, for: AppConfig.defaultKeychainOpenRouterKey)
                changed = true
            }
            if !config.enableOpenRouter && (forceEnable || existing == nil) {
                config.enableOpenRouter = true
                changed = true
            }

        case .deepSeek:
            let existing = secretStore.load(account: AppConfig.defaultKeychainDeepSeekKey)
            if existing != cred.secretValue {
                try? secretStore.save(secret: cred.secretValue, for: AppConfig.defaultKeychainDeepSeekKey)
                changed = true
            }
            if !config.enableDeepSeek && (forceEnable || existing == nil) {
                config.enableDeepSeek = true
                changed = true
            }

        case .moonshot:
            let existing = secretStore.load(account: AppConfig.defaultKeychainMoonshotKey)
            if existing != cred.secretValue {
                try? secretStore.save(secret: cred.secretValue, for: AppConfig.defaultKeychainMoonshotKey)
                changed = true
            }
            if !config.enableMoonshot && (forceEnable || existing == nil) {
                config.enableMoonshot = true
                changed = true
            }

        case .geminiAPIKey:
            let existing = secretStore.load(account: AppConfig.defaultKeychainGeminiAPIKey)
            if existing != cred.secretValue {
                try? secretStore.save(secret: cred.secretValue, for: AppConfig.defaultKeychainGeminiAPIKey)
                changed = true
            }
            if !config.enableGeminiAPI && (forceEnable || existing == nil) {
                config.enableGeminiAPI = true
                changed = true
            }

        case .geminiGCPProject:
            let wasEmpty = config.geminiGCPProjectId.isEmpty
            if config.geminiGCPProjectId != cred.secretValue {
                config.geminiGCPProjectId = cred.secretValue
                changed = true
            }
            if !config.enableGeminiAPI && (forceEnable || wasEmpty) {
                config.enableGeminiAPI = true
                changed = true
            }

        case .customRelay:
            guard let base = cred.baseURL, !base.isEmpty else { return false }
            if let idx = config.relays.firstIndex(where: { RelayAPIProvider.normalizeBaseURL($0.baseURL) == base }) {
                let relay = config.relays[idx]
                if secretStore.load(account: relay.keychainAccount) != cred.secretValue {
                    try? secretStore.save(secret: cred.secretValue, for: relay.keychainAccount)
                    changed = true
                }
                if forceEnable && !config.relays[idx].isEnabled {
                    config.relays[idx].isEnabled = true
                    changed = true
                }
            } else {
                let relay = RelayConfig(
                    name: cred.suggestedName ?? "自动发现中转站",
                    baseURL: base,
                    userId: "",
                    quotaPerDollar: 500_000,
                    isEnabled: true
                )
                config.relays.append(relay)
                try? secretStore.save(secret: cred.secretValue, for: relay.keychainAccount)
                changed = true
            }

        case .openAIStandardKeyNote, .anthropicStandardKeyNote:
            return false
        }

        if refreshImmediately && changed {
            statusMessage = "已导入 \(cred.target.displayName)"
            saveConfigAndRefresh()
        }
        return changed
    }

    // MARK: - Local AI Auto-Discovery

    public func scanLocalAITools(applyAutoEnable: Bool = false) {
        let found = LocalAIDiscovery.scan()
        self.detectedTools = found
        let ids = Set(found.map(\.id))

        if applyAutoEnable {
            config.hasPerformedInitialAutoDetect = true
            if !found.isEmpty {
                config.enableClaudeCode = ids.contains("claude_code")
                config.enableCodexCLI = ids.contains("codex_cli")
                config.enableGeminiCLI = ids.contains("gemini_cli")
                config.enableAntigravityCLI = ids.contains("antigravity_cli")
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
        if ids.contains("antigravity_cli") { config.enableAntigravityCLI = true }
        if ids.contains("cursor") { config.enableCursor = true }

        for tool in detectedTools where tool.kind == .desktopIDEOrApp && tool.id != "cursor" {
            if !isToolEnabled(tool) {
                enableDetectedTool(tool, refreshImmediately: false)
            }
        }
        config.hasPerformedInitialAutoDetect = true
        config.hiddenFromMenuBarIDs = []
        statusMessage = "已一键启用所有已检测到的本机 AI 监控"
        saveConfigAndRefresh()
    }

    public func isToolEnabled(_ tool: DetectedAITool) -> Bool {
        switch tool.id {
        case "antigravity_cli": return config.enableAntigravityCLI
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
        case "antigravity_cli": config.enableAntigravityCLI = true
        case "claude_code": config.enableClaudeCode = true
        case "codex_cli": config.enableCodexCLI = true
        case "gemini_cli": config.enableGeminiCLI = true
        case "cursor": config.enableCursor = true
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

    // MARK: - Auto-Sync & Refresh

    public func refreshNow() async {
        rolloverExpiredSubscriptionsIfNeeded(now: Date())
        if config.autoSyncLocalAPIs {
            _ = scanAndSyncLocalAPIs(applyImport: true, refreshAfter: false)
        }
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
            self.lastSyncTime = newReport.updatedAt
            self.isRefreshing = false
            self.menuBarRevision += 1
        }
    }

    public func refreshIfStale(maxAgeSeconds: TimeInterval = 20) async {
        guard config.autoSyncEnabled else { return }
        if Date().timeIntervalSince(lastSyncTime) >= maxAgeSeconds {
            await refreshNow()
        }
    }

    public func saveConfigAndRefresh() {
        configStore.save(config)
        menuBarRevision += 1
        startAutoRefreshLoop()
        Task {
            await refreshNow()
        }
    }

    public func startAutoRefreshLoop() {
        timerTask?.cancel()
        guard config.autoSyncEnabled else { return }
        let seconds = max(15, config.refreshIntervalSeconds)
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                if Task.isCancelled { break }
                await self?.refreshNow()
            }
        }
    }

    private func setupWakeAutoSync() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.config.autoSyncEnabled else { return }
                await self.refreshNow()
            }
        }
    }

    private func rolloverExpiredSubscriptionsIfNeeded(now: Date) {
        var changed = false
        for idx in config.customSubscriptions.indices {
            let plan = config.customSubscriptions[idx]
            let firstReset = plan.cycle.nextResetDate(from: plan.cycleAnchorDate, now: plan.cycleAnchorDate)
            if now >= firstReset && plan.usedCount > 0 {
                config.customSubscriptions[idx].usedCount = 0
                config.customSubscriptions[idx].cycleAnchorDate = now
                changed = true
            }
        }
        if changed {
            configStore.save(config)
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
            let normURL = RelayAPIProvider.normalizeBaseURL(relay.baseURL)
            if !normURL.isEmpty {
                updateIgnoredAutoSyncKey("relay_url:\(normURL)", ignored: true)
            }
            secretStore.delete(account: relay.keychainAccount)
        }
        config.relays.removeAll { $0.id == id }
        config.hiddenFromMenuBarIDs.removeAll { $0 == "relay_\(id)" }
        config.providerDisplayOrder.removeAll { $0 == "relay_\(id)" }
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
        config.hiddenFromMenuBarIDs.removeAll { $0 == "sub_\(id)" }
        config.providerDisplayOrder.removeAll { $0 == "sub_\(id)" }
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
