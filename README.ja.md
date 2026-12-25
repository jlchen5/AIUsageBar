<p align="center">
  <img src="assets/logo.png" alt="AIUsageBar Logo" width="128" height="128" />
</p>

<h1 align="center">AIUsageBar</h1>

<p align="center">
  <strong>軽量なネイティブ macOS メニューバー AI 利用量モニター</strong><br/>
  Antigravity クォータ・ローカル CLI トークン・公式 API 請求・リレー残高・サブスク枠を一括監視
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
  <img src="https://img.shields.io/badge/Version-v1.3.6-0D96F6" alt="Version v1.3.6" />
  <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License" />
</p>

---

## ダウンロードとインストール（`v1.3.6`）

**[GitHub Releases](https://github.com/jlchen5/AIUsageBar/releases/latest)** からビルド済みの macOS アプリを直接ダウンロードできます：

1. 最新リリースの **`AIUsageBar-v1.3.6-macos-arm64.dmg`**（または **`AIUsageBar-v1.3.6-macos-arm64.zip`**）をダウンロードします。
2. **`AIUsageBar.app`** を `/Applications` フォルダにドラッグして起動します。
3. **初回起動時の注意（アドホック署名ビルド）**：macOS で「開発元を確認できない」と表示された場合は、右クリック → **開く** を選択するか、ターミナルで以下を一度実行してください：
   ```bash
   xattr -cr /Applications/AIUsageBar.app
   ```

---

## 主な機能

- **複数 AI をメニューバーに並列表示**：選択したすべての AI ツールの**実アプリ/ブランドアイコン＋リアルタイム利用量**（`$` / `%` / `$·%` 切替）を macOS メニューバーに横並び表示（ライト/ダーク自動対応）。コンパクト集計モードにも対応。
- **専用の「表示管理」設定ページ**：監視の ON/OFF、メニューバーへの表示切替、並び替え、カスタムリレー/サブスクのワンクリック削除を一画面で完結。
- **自動同期 & ローカル API 自動検出**：
  - 30 秒〜30 分間隔の自動バックグラウンド同期、スリープ復帰時・ポップオーバー表示時の自動更新、サブスク周期の自動リセットに対応。
  - `~/.zshrc`、`~/.claude/settings.json`、`~/.gemini/.env`、`~/.codex/config.toml`、`~/.config/gcloud` から API キーやリレー設定を自動検出して同期（手動で無効化・削除した項目は再有効化しません）。
- **Antigravity リアルタイムクォータ同期**：公式 `agy usage --json` CLI を呼び出し、5 時間枠・週間枠の残りパーセントとリセットカウントダウンをリアルタイム表示。
- **ネイティブ `.app` アイコン対応**：LaunchServices 経由で `Gemini.app`、`Claude.app`、`ChatGPT.app`、`Cursor.app` などの実アイコンを表示。
- **7日間トレンドグラフ & モデル別内訳**：直近7日間の消費チャートとモデル別のトークン・コスト内訳を展開表示。

---

## 対応プロバイダー一覧

| カテゴリ | サービス / ツール | 取得方法 | 主な指標 |
| :--- | :--- | :--- | :--- |
| **公式 CLI（クラウド枠）** | **Google Antigravity** | 公式 `agy usage --json` CLI（テキストフォールバック対応） | 5時間枠・週間枠の残り `%` とリセット残時間 |
| **ローカル CLI（キー不要）** | **Claude Code** | `~/.claude/projects/**/*.jsonl` を自動解析 | 本日 / 30日間トークン・モデル別内訳・推定コスト |
| **ローカル CLI（キー不要）** | **OpenAI Codex CLI** | `~/.codex/sessions/**/*.jsonl` を自動解析 | 差分トークン・推定コスト・5時間 / 7日間制限バー |
| **ローカル CLI（キー不要）** | **Gemini CLI** | `~/.gemini/tmp/**/chats/session-*.json(l)`（`$set.messages` 対応） | 入力 / キャッシュ / 出力 / 思考トークン・推定コスト |
| **公式 API** | **Google Gemini API** | GCP Cloud Monitoring（`gcloud` 自動トークン更新）または `GEMINI_API_KEY` | 本日の API リクエスト数・日次枠 / 接続状態 |
| **公式 API** | **OpenAI API** | Organization Costs API (`sk-admin-...`) | 本日 / 今月の実請求額・月間予算進捗 |
| **公式 API** | **Anthropic API** | Cost Report API (`sk-ant-admin...`) | 本日 / 今月の実請求額・月間予算進捗 |
| **公式 API** | **DeepSeek API** | 公式 Balance API | USD / CNY 残高・チャージ / 付与残高内訳 |
| **公式 API** | **Moonshot / Kimi** | 公式 Balance API | 利用可能残高・現金 / バウチャー内訳 |
| **アグリゲーター / リレー** | **OpenRouter** | `/api/v1/auth/key` + `/api/v1/credits` | 残高・本日 / 今月 / 累計消費額 |
| **アグリゲーター / リレー** | **One API / New API** | 複数カスタムリレー対応（`/v1/dashboard/billing/*`・`/api/user/self`） | 残高・クォータ使用率 |
| **サブスクリプション** | **Cursor** | `WorkosCursorSessionToken` 自動同期または手動カウント | 高速リクエスト残数・リセットまでのカウントダウン |
| **サブスクリプション** | **カスタムプラン追跡** | Claude Pro、ChatGPT Plus、Copilot、Windsurf、Trae プリセット内蔵 | 5時間 / 日次 / 週次 / 月次リセット管理・クイック `+1` / `+10` |

---

## ソースからビルド

**macOS 14.0+** および **Swift 5.10+** が必要です。

```bash
git clone https://github.com/jlchen5/AIUsageBar.git
cd AIUsageBar

# ユニットテストを実行
swift test

# .app をビルド（VERSION を自動読み込み、AppIcon.icns を生成）
chmod +x scripts/build_app.sh scripts/package_release.sh
./scripts/build_app.sh
open dist/AIUsageBar.app

# リリース用 .dmg / .zip を生成
./scripts/package_release.sh v1.3.6
```

---

## 変更履歴

- **v1.3.6**：設定ウィンドウをネイティブ macOS 風の左サイドバー UI に刷新、メニューバーおよびカード内で **5時間枠 (`5h`)** と **週間枠 (`周`)** のクォータを明示的に区別表示（同時表示 / 5h のみ / 週間のみ切替対応）。
- **v1.3.5**：メニューバー表示チェックボックスが即座に反映されるよう修正（全解除時はデフォルトアイコンのみ表示）、表示管理画面にメニューバーのリアルタイムプレビューと「有効 / 追加可能」の 2 セクション構成を導入。
- **v1.3.4**：`Google Antigravity (agy)` を表示管理とメニューバーで厳密に 1 対 1 表示に統一（メニューバーには Antigravity アイコン 1 つのみ表示し、ドロップダウンカード内で Gemini・Claude/GPT の全 4 本のバーを確認可能）、プレビューバッジの折り返しを修正。
- **v1.3.3**：`agy usage --json` の全モデルグループ（**Gemini** / **Claude & GPT**）をネイティブ解析して個別カード・実アイコンで表示、`$·%` モードで 5h・週間枠の同時表示に対応、ライブデータがある場合にメニューバーの `--` プレースホルダーを自動非表示化。
- **v1.3.2**：`VERSION`・`Info.plist`・多言語 README のバージョンとダウンロード案内を同期。
- **v1.3.1**：無効化・削除したリレーの再有効化バグを修正、表示管理でのワンクリック削除、`Gemini.app` 実アイコンおよび Antigravity 専用アイコン対応。
- **v1.3.0**：公式 `agy usage --json` による Antigravity 5時間/週間枠のリアルタイム同期を追加。
- **v1.2.0**：シェル/CLI 設定からのローカル API 自動検出・同期および `gcloud` 自動トークン更新を追加。
- **v1.1.0**：複数 AI のメニューバー並列表示、専用「表示管理」ページ、スリープ復帰時自動同期を追加。
- **v1.0.0〜v1.0.2**：初回リリース、ブランド/実アプリアイコン対応、Gemini CLI `$set.messages` 形式サポート。

---

## ライセンス

[MIT License](LICENSE) の下で公開されています。
