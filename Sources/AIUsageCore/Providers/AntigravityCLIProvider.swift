import Foundation

/// Fetches real-time Google Antigravity quota (5-hour & weekly remaining limits)
/// via the official documented `agy usage --json` CLI command (with plain-text fallback).
public struct AntigravityCLIProvider: UsageProvider {
    public let id = "antigravity_cli"
    public let name = "Antigravity"
    public let category: ProviderCategory = .subscription

    private let customBinaryPath: String
    private let commandRunner: (@Sendable (String, [String]) -> (exitCode: Int32, stdout: String, stderr: String))?

    public init(
        customBinaryPath: String = "",
        commandRunner: (@Sendable (String, [String]) -> (exitCode: Int32, stdout: String, stderr: String))? = nil
    ) {
        self.customBinaryPath = customBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines)
        self.commandRunner = commandRunner
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        let binaryPath: String?
        if commandRunner != nil {
            binaryPath = customBinaryPath.isEmpty ? "agy" : customBinaryPath
        } else {
            binaryPath = Self.locateAgyBinary(customPath: customBinaryPath)
        }

        guard let binary = binaryPath else {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "sparkles",
                accentHex: "#2563EB",
                status: .notConfigured("未安装 Antigravity CLI (agy)。安装并登录后即可自动同步桌面端实时 5h / 每周配额"),
                updatedAt: now,
                subtitle: "需安装 agy CLI 自动同步",
                footnote: "安装命令：curl -fsSL https://antigravity.google/cli/install.sh | bash"
            )
        }

        let runner = commandRunner ?? Self.runProcess

        // Prefer `agy usage --json`, fallback to `agy usage` if older version lacks `--json`
        let jsonResult = runner(binary, ["usage", "--json"])
        if jsonResult.exitCode == 0,
           let snapshot = parseUsageOutput(jsonResult.stdout, now: now) {
            return snapshot
        }

        let textResult = runner(binary, ["usage"])
        if textResult.exitCode == 0,
           let snapshot = parseUsageOutput(textResult.stdout, now: now) {
            return snapshot
        }

        let errOutput = [jsonResult.stderr, textResult.stderr, jsonResult.stdout, textResult.stdout]
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
        let lowerErr = errOutput.lowercased()

        if lowerErr.contains("login") || lowerErr.contains("auth") || lowerErr.contains("sign in") || lowerErr.contains("unauthenticated") {
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "sparkles",
                accentHex: "#2563EB",
                status: .notConfigured("agy CLI 尚未登录，请在终端运行 `agy` 完成 Google 账号登录后自动同步"),
                updatedAt: now,
                subtitle: "待登录 agy CLI"
            )
        }

        let shortErr = errOutput.split(whereSeparator: \.isNewline).first.map(String.init) ?? "退出码 \(jsonResult.exitCode)"
        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkles",
            accentHex: "#2563EB",
            status: .error("调用 agy usage 失败：\(shortErr)"),
            updatedAt: now,
            subtitle: "Antigravity CLI"
        )
    }

    public func parseUsageOutput(_ rawOutput: String, now: Date = Date()) -> ProviderUsageSnapshot? {
        let trimmed = rawOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1. Try JSON parsing (extract JSON payload even if CLI printed preamble lines)
        if let jsonStart = trimmed.firstIndex(where: { $0 == "{" || $0 == "[" }),
           let jsonData = String(trimmed[jsonStart...]).data(using: .utf8),
           let parsedJSON = try? JSONSerialization.jsonObject(with: jsonData) {
            let extracted = extractQuotasFromJSON(parsedJSON)
            if !extracted.quotas.isEmpty {
                return buildSnapshot(quotas: extracted.quotas, planLabel: extracted.planLabel, now: now)
            }
        }

        // 2. Fallback: Plain-text parsing (`agy usage`)
        let textQuotas = extractQuotasFromText(trimmed)
        if !textQuotas.isEmpty {
            return buildSnapshot(quotas: textQuotas, planLabel: nil, now: now)
        }

        return nil
    }

    private func buildSnapshot(quotas: [QuotaWindow], planLabel: String?, now: Date) -> ProviderUsageSnapshot {
        // Order shorter (5-hour) window before weekly window so menu bar shows the immediate limit first
        let sorted = quotas.sorted { lhs, rhs in
            let lScore = lhs.label.contains("5") || lhs.label.lowercased().contains("hour") ? 0 : 1
            let rScore = rhs.label.contains("5") || rhs.label.lowercased().contains("hour") ? 0 : 1
            return lScore < rScore
        }

        let summaryParts = sorted.prefix(2).map { q in
            "\(q.label)剩余 \(UsageFormatter.percent(q.remainingFraction))"
        }
        let subtitle = summaryParts.joined(separator: " · ")
        let footnote = planLabel.map { "方案：\($0) · 同步自 agy usage" } ?? "实时同步自官方 agy usage CLI"

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkles",
            accentHex: "#2563EB",
            status: .ready,
            updatedAt: now,
            quotas: sorted,
            subtitle: subtitle,
            footnote: footnote
        )
    }

    // MARK: - Flexible JSON Extractor

    private func extractQuotasFromJSON(_ root: Any) -> (quotas: [QuotaWindow], planLabel: String?) {
        var windows: [QuotaWindow] = []
        var planLabel: String?
        var seenLabels: Set<String> = []

        func addWindow(id: String, label: String, usedPercent: Double, resetsAt: Date?) {
            let clamped = min(max(usedPercent, 0), 100)
            guard !seenLabels.contains(label) else { return }
            seenLabels.insert(label)
            windows.append(QuotaWindow(
                id: id,
                label: label,
                used: clamped,
                limit: 100.0,
                unit: "%",
                resetsAt: resetsAt
            ))
        }

        func inspectDict(_ dict: [String: Any], parentKey: String?) {
            if planLabel == nil {
                for k in ["plan", "tier", "planName", "plan_name", "subscriptionTier"] {
                    if let p = dict[k] as? String, !p.isEmpty {
                        planLabel = p
                        break
                    }
                }
            }

            // Check if this dictionary itself represents a quota window
            let remainingPct = Self.percentValue(dict["remainingPercent"] ?? dict["remaining_percent"] ?? dict["percentRemaining"] ?? dict["percent_remaining"])
            let remainingFrac = Self.fractionToPercent(dict["remainingFraction"] ?? dict["remaining_fraction"] ?? dict["remainingRatio"])
            let usedPct = Self.percentValue(dict["usedPercent"] ?? dict["used_percent"] ?? dict["percentUsed"] ?? dict["percent_used"])
            let usedFrac = Self.fractionToPercent(dict["usedFraction"] ?? dict["used_fraction"] ?? dict["usedRatio"])

            let resolvedUsed: Double? = {
                if let r = remainingPct { return 100.0 - r }
                if let r = remainingFrac { return 100.0 - r }
                if let u = usedPct { return u }
                if let u = usedFrac { return u }
                return nil
            }()

            if let used = resolvedUsed {
                let rawLabel = (dict["label"] as? String)
                    ?? (dict["name"] as? String)
                    ?? (dict["window"] as? String)
                    ?? (dict["model"] as? String)
                    ?? (dict["modelGroup"] as? String)
                    ?? parentKey
                    ?? "配额"
                let label = Self.prettyWindowLabel(rawLabel)
                let resetRaw = dict["resetsAt"] ?? dict["resets_at"] ?? dict["resetTime"] ?? dict["reset_time"] ?? dict["refreshAt"] ?? dict["refresh_at"]
                let resetsAt = Self.parseDate(resetRaw)
                addWindow(id: "agy_\(label)", label: label, usedPercent: used, resetsAt: resetsAt)
                return
            }

            // Recurse into nested dictionaries and arrays
            for (key, value) in dict {
                if let subDict = value as? [String: Any] {
                    inspectDict(subDict, parentKey: key)
                } else if let arr = value as? [[String: Any]] {
                    for item in arr {
                        inspectDict(item, parentKey: key)
                    }
                }
            }
        }

        if let dict = root as? [String: Any] {
            inspectDict(dict, parentKey: nil)
        } else if let arr = root as? [[String: Any]] {
            for item in arr {
                inspectDict(item, parentKey: nil)
            }
        }

        return (windows, planLabel)
    }

    // MARK: - Plain-text Fallback Parser

    private func extractQuotasFromText(_ text: String) -> [QuotaWindow] {
        var windows: [QuotaWindow] = []
        var seen: Set<String> = []
        let regex = try? NSRegularExpression(pattern: #"(\d+(?:\.\d+)?)\s*%"#)

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            guard let regex,
                  let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let numRange = Range(match.range(at: 1), in: line),
                  let pct = Double(line[numRange]) else {
                continue
            }

            let lower = line.lowercased()
            let label: String
            if lower.contains("5-hour") || lower.contains("5 hour") || lower.contains("five hour") || lower.contains("5h") || line.contains("5小时") {
                label = "5小时窗口"
            } else if lower.contains("weekly") || lower.contains("week") || lower.contains("7-day") || lower.contains("7d") || line.contains("每周") {
                label = "每周窗口"
            } else if lower.contains("gemini") {
                label = "Gemini 模型配额"
            } else if lower.contains("claude") {
                label = "Claude 模型配额"
            } else {
                label = "Antigravity 额度"
            }

            guard !seen.contains(label) else { continue }
            seen.insert(label)

            let isUsed = lower.contains("used") || line.contains("已用")
            let usedPct = isUsed ? pct : (100.0 - pct)

            windows.append(QuotaWindow(
                id: "agy_txt_\(label)",
                label: label,
                used: min(max(usedPct, 0), 100),
                limit: 100.0,
                unit: "%"
            ))
        }
        return windows
    }

    // MARK: - Binary Location & Process Execution

    public static func locateAgyBinary(customPath: String = "") -> String? {
        let fm = FileManager.default
        if !customPath.isEmpty {
            let expanded = DateParsing.expandTilde(customPath)
            if fm.isExecutableFile(atPath: expanded) { return expanded }
        }
        let candidates = [
            DateParsing.expandTilde("~/.local/bin/agy"),
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            DateParsing.expandTilde("~/.antigravity/bin/agy"),
            "/Applications/Antigravity.app/Contents/Resources/app/bin/agy"
        ]
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                let c = "\(dir)/agy"
                if fm.isExecutableFile(atPath: c) { return c }
            }
        }
        return nil
    }

    private static func runProcess(binary: String, args: [String]) -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = args

        // Ensure PATH includes standard user bin folders
        var env = ProcessInfo.processInfo.environment
        let extra = "\(DateParsing.expandTilde("~/.local/bin")):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        env["PATH"] = env["PATH"].map { "\($0):\(extra)" } ?? extra
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }

        // Wait up to 10 seconds so CLI never blocks menu bar refresh
        let deadline = Date().addingTimeInterval(10)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            return (-2, "", "agy 命令超时")
        }

        let stdout = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let stderr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (process.terminationStatus, stdout, stderr)
    }

    private static func prettyWindowLabel(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("five") || lower.contains("5h") || lower.contains("5_hour") || lower.contains("5-hour") || lower.contains("short") {
            return "5小时窗口"
        }
        if lower.contains("week") || lower.contains("7d") || lower.contains("7_day") {
            return "每周窗口"
        }
        return raw
    }

    private static func percentValue(_ raw: Any?) -> Double? {
        guard let v = doubleValue(raw) else { return nil }
        // If API returns 0..1 inside a *Percent field, normalize cleanly
        return (v > 0 && v <= 1.0) ? (v * 100.0) : v
    }

    private static func fractionToPercent(_ raw: Any?) -> Double? {
        guard let v = doubleValue(raw) else { return nil }
        return v <= 1.0 ? (v * 100.0) : v
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let v = raw as? Double { return v }
        if let v = raw as? Int { return Double(v) }
        if let v = raw as? NSNumber { return v.doubleValue }
        if let v = raw as? String { return Double(v) }
        return nil
    }

    private static func parseDate(_ raw: Any?) -> Date? {
        if let str = raw as? String {
            return DateParsing.parseISO8601(str)
        }
        if let num = doubleValue(raw), num > 1_000_000_000 {
            return Date(timeIntervalSince1970: num > 10_000_000_000 ? num / 1000.0 : num)
        }
        return nil
    }
}
