<p align="center">
  <img src="assets/logo.png" alt="AIUsageBar Logo" width="128" height="128" />
</p>

<h1 align="center">AIUsageBar</h1>

<p align="center">
  <strong>Lightweight native macOS menu bar monitor for all your AI usage</strong><br/>
  Track local CLI tokens, official API billing, relay balances, and subscription quotas in one glance
</p>

<p align="center">
  <strong>English</strong> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <a href="https://github.com/jlchen5/AIUsageBar/releases/latest">
    <img src="https://img.shields.io/github/v/release/jlchen5/AIUsageBar?label=Download&color=0D96F6&logo=apple&logoColor=white" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

---

## Download

Download the pre-built macOS app directly from **[GitHub Releases](https://github.com/jlchen5/AIUsageBar/releases/latest)**:

1. Download **`AIUsageBar-v1.0.0-macos-arm64.dmg`** (or `.zip`) from the [Latest Release](https://github.com/jlchen5/AIUsageBar/releases/latest).
2. Drag **`AIUsageBar.app`** into your `/Applications` folder and launch it.
3. **First launch on macOS (ad-hoc signed build)**: If macOS Gatekeeper warns about an unidentified developer, right-click `AIUsageBar.app` → **Open**, or run:
   ```bash
   xattr -cr /Applications/AIUsageBar.app
   ```

---

## Features

- **Menu Bar At-a-Glance (`$` / `%` / `$·%`)**: Display today's spend (`$`), remaining quota percentage (`%`), both (`$·%`), total account balance, or today's token count right in the macOS menu bar, with a one-click switcher in the popover header.
- **Budget & Quota Alerts**: Automatically changes icon and progress bar colors when daily spend or primary quota reaches `80%` (warning) or `95%` (critical).
- **Smart Local AI Auto-Discovery**: Scans `/Applications`, `~/Applications`, common CLI paths, and local log directories to detect installed AI tools (Claude Code, Codex CLI, Gemini CLI, Antigravity, Cursor, Claude Desktop, ChatGPT, Windsurf, Trae, VS Code Copilot, Ollama, LM Studio) with one-click enablement.
- **Native macOS Preferences Window**: Dedicated `NSWindow` with full `⌘C` / `⌘V` / `⌘A` shortcut support, secret reveal toggle, multi-relay management, and custom subscription trackers.
- **7-Day Spend Chart & Model Breakdown**: Built-in 7-day trend bar chart, category filter pills, and expandable cards showing per-model cost and input / output / cache token details.
- **Local-First & Secure**: API keys and session cookies are stored in the macOS Keychain (with an owner-only `0600` file fallback for local ad-hoc builds). Zero telemetry.

---

## Supported Providers

| Category | Service / Tool | How It Works | Metrics |
| :--- | :--- | :--- | :--- |
| **Local CLI (No Key)** | **Claude Code** | Parses `~/.claude/projects/**/*.jsonl` (deduplicated by message/request ID) | Today / 30-day tokens, per-model breakdown, estimated cost |
| **Local CLI (No Key)** | **OpenAI Codex CLI** | Parses `~/.codex/sessions/**/*.jsonl` | Delta tokens, estimated cost, live 5h / 7d rate-limit bars |
| **Local CLI (No Key)** | **Gemini CLI** | Parses `~/.gemini/tmp/**/chats/session-*.json(l)` | Input / cached / output / thoughts tokens & estimated cost |
| **Official API** | **Google Gemini API** | GCP Cloud Monitoring (`GCP Project ID` + Access Token) or `GEMINI_API_KEY` check | Daily API request count & quota bar / live key status |
| **Official API** | **OpenAI API** | Organization Costs API (`sk-admin-...`) | Today / monthly actual spend & budget progress |
| **Official API** | **Anthropic API** | Cost Report API (`sk-ant-admin...`) | Today / monthly actual spend & budget progress |
| **Official API** | **DeepSeek API** | Official Balance API (standard `sk-...` key) | USD / CNY balance, topped-up & granted breakdown |
| **Official API** | **Moonshot / Kimi** | Official Balance API (standard `sk-...` key) | Available, cash, and voucher balance |
| **Aggregators & Relays** | **OpenRouter** | `/api/v1/auth/key` + `/api/v1/credits` | Remaining credits, today / monthly / total usage |
| **Aggregators & Relays** | **One API / New API** | Multiple custom relay servers (`/v1/dashboard/billing/*` & `/api/user/self`) | Remaining balance & credit usage progress |
| **Subscriptions** | **Cursor** | `WorkosCursorSessionToken` auto-sync or manual counter | Premium fast requests remaining & reset countdown |
| **Subscriptions** | **Custom Subscriptions** | One-click presets for Antigravity / Gemini, Claude Pro, ChatGPT Plus, Copilot, Windsurf, Trae | 5h / daily / weekly / monthly cycle countdown & quick `+1` / `+10` |

---

## Build From Source

Requires **macOS 14.0+** and **Swift 5.10+** (Xcode or Command Line Tools).

```bash
git clone https://github.com/jlchen5/AIUsageBar.git
cd AIUsageBar

# Run unit tests
swift test

# Build dist/AIUsageBar.app (with AppIcon.icns)
chmod +x scripts/build_app.sh scripts/package_release.sh
./scripts/build_app.sh
open dist/AIUsageBar.app

# Optional: package .dmg and .zip for distribution
./scripts/package_release.sh v1.0.0
```

To launch at login, move `AIUsageBar.app` into `/Applications`, open it, and enable **Launch at Login** in **Preferences → General**.

---

## Provider Setup Guide

- **Local CLIs (Claude Code / Codex CLI / Gemini CLI)**: No API key required. Open **Local Discovery** from the popover footer to scan and enable installed tools in one click.
- **OpenAI & Anthropic Billing**: Use organization-level Admin Keys (`sk-admin-...` / `sk-ant-admin...`) under **Preferences → CLI / API**.
- **Google Gemini**:
  - **Gemini CLI**: Automatically reads `~/.gemini/tmp/**/chats/session-*.json(l)`.
  - **Gemini API (GCP)**: Provide your `GCP Project ID` and `gcloud auth print-access-token` to track live daily request counts via Cloud Monitoring, or paste a `GEMINI_API_KEY` for connectivity verification.
  - **Antigravity / Consumer Plans**: Add a subscription tracker under **Preferences → Subscriptions** (live Antigravity quota can be viewed in-app via **Settings → Models & Usage**).
- **One API / New API Relays**: Add any number of relays under **Preferences → Relays** with Base URL and API Key (optionally set `New-Api-User` ID to use `/api/user/self`).
- **Cursor**: Paste `WorkosCursorSessionToken` from `cursor.com` browser cookies for automatic live sync, or leave it blank to use manual request tracking.

---

## Project Structure

```text
AIUsageBar/
├── Package.swift                       # SwiftPM manifest (macOS 14+)
├── assets/logo.png                     # App icon source (auto-converted to AppIcon.icns)
├── scripts/
│   ├── build_app.sh                    # Release build, ICNS generation & ad-hoc signing
│   └── package_release.sh              # Packages .dmg, .zip, and SHA256SUMS.txt
├── Sources/
│   ├── AIUsageCore/                    # Core library (Discovery, Models, Pricing, Providers, Storage)
│   └── AIUsageBar/                     # Native SwiftUI MenuBarExtra app & NSWindow Preferences
└── Tests/AIUsageCoreTests/             # Unit tests for parsers, billing & aggregation
```

---

## License

Licensed under the [MIT License](LICENSE).
