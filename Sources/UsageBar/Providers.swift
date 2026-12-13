import Foundation

struct FetchError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Both endpoints are undocumented; they are the same ones the official apps use.
/// Tokens are only read, never refreshed — refreshing would rotate the refresh
/// token and could log the official CLI out.
enum Providers {

    static func fetch(_ kind: ProviderKind) async throws -> ProviderUsage {
        switch kind {
        case .claude: try await fetchClaude()
        case .codex: try await fetchCodex()
        }
    }

    // MARK: Claude

    static func fetchClaude() async throws -> ProviderUsage {
        let creds = try await Task.detached { try readClaudeCredentials() }.value

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        request.setValue("Bearer \(creds.token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        let data = try await send(request, expired: "Claude 로그인이 만료됐어요. 터미널에서 claude를 한 번 실행한 뒤 새로고침하세요.")

        let r = try JSONDecoder().decode(ClaudeResponse.self, from: data)
        var windows: [UsageWindow] = []
        if let limits = r.limits, !limits.isEmpty {
            for l in limits {
                guard let percent = l.percent else { continue }
                let label: String
                switch l.kind {
                case "session": label = "5시간 세션"
                case "weekly_all": label = "주간 전체"
                case "weekly_scoped": label = "주간 · \(l.scope?.model?.display_name ?? "모델별")"
                default: label = l.kind
                }
                windows.append(UsageWindow(id: "\(l.kind)-\(label)", label: label, percent: percent, resetsAt: parseDate(l.resets_at)))
            }
        } else {
            if let w = r.five_hour, let u = w.utilization {
                windows.append(UsageWindow(id: "5h", label: "5시간 세션", percent: u, resetsAt: parseDate(w.resets_at)))
            }
            if let w = r.seven_day, let u = w.utilization {
                windows.append(UsageWindow(id: "7d", label: "주간 전체", percent: u, resetsAt: parseDate(w.resets_at)))
            }
        }
        return ProviderUsage(plan: creds.plan?.capitalized, windows: windows)
    }

    private static func readClaudeCredentials() throws -> (token: String, plan: String?) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        let out = Pipe()
        process.standardOutput = out
        process.standardError = Pipe()
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String
        else { throw FetchError("Keychain에서 Claude Code 로그인 정보를 찾지 못했어요.") }
        return (token, oauth["subscriptionType"] as? String)
    }

    // MARK: Codex

    static func fetchCodex() async throws -> ProviderUsage {
        let authURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/auth.json")
        guard let raw = try? Data(contentsOf: authURL),
              let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let tokens = json["tokens"] as? [String: Any],
              let token = tokens["access_token"] as? String,
              let accountId = tokens["account_id"] as? String
        else { throw FetchError("~/.codex/auth.json에서 Codex 로그인 정보를 찾지 못했어요.") }

        var request = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(accountId, forHTTPHeaderField: "ChatGPT-Account-Id")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await send(request, expired: "Codex 로그인이 만료됐어요. 터미널에서 codex를 한 번 실행한 뒤 새로고침하세요.")

        let r = try JSONDecoder().decode(CodexResponse.self, from: data)
        // primary/secondary don't mean 5h/weekly — the window length is the truth.
        let windows = [r.rate_limit?.primary_window, r.rate_limit?.secondary_window].compactMap { w -> UsageWindow? in
            guard let w, let used = w.used_percent else { return nil }
            let seconds = w.limit_window_seconds ?? 0
            return UsageWindow(
                id: "codex-\(Int(seconds))",
                label: windowLabel(seconds: seconds),
                percent: used,
                resetsAt: w.reset_at.map { Date(timeIntervalSince1970: $0) }
            )
        }
        return ProviderUsage(plan: r.plan_type?.capitalized, windows: windows)
    }

    // MARK: Helpers

    private static func send(_ request: URLRequest, expired: String) async throws -> Data {
        var request = request
        request.timeoutInterval = 10
        request.setValue("UsageBar/0.1", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw FetchError("응답을 해석하지 못했어요.") }
        switch http.statusCode {
        case 200..<300: return data
        case 401, 403: throw FetchError(expired)
        case 429: throw FetchError("요청이 너무 잦아요. 잠시 후 다시 시도할게요.")
        default: throw FetchError("서버 오류 (HTTP \(http.statusCode))")
        }
    }

    private static func windowLabel(seconds: Double) -> String {
        switch seconds {
        case 18_000: "5시간"
        case 604_800: "주간"
        case ..<172_800: "\(Int(seconds / 3600))시간"
        default: "\(Int(seconds / 86_400))일"
        }
    }

    private static func parseDate(_ string: String?) -> Date? {
        guard let string else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: string) { return d }
        return ISO8601DateFormatter().date(from: string)
    }
}

// MARK: Wire formats (only the fields we use; everything optional — the API is unofficial)

private struct ClaudeResponse: Decodable {
    struct Window: Decodable {
        let utilization: Double?
        let resets_at: String?
    }
    struct Limit: Decodable {
        struct Scope: Decodable {
            struct Model: Decodable { let display_name: String? }
            let model: Model?
        }
        let kind: String
        let percent: Double?
        let resets_at: String?
        let scope: Scope?
    }
    let five_hour: Window?
    let seven_day: Window?
    let limits: [Limit]?
}

private struct CodexResponse: Decodable {
    struct Window: Decodable {
        let used_percent: Double?
        let limit_window_seconds: Double?
        let reset_at: Double?
    }
    struct RateLimit: Decodable {
        let primary_window: Window?
        let secondary_window: Window?
    }
    let plan_type: String?
    let rate_limit: RateLimit?
}
