import Foundation

public enum DiscoveredAPITarget: String, Codable, Sendable, Equatable {
    case openAIAdmin
    case anthropicAdmin
    case openRouter
    case deepSeek
    case moonshot
    case geminiAPIKey
    case geminiGCPProject
    case customRelay
    case openAIStandardKeyNote
    case anthropicStandardKeyNote

    public var displayName: String {
        switch self {
        case .openAIAdmin: return "OpenAI Admin Key (官方账单)"
        case .anthropicAdmin: return "Anthropic Admin Key (官方账单)"
        case .openRouter: return "OpenRouter API Key"
        case .deepSeek: return "DeepSeek API Key"
        case .moonshot: return "Moonshot / Kimi API Key"
        case .geminiAPIKey: return "Google Gemini API Key"
        case .geminiGCPProject: return "Google Cloud Project (Gemini Monitoring)"
        case .customRelay: return "自定义中转站 (One API / New API)"
        case .openAIStandardKeyNote: return "OpenAI 普通 Key (需 Admin Key 才可查账单)"
        case .anthropicStandardKeyNote: return "Anthropic 普通 Key (需 Admin Key 才可查账单)"
        }
    }

    public var brand: BrandIdentity {
        switch self {
        case .openAIAdmin, .openAIStandardKeyNote: return .openai
        case .anthropicAdmin, .anthropicStandardKeyNote: return .claude
        case .openRouter: return .openrouter
        case .deepSeek: return .deepseek
        case .moonshot: return .moonshot
        case .geminiAPIKey, .geminiGCPProject: return .gemini
        case .customRelay: return .relay
        }
    }

    public var canAutoSyncDirectly: Bool {
        switch self {
        case .openAIStandardKeyNote, .anthropicStandardKeyNote:
            return false
        default:
            return true
        }
    }
}

public struct DiscoveredAPICredential: Identifiable, Equatable, Sendable {
    public let id: String
    public let target: DiscoveredAPITarget
    public let envVarName: String
    public let sourceFile: String
    public let secretValue: String
    public let baseURL: String?
    public let suggestedName: String?

    public init(
        id: String? = nil,
        target: DiscoveredAPITarget,
        envVarName: String,
        sourceFile: String,
        secretValue: String,
        baseURL: String? = nil,
        suggestedName: String? = nil
    ) {
        self.id = id ?? "\(target.rawValue)_\(envVarName)_\(baseURL ?? "")"
        self.target = target
        self.envVarName = envVarName
        self.sourceFile = sourceFile
        self.secretValue = secretValue
        self.baseURL = baseURL
        self.suggestedName = suggestedName
    }

    public var maskedValue: String {
        let s = secretValue
        if target == .geminiGCPProject { return s }
        if s.count <= 10 { return "••••••" }
        let prefix = s.prefix(7)
        let suffix = s.suffix(4)
        return "\(prefix)••••\(suffix)"
    }
}

/// Safely scans standard user-owned shell profiles and documented CLI config files
/// to auto-discover API keys, custom relay endpoints, and GCP project IDs without manual copy-paste.
public enum LocalAPIDiscovery {
    public static func scan(
        extraEnv: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> [DiscoveredAPICredential] {
        var envMap: [String: (value: String, source: String)] = [:]

        // 1. Shell profiles & dotenv files (lowest to highest priority)
        let shellFiles = [
            (".bashrc", "\(homeDirectory)/.bashrc"),
            (".bash_profile", "\(homeDirectory)/.bash_profile"),
            (".zshenv", "\(homeDirectory)/.zshenv"),
            (".zprofile", "\(homeDirectory)/.zprofile"),
            (".zshrc", "\(homeDirectory)/.zshrc"),
            ("~/.gemini/.env", "\(homeDirectory)/.gemini/.env"),
            ("~/.env", "\(homeDirectory)/.env")
        ]
        for (label, path) in shellFiles {
            if let content = try? String(contentsOfFile: path, encoding: .utf8) {
                for (k, v) in parseEnvAssignments(from: content) {
                    envMap[k] = (v, label)
                }
            }
        }

        // 2. Documented Claude Code settings (`~/.claude/settings.json` -> `env` dict)
        let claudeSettingsPath = "\(homeDirectory)/.claude/settings.json"
        if let data = try? Data(contentsOf: URL(fileURLWithPath: claudeSettingsPath)),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let envDict = json["env"] as? [String: Any] {
            for (k, rawVal) in envDict {
                if let v = rawVal as? String, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    envMap[k] = (v.trimmingCharacters(in: .whitespacesAndNewlines), "~/.claude/settings.json")
                }
            }
        }

        // 3. Documented Codex CLI config (`~/.codex/config.toml` -> `base_url`)
        let codexConfigPath = "\(homeDirectory)/.codex/config.toml"
        if let toml = try? String(contentsOfFile: codexConfigPath, encoding: .utf8) {
            for (k, v) in parseSimpleTOML(from: toml) {
                if k == "base_url" && !v.isEmpty {
                    envMap["CODEX_BASE_URL"] = (v, "~/.codex/config.toml")
                }
            }
        }

        // 4. Documented gcloud default project (`~/.config/gcloud/configurations/config_default`)
        let gcloudConfigPath = "\(homeDirectory)/.config/gcloud/configurations/config_default"
        if let ini = try? String(contentsOfFile: gcloudConfigPath, encoding: .utf8),
           let project = parseGcloudProject(from: ini) {
            envMap["GOOGLE_CLOUD_PROJECT"] = (project, "~/.config/gcloud")
        }

        // 5. Process environment overrides
        let trackedEnvKeys: Set<String> = [
            "OPENAI_ADMIN_KEY", "OPENAI_ADMIN_API_KEY", "OPENAI_API_KEY", "OPENAI_BASE_URL", "OPENAI_API_BASE",
            "ANTHROPIC_ADMIN_KEY", "ANTHROPIC_ADMIN_API_KEY", "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL",
            "OPENROUTER_API_KEY",
            "DEEPSEEK_API_KEY",
            "MOONSHOT_API_KEY", "KIMI_API_KEY",
            "GEMINI_API_KEY", "GOOGLE_API_KEY", "GOOGLE_CLOUD_PROJECT", "GCLOUD_PROJECT"
        ]
        for key in trackedEnvKeys {
            if let v = extraEnv[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty {
                envMap[key] = (v, "环境变量")
            }
        }

        return classify(envMap: envMap)
    }

    public static func classify(envMap: [String: (value: String, source: String)]) -> [DiscoveredAPICredential] {
        var results: [DiscoveredAPICredential] = []
        var seenIDs: Set<String> = []

        func appendUnique(_ cred: DiscoveredAPICredential) {
            guard !cred.secretValue.isEmpty, !seenIDs.contains(cred.id) else { return }
            // Ignore obvious placeholder values
            let lower = cred.secretValue.lowercased()
            if lower.contains("your_api_key") || lower.contains("your-api-key") || lower == "xxx" || lower.hasPrefix("$") {
                return
            }
            seenIDs.insert(cred.id)
            results.append(cred)
        }

        // OpenRouter
        if let entry = envMap["OPENROUTER_API_KEY"] {
            appendUnique(DiscoveredAPICredential(
                target: .openRouter,
                envVarName: "OPENROUTER_API_KEY",
                sourceFile: entry.source,
                secretValue: entry.value
            ))
        }

        // DeepSeek
        if let entry = envMap["DEEPSEEK_API_KEY"] {
            appendUnique(DiscoveredAPICredential(
                target: .deepSeek,
                envVarName: "DEEPSEEK_API_KEY",
                sourceFile: entry.source,
                secretValue: entry.value
            ))
        }

        // Moonshot / Kimi
        if let entry = envMap["MOONSHOT_API_KEY"] ?? envMap["KIMI_API_KEY"] {
            let name = envMap["MOONSHOT_API_KEY"] != nil ? "MOONSHOT_API_KEY" : "KIMI_API_KEY"
            appendUnique(DiscoveredAPICredential(
                target: .moonshot,
                envVarName: name,
                sourceFile: entry.source,
                secretValue: entry.value
            ))
        }

        // OpenAI Admin Key
        if let entry = envMap["OPENAI_ADMIN_KEY"] ?? envMap["OPENAI_ADMIN_API_KEY"] {
            let name = envMap["OPENAI_ADMIN_KEY"] != nil ? "OPENAI_ADMIN_KEY" : "OPENAI_ADMIN_API_KEY"
            appendUnique(DiscoveredAPICredential(
                target: .openAIAdmin,
                envVarName: name,
                sourceFile: entry.source,
                secretValue: entry.value
            ))
        }

        // Anthropic Admin Key
        if let entry = envMap["ANTHROPIC_ADMIN_KEY"] ?? envMap["ANTHROPIC_ADMIN_API_KEY"] {
            let name = envMap["ANTHROPIC_ADMIN_KEY"] != nil ? "ANTHROPIC_ADMIN_KEY" : "ANTHROPIC_ADMIN_API_KEY"
            appendUnique(DiscoveredAPICredential(
                target: .anthropicAdmin,
                envVarName: name,
                sourceFile: entry.source,
                secretValue: entry.value
            ))
        }

        // Gemini API Key
        if let entry = envMap["GEMINI_API_KEY"] ?? envMap["GOOGLE_API_KEY"] {
            let name = envMap["GEMINI_API_KEY"] != nil ? "GEMINI_API_KEY" : "GOOGLE_API_KEY"
            appendUnique(DiscoveredAPICredential(
                target: .geminiAPIKey,
                envVarName: name,
                sourceFile: entry.source,
                secretValue: entry.value
            ))
        }

        // GCP Project for Gemini Cloud Monitoring
        if let entry = envMap["GOOGLE_CLOUD_PROJECT"] ?? envMap["GCLOUD_PROJECT"] {
            let name = envMap["GOOGLE_CLOUD_PROJECT"] != nil ? "GOOGLE_CLOUD_PROJECT" : "GCLOUD_PROJECT"
            appendUnique(DiscoveredAPICredential(
                target: .geminiGCPProject,
                envVarName: name,
                sourceFile: entry.source,
                secretValue: entry.value
            ))
        }

        // OpenAI Key + optional custom relay base URL
        if let keyEntry = envMap["OPENAI_API_KEY"] {
            if keyEntry.value.hasPrefix("sk-admin-") {
                appendUnique(DiscoveredAPICredential(
                    target: .openAIAdmin,
                    envVarName: "OPENAI_API_KEY",
                    sourceFile: keyEntry.source,
                    secretValue: keyEntry.value
                ))
            } else if keyEntry.value.hasPrefix("sk-or-") {
                appendUnique(DiscoveredAPICredential(
                    target: .openRouter,
                    envVarName: "OPENAI_API_KEY",
                    sourceFile: keyEntry.source,
                    secretValue: keyEntry.value
                ))
            } else if let baseEntry = envMap["OPENAI_BASE_URL"] ?? envMap["OPENAI_API_BASE"] ?? envMap["CODEX_BASE_URL"],
                      isCustomRelayURL(baseEntry.value) {
                let normalized = RelayAPIProvider.normalizeBaseURL(baseEntry.value)
                appendUnique(DiscoveredAPICredential(
                    target: .customRelay,
                    envVarName: "OPENAI_BASE_URL",
                    sourceFile: baseEntry.source,
                    secretValue: keyEntry.value,
                    baseURL: normalized,
                    suggestedName: hostLabel(from: normalized, fallback: "OpenAI 中转站")
                ))
            } else {
                appendUnique(DiscoveredAPICredential(
                    target: .openAIStandardKeyNote,
                    envVarName: "OPENAI_API_KEY",
                    sourceFile: keyEntry.source,
                    secretValue: keyEntry.value
                ))
            }
        }

        // Anthropic Key / Auth Token + optional custom relay base URL (very common in ~/.claude/settings.json!)
        if let keyEntry = envMap["ANTHROPIC_AUTH_TOKEN"] ?? envMap["ANTHROPIC_API_KEY"] {
            let envName = envMap["ANTHROPIC_AUTH_TOKEN"] != nil ? "ANTHROPIC_AUTH_TOKEN" : "ANTHROPIC_API_KEY"
            if keyEntry.value.hasPrefix("sk-ant-admin") {
                appendUnique(DiscoveredAPICredential(
                    target: .anthropicAdmin,
                    envVarName: envName,
                    sourceFile: keyEntry.source,
                    secretValue: keyEntry.value
                ))
            } else if let baseEntry = envMap["ANTHROPIC_BASE_URL"], isCustomRelayURL(baseEntry.value) {
                let normalized = RelayAPIProvider.normalizeBaseURL(baseEntry.value)
                appendUnique(DiscoveredAPICredential(
                    target: .customRelay,
                    envVarName: "ANTHROPIC_BASE_URL",
                    sourceFile: baseEntry.source,
                    secretValue: keyEntry.value,
                    baseURL: normalized,
                    suggestedName: hostLabel(from: normalized, fallback: "Claude 中转站")
                ))
            } else {
                appendUnique(DiscoveredAPICredential(
                    target: .anthropicStandardKeyNote,
                    envVarName: envName,
                    sourceFile: keyEntry.source,
                    secretValue: keyEntry.value
                ))
            }
        }

        return results
    }

    // MARK: - Lightweight Parsers

    public static func parseEnvAssignments(from content: String) -> [String: String] {
        var result: [String: String] = [:]
        for rawLine in content.split(whereSeparator: \.isNewline) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("export ") {
                line = String(line.dropFirst("export ".count)).trimmingCharacters(in: .whitespaces)
            }
            guard let eqIdx = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eqIdx]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { continue }

            var value = String(line[line.index(after: eqIdx)...]).trimmingCharacters(in: .whitespaces)
            // Strip inline comments outside quotes
            if value.hasPrefix("\"") || value.hasPrefix("'") {
                let quote = value.first!
                value.removeFirst()
                if let endQuote = value.firstIndex(of: quote) {
                    value = String(value[..<endQuote])
                }
            } else if let hashIdx = value.firstIndex(of: "#") {
                value = String(value[..<hashIdx]).trimmingCharacters(in: .whitespaces)
            }
            if !value.isEmpty {
                result[key] = value
            }
        }
        return result
    }

    private static func parseSimpleTOML(from content: String) -> [String: String] {
        var out: [String: String] = [:]
        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("[") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let k = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
            var v = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if (v.hasPrefix("\"") && v.hasSuffix("\"")) || (v.hasPrefix("'") && v.hasSuffix("'")) {
                v = String(v.dropFirst().dropLast())
            }
            out[k] = v
        }
        return out
    }

    private static func parseGcloudProject(from content: String) -> String? {
        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("project") && line.contains("=") {
                if let eq = line.firstIndex(of: "=") {
                    let val = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                    if !val.isEmpty { return val }
                }
            }
        }
        return nil
    }

    private static func isCustomRelayURL(_ raw: String) -> Bool {
        let lower = raw.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return false }
        let officialHosts = [
            "api.openai.com",
            "api.anthropic.com",
            "generativelanguage.googleapis.com",
            "openrouter.ai",
            "api.deepseek.com",
            "api.moonshot.cn"
        ]
        return !officialHosts.contains { lower.contains($0) }
    }

    private static func hostLabel(from urlString: String, fallback: String) -> String {
        if let host = URL(string: urlString)?.host, !host.isEmpty {
            return "中转站 (\(host))"
        }
        return fallback
    }
}
