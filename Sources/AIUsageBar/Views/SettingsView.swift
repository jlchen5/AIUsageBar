import SwiftUI
import AppKit
import AIUsageCore

public enum SettingsTab: String, CaseIterable, Identifiable {
    case display = "展示管理"
    case discovered = "本机检测"
    case general = "通用与显示"
    case providers = "CLI / API"
    case relays = "中转站"
    case subscriptions = "订阅套餐"

    public var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .display: return "menubar.rectangle"
        case .discovered: return "sparkle.magnifyingglass"
        case .general: return "slider.horizontal.3"
        case .providers: return "terminal"
        case .relays: return "server.rack"
        case .subscriptions: return "calendar.badge.clock"
        }
    }

    var pageSubtitle: String {
        switch self {
        case .display: return "控制哪些 AI 软件固定显示在顶部工具栏、调整排序并配置自动同步"
        case .discovered: return "自动发现本机已安装的 AI 客户端、CLI 以及环境变量中的 API 配置"
        case .general: return "自定义菜单栏数值单位、5小时/本周周期展示方式、预算预警与开机自启"
        case .providers: return "配置本地 CLI 路径与官方 API 账单/余额密钥（安全保存在钥匙串）"
        case .relays: return "管理多个兼容 One API / New API 的第三方中转站余额监控"
        case .subscriptions: return "配置 Cursor Cookie 自动同步或添加其他订阅制周期追踪"
        }
    }
}

struct SettingsView: View {
    @Bindable var viewModel: UsageViewModel
    var onClose: () -> Void

    @State private var activeTab: SettingsTab

    // Local draft fields for Keychain-backed secrets
    @State private var openAIKeyDraft: String = ""
    @State private var anthropicKeyDraft: String = ""
    @State private var geminiKeyDraft: String = ""
    @State private var geminiGCPTokenDraft: String = ""
    @State private var deepSeekKeyDraft: String = ""
    @State private var moonshotKeyDraft: String = ""
    @State private var openRouterKeyDraft: String = ""
    @State private var cursorCookieDraft: String = ""
    @State private var relayKeyDrafts: [String: String] = [:]
    @State private var savedBanner: String? = nil

    init(viewModel: UsageViewModel, initialTab: SettingsTab = .display, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onClose = onClose
        self._activeTab = State(initialValue: initialTab)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebarNavigation
                .frame(width: 176)
                .background(Color.primary.opacity(0.035))

            Divider()

            VStack(spacing: 0) {
                detailHeader
                Divider()

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 16) {
                        switch activeTab {
                        case .display:
                            displayManagerTab
                        case .discovered:
                            discoveredTab
                        case .general:
                            generalTab
                        case .providers:
                            providersTab
                        case .relays:
                            relaysTab
                        case .subscriptions:
                            subscriptionsTab
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider()
                bottomActionBar
            }
        }
        .frame(minWidth: 700, minHeight: 520)
        .onAppear {
            loadSecretDrafts()
            viewModel.scanLocalAITools(applyAutoEnable: false)
        }
    }

    // MARK: - Native macOS Left Sidebar

    private var sidebarNavigation: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                BrandIconView(brand: .generic, size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text("AIUsageBar")
                        .font(.system(size: 13, weight: .bold))
                    Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.3.7")")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ForEach(SettingsTab.allCases) { tab in
                let isSelected = (activeTab == tab)
                Button {
                    activeTab = tab
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: tab.symbolName)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            .frame(width: 18)
                            .foregroundStyle(isSelected ? Color.white : Color.accentColor)

                        Text(tab.rawValue)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)

                        Spacer()

                        if let badge = sidebarBadge(for: tab) {
                            Text(badge)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(
                                    Capsule().fill(isSelected ? Color.white.opacity(0.24) : Color.primary.opacity(0.08))
                                )
                                .foregroundStyle(isSelected ? Color.white : Color.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isSelected ? Color.accentColor : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(viewModel.config.autoSyncEnabled ? Color.green : Color.secondary)
                        .frame(width: 6.5, height: 6.5)
                    Text(viewModel.autoSyncSummaryText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
    }

    private func sidebarBadge(for tab: SettingsTab) -> String? {
        switch tab {
        case .display:
            let count = viewModel.managedSoftwareItems.filter { $0.isEnabled && $0.isShownInMenuBar }.count
            return count > 0 ? "\(count)" : nil
        case .discovered:
            let count = viewModel.detectedTools.count
            return count > 0 ? "\(count)" : nil
        case .relays:
            return viewModel.config.relays.isEmpty ? nil : "\(viewModel.config.relays.count)"
        case .subscriptions:
            let count = viewModel.config.customSubscriptions.count + (viewModel.config.enableCursor ? 1 : 0)
            return count > 0 ? "\(count)" : nil
        default:
            return nil
        }
    }

    private var detailHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(activeTab.rawValue)
                    .font(.system(size: 16, weight: .bold))
                Text(activeTab.pageSubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var bottomActionBar: some View {
        HStack(spacing: 10) {
            if let banner = savedBanner ?? viewModel.statusMessage {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(banner)
                        .lineLimit(1)
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            }

            Spacer()

            Button("关闭") {
                onClose()
            }
            .keyboardShortcut(.cancelAction)

            Button("保存并刷新") {
                saveAll(closeAfter: false)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    // MARK: - Display Manager Tab

    private var displayManagerTab: some View {
        let allItems = viewModel.managedSoftwareItems
        let enabledItems = allItems.filter(\.isEnabled)
        let disabledItems = allItems.filter { !$0.isEnabled }
        let toolbarCount = enabledItems.filter(\.isShownInMenuBar).count
        let _ = viewModel.menuBarRevision

        return VStack(alignment: .leading, spacing: 16) {
            // Live Top Menu Bar Preview Card
            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("顶部菜单栏实时预览")
                                .font(.system(size: 13, weight: .semibold))
                            Text("勾选下方「顶部栏」立即显示/隐藏（当前固定 \(toolbarCount) 项）")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            Button {
                                let count = viewModel.scanAndSyncLocalAPIs(applyImport: true)
                                loadSecretDrafts()
                                savedBanner = count > 0 ? "已自动同步 \(count) 项本机 API" : "已完成本机 API 扫描"
                            } label: {
                                Label("自动获取 API", systemImage: "key.viewfinder")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("全部显示") {
                                viewModel.showAllEnabledInMenuBar()
                                savedBanner = "已将所有已启用项固定到顶部工具栏"
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    // Simulated macOS menu bar strip preview
                    HStack {
                        Spacer()
                        Image(nsImage: viewModel.menuBarStripImage(isDarkMode: true))
                            .renderingMode(.original)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(hex: "#161B22"))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(Color.white.opacity(0.14), lineWidth: 0.7)
                            )
                        Spacer()
                    }

                    Divider()

                    HStack(spacing: 12) {
                        HStack(spacing: 6) {
                            Text("周期标签")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            Picker("", selection: Binding(
                                get: { viewModel.config.quotaWindowDisplay },
                                set: {
                                    viewModel.config.quotaWindowDisplay = $0
                                    viewModel.saveConfigAndRefresh()
                                }
                            )) {
                                ForEach(QuotaWindowDisplayPreference.allCases) { pref in
                                    Text(pref.displayName).tag(pref)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 195)
                        }

                        Spacer()

                        Toggle("自动同步", isOn: Binding(
                            get: { viewModel.config.autoSyncEnabled },
                            set: {
                                viewModel.config.autoSyncEnabled = $0
                                viewModel.saveConfigAndRefresh()
                            }
                        ))
                        .font(.system(size: 11.5, weight: .medium))

                        if viewModel.config.autoSyncEnabled {
                            Picker("", selection: Binding(
                                get: { viewModel.config.refreshIntervalSeconds },
                                set: {
                                    viewModel.config.refreshIntervalSeconds = $0
                                    viewModel.config.refreshIntervalMinutes = max(1, $0 / 60)
                                    viewModel.saveConfigAndRefresh()
                                }
                            )) {
                                Text("30秒").tag(30)
                                Text("1分钟").tag(60)
                                Text("5分钟").tag(300)
                                Text("15分钟").tag(900)
                                Text("30分钟").tag(1800)
                            }
                            .labelsHidden()
                            .frame(width: 76)
                        }
                    }
                }
            }

            // Section 1: Enabled Providers
            HStack {
                Text("已启用监控（\(enabledItems.count)）")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("↑↓ 调整从左到右顺序 · 勾选「顶部栏」实时生效")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            if enabledItems.isEmpty {
                SettingsCard {
                    Text("当前尚未启用任何 AI 监控，请从下方列表中点击「+ 启用」。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 8)
                }
            } else {
                VStack(spacing: 8) {
                    let enabledIDs = enabledItems.map(\.id)
                    ForEach(enabledItems) { item in
                        SettingsCard(padding: 10) {
                            HStack(spacing: 10) {
                                BrandIconView(brand: item.brand, size: 30)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(item.name)
                                            .font(.system(size: 13, weight: .semibold))
                                            .lineLimit(1)

                                        if let preview = item.livePreview {
                                            Text(preview)
                                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                                .lineLimit(1)
                                                .fixedSize()
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1.5)
                                                .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                    }

                                    Text(item.shortDescription)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 8)

                                if let pos = enabledIDs.firstIndex(of: item.id) {
                                    HStack(spacing: 2) {
                                        Button {
                                            viewModel.moveProvider(providerId: item.id, direction: -1)
                                        } label: {
                                            Image(systemName: "chevron.up")
                                                .font(.system(size: 10, weight: .semibold))
                                        }
                                        .buttonStyle(.borderless)
                                        .disabled(pos == 0)

                                        Button {
                                            viewModel.moveProvider(providerId: item.id, direction: 1)
                                        } label: {
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 10, weight: .semibold))
                                        }
                                        .buttonStyle(.borderless)
                                        .disabled(pos == enabledIDs.count - 1)
                                    }
                                }

                                Toggle("顶部栏", isOn: Binding(
                                    get: { item.isShownInMenuBar },
                                    set: { newVal in
                                        viewModel.setShownInMenuBar(newVal, providerId: item.id)
                                        savedBanner = newVal ? "已在顶部工具栏显示 \(item.name)" : "已从顶部工具栏隐藏 \(item.name)"
                                    }
                                ))
                                .toggleStyle(.checkbox)
                                .font(.system(size: 11, weight: .medium))
                                .fixedSize()

                                Button("配置") {
                                    activeTab = item.configTabTarget
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)

                                Button("停用") {
                                    viewModel.setSoftwareEnabled(false, providerId: item.id)
                                    savedBanner = "已停用 \(item.name)"
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .foregroundStyle(.secondary)

                                if viewModel.canDeleteSoftware(providerId: item.id) {
                                    Button(role: .destructive) {
                                        viewModel.deleteSoftware(providerId: item.id)
                                        savedBanner = "已删除 \(item.name)"
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 11))
                                    }
                                    .buttonStyle(.borderless)
                                    .help("删除该自定义配置")
                                }
                            }
                        }
                    }
                }
            }

            // Section 2: Available (not enabled yet)
            HStack {
                Text("更多可添加的 AI 软件（\(disabledItems.count)）")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button {
                    activeTab = .discovered
                } label: {
                    Label("查看本机检测", systemImage: "magnifyingglass")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
            }
            .padding(.top, 4)

            VStack(spacing: 6) {
                ForEach(disabledItems) { item in
                    SettingsCard(padding: 9) {
                        HStack(spacing: 10) {
                            BrandIconView(brand: item.brand, size: 26)
                                .opacity(0.88)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(item.name)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .lineLimit(1)
                                    if item.isInstalledLocally {
                                        Text("本机已装")
                                            .font(.system(size: 9, weight: .medium))
                                            .lineLimit(1)
                                            .fixedSize()
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(Color.green.opacity(0.15)))
                                            .foregroundStyle(.green)
                                    }
                                    Text(item.category.displayName)
                                        .font(.system(size: 9))
                                        .lineLimit(1)
                                        .fixedSize()
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                                        .foregroundStyle(.secondary)
                                }
                                Text(item.shortDescription)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            Button("+ 启用") {
                                viewModel.setSoftwareEnabled(true, providerId: item.id)
                                viewModel.setShownInMenuBar(true, providerId: item.id)
                                savedBanner = "已启用并显示 \(item.name)"
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            if viewModel.canDeleteSoftware(providerId: item.id) {
                                Button(role: .destructive) {
                                    viewModel.deleteSoftware(providerId: item.id)
                                    savedBanner = "已删除 \(item.name)"
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Discovered Local AI Tab

    private var discoveredTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("已安装的本机 AI 工具（\(viewModel.detectedTools.count)）")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        viewModel.scanLocalAITools(applyAutoEnable: false)
                        savedBanner = "扫描完成，发现 \(viewModel.detectedTools.count) 项"
                    } label: {
                        Label("重新扫描", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    if !viewModel.detectedTools.isEmpty {
                        Button("一键启用全部") {
                            viewModel.autoEnableAllDetectedTools()
                            savedBanner = "已一键启用所有已安装 AI 工具"
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }

            if viewModel.detectedTools.isEmpty {
                SettingsCard {
                    VStack(spacing: 6) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.system(size: 22))
                            .foregroundStyle(.secondary)
                        Text("暂未扫描到常见本地 AI 软件")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.detectedTools) { tool in
                        SettingsCard(padding: 10) {
                            HStack(spacing: 12) {
                                BrandIconView(brand: tool.brand, size: 32)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(tool.name)
                                            .font(.system(size: 13, weight: .semibold))
                                        Text(tool.supportsAutoLogs ? "自动同步" : (tool.kind == .localRuntime ? "本地免费" : "已安装"))
                                            .font(.system(size: 9.5, weight: .medium))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(Capsule().fill((tool.supportsAutoLogs ? Color.green : Color.blue).opacity(0.14)))
                                            .foregroundStyle(tool.supportsAutoLogs ? Color.green : Color.blue)
                                    }
                                    Text(tool.monitoringHint)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                    Text(tool.detectedPath)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if tool.kind == .localRuntime {
                                    Text("免计费")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                } else if viewModel.isToolEnabled(tool) {
                                    Label("已监控", systemImage: "checkmark.circle.fill")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.green)
                                } else {
                                    Button("一键启用") {
                                        viewModel.enableDetectedTool(tool)
                                        savedBanner = "已启用 \(tool.name)"
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                }
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("自动发现的本机 API 与中转站配置")
                        .font(.system(size: 13, weight: .semibold))
                    Text("读取 ~/.zshrc、~/.claude/settings.json、~/.gemini/.env、~/.codex/config.toml、~/.config/gcloud")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("扫描并同步 API") {
                    let imported = viewModel.scanAndSyncLocalAPIs(applyImport: true)
                    loadSecretDrafts()
                    savedBanner = imported > 0 ? "已导入并同步 \(imported) 项 API 配置" : "已完成 API 扫描"
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            if viewModel.discoveredAPIs.isEmpty {
                SettingsCard {
                    Text("暂未在本机 Shell / CLI 配置文件中检测到 API Key。将 API Key 写入 ~/.zshrc 或 ~/.claude/settings.json 后可一键同步。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.discoveredAPIs) { cred in
                        SettingsCard(padding: 10) {
                            HStack(spacing: 10) {
                                BrandIconView(brand: cred.target.brand, size: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(cred.suggestedName ?? cred.target.displayName)
                                            .font(.system(size: 12.5, weight: .semibold))
                                        Text(cred.sourceFile)
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                                            .foregroundStyle(.secondary)
                                    }
                                    HStack(spacing: 6) {
                                        Text("\(cred.envVarName) = \(cred.maskedValue)")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                        if let base = cred.baseURL {
                                            Text("· \(base)")
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                        }
                                    }
                                }

                                Spacer()

                                if cred.target.canAutoSyncDirectly {
                                    Button("导入同步") {
                                        _ = viewModel.importDiscoveredAPI(cred)
                                        loadSecretDrafts()
                                        savedBanner = "已同步 \(cred.target.displayName)"
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                } else {
                                    Text("需 Admin Key")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard {
                VStack(alignment: .leading, spacing: 14) {
                    sectionHeader("数值与周期显示")

                    VStack(alignment: .leading, spacing: 6) {
                        Text("主数值显示方式")
                            .font(.system(size: 12, weight: .medium))
                        Picker("主数值显示方式", selection: $viewModel.config.primaryMetricStyle) {
                            ForEach(PrimaryMetricStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("配额周期显示（区分 5h 内 / 本周）")
                                .font(.system(size: 12, weight: .medium))
                            Text("如 Antigravity 与 Codex 同时包含 5 小时与每周双窗口")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("", selection: $viewModel.config.quotaWindowDisplay) {
                            ForEach(QuotaWindowDisplayPreference.allCases) { pref in
                                Text(pref.displayName).tag(pref)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 215)
                    }

                    Divider()

                    HStack {
                        Text("顶部工具栏布局")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        Picker("", selection: $viewModel.config.menuBarLayoutMode) {
                            ForEach(MenuBarLayoutMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 235)
                    }

                    if viewModel.config.menuBarLayoutMode == .compactSummary {
                        HStack {
                            Text("紧凑模式指标来源")
                                .font(.system(size: 12))
                            Spacer()
                            Picker("", selection: $viewModel.config.menuBarDisplayMode) {
                                ForEach(MenuBarDisplayMode.allCases) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 235)
                        }

                        HStack {
                            Text("紧凑模式应用图标")
                                .font(.system(size: 12))
                            Spacer()
                            Picker("", selection: $viewModel.config.menuBarIconSource) {
                                Text("自动（跟随当前主力 AI）").tag("auto")
                                Text("AIUsageBar 默认图标").tag("default")
                                Divider()
                                ForEach(viewModel.report.snapshots) { snap in
                                    Text("固定：\(snap.name)").tag(snap.id)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 235)
                        }
                    }
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader("同步与预算预警")

                    HStack {
                        Toggle("开启自动后台同步", isOn: $viewModel.config.autoSyncEnabled)
                            .font(.system(size: 12.5))
                        Spacer()
                        if viewModel.config.autoSyncEnabled {
                            Picker("", selection: $viewModel.config.refreshIntervalSeconds) {
                                Text("每 30 秒").tag(30)
                                Text("每 1 分钟").tag(60)
                                Text("每 5 分钟").tag(300)
                                Text("每 15 分钟").tag(900)
                                Text("每 30 分钟").tag(1800)
                            }
                            .labelsHidden()
                            .frame(width: 130)
                        }
                    }

                    Toggle("自动扫描并同步本机环境变量 / CLI API 配置", isOn: $viewModel.config.autoSyncLocalAPIs)
                        .font(.system(size: 12))

                    HStack {
                        Text("每日消费预算提醒 (USD)")
                            .font(.system(size: 12.5))
                        Spacer()
                        TextField("20", value: $viewModel.config.dailyBudgetUSD, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 95)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader("系统集成与安全")

                    Toggle("登录 macOS 时自动启动 AIUsageBar", isOn: Binding(
                        get: { viewModel.launchAtLoginEnabled },
                        set: { viewModel.setLaunchAtLogin($0) }
                    ))
                    .font(.system(size: 12.5))

                    Text("所有 API Key 与会话 Cookie 优先加密保存在 macOS 系统钥匙串（Keychain）中；支持 ⌘V 直接粘贴。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Providers Tab

    private var providersTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader("官方 CLI 与本地日志（免填 API Key）")

                    Toggle("Google Antigravity 实时配额 (官方 agy CLI)", isOn: $viewModel.config.enableAntigravityCLI)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableAntigravityCLI {
                        TextField("agy 路径（留空自动查找 ~/.local/bin/agy）", text: $viewModel.config.antigravityCLIPath)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                        HStack {
                            Text(AntigravityCLIProvider.locateAgyBinary(customPath: viewModel.config.antigravityCLIPath) != nil
                                 ? "已检测到 agy CLI，通过 agy usage --json 同步 5h 与每周配额"
                                 : "尚未安装 agy CLI，安装并登录后即可实时同步桌面端配额")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("复制安装命令") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString("curl -fsSL https://antigravity.google/cli/install.sh | bash", forType: .string)
                                savedBanner = "已复制 agy 安装命令"
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }

                    Divider()

                    Toggle("Claude Code 本地日志", isOn: $viewModel.config.enableClaudeCode)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableClaudeCode {
                        TextField("~/.claude/projects", text: $viewModel.config.claudeProjectsPath)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                    }

                    Divider()

                    Toggle("OpenAI Codex CLI 本地日志", isOn: $viewModel.config.enableCodexCLI)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableCodexCLI {
                        TextField("~/.codex/sessions", text: $viewModel.config.codexSessionsPath)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                    }

                    Divider()

                    Toggle("Gemini CLI 本地日志 (@google/gemini-cli)", isOn: $viewModel.config.enableGeminiCLI)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableGeminiCLI {
                        TextField("~/.gemini/tmp", text: $viewModel.config.geminiSessionsPath)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                    }
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader("官方 API 账单与余额")

                    Toggle("Google Gemini API (AI Studio / GCP Monitoring)", isOn: $viewModel.config.enableGeminiAPI)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableGeminiAPI {
                        SecretInputField(placeholder: "GEMINI_API_KEY (检测 AI Studio 状态)", text: $geminiKeyDraft)
                        TextField("GCP Project ID (可选，用于拉取实时请求数)", text: $viewModel.config.geminiGCPProjectId)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                        Toggle("自动调用本地 gcloud 刷新 Access Token", isOn: $viewModel.config.geminiUseGcloudAuth)
                            .font(.system(size: 11.5))
                        SecretInputField(placeholder: "手动 GCP Access Token (留空则自动使用 gcloud)", text: $geminiGCPTokenDraft)
                        HStack {
                            Text("每日请求配额上限")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            TextField("1500", value: $viewModel.config.geminiDailyRequestLimit, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                                .multilineTextAlignment(.trailing)
                        }
                    }

                    Divider()

                    Toggle("OpenAI Organization Costs API", isOn: $viewModel.config.enableOpenAIBilling)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableOpenAIBilling {
                        SecretInputField(placeholder: "sk-admin-...", text: $openAIKeyDraft)
                        HStack {
                            Text("月度预算 (USD)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            TextField("100", value: $viewModel.config.openAIMonthlyBudgetUSD, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                                .multilineTextAlignment(.trailing)
                        }
                    }

                    Divider()

                    Toggle("Anthropic Cost Report API", isOn: $viewModel.config.enableAnthropicBilling)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableAnthropicBilling {
                        SecretInputField(placeholder: "sk-ant-admin...", text: $anthropicKeyDraft)
                        HStack {
                            Text("月度预算 (USD)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            TextField("100", value: $viewModel.config.anthropicMonthlyBudgetUSD, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                                .multilineTextAlignment(.trailing)
                        }
                    }

                    Divider()

                    Toggle("DeepSeek 官方账户余额", isOn: $viewModel.config.enableDeepSeek)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableDeepSeek {
                        SecretInputField(placeholder: "DeepSeek API Key (sk-...)", text: $deepSeekKeyDraft)
                    }

                    Divider()

                    Toggle("Moonshot / Kimi 官方账户余额", isOn: $viewModel.config.enableMoonshot)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableMoonshot {
                        SecretInputField(placeholder: "Moonshot API Key (sk-...)", text: $moonshotKeyDraft)
                    }

                    Divider()

                    Toggle("OpenRouter 余额与消耗", isOn: $viewModel.config.enableOpenRouter)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableOpenRouter {
                        SecretInputField(placeholder: "sk-or-v1-...", text: $openRouterKeyDraft)
                    }
                }
            }
        }
    }

    // MARK: - Relays Tab

    private var relaysTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("One API / New API 中转站列表")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button {
                    let added = viewModel.addRelay()
                    relayKeyDrafts[added.id] = ""
                } label: {
                    Label("添加中转站", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            if viewModel.config.relays.isEmpty {
                SettingsCard {
                    Text("支持添加任意兼容 One API / New API 的第三方中转站，填入 Base URL 和 API Key 即可查询剩余额度。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            ForEach($viewModel.config.relays) { $relay in
                SettingsCard(padding: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle("", isOn: $relay.isEnabled)
                                .labelsHidden()
                            TextField("站点名称", text: $relay.name)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5, weight: .medium))
                            Button(role: .destructive) {
                                viewModel.removeRelay(id: relay.id)
                                savedBanner = "已删除中转站"
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }

                        TextField("Base URL (例: https://api.example.com)", text: $relay.baseURL)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))

                        SecretInputField(
                            placeholder: "API Key (sk-...) 或 Access Token",
                            text: Binding(
                                get: { relayKeyDrafts[relay.id] ?? "" },
                                set: { relayKeyDrafts[relay.id] = $0 }
                            )
                        )

                        HStack(spacing: 10) {
                            TextField("New-Api-User ID (可选)", text: $relay.userId)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11.5))
                            HStack(spacing: 4) {
                                Text("额度/$")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                TextField("500000", value: $relay.quotaPerDollar, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11.5))
                                    .frame(width: 90)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Subscriptions Tab

    private var subscriptionsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader("Cursor 套餐额度")
                    Toggle("启用 Cursor 额度监控", isOn: $viewModel.config.enableCursor)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableCursor {
                        SecretInputField(
                            placeholder: "WorkosCursorSessionToken (可选，留空为手动模式)",
                            text: $cursorCookieDraft
                        )
                        HStack {
                            Text("手动上限 (次)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            TextField("500", value: $viewModel.config.cursorManualMaxRequests, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 85)
                                .multilineTextAlignment(.trailing)
                        }
                        Text("填入浏览器 cursor.com 的 WorkosCursorSessionToken Cookie 即可自动同步官方剩余请求数。")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader("快捷添加其他订阅制套餐")
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        Button("+ Claude Pro / Max") {
                            viewModel.addSubscriptionPreset(name: "Claude Pro", provider: "Anthropic", cycle: .fiveHours, limit: 45, unit: "次")
                        }
                        Button("+ ChatGPT Plus") {
                            viewModel.addSubscriptionPreset(name: "ChatGPT Plus", provider: "OpenAI", cycle: .fiveHours, limit: 80, unit: "次")
                        }
                        Button("+ GitHub Copilot") {
                            viewModel.addSubscriptionPreset(name: "GitHub Copilot", provider: "GitHub", cycle: .monthly, limit: 300, unit: "次")
                        }
                        Button("+ Windsurf") {
                            viewModel.addSubscriptionPreset(name: "Windsurf", provider: "Codeium", cycle: .monthly, limit: 500, unit: "次")
                        }
                        Button("+ Trae") {
                            viewModel.addSubscriptionPreset(name: "Trae", provider: "ByteDance", cycle: .monthly, limit: 600, unit: "次")
                        }
                        Button("+ 自定义周期") {
                            viewModel.addSubscriptionPreset(name: "自定义 AI 套餐", provider: "订阅", cycle: .weekly, limit: 100, unit: "%")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            ForEach($viewModel.config.customSubscriptions) { $plan in
                SettingsCard(padding: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle("", isOn: $plan.isEnabled)
                                .labelsHidden()
                            TextField("套餐名称", text: $plan.name)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5, weight: .medium))
                            Button(role: .destructive) {
                                viewModel.removeSubscription(id: plan.id)
                                savedBanner = "已删除订阅套餐"
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }

                        HStack(spacing: 8) {
                            Picker("周期", selection: $plan.cycle) {
                                ForEach(SubscriptionCycle.allCases) { c in
                                    Text(c.displayName).tag(c)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 105)

                            Text("已用")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            TextField("0", value: $plan.usedCount, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 65)
                            Text("/")
                                .foregroundStyle(.secondary)
                            TextField("100", value: $plan.quotaLimit, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 70)
                            TextField("单位", text: $plan.unit)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 50)
                        }
                    }
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.primary)
    }

    private func loadSecretDrafts() {
        openAIKeyDraft = viewModel.loadSecret(account: AppConfig.defaultKeychainOpenAIAdminKey)
        anthropicKeyDraft = viewModel.loadSecret(account: AppConfig.defaultKeychainAnthropicAdminKey)
        geminiKeyDraft = viewModel.loadSecret(account: AppConfig.defaultKeychainGeminiAPIKey)
        geminiGCPTokenDraft = viewModel.loadSecret(account: AppConfig.defaultKeychainGeminiGCPToken)
        deepSeekKeyDraft = viewModel.loadSecret(account: AppConfig.defaultKeychainDeepSeekKey)
        moonshotKeyDraft = viewModel.loadSecret(account: AppConfig.defaultKeychainMoonshotKey)
        openRouterKeyDraft = viewModel.loadSecret(account: AppConfig.defaultKeychainOpenRouterKey)
        cursorCookieDraft = viewModel.loadSecret(account: AppConfig.defaultKeychainCursorCookie)
        var map: [String: String] = [:]
        for relay in viewModel.config.relays {
            map[relay.id] = viewModel.loadSecret(account: relay.keychainAccount)
        }
        relayKeyDrafts = map
    }

    private func saveAll(closeAfter: Bool) {
        viewModel.saveSecret(openAIKeyDraft, account: AppConfig.defaultKeychainOpenAIAdminKey)
        viewModel.saveSecret(anthropicKeyDraft, account: AppConfig.defaultKeychainAnthropicAdminKey)
        viewModel.saveSecret(geminiKeyDraft, account: AppConfig.defaultKeychainGeminiAPIKey)
        viewModel.saveSecret(geminiGCPTokenDraft, account: AppConfig.defaultKeychainGeminiGCPToken)
        viewModel.saveSecret(deepSeekKeyDraft, account: AppConfig.defaultKeychainDeepSeekKey)
        viewModel.saveSecret(moonshotKeyDraft, account: AppConfig.defaultKeychainMoonshotKey)
        viewModel.saveSecret(openRouterKeyDraft, account: AppConfig.defaultKeychainOpenRouterKey)
        viewModel.saveSecret(cursorCookieDraft, account: AppConfig.defaultKeychainCursorCookie)
        for relay in viewModel.config.relays {
            if let draft = relayKeyDrafts[relay.id] {
                viewModel.saveSecret(draft, account: relay.keychainAccount)
            }
        }
        viewModel.saveConfigAndRefresh()
        savedBanner = "已保存并触发刷新"
        if closeAfter {
            onClose()
        }
    }
}

struct SettingsCard<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.7)
            )
    }
}

struct SecretInputField: View {
    let placeholder: String
    @Binding var text: String
    @State private var isRevealed: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if isRevealed {
                    TextField(placeholder, text: $text)
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 11.5, design: .monospaced))

            Button {
                isRevealed.toggle()
            } label: {
                Image(systemName: isRevealed ? "eye.slash" : "eye")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help(isRevealed ? "隐藏密钥" : "显示密钥")
        }
    }
}
