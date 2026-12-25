import XCTest
@testable import AIUsageCore

private final class MockHTTPClient: HTTPFetching, @unchecked Sendable {
    var handler: ((URLRequest) throws -> (Data, Int))?

    init(handler: @escaping (URLRequest) throws -> (Data, Int)) {
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let handler else { throw URLError(.badURL) }
        let (data, status) = try handler(request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.com")!,
            statusCode: status,
            httpVersion: nil,
            headerFields: nil
        )!
        return (data, response)
    }
}

final class AIUsageCoreTests: XCTestCase {
    private let utcCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private var fixedNow: Date {
        DateParsing.parseISO8601("2026-12-25T10:00:00Z")!
    }

    func testClaudeCodeJSONLDeduplicationAndCostEstimation() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let jsonl = """
        {"timestamp":"2026-12-25T08:00:00Z","requestId":"req_1","message":{"id":"msg_1","model":"claude-sonnet-4-5","usage":{"input_tokens":1000,"output_tokens":100,"cache_creation_input_tokens":0,"cache_read_input_tokens":0}}}
        {"timestamp":"2026-12-25T08:00:02Z","requestId":"req_1","message":{"id":"msg_1","model":"claude-sonnet-4-5","usage":{"input_tokens":1000,"output_tokens":500,"cache_creation_input_tokens":0,"cache_read_input_tokens":10000}}}
        {"timestamp":"2026-12-24T12:00:00Z","requestId":"req_2","costUSD":1.5,"message":{"id":"msg_2","model":"claude-opus-4-5","usage":{"input_tokens":2000,"output_tokens":1000,"cache_creation_input_tokens":0,"cache_read_input_tokens":0}}}
        """
        let fileURL = tmpDir.appendingPathComponent("session.jsonl")
        try jsonl.write(to: fileURL, atomically: true, encoding: .utf8)

        let provider = ClaudeCodeProvider(projectsPath: tmpDir.path, calendar: utcCalendar)
        let snapshot = provider.parseFiles([fileURL], now: fixedNow)

        XCTAssertTrue(snapshot.status.isHealthy)
        // msg_1 deduplicated: 1000 input ($0.003) + 500 output ($0.0075) + 10000 cache read ($0.003) = $0.0135
        XCTAssertEqual(snapshot.todayTokens?.outputTokens, 500)
        XCTAssertEqual(snapshot.todayTokens?.cacheReadTokens, 10000)
        XCTAssertEqual(snapshot.todayCostUSD ?? 0, 0.0135, accuracy: 0.0001)
        // 30-day includes msg_2 explicit cost $1.50
        XCTAssertEqual(snapshot.monthCostUSD ?? 0, 1.5135, accuracy: 0.0001)
        XCTAssertEqual(snapshot.modelsToday.count, 1)
        XCTAssertEqual(snapshot.dailyHistory.count, 7)
    }

    func testCodexCLIDeltaTokensAndRateLimits() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let jsonl = """
        {"timestamp":"2026-12-25T09:00:00Z","type":"turn_context","payload":{"model":"gpt-5-codex"}}
        {"timestamp":"2026-12-25T09:01:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":10000,"cached_input_tokens":4000,"output_tokens":1000}},"rate_limits":{"primary":{"used_percent":35.0,"window_minutes":300,"resets_at":1798200000},"secondary":{"used_percent":20.0,"window_minutes":10080}}}}
        {"timestamp":"2026-12-25T09:02:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":10000,"cached_input_tokens":4000,"output_tokens":1000}}}}
        {"timestamp":"2026-12-25T09:05:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":20000,"cached_input_tokens":8000,"output_tokens":2000}}}}
        """
        let fileURL = tmpDir.appendingPathComponent("rollout.jsonl")
        try jsonl.write(to: fileURL, atomically: true, encoding: .utf8)

        let provider = CodexCLIProvider(sessionsPath: tmpDir.path, calendar: utcCalendar)
        let snapshot = provider.parseFiles([fileURL], now: fixedNow)

        XCTAssertTrue(snapshot.status.isHealthy)
        // Total non-cached input = 20000 - 8000 = 12000; cacheRead = 8000; output = 2000
        XCTAssertEqual(snapshot.todayTokens?.inputTokens, 12000)
        XCTAssertEqual(snapshot.todayTokens?.cacheReadTokens, 8000)
        XCTAssertEqual(snapshot.todayTokens?.outputTokens, 2000)
        XCTAssertEqual(snapshot.quotas.count, 2)
        XCTAssertEqual(snapshot.quotas[0].usedPercent, 35.0, accuracy: 0.01)
        XCTAssertEqual(snapshot.quotas[1].usedPercent, 20.0, accuracy: 0.01)
    }

    func testOpenAIBillingParser() async {
        let todayStart = Int(utcCalendar.startOfDay(for: fixedNow).timeIntervalSince1970)
        let yesterdayStart = todayStart - 86400
        let payload = """
        {
          "data": [
            {"start_time": \(yesterdayStart), "results": [{"amount": {"value": 4.25, "currency": "usd"}}]},
            {"start_time": \(todayStart), "results": [{"amount": {"value": 2.50, "currency": "usd"}}]}
          ]
        }
        """
        let client = MockHTTPClient { _ in (Data(payload.utf8), 200) }
        let provider = OpenAIBillingProvider(apiKey: "sk-admin-test", monthlyBudgetUSD: 50, httpClient: client, calendar: utcCalendar)
        let snapshot = await provider.fetchUsage(now: fixedNow)

        XCTAssertTrue(snapshot.status.isHealthy)
        XCTAssertEqual(snapshot.todayCostUSD ?? 0, 2.50, accuracy: 0.001)
        XCTAssertEqual(snapshot.monthCostUSD ?? 0, 6.75, accuracy: 0.001)
        XCTAssertEqual(snapshot.primaryQuota?.limit, 50.0)
    }

    func testAnthropicBillingCentsConversion() async {
        let payload = """
        {
          "data": [
            {"starting_at": "2026-12-24T00:00:00Z", "results": [{"amount": "350.0", "currency": "USD"}]},
            {"starting_at": "2026-12-25T00:00:00Z", "results": [{"amount": "125.5", "currency": "USD"}]}
          ]
        }
        """
        let client = MockHTTPClient { _ in (Data(payload.utf8), 200) }
        let provider = AnthropicBillingProvider(adminKey: "sk-ant-admin-test", monthlyBudgetUSD: 100, httpClient: client, calendar: utcCalendar)
        let snapshot = await provider.fetchUsage(now: fixedNow)

        XCTAssertTrue(snapshot.status.isHealthy)
        XCTAssertEqual(snapshot.todayCostUSD ?? 0, 1.255, accuracy: 0.001)
        XCTAssertEqual(snapshot.monthCostUSD ?? 0, 4.755, accuracy: 0.001)
    }

    func testOpenRouterCombinedKeyAndCredits() async {
        let client = MockHTTPClient { req in
            if req.url?.path.contains("credits") == true {
                return (Data(#"{"data":{"total_credits":50.0,"total_usage":12.5}}"#.utf8), 200)
            }
            return (Data(#"{"data":{"usage":12.5,"usage_daily":1.2,"usage_monthly":9.8}}"#.utf8), 200)
        }
        let provider = OpenRouterProvider(apiKey: "sk-or-test", httpClient: client)
        let snapshot = await provider.fetchUsage(now: fixedNow)

        XCTAssertTrue(snapshot.status.isHealthy)
        XCTAssertEqual(snapshot.todayCostUSD ?? 0, 1.2, accuracy: 0.001)
        XCTAssertEqual(snapshot.remainingBalanceUSD ?? 0, 37.5, accuracy: 0.001)
        XCTAssertEqual(snapshot.totalCreditUSD ?? 0, 50.0, accuracy: 0.001)
    }

    func testRelayNewAPIAndDashboardBilling() async {
        let cfg = RelayConfig(name: "MyRelay", baseURL: "https://relay.example.com/v1/", userId: "", quotaPerDollar: 500_000)
        XCTAssertEqual(RelayAPIProvider.normalizeBaseURL(cfg.baseURL), "https://relay.example.com")

        let client = MockHTTPClient { req in
            let url = req.url?.absoluteString ?? ""
            if url.contains("subscription") {
                return (Data(#"{"hard_limit_usd": 25.0}"#.utf8), 200)
            }
            if url.contains("2026-12-25") && !url.contains("2026-09") {
                return (Data(#"{"total_usage": 150}"#.utf8), 200)
            }
            return (Data(#"{"total_usage": 1000}"#.utf8), 200)
        }

        let provider = RelayAPIProvider(config: cfg, apiKey: "sk-relay", httpClient: client, calendar: utcCalendar)
        let snapshot = await provider.fetchUsage(now: fixedNow)

        XCTAssertTrue(snapshot.status.isHealthy)
        XCTAssertEqual(snapshot.remainingBalanceUSD ?? 0, 15.0, accuracy: 0.001)
        XCTAssertEqual(snapshot.todayCostUSD ?? 0, 1.5, accuracy: 0.001)
    }

    func testCursorCookieExtractionAndUsageParsing() async {
        XCTAssertEqual(CursorProvider.extractUserId(from: "user_01ABC%3A%3Atoken123"), "user_01ABC")
        XCTAssertEqual(CursorProvider.extractUserId(from: "user_01XYZ::token456"), "user_01XYZ")
        XCTAssertEqual(CursorProvider.normalizeCookieValue("WorkosCursorSessionToken=user_1::abc"), "user_1::abc")

        let client = MockHTTPClient { _ in
            let body = #"{"gpt-4":{"numRequests":150,"maxRequestUsage":500,"numTokens":850000},"startOfMonth":"2026-12-05T00:00:00.000Z"}"#
            return (Data(body.utf8), 200)
        }
        let provider = CursorProvider(sessionCookie: "user_01ABC%3A%3Atoken", httpClient: client, calendar: utcCalendar)
        let snapshot = await provider.fetchUsage(now: fixedNow)

        XCTAssertTrue(snapshot.status.isHealthy)
        XCTAssertEqual(snapshot.primaryQuota?.used, 150)
        XCTAssertEqual(snapshot.primaryQuota?.limit, 500)
        XCTAssertEqual(snapshot.primaryQuota?.remainingPercent ?? 0, 70.0, accuracy: 0.01)
    }

    func testAggregatedMenuBarFormattingAndAlertLevels() {
        let snap1 = ProviderUsageSnapshot(
            id: "claude_code",
            name: "Claude Code",
            category: .localCLI,
            symbolName: "terminal",
            accentHex: "#D97757",
            status: .ready,
            todayCostUSD: 4.50,
            monthCostUSD: 30.0,
            todayTokens: TokenBreakdown(inputTokens: 100_000, outputTokens: 20_000)
        )
        let snap2 = ProviderUsageSnapshot(
            id: "cursor",
            name: "Cursor",
            category: .subscription,
            symbolName: "cursorarrow.rays",
            accentHex: "#3B82F6",
            status: .ready,
            quotas: [QuotaWindow(id: "q1", label: "Premium", used: 425, limit: 500, unit: "次")]
        )
        let snap3 = ProviderUsageSnapshot(
            id: "openrouter",
            name: "OpenRouter",
            category: .aggregatorRelay,
            symbolName: "network",
            accentHex: "#6366F1",
            status: .ready,
            todayCostUSD: 1.25,
            remainingBalanceUSD: 28.40
        )

        let report = AggregatedUsageReport(snapshots: [snap1, snap2, snap3], updatedAt: fixedNow, calendar: utcCalendar)

        XCTAssertEqual(report.totalTodayCostUSD, 5.75, accuracy: 0.001)
        XCTAssertEqual(report.totalRemainingBalanceUSD ?? 0, 28.40, accuracy: 0.001)
        XCTAssertEqual(report.menuBarText(mode: .smartCostOrQuota), "$5.75")
        XCTAssertEqual(report.menuBarText(mode: .primaryQuotaRemaining), "15%")
        XCTAssertEqual(report.menuBarText(mode: .costAndQuota), "$5.75 · 15%")
        XCTAssertEqual(report.menuBarText(mode: .remainingBalance), "$28.40")
        XCTAssertEqual(report.menuBarText(mode: .todayTokens), "120.0K")
        XCTAssertEqual(report.menuBarText(style: .amount, mode: .smartCostOrQuota, dailyBudgetUSD: 20.0), "$5.75")
        XCTAssertEqual(report.menuBarText(style: .percentage, mode: .smartCostOrQuota, dailyBudgetUSD: 20.0), "15%")
        XCTAssertEqual(report.menuBarText(style: .both, mode: .smartCostOrQuota, dailyBudgetUSD: 20.0), "$5.75 · 15%")
        // Cursor quota used is 85% -> warning
        XCTAssertEqual(report.alertLevel(dailyBudgetUSD: 20.0), .warning)
        // Auto active brand follows the metric source (Claude highest spend for $, Cursor for %, OpenRouter for balance)
        XCTAssertEqual(report.activeBrand(style: .amount, mode: .smartCostOrQuota), .claude)
        XCTAssertEqual(report.activeBrand(style: .percentage, mode: .smartCostOrQuota), .cursor)
        XCTAssertEqual(report.activeBrand(style: .amount, mode: .remainingBalance), .openrouter)
        XCTAssertEqual(report.activeBrand(style: .amount, mode: .smartCostOrQuota, iconSource: "default"), .generic)
        XCTAssertEqual(BrandIdentity.infer(id: "gemini_cli", name: "Gemini CLI"), .gemini)
        XCTAssertEqual(BrandIdentity.infer(id: "sub_1", name: "Antigravity / Gemini"), .antigravity)

        // Multi-provider menu bar strip ordering, filtering & metric styles
        let allItems = report.menuBarItems(
            style: .amount,
            dailyBudgetUSD: 20.0,
            hiddenIDs: ["openrouter"],
            customOrder: ["cursor", "claude_code"]
        )
        XCTAssertEqual(allItems.map(\.id), ["cursor", "claude_code"])
        XCTAssertEqual(allItems[0].brand, .cursor)
        XCTAssertEqual(allItems[0].valueText, "15%")
        XCTAssertEqual(allItems[1].brand, .claude)
        XCTAssertEqual(allItems[1].valueText, "$4.50")

        let pctItems = report.menuBarItems(style: .percentage, dailyBudgetUSD: 20.0, customOrder: ["claude_code", "cursor"])
        XCTAssertEqual(pctItems[0].valueText, "78%")
        XCTAssertEqual(pctItems[1].valueText, "15%")

        // When no subscription quota exists, percentage mode falls back to daily budget remaining %
        let costOnlyReport = AggregatedUsageReport(snapshots: [snap1], updatedAt: fixedNow, calendar: utcCalendar)
        XCTAssertEqual(costOnlyReport.menuBarText(style: .percentage, mode: .smartCostOrQuota, dailyBudgetUSD: 20.0), "78%")
        XCTAssertEqual(costOnlyReport.menuBarText(style: .both, mode: .smartCostOrQuota, dailyBudgetUSD: 20.0), "$4.50 · 78%")
    }

    func testGeminiCLIJSONAndJSONLParsing() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let chatsDir = tmpDir.appendingPathComponent("proj1/chats")
        try FileManager.default.createDirectory(at: chatsDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let sessionJSON = """
        {
          "sessionId": "s1",
          "startTime": "2026-12-25T07:00:00Z",
          "messages": [
            {
              "id": "m1",
              "timestamp": "2026-12-25T07:05:00Z",
              "type": "gemini",
              "model": "gemini-2.5-pro",
              "tokens": {"input": 10000, "cached": 4000, "output": 1000, "thoughts": 500}
            }
          ]
        }
        """
        let jsonFile = chatsDir.appendingPathComponent("session-1.json")
        try sessionJSON.write(to: jsonFile, atomically: true, encoding: .utf8)

        let sessionJSONL = """
        {"sessionId":"s2","startTime":"2026-12-25T08:00:00Z","lastUpdated":"2026-12-25T08:01:00Z"}
        {"$set":{"lastUpdated":"2026-12-25T08:01:00Z","messages":[{"id":"u1","type":"user","timestamp":"2026-12-25T08:00:00Z"},{"id":"m2","type":"gemini","timestamp":"2026-12-25T08:01:00Z","model":"gemini-2.5-flash","tokens":{"input":5000,"cached":1000,"output":500,"thoughts":0}}]}}
        """
        let jsonlFile = chatsDir.appendingPathComponent("session-2.jsonl")
        try sessionJSONL.write(to: jsonlFile, atomically: true, encoding: .utf8)

        let provider = GeminiCLIProvider(sessionsRootPath: tmpDir.path, calendar: utcCalendar)
        let snapshot = provider.parseFiles([jsonFile, jsonlFile], now: fixedNow)

        XCTAssertTrue(snapshot.status.isHealthy)
        // m1: non-cached input 6000, cached 4000, output+thoughts 1500
        // m2: non-cached input 4000, cached 1000, output 500
        XCTAssertEqual(snapshot.todayTokens?.inputTokens, 10_000)
        XCTAssertEqual(snapshot.todayTokens?.cacheReadTokens, 5_000)
        XCTAssertEqual(snapshot.todayTokens?.outputTokens, 2_000)
        XCTAssertEqual(snapshot.modelsToday.count, 2)
        XCTAssertGreaterThan(snapshot.todayCostUSD ?? 0, 0)
    }

    func testGeminiGCPMonitoringAndDeepSeekMoonshotBalances() async {
        let gcpPayload = """
        {
          "timeSeries": [
            {"points": [{"value": {"int64Value": "320"}}]},
            {"points": [{"value": {"int64Value": "130"}}]}
          ]
        }
        """
        let gcpClient = MockHTTPClient { _ in (Data(gcpPayload.utf8), 200) }
        let geminiProvider = GeminiAPIProvider(
            apiKey: nil,
            gcpProjectId: "my-gcp-proj",
            gcpAccessToken: "ya29.test",
            dailyRequestLimit: 1000,
            httpClient: gcpClient,
            calendar: utcCalendar
        )
        let gcpSnap = await geminiProvider.fetchUsage(now: fixedNow)
        XCTAssertTrue(gcpSnap.status.isHealthy)
        XCTAssertEqual(gcpSnap.primaryQuota?.used, 450)
        XCTAssertEqual(gcpSnap.primaryQuota?.remainingPercent ?? 0, 55.0, accuracy: 0.01)

        let dsPayload = #"{"is_available":true,"balance_infos":[{"currency":"USD","total_balance":"12.34","granted_balance":"2.00","topped_up_balance":"10.34"}]}"#
        let dsSnap = await DeepSeekProvider(apiKey: "sk-ds", httpClient: MockHTTPClient { _ in (Data(dsPayload.utf8), 200) }).fetchUsage(now: fixedNow)
        XCTAssertTrue(dsSnap.status.isHealthy)
        XCTAssertEqual(dsSnap.remainingBalanceUSD ?? 0, 12.34, accuracy: 0.001)

        let msPayload = #"{"data":{"available_balance":72.0,"cash_balance":50.0,"voucher_balance":22.0}}"#
        let msSnap = await MoonshotProvider(apiKey: "sk-ms", httpClient: MockHTTPClient { _ in (Data(msPayload.utf8), 200) }).fetchUsage(now: fixedNow)
        XCTAssertTrue(msSnap.status.isHealthy)
        XCTAssertEqual(msSnap.remainingBalanceUSD ?? 0, 10.0, accuracy: 0.01)
    }

    func testLocalAPIDiscoveryParsesShellClaudeRelayAndGcloud() throws {
        let tmpHome = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let claudeDir = tmpHome.appendingPathComponent(".claude")
        let gcloudDir = tmpHome.appendingPathComponent(".config/gcloud/configurations")
        try FileManager.default.createDirectory(at: claudeDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: gcloudDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpHome) }

        let zshrc = """
        # Comment line
        export OPENROUTER_API_KEY="sk-or-v1-1234567890abcdef"
        export DEEPSEEK_API_KEY='sk-ds-998877665544'
        export GEMINI_API_KEY=AIzaSyTestKey123456789
        export OPENAI_ADMIN_KEY=sk-admin-secret123456
        """
        try zshrc.write(to: tmpHome.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)

        let claudeSettings = """
        {
          "env": {
            "ANTHROPIC_BASE_URL": "https://relay.mycorp.ai/v1",
            "ANTHROPIC_AUTH_TOKEN": "sk-relay-token-abcdef1234"
          }
        }
        """
        try claudeSettings.write(to: claudeDir.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)

        let gcloudCfg = """
        [core]
        project = my-gemini-gcp-project
        """
        try gcloudCfg.write(to: gcloudDir.appendingPathComponent("config_default"), atomically: true, encoding: .utf8)

        let discovered = LocalAPIDiscovery.scan(extraEnv: [:], homeDirectory: tmpHome.path)
        let targets = Set(discovered.map(\.target))

        XCTAssertTrue(targets.contains(.openRouter))
        XCTAssertTrue(targets.contains(.deepSeek))
        XCTAssertTrue(targets.contains(.geminiAPIKey))
        XCTAssertTrue(targets.contains(.openAIAdmin))
        XCTAssertTrue(targets.contains(.geminiGCPProject))
        XCTAssertTrue(targets.contains(.customRelay))

        let relay = discovered.first { $0.target == .customRelay }
        XCTAssertEqual(relay?.baseURL, "https://relay.mycorp.ai")
        XCTAssertEqual(relay?.sourceFile, "~/.claude/settings.json")
        XCTAssertEqual(discovered.first { $0.target == .geminiGCPProject }?.secretValue, "my-gemini-gcp-project")
    }

    func testAntigravityCLIJSONAndTextParsing() async {
        // Real official `agy usage --json` schema with multiple model groups
        let officialJSON = """
        {
          "status": "SUCCESS",
          "command": {
            "name": "usage",
            "data": {
              "groups": [
                {
                  "name": "Gemini Models",
                  "description": "Models within this group: Gemini Neon, Gemini Carbon",
                  "buckets": [
                    {"id": "gemini-weekly", "name": "Weekly Limit Remaining", "window": "weekly", "remaining_fraction": 0.906, "reset_time": "2027-01-01T00:35:13Z"},
                    {"id": "gemini-5h", "name": "Five Hour Limit Remaining", "window": "5h", "remaining_fraction": 0.624, "reset_time": "2026-12-25T05:35:13Z"}
                  ]
                },
                {
                  "name": "Claude and GPT models",
                  "description": "Models within this group: Claude Opus 5.5, Claude Sonnet 5.5",
                  "buckets": [
                    {"id": "3p-weekly", "name": "Weekly Limit Remaining", "window": "weekly", "remaining_fraction": 1},
                    {"id": "3p-5h", "name": "Five Hour Limit Remaining", "window": "5h", "remaining_fraction": 1}
                  ]
                }
              ]
            }
          }
        }
        """
        let jsonProvider = AntigravityCLIProvider { _, args in
            if args.contains("--json") {
                return (0, officialJSON, "")
            }
            return (1, "", "unsupported")
        }
        let unifiedSnap = await jsonProvider.fetchUsage(now: fixedNow)
        XCTAssertEqual(unifiedSnap.id, "antigravity_cli")
        XCTAssertEqual(unifiedSnap.brand, .antigravity)
        XCTAssertEqual(unifiedSnap.quotas.count, 4)
        XCTAssertEqual(unifiedSnap.quotas[0].label, "Gemini · 5小时窗口")
        XCTAssertEqual(unifiedSnap.quotas[0].remainingPercent, 62.4, accuracy: 0.1)
        XCTAssertEqual(unifiedSnap.quotas[1].label, "Gemini · 每周窗口")
        XCTAssertEqual(unifiedSnap.quotas[1].remainingPercent, 90.6, accuracy: 0.1)
        XCTAssertEqual(unifiedSnap.quotas[2].label, "Claude/GPT · 5小时窗口")
        XCTAssertEqual(unifiedSnap.quotas[2].remainingPercent, 100.0, accuracy: 0.01)

        // Strict WYSIWYG: menu bar shows exactly what is not in hiddenIDs
        let emptySnap = ProviderUsageSnapshot(
            id: "gemini_cli",
            name: "Gemini CLI",
            category: .localCLI,
            symbolName: "sparkle",
            accentHex: "#4285F4",
            status: .noData("no logs")
        )
        let mixedReport = AggregatedUsageReport(snapshots: [emptySnap, unifiedSnap], updatedAt: fixedNow, calendar: utcCalendar)
        let bothChecked = mixedReport.menuBarItems(style: .both, dailyBudgetUSD: 20.0)
        XCTAssertEqual(bothChecked.map(\.id), ["gemini_cli", "antigravity_cli"])

        let onlyAntigravity = mixedReport.menuBarItems(style: .both, dailyBudgetUSD: 20.0, quotaWindowDisplay: .both, hiddenIDs: ["gemini_cli"])
        XCTAssertEqual(onlyAntigravity.map(\.id), ["antigravity_cli"])
        XCTAssertEqual(onlyAntigravity[0].brand, .antigravity)
        XCTAssertEqual(onlyAntigravity[0].valueText, "5h 62%·周 91%")

        let only5h = mixedReport.menuBarItems(style: .percentage, dailyBudgetUSD: 20.0, quotaWindowDisplay: .fiveHourOnly, hiddenIDs: ["gemini_cli"])
        XCTAssertEqual(only5h[0].valueText, "5h 62%")

        let onlyWeekly = mixedReport.menuBarItems(style: .percentage, dailyBudgetUSD: 20.0, quotaWindowDisplay: .weeklyOnly, hiddenIDs: ["gemini_cli"])
        XCTAssertEqual(onlyWeekly[0].valueText, "周 91%")

        let noneChecked = mixedReport.menuBarItems(style: .both, dailyBudgetUSD: 20.0, hiddenIDs: ["gemini_cli", "antigravity_cli"])
        XCTAssertTrue(noneChecked.isEmpty)

        // Plain-text fallback when `--json` fails
        let textOut = """
        Gemini Models
        Weekly Limit Remaining: 94%
        Five Hour Limit Remaining: 79%
        """
        let textProvider = AntigravityCLIProvider { _, args in
            if args.contains("--json") {
                return (1, "", "unknown flag --json")
            }
            return (0, textOut, "")
        }
        let textSnap = await textProvider.fetchUsage(now: fixedNow)
        XCTAssertTrue(textSnap.status.isHealthy)
        XCTAssertEqual(textSnap.quotas.count, 2)
        XCTAssertEqual(textSnap.quotas[0].remainingPercent, 79.0, accuracy: 0.01)
        XCTAssertEqual(textSnap.quotas[1].remainingPercent, 94.0, accuracy: 0.01)
    }
}
