import Foundation

/// Fetches real-time Google Antigravity quota (all model groups, 5-hour & weekly remaining limits)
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
        let groupSnapshots = await fetchGroupSnapshots(now: now)
        if groupSnapshots.count == 1, let single = groupSnapshots.first {
            // Ensure unified Antigravity snapshot ID & brand
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "sparkles",
                accentHex: "#2563EB",
                status: single.status,
                updatedAt: now,
                quotas: single.quotas,
                subtitle: single.subtitle,
                footnote: single.footnote
            )
        }
        // Merge all model groups into ONE Antigravity card (1-to-1 with Display Manager & Menu Bar)
        var mergedQuotas: [QuotaWindow] = []
        var summaryParts: [String] = []
        for snap in groupSnapshots {
            let prefix: String
            if snap.id == "antigravity_gemini" {
                prefix = "Gemini"
            } else if snap.id == "antigravity_claude_gpt" {
                prefix = "Claude/GPT"
            } else {
                prefix = snap.name.replacingOccurrences(of: " (Antigravity)", with: "")
            }

            for q in snap.quotas {
                mergedQuotas.append(QuotaWindow(
                    id: q.id,
                    label: "\(prefix) · \(q.label)",
                    used: q.used,
                    limit: q.limit,
                    unit: q.unit,
                    resetsAt: q.resetsAt
                ))
            }
            if let primary = snap.primaryQuota {
                summaryParts.append("\(prefix) \(UsageFormatter.percent(primary.remainingFraction))")
            }
        }

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkles",
            accentHex: "#2563EB",
            status: groupSnapshots.first?.status ?? .noData("暂无配额数据"),
            updatedAt: now,
            quotas: mergedQuotas,
            subtitle: summaryParts.joined(separator: " · "),
            footnote: "实时同步自官方 agy usage --json（含 Gemini 与 Claude/GPT 全部分组）"
        )
    }

    /// Runs `agy usage --json` once and returns one live snapshot per model group
    /// (e.g. "Antigravity · Gemini" and "Antigravity · Claude & GPT").
    public func fetchGroupSnapshots(now: Date = Date()) async -> [ProviderUsageSnapshot] {
        let binaryPath: String?
        if commandRunner != nil {
            binaryPath = customBinaryPath.isEmpty ? "agy" : customBinaryPath
        } else {
            binaryPath = Self.locateAgyBinary(customPath: customBinaryPath)
        }

        guard let binary = binaryPath else {
            return [ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "sparkles",
                accentHex: "#2563EB",
                status: .notConfigured("未安装 Antigravity CLI (agy)。安装并登录后即可自动同步桌面端实时 5h / 每周配额"),
                updatedAt: now,
                subtitle: "需安装 agy CLI 自动同步",
                footnote: "安装命令：curl -fsSL https://antigravity.google/cli/install.sh | bash"
            )]
        }

        let runner = commandRunner ?? Self.runProcess

        // Prefer `agy usage --json`, fallback to `agy usage` if older version lacks `--json`
        let jsonResult = runner(binary, ["usage", "--json"])
        if jsonResult.exitCode == 0 {
            let parsed = parseGroupSnapshots(jsonResult.stdout, now: now)
            if !parsed.isEmpty {
                return parsed
            }
        }

        let textResult = runner(binary, ["usage"])
        if textResult.exitCode == 0 {
            let parsed = parseGroupSnapshots(textResult.stdout, now: now)
            if !parsed.isEmpty {
                return parsed
            }
        }

        let errOutput = [jsonResult.stderr, textResult.stderr, jsonResult.stdout, textResult.stdout]
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
        let lowerErr = errOutput.lowercased()

        if lowerErr.contains("login") || lowerErr.contains("auth") || lowerErr.contains("sign in") || lowerErr.contains("unauthenticated") {
            return [ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "sparkles",
                accentHex: "#2563EB",
                status: .notConfigured("agy CLI 尚未登录，请在终端运行 `agy` 完成 Google 账号登录后自动同步"),
                updatedAt: now,
                subtitle: "待登录 agy CLI"
            )]
        }

        let shortErr = errOutput.split(whereSeparator: \.isNewline).first.map(String.init) ?? "退出码 \(jsonResult.exitCode)"
        return [ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkles",
            accentHex: "#2563EB",
            status: .error("调用 agy usage 失败：\(shortErr)"),
            updatedAt: now,
            subtitle: "Antigravity CLI"
        )]
    }

    public func parseGroupSnapshots(_ rawOutput: String, now: Date = Date()) -> [ProviderUsageSnapshot] {
        let trimmed = rawOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // 1. Try JSON parsing
        if let jsonStart = trimmed.firstIndex(where: { $0 == "{" || $0 == "[" }),
           let jsonData = String(trimmed[jsonStart...]).data(using: .utf8),
           let parsedJSON = try? JSONSerialization.jsonObject(with: jsonData) {
            // Native official `agy usage --json` schema: command.data.groups[].buckets[]
            if let rootDict = parsedJSON as? [String: Any],
               let command = rootDict["command"] as? [String: Any],
               let data = command["data"] as? [String: Any],
               let groups = data["groups"] as? [[String: Any]],
               !groups.isEmpty {
                let snapshots = parseOfficialGroups(groups, now: now)
                if !snapshots.isEmpty {
                    return snapshots
                }
            }

            // Generic JSON fallback (e.g. flat windows/quotas arrays)
            let extracted = extractQuotasFromGenericJSON(parsedJSON)
            if !extracted.quotas.isEmpty {
                return [buildSingleSnapshot(
                    snapshotId: id,
                    displayName: name,
                    symbol: "sparkles",
                    accent: "#2563EB",
                    quotas: extracted.quotas,
                    description: extracted.planLabel.map { "方案：\($0)" },
                    now: now
                )]
            }
        }

        // 2. Plain-text fallback (`agy usage`)
        let textQuotas = extractQuotasFromText(trimmed)
        if !textQuotas.isEmpty {
            return [buildSingleSnapshot(
                snapshotId: id,
                displayName: name,
                symbol: "sparkles",
                accent: "#2563EB",
                quotas: textQuotas,
                description: nil,
                now: now
            )]
        }

        return []
    }

    private func parseOfficialGroups(_ groups: [[String: Any]], now: Date) -> [ProviderUsageSnapshot] {
        var result: [ProviderUsageSnapshot] = []

        for (idx, group) in groups.enumerated() {
            let rawGroupName = (group["name"] as? String) ?? "Group \(idx + 1)"
            let groupDesc = group["description"] as? String
            let buckets = group["buckets"] as? [[String: Any]] ?? []

            var quotas: [QuotaWindow] = []
            for bucket in buckets {
                let bucketId = (bucket["id"] as? String) ?? UUID().uuidString
                let windowRaw = (bucket["window"] as? String) ?? (bucket["name"] as? String) ?? "配额"
                let label = Self.prettyWindowLabel(windowRaw)

                let remainingFraction: Double? = {
                    if let f = Self.fractionToPercent(bucket["remaining_fraction"] ?? bucket["remainingFraction"]) {
                        return f / 100.0
                    }
                    if let p = Self.percentValue(bucket["remaining_percent"] ?? bucket["remainingPercent"]) {
                        return p / 100.0
                    }
                    if let u = Self.percentValue(bucket["used_percent"] ?? bucket["usedPercent"]) {
                        return max(0, 1.0 - u / 100.0)
                    }
                    return nil
                }()

                guard let remFrac = remainingFraction else { continue }
                let usedPct = min(max((1.0 - remFrac) * 100.0, 0), 100)
                let resetDate = Self.parseDate(bucket["reset_time"] ?? bucket["resetTime"] ?? bucket["resets_at"] ?? bucket["resetsAt"])

                quotas.append(QuotaWindow(
                    id: "agy_\(bucketId)",
                    label: label,
                    used: usedPct,
                    limit: 100.0,
                    unit: "%",
                    resetsAt: resetDate
                ))
            }

            guard !quotas.isEmpty else { continue }

            let lowerName = rawGroupName.lowercased()
            let (snapId, displayName, symbol, accent): (String, String, String, String)
            if lowerName.contains("gemini") {
                snapId = "antigravity_gemini"
                displayName = "Gemini (Antigravity)"
                symbol = "sparkle"
                accent = "#4285F4"
            } else if lowerName.contains("claude") || lowerName.contains("gpt") || lowerName.contains("3p") {
                snapId = "antigravity_claude_gpt"
                displayName = "Claude & GPT (Antigravity)"
                symbol = "brain.head.profile"
                accent = "#D97757"
            } else {
                snapId = "antigravity_group_\(idx)"
                displayName = "\(rawGroupName) (Antigravity)"
                symbol = "sparkles"
                accent = "#2563EB"
            }

            result.append(buildSingleSnapshot(
                snapshotId: snapId,
                displayName: displayName,
                symbol: symbol,
                accent: accent,
                quotas: quotas,
                description: groupDesc,
                now: now
            ))
        }

        return result
    }

    private func buildSingleSnapshot(
        snapshotId: String,
        displayName: String,
        symbol: String,
        accent: String,
        quotas: [QuotaWindow],
        description: String?,
        now: Date
    ) -> ProviderUsageSnapshot {
        // Order shorter (5-hour) window before weekly window so menu bar shows immediate limit first
        let sorted = quotas.sorted { lhs, rhs in
            let lScore = lhs.label.contains("5") || lhs.label.lowercased().contains("hour") ? 0 : 1
            let rScore = rhs.label.contains("5") || rhs.label.lowercased().contains("hour") ? 0 : 1
            return lScore < rScore
        }

        let summaryParts = sorted.prefix(2).map { q in
            "\(q.label)剩余 \(UsageFormatter.percent(q.remainingFraction))"
        }
        let subtitle = summaryParts.joined(separator: " · ")
        let footnote = description.map { "\($0)" } ?? "实时同步自官方 agy usage --json"

        return ProviderUsageSnapshot(
            id: snapshotId,
            name: displayName,
            category: category,
            symbolName: symbol,
            accentHex: accent,
            status: .ready,
            updatedAt: now,
            quotas: sorted,
            subtitle: subtitle,
            footnote: footnote
        )
    }

    // MARK: - Generic JSON Fallback Extractor

    private func extractQuotasFromGenericJSON(_ root: Any) -> (quotas: [QuotaWindow], planLabel: String?) {
        var windows: [QuotaWindow] = []
        var planLabel: String?
        var seenIDs: Set<String> = []

        func addWindow(id: String, label: String, usedPercent: Double, resetsAt: Date?) {
            let clamped = min(max(usedPercent, 0), 100)
            guard !seenIDs.contains(id) else { return }
            seenIDs.insert(id)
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
                    ?? parentKey
                    ?? "配额"
                let label = Self.prettyWindowLabel(rawLabel)
                let winId = (dict["id"] as? String) ?? "agy_\(label)"
                let resetRaw = dict["resetsAt"] ?? dict["resets_at"] ?? dict["resetTime"] ?? dict["reset_time"] ?? dict["refreshAt"] ?? dict["refresh_at"]
                let resetsAt = Self.parseDate(resetRaw)
                addWindow(id: winId, label: label, usedPercent: used, resetsAt: resetsAt)
                return
            }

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
