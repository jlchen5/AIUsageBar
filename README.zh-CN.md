<p align="center">
  <img src="assets/logo.png" alt="AIUsageBar Logo" width="128" height="128" />
</p>

<h1 align="center">AIUsageBar</h1>

<p align="center">
  <strong>轻量级原生 macOS 菜单栏 AI 用量监控工具</strong><br/>
  一站式实时查看本地 CLI Token、官方 API 账单、中转站余额与订阅制套餐剩余额度
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <strong>简体中文</strong> ·
  <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <a href="https://github.com/jlchen5/AIUsageBar/releases/latest">
    <img src="https://img.shields.io/github/v/release/jlchen5/AIUsageBar?label=%E7%AB%8B%E5%8D%B3%E4%B8%8B%E8%BD%BD&color=0D96F6&logo=apple&logoColor=white" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

---

## 直接下载安装

前往 **[GitHub Releases](https://github.com/jlchen5/AIUsageBar/releases/latest)** 直接下载预编译好的 macOS 应用：

1. 下载最新版本的 **`AIUsageBar-v1.0.0-macos-arm64.dmg`**（或 `.zip` 压缩包）。
2. 将 **`AIUsageBar.app`** 拖入 `/Applications`（应用程序）目录并双击打开。
3. **首次打开说明（本地自签名应用）**：如果 macOS 提示「无法验证开发者」，请右键点击 `AIUsageBar.app` → 选择「打开」，或在终端执行一次：
   ```bash
   xattr -cr /Applications/AIUsageBar.app
   ```

---

## 核心功能

- **菜单栏常驻指标与一键切换**：支持实时显示 **金额 (`$`)**、**剩余百分比 (`%`)**、**金额 + 百分比 (`$·%`)**、**账户总余额** 或 **今日 Token 总量**；下拉面板顶部可一键切换。
- **预算与额度预警**：今日消耗或主套餐配额达到 `80%` / `95%` 时自动切换告警图标与进度条颜色。
- **本机 AI 软件智能检测**：自动扫描 `/Applications`、`~/Applications`、常见 CLI 路径与本地会话目录（Claude Code、Codex CLI、Gemini CLI、Antigravity、Cursor、Claude Desktop、ChatGPT、Windsurf、Trae、VS Code Copilot、Ollama、LM Studio），支持一键启用监控。
- **独立原生偏好设置窗口**：采用独立 macOS `NSWindow`，支持 `⌘V` 直接粘贴 API Key / Cookie、明文查看切换、多中转站管理与自定义订阅追踪。
- **7 日消耗趋势 & 分模型明细**：内置近 7 天消耗柱状图、分类筛选胶囊，点击卡片可展开今日输入 / 输出 / 缓存 Token 及分模型消耗明细。
- **本地加密、零遥测**：所有 API Key 与会话 Cookie 优先存入 macOS 系统钥匙串（Keychain），本地自签名场景自动回退至 `0600` 权限文件，不向任何第三方服务器上报数据。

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

## 从源码编译

需要 **macOS 14.0+** 与 **Swift 5.10+**（Xcode 或 Command Line Tools 即可）。

```bash
git clone https://github.com/jlchen5/AIUsageBar.git
cd AIUsageBar

# 运行单元测试
swift test

# 编译打包 dist/AIUsageBar.app（含原生 AppIcon.icns）
chmod +x scripts/build_app.sh scripts/package_release.sh
./scripts/build_app.sh
open dist/AIUsageBar.app

# 可选：打包发布用的 .dmg 与 .zip
./scripts/package_release.sh v1.0.0
```

如需开机自启，将 `AIUsageBar.app` 拖入 `/Applications` 后打开，在 **设置 → 通用** 中开启「登录 macOS 时自动启动」。

---

## 各平台配置指南

- **本地 CLI（Claude Code / Codex CLI / Gemini CLI）**：免填 Key；打开面板底部的 **「本机检测」** 可一键扫描并启用已安装工具。
- **OpenAI / Anthropic 官方账单**：分别使用组织级 Admin Key（`sk-admin-...` / `sk-ant-admin...`）填入 **设置 → CLI / API**。
- **Google Gemini**：
  - **Gemini CLI**：自动读取 `~/.gemini/tmp/**/chats/session-*.json(l)`。
  - **Gemini API (GCP)**：填入 `GCP Project ID` 与 `gcloud auth print-access-token` 可实时统计今日请求数；仅填 `GEMINI_API_KEY` 时提供在线检测。
  - **Antigravity / 网页订阅**：可在 **设置 → 订阅** 中添加周期追踪卡片（Antigravity 官方实时配额请在应用内 **Settings → Models & Usage** 查看）。
- **One API / New API 中转站**：在 **设置 → 中转站** 中填入站点名称、Base URL 与 API Key（若需走 `/api/user/self`，补充填写 `New-Api-User` ID）。
- **Cursor**：填入浏览器 `cursor.com` 的 `WorkosCursorSessionToken` Cookie 可自动拉取实时剩余次数，留空则为手动计数模式。

---

## 开源协议

本项目采用 [MIT License](LICENSE) 开源。
