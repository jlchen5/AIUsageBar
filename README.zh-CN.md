<p align="center">
  <img src="assets/logo.png" alt="AIUsageBar Logo" width="128" height="128" />
</p>

<h1 align="center">AIUsageBar</h1>

<p align="center">
  <strong>轻量级原生 macOS 菜单栏 AI 用量监控工具</strong><br/>
  一站式实时查看 Antigravity 配额、本地 CLI Token、官方 API 账单、中转站余额与订阅制套餐剩余额度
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
  <img src="https://img.shields.io/badge/Version-v1.3.6-0D96F6" alt="Version v1.3.6" />
  <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

---

## 直接下载安装（`v1.3.6`）

前往 **[GitHub Releases](https://github.com/jlchen5/AIUsageBar/releases/latest)** 直接下载预编译好的 macOS 应用：

1. 下载最新版本的 **`AIUsageBar-v1.3.6-macos-arm64.dmg`**（或 **`AIUsageBar-v1.3.6-macos-arm64.zip`**）。
2. 将 **`AIUsageBar.app`** 拖入 `/Applications`（应用程序）目录并双击打开。
3. **首次打开说明（本地自签名应用）**：如果 macOS 提示「无法验证开发者」，请右键点击 `AIUsageBar.app` → 选择「打开」，或在终端执行一次：
   ```bash
   xattr -cr /Applications/AIUsageBar.app
   ```

---

## 核心功能

- **顶部工具栏并排展示全部已选 AI 用量**：在 macOS 菜单栏横向并排展示每个已选 AI 的**真实应用/品牌图标 + 实时用量**（支持 `$` / `%` / `$·%` 一键切换，自动适配深浅色菜单栏），也可切换回单图标紧凑汇总模式。
- **专属「展示管理」配置页**：一页集中管理所有 AI 软件——独立控制「启用监控」与「固定到顶部工具栏」、支持 `↑` / `↓` 调整顺序、支持一键删除自定义中转站与订阅。
- **自动同步与本机 API 自动发现**：
  - 支持每 30 秒 / 1 分钟 / 5 分钟 / 15 分钟 / 30 分钟自动同步，支持 macOS 休眠唤醒与打开面板自动刷新，订阅周期到期自动清零。
  - 自动安全扫描 `~/.zshrc`、`~/.zprofile`、`~/.bashrc`、`~/.claude/settings.json`、`~/.gemini/.env`、`~/.codex/config.toml`、`~/.config/gcloud` 中的 API Key、自定义中转站和 GCP Project ID，并严格尊重你手动关闭/删除的配置，绝不擅自复活。
- **Antigravity 实时配额同步**：调用官方 `agy usage --json` CLI，实时同步你的 5 小时剩余百分比、每周剩余百分比及重置倒计时。
- **本机 AI 智能检测与真实应用图标**：自动识别已安装的桌面端与 CLI（覆盖 `nvm` / `npm` / Homebrew 路径），优先通过系统 LaunchServices 读取真实本机 `.app` 图标（如 `Gemini.app`、`Claude.app`、`ChatGPT.app`、`Cursor.app`）。
- **7 日消耗趋势 & 分模型明细**：内置近 7 天柱状图、分类筛选胶囊，点击任意卡片展开输入 / 输出 / 缓存 Token 与分模型明细。
- **本地加密、零遥测**：所有密钥优先加密存入 macOS 钥匙串（本地签名版自动回退 `0600` 权限文件），零数据上报。

---

## 支持的数据源一览

| 分类 | 服务 / 工具 | 监控方式 | 主要指标 |
| :--- | :--- | :--- | :--- |
| **官方 CLI（云端配额）** | **Google Antigravity** | 官方 `agy usage --json` CLI（兼容纯文本回退） | 实时 5 小时 & 每周剩余 `%` + 重置倒计时 |
| **本地 CLI（免 Key）** | **Claude Code** | 自动解析 `~/.claude/projects/**/*.jsonl`（按请求 ID 去重） | 今日 / 30 天 Token、分模型明细、估算费用 |
| **本地 CLI（免 Key）** | **OpenAI Codex CLI** | 自动解析 `~/.codex/sessions/**/*.jsonl` | 增量 Token、估算费用、5h / 7d 限流进度条 |
| **本地 CLI（免 Key）** | **Gemini CLI** | 自动解析 `~/.gemini/tmp/**/chats/session-*.json(l)`（支持 `$set.messages`） | Input / Cached / Output / Thoughts Token 与估算费用 |
| **官方 API** | **Google Gemini API** | GCP Cloud Monitoring（支持 `gcloud` 自动续期 Token）或 `GEMINI_API_KEY` | 今日 API 请求数与日配额进度 / Key 在线状态 |
| **官方 API** | **OpenAI API** | Organization Costs API（`sk-admin-...`） | 今日 / 本月真实账单、月度预算进度 |
| **官方 API** | **Anthropic API** | Cost Report API（`sk-ant-admin...`） | 今日 / 本月真实账单、月度预算进度 |
| **官方 API** | **DeepSeek API** | 官方 Balance API（普通 `sk-...` Key） | USD / CNY 账户余额、充值与赠金明细 |
| **官方 API** | **Moonshot / Kimi** | 官方 Balance API（普通 `sk-...` Key） | 可用余额、现金与代金券明细 |
| **聚合 / 中转站** | **OpenRouter** | `/api/v1/auth/key` + `/api/v1/credits` | 剩余额度、今日 / 本月 / 累计消耗 |
| **聚合 / 中转站** | **One API / New API** | 支持多个自定义中转站（`/v1/dashboard/billing/*` 与 `/api/user/self`） | 剩余余额、总额度进度 |
| **订阅套餐** | **Cursor** | `WorkosCursorSessionToken` 自动同步或手动计数 | 高级快速请求剩余数、重置倒计时 |
| **订阅套餐** | **自定义订阅追踪** | 内置 Claude Pro、ChatGPT Plus、Copilot、Windsurf、Trae 模板 | 5 小时 / 每日 / 每周 / 每月周期进度与快捷 `+1` / `+10` |

---

## 从源码编译

需要 **macOS 14.0+** 与 **Swift 5.10+**（Xcode 或 Command Line Tools 即可）。

```bash
git clone https://github.com/jlchen5/AIUsageBar.git
cd AIUsageBar

# 运行单元测试
swift test

# 编译打包 dist/AIUsageBar.app（自动读取 VERSION 并生成 AppIcon.icns）
chmod +x scripts/build_app.sh scripts/package_release.sh
./scripts/build_app.sh
open dist/AIUsageBar.app

# 打包发布用的 .dmg、.zip 与 SHA256SUMS.txt
./scripts/package_release.sh v1.3.6
```

如需开机自启，将 `AIUsageBar.app` 拖入 `/Applications` 后打开，在 **设置 → 通用** 中开启「登录 macOS 时自动启动」。

---

## 各平台配置指南

- **Google Antigravity（实时 5 小时 / 每周配额）**：终端安装官方 `agy` CLI（`curl -fsSL https://antigravity.google/cli/install.sh | bash`），运行一次 `agy` 登录你的 Google 账号，即可在菜单栏全自动实时同步桌面端配额。
- **本地 CLI（Claude Code / Codex CLI / Gemini CLI）**：免填 Key；在终端中使用对应 CLI 对话后即自动解析本地会话日志。
- **本机 API 自动发现**：在 `~/.zshrc` 导出 `OPENROUTER_API_KEY`、`DEEPSEEK_API_KEY`、`MOONSHOT_API_KEY`、`OPENAI_ADMIN_KEY`、`ANTHROPIC_ADMIN_KEY`，或在 `~/.claude/settings.json` 配置第三方中转站后，`AIUsageBar` 会自动识别同步。
- **Google Gemini API (GCP)**：填入 `GCP Project ID`（或由 `~/.config/gcloud` 自动检测），保持「自动调用本地 `gcloud` 刷新 Token」开启即可免手动续期。
- **Cursor**：填入浏览器 `cursor.com` 的 `WorkosCursorSessionToken` Cookie 可自动拉取实时剩余次数，留空则为手动计数模式。

---

## 更新日志

- **v1.3.6**：全面重构偏好设置窗口为原生 macOS 左侧导航栏布局（含图标与实时计数徽章）；顶部菜单栏与下拉卡片明确区分 **5小时内 (`5h`)** 与 **本周 (`周`)** 配额标签（如 `5h 60%·周 91%`），并支持自由切换仅看 5h / 仅看本周 / 同时展示。
- **v1.3.5**：彻底修复「顶部栏」勾选/取消不生效问题（严格所见即所得，取消全部勾选后仅保留干净默认图标并立即重绘）；重构「展示管理」页面，新增顶部工具栏实时预览条并清晰拆分为「已启用监控」与「更多可添加」两组。
- **v1.3.4**：修正 `Google Antigravity (agy)` 与顶部菜单栏严格保持 1 对 1（菜单栏仅显示 1 个 Antigravity 图标与主配额，下拉面板同一卡片内集中展示 Gemini 与 Claude/GPT 全部四条 5h/每周进度条），并修复展示管理页预览胶囊换行。
- **v1.3.3**：原生解析 `agy usage --json` 全部分组（拆分为 **Gemini** 与 **Claude & GPT** 两张实时卡片，分别匹配真实应用图标并展示 5h/每周进度与精确倒计时）；`$·%` 模式下支持同时显示 5h 与每周剩余百分比；有实时数据时自动隐藏顶部工具栏的 `--` 空日志占位。
- **v1.3.2**：统一 `VERSION`、`Info.plist` 版本源并同步更新三语 README 与 Release 下载指引。
- **v1.3.1**：修复中转站/API 关闭或删除后被后台自动扫描重新打开的问题；在「展示管理」新增一键删除按钮；自动清理重复的 Antigravity 占位项；修复 `Gemini.app` 真实图标读取并为 Antigravity 绘制专属图标。
- **v1.3.0**：新增 `AntigravityCLIProvider`，通过官方 `agy usage --json` 实时同步 5 小时与每周配额。
- **v1.2.0**：新增本机 API / 中转站自动发现与同步（`LocalAPIDiscovery`）及 Gemini GCP `gcloud` 自动刷新 Token。
- **v1.1.0**：顶部菜单栏支持并排显示所有已选 AI 用量，新增「展示管理」专属页面与休眠唤醒自动同步。
- **v1.0.2**：菜单栏、卡片及检测列表全面接入真实 `.app` 图标与专属品牌矢量图标。
- **v1.0.1**：支持新版 Gemini CLI `$set.messages` JSONL 日志格式及 `nvm`/`npm` CLI 路径扫描。
- **v1.0.0**：首个版本发布，支持原生 SwiftUI 菜单栏、GitHub Actions 自动打包与多语言文档。

---

## 开源协议

本项目采用 [MIT License](LICENSE) 开源。
