import SwiftUI
import AIUsageCore

public enum SettingsTab: String, CaseIterable, Identifiable {
    case display = "展示管理"
    case discovered = "本机检测"
    case general = "通用"
    case providers = "CLI / API"
    case relays = "中转站"
    case subscriptions = "订阅"

    public var id: String { rawValue }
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
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Picker("", selection: $activeTab) {
                    ForEach(SettingsTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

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
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack(spacing: 10) {
                if let banner = savedBanner ?? viewModel.statusMessage {
                    Label(banner, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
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
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(minWidth: 600, minHeight: 500)
        .onAppear {
            loadSecretDrafts()
            viewModel.scanLocalAITools(applyAutoEnable: false)
        }
    }

    // MARK: - Display Manager Tab

    private var displayManagerTab: some View {
        let allItems = viewModel.managedSoftwareItems
        let enabledItems = allItems.filter(\.isEnabled)
        let disabledItems = allItems.filter { !$0.isEnabled }
        let toolbarCount = enabledItems.filter(\.isShownInMenuBar).count
        let _ = viewModel.menuBarRevision

        return VStack(alignment: .leading, spacing: 14) {
            // Live Top Menu Bar Preview Card
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("顶部菜单栏实时预览")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text("勾选下方「顶部栏」即可立即显示或隐藏（当前已固定 \(toolbarCount) 项）")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            Button {
                                let count = viewModel.scanAndSyncLocalAPIs(applyImport: true)
                                loadSecretDrafts()
                                savedBanner = count > 0 ? "已自动同步 \(count) 项本机 API" : "已重新扫描本机 API"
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
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(hex: "#161B22"))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 0.7)
                            )
                        Spacer()
                    }

                    Divider()

                    HStack(spacing: 12) {
                        Picker("模式", selection: Binding(
                            get: { viewModel.config.menuBarLayoutMode },
                            set: {
                                viewModel.config.menuBarLayoutMode = $0
                                viewModel.saveConfigAndRefresh()
                            }
                        )) {
                            ForEach(MenuBarLayoutMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 225)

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
                            .frame(width: 78)
                        }
                    }
                }
                .padding(6)
            }

            // Section 1: Enabled Providers (clear separation & controls)
            HStack {
                Text("已启用监控（\(enabledItems.count)）")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Text("↑↓ 调整工具栏顺序 · 勾选「顶部栏」立即生效")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            if enabledItems.isEmpty {
                GroupBox {
                    Text("当前尚未启用任何 AI 监控，请从下方列表中点击「+ 启用」。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(12)
                }
            } else {
                VStack(spacing: 8) {
                    let enabledIDs = enabledItems.map(\.id)
                    ForEach(enabledItems) { item in
                        GroupBox {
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
                                                .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                    }

                                    Text(item.shortDescription)
                                        .font(.system(size: 10.5))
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
                            .padding(4)
                        }
                    }
                }
            }

            Divider()

            // Section 2: Available (not enabled yet)
            HStack {
                Text("更多可添加的 AI 软件（\(disabledItems.count)）")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button {
                    activeTab = .discovered
                } label: {
                    Label("本机检测详情", systemImage: "magnifyingglass")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
            }

            VStack(spacing: 6) {
                ForEach(disabledItems) { item in
                    GroupBox {
                        HStack(spacing: 10) {
                            BrandIconView(brand: item.brand, size: 26)
                                .opacity(0.85)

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
                        .padding(3)
                    }
                }
            }
        }
    }

    // MARK: - Discovered Local AI Tab

    private var discoveredTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("智能检测本机已安装的 AI 软件")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text("自动扫描 /Applications、常用 CLI 路径与本地日志目录，支持一键开启监控。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    viewModel.scanLocalAITools(applyAutoEnable: false)
                    savedBanner = "扫描完成，发现 \(viewModel.detectedTools.count) 项"
                } label: {
                    Label("重新扫描", systemImage: "magnifyingglass")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if !viewModel.detectedTools.isEmpty {
                HStack {
                    Text("共检测到 \(viewModel.detectedTools.count) 款 AI 工具 / 客户端")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("一键启用全部可监控项") {
                        viewModel.autoEnableAllDetectedTools()
                        savedBanner = "已一键启用所有已安装 AI 工具"
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            if viewModel.detectedTools.isEmpty {
                GroupBox {
                    VStack(spacing: 8) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.system(size: 24))
                            .foregroundStyle(.secondary)
                        Text("暂未扫描到常见本地 AI 软件")
                            .font(.system(size: 12.5, weight: .medium))
                        Text("你可以在「CLI / API」「中转站」或「订阅」页签中手动配置 API Key 或套餐。")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(16)
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.detectedTools) { tool in
                        GroupBox {
                            HStack(spacing: 12) {
                                BrandIconView(brand: tool.brand, size: 32)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(tool.name)
                                            .font(.system(size: 13, weight: .semibold))
                                        Text(tool.supportsAutoLogs ? "免 Key 自动统计" : (tool.kind == .localRuntime ? "本地免费运行" : "已安装"))
                                            .font(.system(size: 9.5, weight: .medium))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(
                                                Capsule().fill((tool.supportsAutoLogs ? Color.green : Color.blue).opacity(0.14))
                                            )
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
                            .padding(4)
                        }
                    }
                }
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("自动发现的本机 API 与中转站配置")
                        .font(.system(size: 13, weight: .semibold))
                    Text("自动读取 ~/.zshrc、~/.claude/settings.json、~/.gemini/.env、~/.codex/config.toml、~/.config/gcloud")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("一键扫描并同步 API") {
                    let imported = viewModel.scanAndSyncLocalAPIs(applyImport: true)
                    loadSecretDrafts()
                    savedBanner = imported > 0 ? "已导入并同步 \(imported) 项 API 配置" : "已完成 API 扫描"
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            if viewModel.discoveredAPIs.isEmpty {
                Text("暂未在本机 Shell / CLI 配置文件中检测到 API Key。将 API Key 写入 ~/.zshrc（如 export DEEPSEEK_API_KEY=...）或 ~/.claude/settings.json 后可一键自动同步。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.discoveredAPIs) { cred in
                        GroupBox {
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
                            .padding(3)
                        }
                    }
                }
            }
        }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("菜单栏与面板显示")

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

            VStack(alignment: .leading, spacing: 6) {
                Text("菜单栏指标来源")
                    .font(.system(size: 12, weight: .medium))
                Picker("菜单栏指标来源", selection: $viewModel.config.menuBarDisplayMode) {
                    ForEach(MenuBarDisplayMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 340)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("菜单栏对应应用图标")
                    .font(.system(size: 12, weight: .medium))
                Picker("菜单栏对应应用图标", selection: $viewModel.config.menuBarIconSource) {
                    Text("自动（跟随当前主力使用的 AI）").tag("auto")
                    Text("AIUsageBar 默认图标").tag("default")
                    Divider()
                    ForEach(viewModel.report.snapshots) { snap in
                        Text("固定显示：\(snap.name)").tag(snap.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 340)
            }

            HStack {
                Toggle("开启自动后台同步", isOn: $viewModel.config.autoSyncEnabled)
                    .font(.system(size: 12.5))
                Spacer()
                if viewModel.config.autoSyncEnabled {
                    Picker("自动同步频率", selection: $viewModel.config.refreshIntervalSeconds) {
                        Text("每 30 秒").tag(30)
                        Text("每 1 分钟").tag(60)
                        Text("每 5 分钟").tag(300)
                        Text("每 15 分钟").tag(900)
                        Text("每 30 分钟").tag(1800)
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }
            }

            HStack {
                Text("每日预算提醒 (USD)")
                    .font(.system(size: 12.5))
                Spacer()
                TextField("20", value: $viewModel.config.dailyBudgetUSD, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                    .multilineTextAlignment(.trailing)
            }

            Divider()

            sectionHeader("系统集成")

            Toggle("登录 macOS 时自动启动", isOn: Binding(
                get: { viewModel.launchAtLoginEnabled },
                set: { viewModel.setLaunchAtLogin($0) }
            ))
            .font(.system(size: 12.5))

            Text("API Key 与会话凭证优先保存在 macOS 钥匙串（Keychain）中；支持 ⌘V 直接粘贴。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Providers Tab

    private var providersTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("本地 CLI 用量（免填 Key，自动解析本地日志）")

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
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

                    Divider()

                    Toggle("Google Antigravity 实时配额 (官方 agy CLI)", isOn: $viewModel.config.enableAntigravityCLI)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableAntigravityCLI {
                        TextField("agy 路径（留空自动查找 ~/.local/bin/agy）", text: $viewModel.config.antigravityCLIPath)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                        HStack {
                            Text(AntigravityCLIProvider.locateAgyBinary(customPath: viewModel.config.antigravityCLIPath) != nil
                                 ? "已检测到 agy CLI，将通过 agy usage --json 同步 5h / 每周剩余配额"
                                 : "尚未安装 agy CLI（安装并登录后可自动同步桌面端实时配额）")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("复制安装命令") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString("curl -fsSL https://antigravity.google/cli/install.sh | bash", forType: .string)
                                savedBanner = "已复制 agy 安装命令，请粘贴到终端执行"
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                }
                .padding(6)
            }

            sectionHeader("官方 API 账单与余额")

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    // Gemini API
                    Toggle("Google Gemini API (AI Studio / GCP Monitoring)", isOn: $viewModel.config.enableGeminiAPI)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableGeminiAPI {
                        SecretInputField(placeholder: "GEMINI_API_KEY (检测 AI Studio 状态)", text: $geminiKeyDraft)
                        TextField("GCP Project ID (可选，用于拉取实时请求数)", text: $viewModel.config.geminiGCPProjectId)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                        Toggle("自动调用本地 gcloud 刷新 Access Token（免手动粘贴）", isOn: $viewModel.config.geminiUseGcloudAuth)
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

                    // OpenAI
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

                    // Anthropic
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

                    // DeepSeek
                    Toggle("DeepSeek 官方账户余额", isOn: $viewModel.config.enableDeepSeek)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableDeepSeek {
                        SecretInputField(placeholder: "DeepSeek API Key (sk-...)", text: $deepSeekKeyDraft)
                    }

                    Divider()

                    // Moonshot / Kimi
                    Toggle("Moonshot / Kimi 官方账户余额", isOn: $viewModel.config.enableMoonshot)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableMoonshot {
                        SecretInputField(placeholder: "Moonshot API Key (sk-...)", text: $moonshotKeyDraft)
                    }
                }
                .padding(6)
            }

            sectionHeader("聚合平台")

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("OpenRouter 余额与消耗", isOn: $viewModel.config.enableOpenRouter)
                        .font(.system(size: 12.5, weight: .medium))
                    if viewModel.config.enableOpenRouter {
                        SecretInputField(placeholder: "sk-or-v1-...", text: $openRouterKeyDraft)
                    }
                }
                .padding(6)
            }
        }
    }

    // MARK: - Relays Tab

    private var relaysTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionHeader("One API / New API 中转站")
                Spacer()
                Button {
                    let added = viewModel.addRelay()
                    relayKeyDrafts[added.id] = ""
                } label: {
                    Label("添加中转站", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if viewModel.config.relays.isEmpty {
                Text("支持添加任意兼容 One API / New API 的第三方中转站，填入 Base URL 和 API Key 即可查询剩余额度。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }

            ForEach($viewModel.config.relays) { $relay in
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle("", isOn: $relay.isEnabled)
                                .labelsHidden()
                            TextField("站点名称", text: $relay.name)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5, weight: .medium))
                            Button(role: .destructive) {
                                viewModel.removeRelay(id: relay.id)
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
                    .padding(6)
                }
            }
        }
    }

    // MARK: - Subscriptions Tab

    private var subscriptionsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Cursor 套餐额度")

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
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
                        Text("提示：填入 cursor.com 的 WorkosCursorSessionToken Cookie 可自动同步官方剩余请求数。")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(6)
            }

            sectionHeader("快捷添加订阅制 AI 套餐")

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                Button("+ Gemini / Antigravity") {
                    viewModel.addSubscriptionPreset(name: "Antigravity / Gemini", provider: "Google", cycle: .fiveHours, limit: 100, unit: "%")
                }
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
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            ForEach($viewModel.config.customSubscriptions) { $plan in
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle("", isOn: $plan.isEnabled)
                                .labelsHidden()
                            TextField("套餐名称", text: $plan.name)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5, weight: .medium))
                            Button(role: .destructive) {
                                viewModel.removeSubscription(id: plan.id)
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
                    .padding(6)
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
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
