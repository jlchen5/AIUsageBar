import Foundation

public enum DetectedToolKind: String, Codable, Sendable {
    case localCLIWithLogs   // Can auto-parse local token/cost logs without API key
    case desktopIDEOrApp    // Installed desktop app/IDE (subscription or session cookie)
    case localRuntime       // Local model runtime (e.g. Ollama, LM Studio)
}

public struct DetectedAITool: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let kind: DetectedToolKind
    public let symbolName: String
    public let accentHex: String
    public let detectedPath: String
    public let monitoringHint: String
    public let supportsAutoLogs: Bool

    public init(
        id: String,
        name: String,
        kind: DetectedToolKind,
        symbolName: String,
        accentHex: String,
        detectedPath: String,
        monitoringHint: String,
        supportsAutoLogs: Bool
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.detectedPath = detectedPath
        self.monitoringHint = monitoringHint
        self.supportsAutoLogs = supportsAutoLogs
    }

    public var brand: BrandIdentity {
        BrandIdentity.infer(id: id, name: name)
    }
}

/// Scans standard macOS application folders, CLI binary locations, and local log directories
/// to discover installed AI tools automatically.
public enum LocalAIDiscovery {
    public static func scan() -> [DetectedAITool] {
        var found: [DetectedAITool] = []
        let fm = FileManager.default

        // 1. Claude Code CLI
        if let path = firstExisting([
            "~/.claude/projects",
            "~/.config/claude/projects",
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
            "~/.local/bin/claude"
        ], fm: fm) ?? findInPATH("claude", fm: fm) {
            found.append(DetectedAITool(
                id: "claude_code",
                name: "Claude Code",
                kind: .localCLIWithLogs,
                symbolName: "terminal.fill",
                accentHex: "#D97757",
                detectedPath: path,
                monitoringHint: "可免 Key 自动解析本地 JSONL 日志",
                supportsAutoLogs: true
            ))
        }

        // 2. OpenAI Codex CLI
        if let path = firstExisting([
            "~/.codex/sessions",
            "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex",
            "~/.local/bin/codex"
        ], fm: fm) ?? findInPATH("codex", fm: fm) {
            found.append(DetectedAITool(
                id: "codex_cli",
                name: "OpenAI Codex CLI",
                kind: .localCLIWithLogs,
                symbolName: "chevron.left.forwardslash.chevron.right",
                accentHex: "#10A37F",
                detectedPath: path,
                monitoringHint: "可免 Key 自动解析本地会话与限流进度",
                supportsAutoLogs: true
            ))
        }

        // 3. Gemini CLI (@google/gemini-cli)
        if let path = firstExisting([
            "~/.gemini/tmp",
            "/opt/homebrew/bin/gemini",
            "/usr/local/bin/gemini",
            "~/.local/bin/gemini"
        ], fm: fm) ?? findInPATH("gemini", fm: fm) {
            found.append(DetectedAITool(
                id: "gemini_cli",
                name: "Gemini CLI",
                kind: .localCLIWithLogs,
                symbolName: "sparkle",
                accentHex: "#4285F4",
                detectedPath: path,
                monitoringHint: "可免 Key 自动解析 ~/.gemini/tmp 会话 Token",
                supportsAutoLogs: true
            ))
        }

        // 4. Google Antigravity (App or `agy` CLI)
        let agyBin = findInPATH("agy", fm: fm) ?? firstExisting([
            "~/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy"
        ], fm: fm)
        if let path = agyBin ?? firstExisting([
            "/Applications/Antigravity.app",
            "~/Applications/Antigravity.app",
            "~/.gemini/antigravity"
        ], fm: fm) {
            let hasCLI = (agyBin != nil)
            found.append(DetectedAITool(
                id: "antigravity_cli",
                name: "Google Antigravity",
                kind: hasCLI ? .localCLIWithLogs : .desktopIDEOrApp,
                symbolName: "sparkles",
                accentHex: "#2563EB",
                detectedPath: path,
                monitoringHint: hasCLI
                    ? "已安装 agy CLI，可直接通过 agy usage --json 实时同步 5h / 每周配额"
                    : "已安装桌面端；安装官方 agy CLI 登录后即可自动实时同步云端配额",
                supportsAutoLogs: hasCLI
            ))
        }

        // 5. Cursor
        if let path = firstExisting([
            "/Applications/Cursor.app",
            "~/Applications/Cursor.app",
            "~/Library/Application Support/Cursor"
        ], fm: fm) {
            found.append(DetectedAITool(
                id: "cursor",
                name: "Cursor",
                kind: .desktopIDEOrApp,
                symbolName: "cursorarrow.rays",
                accentHex: "#3B82F6",
                detectedPath: path,
                monitoringHint: "支持填入 Session Cookie 自动同步或手动计数",
                supportsAutoLogs: false
            ))
        }

        // 6. Claude Desktop
        if let path = firstExisting([
            "/Applications/Claude.app",
            "~/Applications/Claude.app"
        ], fm: fm) {
            found.append(DetectedAITool(
                id: "claude_desktop",
                name: "Claude Desktop",
                kind: .desktopIDEOrApp,
                symbolName: "message.badge.waveform",
                accentHex: "#CC785C",
                detectedPath: path,
                monitoringHint: "可一键添加 Claude Pro / Max 5小时周期追踪",
                supportsAutoLogs: false
            ))
        }

        // 7. ChatGPT Desktop
        if let path = firstExisting([
            "/Applications/ChatGPT.app",
            "~/Applications/ChatGPT.app"
        ], fm: fm) {
            found.append(DetectedAITool(
                id: "chatgpt_desktop",
                name: "ChatGPT Desktop",
                kind: .desktopIDEOrApp,
                symbolName: "bubble.left.and.bubble.right.fill",
                accentHex: "#10A37F",
                detectedPath: path,
                monitoringHint: "可一键添加 ChatGPT Plus / Pro 周期追踪",
                supportsAutoLogs: false
            ))
        }

        // 8. Windsurf
        if let path = firstExisting([
            "/Applications/Windsurf.app",
            "~/Applications/Windsurf.app"
        ], fm: fm) {
            found.append(DetectedAITool(
                id: "windsurf",
                name: "Windsurf",
                kind: .desktopIDEOrApp,
                symbolName: "wind",
                accentHex: "#06B6D4",
                detectedPath: path,
                monitoringHint: "可一键添加 Windsurf 月度额度追踪",
                supportsAutoLogs: false
            ))
        }

        // 9. Trae
        if let path = firstExisting([
            "/Applications/Trae.app",
            "~/Applications/Trae.app"
        ], fm: fm) {
            found.append(DetectedAITool(
                id: "trae",
                name: "Trae",
                kind: .desktopIDEOrApp,
                symbolName: "hammer.fill",
                accentHex: "#14B8A6",
                detectedPath: path,
                monitoringHint: "可一键添加 Trae 快速请求月度追踪",
                supportsAutoLogs: false
            ))
        }

        // 10. VS Code + GitHub Copilot
        if let path = detectCopilotExtension(fm: fm) {
            found.append(DetectedAITool(
                id: "github_copilot",
                name: "GitHub Copilot",
                kind: .desktopIDEOrApp,
                symbolName: "airplane",
                accentHex: "#6E40C9",
                detectedPath: path,
                monitoringHint: "已检测到 VS Code Copilot 扩展，可添加月度额度追踪",
                supportsAutoLogs: false
            ))
        }

        // 11. Ollama
        if let path = firstExisting([
            "/Applications/Ollama.app",
            "/opt/homebrew/bin/ollama",
            "/usr/local/bin/ollama",
            "~/.ollama"
        ], fm: fm) ?? findInPATH("ollama", fm: fm) {
            found.append(DetectedAITool(
                id: "ollama",
                name: "Ollama (本地模型)",
                kind: .localRuntime,
                symbolName: "cpu",
                accentHex: "#64748B",
                detectedPath: path,
                monitoringHint: "本地免费推理引擎，不产生云端费用",
                supportsAutoLogs: false
            ))
        }

        // 12. LM Studio
        if let path = firstExisting([
            "/Applications/LM Studio.app",
            "~/Applications/LM Studio.app"
        ], fm: fm) {
            found.append(DetectedAITool(
                id: "lm_studio",
                name: "LM Studio (本地模型)",
                kind: .localRuntime,
                symbolName: "desktopcomputer",
                accentHex: "#6366F1",
                detectedPath: path,
                monitoringHint: "本地免费推理客户端，不产生云端费用",
                supportsAutoLogs: false
            ))
        }

        return found
    }

    private static func firstExisting(_ paths: [String], fm: FileManager) -> String? {
        for raw in paths {
            let expanded = DateParsing.expandTilde(raw)
            if fm.fileExists(atPath: expanded) {
                return raw
            }
        }
        return nil
    }

    private static func findInPATH(_ binary: String, fm: FileManager) -> String? {
        var searchDirs: [String] = []
        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            searchDirs.append(contentsOf: pathEnv.split(separator: ":").map(String.init))
        }
        // GUI .app bundles launched via Finder have minimal PATH; include common CLI install dirs
        let extraDirs = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            DateParsing.expandTilde("~/.local/bin"),
            DateParsing.expandTilde("~/.npm-global/bin"),
            DateParsing.expandTilde("~/.volta/bin"),
            DateParsing.expandTilde("~/.bun/bin"),
            DateParsing.expandTilde("~/Library/pnpm")
        ]
        searchDirs.append(contentsOf: extraDirs)

        // Check active nvm node bin directories if present
        let nvmDir = DateParsing.expandTilde("~/.nvm/versions/node")
        if let versions = try? fm.contentsOfDirectory(atPath: nvmDir) {
            for v in versions.sorted().reversed() {
                searchDirs.append("\(nvmDir)/\(v)/bin")
            }
        }

        for dir in searchDirs {
            let candidate = "\(dir)/\(binary)"
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func detectCopilotExtension(fm: FileManager) -> String? {
        let extDir = DateParsing.expandTilde("~/.vscode/extensions")
        guard let items = try? fm.contentsOfDirectory(atPath: extDir) else { return nil }
        if let match = items.first(where: { $0.lowercased().hasPrefix("github.copilot") }) {
            return "~/.vscode/extensions/\(match)"
        }
        return nil
    }
}
