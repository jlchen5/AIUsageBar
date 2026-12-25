<p align="center">
  <img src="assets/logo.png" alt="AIUsageBar Logo" width="128" height="128" />
</p>

<h1 align="center">AIUsageBar</h1>

<p align="center">
  <strong>轻量级原生 macOS 菜单栏 AI 用量监控工具</strong><br/>
  一站式实时查看本地 CLI Token、官方 API 账单、中转站余额与订阅制套餐剩余额度
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/SwiftUI-Native-0D96F6?logo=swift&logoColor=white" alt="SwiftUI Native" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

---

## 为什么做 AIUsageBar？

日常开发往往会同时使用多个 AI 工具与平台——本地终端跑 **Claude Code / Codex CLI / Gemini CLI**，项目里调 **OpenAI / Anthropic / Gemini / DeepSeek / OpenRouter / New API 中转站**，编辑器里用 **Cursor / Antigravity / Copilot / Windsurf**。每次想知道今天花了多少钱、还剩多少额度，都得在不同网页后台之间来回切换。

**AIUsageBar** 是一个纯原生 Swift / SwiftUI 打造的 macOS 菜单栏常驻工具（安装包仅约 1.6 MB，零第三方运行环境依赖、不占 Dock 栏），把所有 AI 用量汇聚到屏幕右上角。

---

## 核心功能

- **菜单栏常驻指标与一键切换**：支持在菜单栏实时展示 **金额 (`$`)**、**剩余百分比 (`%`)**、**金额 + 百分比 (`$·%`)**、**账户总余额** 或 **今日 Token 总量**；下拉面板顶部提供一键切换胶囊。
- **预算与额度预警**：今日消耗或主套餐配额达到 `80%` / `95%` 时自动切换告警图标与进度条颜色。
- **本机 AI 软件智能检测**：自动扫描 `/Applications`、`~/Applications`、常见 CLI 路径与本地会话目录（Claude Code、Codex CLI、Gemini CLI、Antigravity、Cursor、Claude Desktop、ChatGPT、Windsurf、Trae、VS Code Copilot、Ollama、LM Studio），支持一键启用监控。
- **独立原生偏好设置窗口**：采用独立 macOS `NSWindow`，支持 `⌘V` 直接粘贴 API Key / Cookie、明文查看开关，以及多站点中转站与自定义订阅周期管理。
- **7 日消耗趋势 & 分模型明细**：下拉面板内置近 7 天消耗柱状图、分类筛选胶囊，点击任意数据源卡片可展开今日输入 / 输出 / 缓存 Token 及分模型消耗明细。
- **本地加密与零上报**：所有 API Key 与会话 Cookie 优先存入 macOS 系统钥匙串（Keychain），应用仅直接请求你配置的服务端接口，无任何遥测上报。

---

## 支持的数据源一览

| 分类 | 服务 / 工具 | 监控方式 | 主要指标 |
| :--- | :--- | :--- | :--- |
| **本地 CLI（免 Key）** | **Claude Code** | 自动解析 `~/.claude/projects/**/*.jsonl`（按请求 ID 去重） | 今日 / 30 天 Token、分模型明细、估算费用 |
| **本地 CLI（免 Key）** | **OpenAI Codex CLI** | 自动解析 `~/.codex/sessions/**/*.jsonl` | 增量 Token、估算费用、5h / 7d 限流进度条 |
| **本地 CLI（免 Key）** | **Gemini CLI** | 自动解析 `~/.gemini/tmp/**/chats/session-*.json(l)` | Input / Cached / Output / Thoughts Token 与估算费用 |
| **官方 API** | **Google Gemini API** | `GCP Project ID` + Access Token（Cloud Monitoring）或 `GEMINI_API_KEY` | 今日 API 请求数与日配额进度 / Key 在线状态 |
| **官方 API** | **OpenAI API** | Organization Costs API（`sk-admin-...`） | 今日 / 本月真实账单、月度预算进度 |
| **官方 API** | **Anthropic API** | Cost Report API（`sk-ant-admin...`） | 今日 / 本月真实账单、月度预算进度 |
| **官方 API** | **DeepSeek API** | 官方 Balance API（普通 `sk-...` Key） | USD / CNY 账户余额、充值与赠金明细 |
| **官方 API** | **Moonshot / Kimi** | 官方 Balance API（普通 `sk-...` Key） | 可用余额、现金与代金券明细 |
| **聚合 / 中转站** | **OpenRouter** | `/api/v1/auth/key` + `/api/v1/credits` | 剩余额度、今日 / 本月 / 累计消耗 |
| **聚合 / 中转站** | **One API / New API** | 支持添加多个自定义站点（兼容 `/v1/dashboard/billing/*` 与 `/api/user/self`） | 剩余余额、总额度进度 |
| **订阅套餐** | **Cursor** | `WorkosCursorSessionToken` 自动同步或手动计数 | 高级快速请求剩余数、重置倒计时 |
| **订阅套餐** | **自定义订阅追踪** | 内置 Antigravity / Gemini、Claude Pro、ChatGPT Plus、Copilot、Windsurf、Trae 模板 | 5 小时 / 每日 / 每周 / 每月周期进度与快捷 `+1` / `+10` |

---

## 架构概览

```text
AIUsageBar/
├── Package.swift                       # SwiftPM 包定义（macOS 14+）
├── assets/
│   └── logo.png                        # 应用 Logo（打包时自动生成 AppIcon.icns）
├── scripts/
│   └── build_app.sh                    # Release 编译、图标生成、.app 打包与本地签名脚本
├── Sources/
│   ├── AIUsageCore/                    # 核心库（零 UI 依赖，完整单元测试覆盖）
│   │   ├── Discovery/                  # LocalAIDiscovery 本机 AI 软件自动扫描器
│   │   ├── Models/                     # UsageModels、AppConfig、显示风格与格式化工具
│   │   ├── Pricing/                    # Claude / OpenAI / Gemini / DeepSeek 本地估算价目表
│   │   ├── Providers/                  # 各数据源 Provider 实现（并发拉取）
│   │   ├── Storage/                    # KeychainStore（含 0600 本地权限文件兜底）
│   │   └── UsageAggregator.swift       # 并发聚合引擎、预算告警与菜单栏文案生成
│   └── AIUsageBar/                     # 原生 SwiftUI 菜单栏应用
│       ├── AIUsageBarApp.swift         # MenuBarExtra 入口与系统 Edit/Window 快捷键菜单
│       ├── SettingsWindowController.swift  # 独立原生偏好设置 NSWindow 控制器
│       ├── UsageViewModel.swift        # @Observable 状态管理、自动刷新与开机自启
│       └── Views/                      # DashboardView 下拉面板 & SettingsView 设置面板
└── Tests/
    └── AIUsageCoreTests/               # 解析器、账单换算、聚合与菜单栏文案单元测试
```

---

## 快速开始

### 环境要求

- **macOS 14.0 (Sonoma) 或更高版本**
- **Swift 5.10+**（安装 Xcode 或 `xcode-select --install` 即可）

### 1. 克隆并打包为 `.app`

```bash
git clone https://github.com/<your-username>/AIUsageBar.git
cd AIUsageBar
chmod +x scripts/build_app.sh
./scripts/build_app.sh
```

打包完成后会生成带原生图标的 `dist/AIUsageBar.app`，直接启动即可：

```bash
open dist/AIUsageBar.app
```

> **开启开机自启**：将 `dist/AIUsageBar.app` 拖入 `/Applications` 目录后启动，在偏好设置 → **通用** 中开启「登录 macOS 时自动启动」。

### 2. 开发调试与运行测试

```bash
# 运行全部单元测试
swift test

# 开发态直接运行
swift run AIUsageBar
```

---

## 各平台配置指南

### 本地 CLI（Claude Code / Codex CLI / Gemini CLI）
- 无需填写任何 API Key。
- 首次启动会自动扫描本机已安装的 CLI 与日志目录；也可在菜单栏底部点击 **「本机检测」** 重新扫描并一键开启。

### OpenAI / Anthropic 官方账单
- **OpenAI**：前往 OpenAI Platform 创建组织级 **Admin API Key**（以 `sk-admin-` 开头），填入 **设置 → CLI / API → OpenAI**。
- **Anthropic**：前往 Anthropic Console 创建组织级 **Admin Key**（以 `sk-ant-admin` 开头），填入 **设置 → CLI / API → Anthropic**。

### Google Gemini
- **Gemini CLI 用户**：安装并使用 `@google/gemini-cli` 后会自动解析 `~/.gemini/tmp/**/chats/session-*.json(l)`。
- **Google Cloud / Gemini API 用户**：在 **设置 → CLI / API → Google Gemini API** 中填入 `GCP Project ID` 与 `gcloud auth print-access-token` 获取的 Access Token，即可实时统计今日请求数与日配额进度；若仅填入 Google AI Studio `GEMINI_API_KEY`，则提供 Key 在线状态检测。
- **Antigravity / Gemini 订阅用户**：可在 **设置 → 本机检测** 或 **设置 → 订阅** 中一键添加周期追踪卡片辅助记录（Antigravity 官方实时额度请在应用内 **Settings → Models & Usage** 查看）。

### One API / New API 中转站
1. 打开 **设置 → 中转站 → 添加中转站**。
2. 填入站点名称、Base URL（例如 `https://api.example.com`）与 API Key（`sk-...`）。
3. 如果你的中转站关闭了令牌查询接口，可改为填入系统 Access Token 并补填 `New-Api-User` ID，应用会自动使用 `/api/user/self` 接口查询余额。

### Cursor 套餐额度
- **自动同步模式**：打开浏览器访问 `cursor.com` 登录后，在开发者工具（Application → Cookies）中复制 `WorkosCursorSessionToken` 的值，填入 **设置 → 订阅 → Cursor**，即可自动拉取剩余高级快速请求数与重置倒计时。
- **手动模式**：不填 Cookie 时自动切换为手动计数模式，可在卡片内一键 `+1` / `+10` / `清零`。

---

## 隐私与安全

- **密钥存储**：所有 API Key、Access Token 与 Cookie 均通过 `KeychainStore` 优先保存在 macOS 系统钥匙串中；在本地自签名构建无法访问钥匙串时，自动回退至仅当前用户可读写的 `0600` 权限文件（`~/Library/Application Support/AIUsageBar/secrets.json`）。
- **无第三方服务器**：应用不会向任何第三方统计服务器发送你的密钥、日志或用量数据。

---

## License

本项目采用 [MIT License](LICENSE) 开源。
