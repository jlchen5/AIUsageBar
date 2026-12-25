<p align="center">
  <img src="assets/logo.png" alt="AIUsageBar Logo" width="128" height="128" />
</p>

<h1 align="center">AIUsageBar</h1>

<p align="center">
  <strong>Lightweight native macOS menu bar monitor for all your AI usage</strong><br/>
  Track Antigravity quotas, local CLI tokens, official API billing, relay balances, and subscription limits in one glance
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
  <img src="https://img.shields.io/badge/Version-v1.3.6-0D96F6" alt="Version v1.3.6" />
  <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

---

## Download (`v1.3.6`)

Download the pre-built macOS app directly from **[GitHub Releases](https://github.com/jlchen5/AIUsageBar/releases/latest)**:

1. Download **`AIUsageBar-v1.3.6-macos-arm64.dmg`** (or **`AIUsageBar-v1.3.6-macos-arm64.zip`**) from the [Latest Release](https://github.com/jlchen5/AIUsageBar/releases/latest).
2. Drag **`AIUsageBar.app`** into `/Applications` and launch it.
3. **First launch on macOS (ad-hoc signed build)**: If macOS Gatekeeper warns about an unidentified developer, right-click `AIUsageBar.app` → **Open**, or run:
   ```bash
   xattr -cr /Applications/AIUsageBar.app
   ```

---

## Features

- **Multi-App Menu Bar Strip**: Display **all selected AI apps side-by-side** in the macOS menu bar with each app's real macOS `.app` icon (or crisp brand vector icon) and live usage (`$` / `%` / `$·%`), automatically adapting to Light and Dark menu bars. Also supports Compact Summary mode.
- **Dedicated Display Manager (`展示管理`)**: One unified page to enable/disable monitoring, choose which AI apps appear in the top menu bar, reorder left-to-right display priority, and delete custom relays or subscriptions.
- **Automatic Sync & Auto API Discovery**:
  - Background auto-sync (every 30s / 1m / 5m / 15m / 30m), automatic refresh on wake from sleep and popover open, and automatic subscription cycle rollover.
  - Safely discovers existing API keys, custom relays, and GCP Project IDs from `~/.zshrc`, `~/.zprofile`, `~/.bashrc`, `~/.claude/settings.json`, `~/.gemini/.env`, `~/.codex/config.toml`, and `~/.config/gcloud` (respecting any disabled or deleted entries).
- **Live Antigravity Quota Sync**: Calls the official `agy usage --json` CLI to sync real-time 5-hour and weekly remaining percentages plus reset countdowns directly into your menu bar.
- **Smart Local AI Detection & Real App Icons**: Detects installed macOS AI desktop apps and CLIs (including `nvm` / `npm` / Homebrew paths) and resolves real installed `.app` icons (`Gemini.app`, `Claude.app`, `ChatGPT.app`, `Cursor.app`, etc.) via LaunchServices.
- **7-Day Spend Chart & Model Breakdown**: Built-in 7-day bar chart, category filter chips, and expandable cards with per-model cost and input / output / cache token breakdowns.
- **Local-First & Secure**: Credentials are stored in the macOS Keychain (with `0600` local fallback for ad-hoc builds). Zero telemetry.

---

## Supported Providers

| Category | Service / Tool | How It Works | Metrics |
| :--- | :--- | :--- | :--- |
| **Official CLI (Cloud Quota)** | **Google Antigravity** | Official `agy usage --json` CLI (plain-text fallback) | Live 5-hour & weekly remaining `%` + reset countdown |
| **Local CLI (No Key)** | **Claude Code** | Parses `~/.claude/projects/**/*.jsonl` (deduplicated by message/request ID) | Today / 30-day tokens, per-model breakdown, estimated cost |
| **Local CLI (No Key)** | **OpenAI Codex CLI** | Parses `~/.codex/sessions/**/*.jsonl` | Delta tokens, estimated cost, live 5h / 7d rate-limit bars |
| **Local CLI (No Key)** | **Gemini CLI** | Parses `~/.gemini/tmp/**/chats/session-*.json(l)` (including `$set.messages` patches) | Input / cached / output / thoughts tokens & estimated cost |
| **Official API** | **Google Gemini API** | GCP Cloud Monitoring (`gcloud` auto-token refresh) or `GEMINI_API_KEY` check | Daily API request count & quota bar / live key status |
| **Official API** | **OpenAI API** | Organization Costs API (`sk-admin-...`) | Today / monthly actual spend & budget progress |
| **Official API** | **Anthropic API** | Cost Report API (`sk-ant-admin...`) | Today / monthly actual spend & budget progress |
| **Official API** | **DeepSeek API** | Official Balance API (standard `sk-...` key) | USD / CNY balance, topped-up & granted breakdown |
| **Official API** | **Moonshot / Kimi** | Official Balance API (standard `sk-...` key) | Available, cash, and voucher balance |
| **Aggregators & Relays** | **OpenRouter** | `/api/v1/auth/key` + `/api/v1/credits` | Remaining credits, today / monthly / total usage |
| **Aggregators & Relays** | **One API / New API** | Multiple custom relay servers (`/v1/dashboard/billing/*` & `/api/user/self`) | Remaining balance & credit usage progress |
| **Subscriptions** | **Cursor** | `WorkosCursorSessionToken` auto-sync or manual counter | Premium fast requests remaining & reset countdown |
| **Subscriptions** | **Custom Subscriptions** | One-click presets for Claude Pro, ChatGPT Plus, Copilot, Windsurf, Trae | 5h / daily / weekly / monthly cycle countdown & quick `+1` / `+10` |

---

## Build From Source

Requires **macOS 14.0+** and **Swift 5.10+** (Xcode or Command Line Tools).

```bash
git clone https://github.com/jlchen5/AIUsageBar.git
cd AIUsageBar

# Run unit tests
swift test

# Build dist/AIUsageBar.app (reads version from VERSION and generates AppIcon.icns)
chmod +x scripts/build_app.sh scripts/package_release.sh
./scripts/build_app.sh
open dist/AIUsageBar.app

# Package .dmg, .zip, and SHA256SUMS.txt
./scripts/package_release.sh v1.3.6
```

To launch at login, move `AIUsageBar.app` into `/Applications`, open it, and enable **Launch at Login** in **Preferences → General**.

---

## Provider Setup Guide

- **Google Antigravity (Live 5h / Weekly Quota)**: Install the official `agy` CLI (`curl -fsSL https://antigravity.google/cli/install.sh | bash`), run `agy` once to sign in with Google, and `AIUsageBar` will automatically sync your live account quotas via `agy usage --json`.
- **Local CLIs (Claude Code / Codex CLI / Gemini CLI)**: No API key required—token usage is automatically parsed from local session logs as you use each CLI.
- **Auto API Discovery**: Export your API keys in `~/.zshrc` (e.g. `OPENROUTER_API_KEY`, `DEEPSEEK_API_KEY`, `MOONSHOT_API_KEY`, `OPENAI_ADMIN_KEY`, `ANTHROPIC_ADMIN_KEY`) or configure custom relays in `~/.claude/settings.json`; `AIUsageBar` discovers and syncs them automatically.
- **Google Gemini API (GCP)**: Set your `GCP Project ID` (or let `AIUsageBar` detect `~/.config/gcloud`) and keep **Auto-refresh via `gcloud`** enabled.
- **Cursor**: Paste `WorkosCursorSessionToken` from `cursor.com` cookies for automatic live sync, or leave blank for manual counting.

---

## Changelog

- **v1.3.6**: Redesigned Preferences into a modern native macOS left-sidebar window with live badges, and added explicit **5h vs. Weekly (`5h 60%·周 91%`)** window labels in both the top menu bar (configurable: Both / 5h only / Weekly only) and color-coded window pills in popover cards.
- **v1.3.5**: Fixed the "Show in Menu Bar" (`顶部栏`) toggle so checking/unchecking immediately updates the macOS menu bar with strict WYSIWYG behavior (shows only the generic app icon when 0 items are checked), and redesigned the Display Manager with a live menu bar preview strip and clear Enabled vs. Available sections.
- **v1.3.4**: Kept strict 1-to-1 mapping between Display Manager and macOS menu bar for `Google Antigravity (agy)` (1 Antigravity icon in the menu bar; all Gemini & Claude/GPT 5h/weekly bars unified inside the Antigravity card) and prevented status pill text wrapping.
- **v1.3.3**: Native multi-group parsing for `agy usage --json` (separates **Gemini** and **Claude & GPT** groups with live 5h/weekly quotas, reset countdowns, and matching icons), supports dual `5h·weekly` percentages in `$·%` mode, and hides `--` empty log placeholders from the top menu bar when live data exists.
- **v1.3.2**: Synced `VERSION`, `Info.plist`, and multi-language READMEs with latest features and Release download links.
- **v1.3.1**: Fixed disabled/deleted relays re-enabling on auto-sync, added 1-click delete in Display Manager, auto-cleaned duplicate Antigravity entries, and improved real macOS `.app` icon resolution (`Gemini.app` + distinct Antigravity icon).
- **v1.3.0**: Added `AntigravityCLIProvider` syncing real-time 5-hour & weekly quotas via `agy usage --json`.
- **v1.2.0**: Added `LocalAPIDiscovery` (auto-sync local API keys & custom relays from shell/CLI configs) and `gcloud` auto-token refresh for Gemini API.
- **v1.1.0**: Added multi-app menu bar strip rendering all selected AI usages side-by-side, dedicated Display Manager page, and wake/popover auto-sync.
- **v1.0.2**: Added real `.app` icon & dynamic brand vector icons across menu bar, cards, and discovery list.
- **v1.0.1**: Added Gemini CLI `$set.messages` JSONL parsing and `nvm`/`npm` CLI path discovery.
- **v1.0.0**: Initial release with native macOS SwiftUI menu bar app, automated GitHub Releases, and multi-language READMEs.

---

## License

Licensed under the [MIT License](LICENSE).
