<p align="center">
  <img src="assets/logo.png" alt="AIUsageBar Logo" width="128" height="128" />
</p>

<h1 align="center">AIUsageBar</h1>

<p align="center">
  <strong>軽量なネイティブ macOS メニューバー AI 利用量モニター</strong><br/>
  ローカル CLI トークン・公式 API 請求・リレー残高・サブスクリプション枠をまとめて監視
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <strong>日本語</strong>
</p>

<p align="center">
  <a href="https://github.com/jlchen5/AIUsageBar/releases/latest">
    <img src="https://img.shields.io/github/v/release/jlchen5/AIUsageBar?label=%E3%83%80%E3%82%A6%E3%83%B3%E3%83%AD%E3%83%BC%E3%83%89&color=0D96F6&logo=apple&logoColor=white" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

---

## ダウンロードとインストール

**[GitHub Releases](https://github.com/jlchen5/AIUsageBar/releases/latest)** からビルド済みの macOS アプリを直接ダウンロードできます：

1. 最新リリースの **`AIUsageBar-v1.0.0-macos-arm64.dmg`**（または `.zip`）をダウンロードします。
2. **`AIUsageBar.app`** を `/Applications` フォルダにドラッグして起動します。
3. **初回起動時の注意（アドホック署名ビルド）**：macOS で「開発元を確認できない」と表示された場合は、右クリック → **開く** を選択するか、ターミナルで以下を一度実行してください：
   ```bash
   xattr -cr /Applications/AIUsageBar.app
   ```

---

## 主な機能

- **メニューバー常駐表示（`$` / `%` / `$·%` 切替）**：本日の利用額（`$`）、残量パーセント（`%`）、併用（`$·%`）、アカウント総残高、本日のトークン数をメニューバーに表示。ポップオーバー上部からワンクリックで切替可能。
- **予算・クォータアラート**：日次予算またはメイン枠が `80%` / `95%` に達するとアイコンとプログレスバーの色が自動変化。
- **ローカル AI ツール自動検出**：`/Applications`・`~/Applications`・CLI パス・ログディレクトリをスキャンし、インストール済みの AI ツール（Claude Code、Codex CLI、Gemini CLI、Antigravity、Cursor、Claude Desktop、ChatGPT、Windsurf、Trae、VS Code Copilot、Ollama、LM Studio）を検出してワンクリックで監視開始。
- **独立したネイティブ設定ウィンドウ**：`NSWindow` ベースの設定画面で `⌘V` 貼り付けやキー表示切替に対応。
- **7日間トレンドグラフ & モデル別内訳**：直近7日間の消費バーチャート、カテゴリ別フィルタ、モデルごとのトークン・コスト詳細表示を搭載。
- **安全・プライバシー重視**：API キーや Cookie は macOS キーチェーンに保存され、外部サーバーへのテレメトリ送信は一切ありません。

---

## 対応プロバイダー一覧

| カテゴリ | サービス / ツール | 取得方法 | 主な指標 |
| :--- | :--- | :--- | :--- |
| **ローカル CLI（キー不要）** | **Claude Code** | `~/.claude/projects/**/*.jsonl` を自動解析 | 本日 / 30日間トークン・モデル別内訳・推定コスト |
| **ローカル CLI（キー不要）** | **OpenAI Codex CLI** | `~/.codex/sessions/**/*.jsonl` を自動解析 | 差分トークン・推定コスト・5時間 / 7日間制限バー |
| **ローカル CLI（キー不要）** | **Gemini CLI** | `~/.gemini/tmp/**/chats/session-*.json(l)` を自動解析 | 入力 / キャッシュ / 出力 / 思考トークン・推定コスト |
| **公式 API** | **Google Gemini API** | GCP Cloud Monitoring または `GEMINI_API_KEY` 接続確認 | 本日の API リクエスト数・日次枠 / 接続状態 |
| **公式 API** | **OpenAI API** | Organization Costs API (`sk-admin-...`) | 本日 / 今月の実請求額・月間予算進捗 |
| **公式 API** | **Anthropic API** | Cost Report API (`sk-ant-admin...`) | 本日 / 今月の実請求額・月間予算進捗 |
| **公式 API** | **DeepSeek API** | 公式 Balance API | USD / CNY 残高・チャージ / 付与残高内訳 |
| **公式 API** | **Moonshot / Kimi** | 公式 Balance API | 利用可能残高・現金 / バウチャー内訳 |
| **アグリゲーター / リレー** | **OpenRouter** | `/api/v1/auth/key` + `/api/v1/credits` | 残高・本日 / 今月 / 累計消費額 |
| **アグリゲーター / リレー** | **One API / New API** | 複数カスタムリレー対応（`/v1/dashboard/billing/*`・`/api/user/self`） | 残高・クォータ使用率 |
| **サブスクリプション** | **Cursor** | `WorkosCursorSessionToken` 自動同期または手動カウント | 高速リクエスト残数・リセットまでのカウントダウン |
| **サブスクリプション** | **カスタムプラン追跡** | Antigravity / Gemini、Claude Pro、ChatGPT Plus、Copilot、Windsurf、Trae プリセット内蔵 | 5時間 / 日次 / 週次 / 月次リセット管理・クイック `+1` / `+10` |

---

## ソースからビルド

**macOS 14.0+** および **Swift 5.10+** が必要です。

```bash
git clone https://github.com/jlchen5/AIUsageBar.git
cd AIUsageBar

# ユニットテストを実行
swift test

# .app をビルド
chmod +x scripts/build_app.sh scripts/package_release.sh
./scripts/build_app.sh
open dist/AIUsageBar.app

# リリース用 .dmg / .zip を生成
./scripts/package_release.sh v1.0.0
```

---

## ライセンス

[MIT License](LICENSE) の下で公開されています。
