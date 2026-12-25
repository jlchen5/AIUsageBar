import Foundation

/// Monitors Google Gemini API usage:
/// - If a GCP Project ID + Access Token is provided, queries Google Cloud Monitoring API
///   for today's `generativelanguage.googleapis.com` request count against an optional daily quota.
/// - If only a Google AI Studio `GEMINI_API_KEY` is provided, verifies key connectivity and
///   reports live status (Google AI Studio keys do not expose a standalone billing REST endpoint).
public struct GeminiAPIProvider: UsageProvider {
    public let id = "gemini_api"
    public let name = "Gemini API"
    public let category: ProviderCategory = .officialAPI

    private let apiKey: String?
    private let gcpProjectId: String
    private let gcpAccessToken: String?
    private let useGcloudCLIAuth: Bool
    private let dailyRequestLimit: Int
    private let httpClient: HTTPFetching
    private let calendar: Calendar

    public init(
        apiKey: String?,
        gcpProjectId: String = "",
        gcpAccessToken: String? = nil,
        useGcloudCLIAuth: Bool = true,
        dailyRequestLimit: Int = 1500,
        httpClient: HTTPFetching = URLSessionHTTPClient(),
        calendar: Calendar = .current
    ) {
        self.apiKey = apiKey
        self.gcpProjectId = gcpProjectId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.gcpAccessToken = gcpAccessToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.useGcloudCLIAuth = useGcloudCLIAuth
        self.dailyRequestLimit = max(1, dailyRequestLimit)
        self.httpClient = httpClient
        self.calendar = calendar
    }

    public func fetchUsage(now: Date = Date()) async -> ProviderUsageSnapshot {
        // Mode 1: Google Cloud Monitoring API (manual token OR auto-refreshed via local `gcloud` CLI)
        if !gcpProjectId.isEmpty {
            let resolvedToken: String?
            if let token = gcpAccessToken, !token.isEmpty {
                resolvedToken = token
            } else if useGcloudCLIAuth {
                resolvedToken = Self.fetchGcloudAccessToken()
            } else {
                resolvedToken = nil
            }
            if let token = resolvedToken, !token.isEmpty {
                return await fetchGCPMonitoring(projectId: gcpProjectId, token: token, now: now)
            }
        }

        // Mode 2: Google AI Studio API Key live check
        if let key = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
            return await verifyAIStudioKey(key: key, now: now)
        }

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkle.magnifyingglass",
            accentHex: "#4285F4",
            status: .notConfigured("可填入 GCP Project ID + Access Token 查询实时请求量，或填入 AI Studio Key 检测状态"),
            updatedAt: now,
            subtitle: "Google AI Studio / GCP"
        )
    }

    private func fetchGCPMonitoring(projectId: String, token: String, now: Date) async -> ProviderUsageSnapshot {
        let startOfToday = calendar.startOfDay(for: now)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let filter = #"metric.type="serviceruntime.googleapis.com/api/request_count" AND resource.labels.service="generativelanguage.googleapis.com""#

        var components = URLComponents(string: "https://monitoring.googleapis.com/v3/projects/\(projectId)/timeSeries")!
        components.queryItems = [
            URLQueryItem(name: "filter", value: filter),
            URLQueryItem(name: "interval.startTime", value: iso.string(from: startOfToday)),
            URLQueryItem(name: "interval.endTime", value: iso.string(from: now)),
            URLQueryItem(name: "aggregation.alignmentPeriod", value: "86400s"),
            URLQueryItem(name: "aggregation.perSeriesAligner", value: "ALIGN_SUM")
        ]

        guard let url = components.url else {
            return errorSnapshot("GCP URL 构造失败", now: now)
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await httpClient.data(for: req)
            guard (200...299).contains(response.statusCode) else {
                if response.statusCode == 401 || response.statusCode == 403 {
                    return errorSnapshot("GCP Token 已过期或缺少 Monitoring Viewer 权限", now: now)
                }
                return errorSnapshot("GCP Monitoring 请求失败 (HTTP \(response.statusCode))", now: now)
            }
            return try parseGCPMonitoringResponse(data, projectId: projectId, now: now)
        } catch {
            return errorSnapshot("网络错误：\(error.localizedDescription)", now: now)
        }
    }

    public func parseGCPMonitoringResponse(_ data: Data, projectId: String, now: Date) throws -> ProviderUsageSnapshot {
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        let seriesList = json["timeSeries"] as? [[String: Any]] ?? []

        var totalRequests = 0
        for series in seriesList {
            let points = series["points"] as? [[String: Any]] ?? []
            for pt in points {
                if let val = pt["value"] as? [String: Any] {
                    if let intStr = val["int64Value"] as? String, let n = Int(intStr) {
                        totalRequests += n
                    } else if let n = val["int64Value"] as? Int {
                        totalRequests += n
                    } else if let d = val["doubleValue"] as? Double {
                        totalRequests += Int(d)
                    }
                }
            }
        }

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        let quota = QuotaWindow(
            id: "gemini_gcp_daily_requests",
            label: "今日 Gemini API 请求数",
            used: Double(totalRequests),
            limit: Double(dailyRequestLimit),
            unit: "次",
            resetsAt: tomorrow
        )

        return ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkle.magnifyingglass",
            accentHex: "#4285F4",
            status: .ready,
            updatedAt: now,
            quotas: [quota],
            subtitle: "今日 \(totalRequests) / \(dailyRequestLimit) 次 · GCP \(projectId)",
            footnote: "数据来源：Google Cloud Monitoring API"
        )
    }

    private func verifyAIStudioKey(key: String, now: Date) async -> ProviderUsageSnapshot {
        var components = URLComponents(string: "https://generativelanguage.googleapis.com/v1beta/models")!
        components.queryItems = [
            URLQueryItem(name: "pageSize", value: "5"),
            URLQueryItem(name: "key", value: key)
        ]

        guard let url = components.url else {
            return errorSnapshot("URL 无效", now: now)
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"

        do {
            let (data, response) = try await httpClient.data(for: req)
            guard (200...299).contains(response.statusCode) else {
                if response.statusCode == 400 || response.statusCode == 401 || response.statusCode == 403 {
                    return errorSnapshot("Gemini API Key 无效或权限不足", now: now)
                }
                return errorSnapshot("连接失败 (HTTP \(response.statusCode))", now: now)
            }
            let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
            let modelsCount = (json["models"] as? [[String: Any]])?.count ?? 0
            return ProviderUsageSnapshot(
                id: id,
                name: name,
                category: category,
                symbolName: "sparkle.magnifyingglass",
                accentHex: "#4285F4",
                status: .ready,
                updatedAt: now,
                subtitle: "AI Studio Key 在线（可访问 \(modelsCount)+ 模型）",
                footnote: "Google AI Studio Key 无公开账单接口；填入 GCP Project + Token 可实时统计请求数，或前往 aistudio.google.com/usage"
            )
        } catch {
            return errorSnapshot("网络错误：\(error.localizedDescription)", now: now)
        }
    }

    private static func fetchGcloudAccessToken() -> String? {
        let candidates = [
            "/opt/homebrew/bin/gcloud",
            "/usr/local/bin/gcloud",
            DateParsing.expandTilde("~/google-cloud-sdk/bin/gcloud"),
            "/opt/homebrew/share/google-cloud-sdk/bin/gcloud"
        ]
        guard let binary = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            return nil
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = ["auth", "print-access-token"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (token?.isEmpty == false) ? token : nil
        } catch {
            return nil
        }
    }

    private func errorSnapshot(_ message: String, now: Date) -> ProviderUsageSnapshot {
        ProviderUsageSnapshot(
            id: id,
            name: name,
            category: category,
            symbolName: "sparkle.magnifyingglass",
            accentHex: "#4285F4",
            status: .error(message),
            updatedAt: now,
            subtitle: "Google AI Studio / GCP"
        )
    }
}
