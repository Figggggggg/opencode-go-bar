import Foundation

/// Reads OpenCode Go usage from the Console API (richest) with a
/// `/zen/go/v1/usage` API-key fallback.
public struct OpenCodeGoClient {
    public var session: URLSession
    public var usageURL: URL

    public init(session: URLSession = OpenCodeGoClient.makeSession(),
                usageURL: URL = URL(string: "https://opencode.ai/zen/go/v1/usage")!) {
        self.session = session
        self.usageURL = usageURL
    }

    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }

    public func fetch(bundle: CredentialBundle, now: Date = Date()) async throws -> GoSnapshot {
        var failures: [String] = []

        if let console = bundle.console {
            if console.isUsable(at: now) {
                do {
                    return try await fetchConsoleWithRetry(console, now: now)
                } catch {
                    failures.append("Console：\(error.localizedDescription)")
                }
            } else {
                failures.append("Console：登录已过期，请运行 `opencode auth login opencode`")
            }
        }

        if let key = bundle.goAPIKey {
            do {
                return try await fetchUsageWithRetry(key: key, now: now)
            } catch {
                failures.append("Go API Key：\(error.localizedDescription)")
            }
        }

        if failures.isEmpty {
            throw QuotaError.credentialsNotFound
        }
        throw QuotaError.allSourcesFailed(failures)
    }

    // MARK: - Console

    private func fetchConsoleWithRetry(_ credential: ConsoleCredential, now: Date) async throws -> GoSnapshot {
        do {
            return try await fetchConsole(credential, now: now)
        } catch {
            guard isTransient(error) else { throw error }
            try? await Task.sleep(nanoseconds: 400_000_000)
            return try await fetchConsole(credential, now: now)
        }
    }

    private func fetchUsageWithRetry(key: String, now: Date) async throws -> GoSnapshot {
        do {
            return try await fetchUsage(key: key, now: now)
        } catch {
            guard isTransient(error) else { throw error }
            try? await Task.sleep(nanoseconds: 400_000_000)
            return try await fetchUsage(key: key, now: now)
        }
    }

    private func isTransient(_ error: Error) -> Bool {
        guard let quotaError = error as? QuotaError else { return false }
        switch quotaError {
        case .network:
            return true
        case .http(let code):
            return code >= 500
        default:
            return false
        }
    }

    func fetchConsole(_ credential: ConsoleCredential, now: Date) async throws -> GoSnapshot {
        var base = credential.server.absoluteString
        while base.hasSuffix("/") {
            base.removeLast()
        }
        guard let url = URL(string: base + "/api/go/status") else {
            throw QuotaError.invalidResponse("Console 地址无效")
        }

        var headers: [String: String] = [
            "Authorization": "Bearer \(credential.accessToken)"
        ]
        if let orgID = credential.orgID, !orgID.isEmpty {
            headers["x-org-id"] = orgID
        }

        let (data, status) = try await request(url, headers: headers)
        switch status {
        case 200..<300:
            return try Self.parseConsole(data, now: now)
        case 404:
            throw QuotaError.notSubscribed
        case 401, 403:
            throw QuotaError.unauthorized
        default:
            throw QuotaError.http(status)
        }
    }

    // MARK: - API key

    func fetchUsage(key: String, now: Date) async throws -> GoSnapshot {
        let (data, status) = try await request(
            usageURL,
            headers: ["Authorization": "Bearer \(key)"]
        )
        switch status {
        case 200..<300:
            return try Self.parseUsage(data, now: now)
        case 401:
            throw QuotaError.unauthorized
        case 403:
            let body = String(data: data, encoding: .utf8) ?? ""
            if body.contains("EntitlementError") {
                throw QuotaError.notSubscribed
            }
            throw QuotaError.unauthorized
        case 429:
            throw QuotaError.rateLimited
        default:
            throw QuotaError.http(status)
        }
    }

    // MARK: - HTTP

    private func request(_ url: URL, headers: [String: String]) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("OpenCodeGoBar/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw QuotaError.invalidResponse("非 HTTP 响应")
            }
            return (data, http.statusCode)
        } catch let error as QuotaError {
            throw error
        } catch {
            throw QuotaError.network(error.localizedDescription)
        }
    }

    // MARK: - Parsing

    struct FlexibleDecimal: Decodable {
        let value: Decimal

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                guard let decimal = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
                    throw DecodingError.dataCorruptedError(in: container,
                                                           debugDescription: "invalid decimal string")
                }
                value = decimal
            } else if let decimal = try? container.decode(Decimal.self) {
                value = decimal
            } else if let integer = try? container.decode(Int.self) {
                value = Decimal(integer)
            } else if let double = try? container.decode(Double.self) {
                value = Decimal(double)
            } else {
                throw DecodingError.dataCorruptedError(in: container,
                                                       debugDescription: "invalid decimal")
            }
        }
    }

    private struct ConsoleStatus: Decodable {
        struct Renewal: Decodable {
            let amountCents: FlexibleDecimal?
            let currency: String?
        }

        struct Access: Decodable {
            let endsAt: String?
            let meters: [String: Meter]?
        }

        struct Meter: Decodable {
            let limitMicroCents: FlexibleDecimal?
            let usedMicroCents: FlexibleDecimal?
            let resetsAt: String?
        }

        let product: String?
        let termEndsAt: String?
        let cancelAtPeriodEnd: Bool?
        let renewalCheckout: Renewal?
        let access: Access?
    }

    private struct UsageResponse: Decodable {
        struct UsageWindow: Decodable {
            let status: String?
            let percent: Double?
            let resetsAt: String?
        }

        let usage: [String: UsageWindow]?
    }

    public static func parseConsole(_ data: Data, now: Date = Date()) throws -> GoSnapshot {
        let decoded: ConsoleStatus
        do {
            decoded = try JSONDecoder().decode(ConsoleStatus.self, from: data)
        } catch {
            throw QuotaError.invalidResponse("无法解析 Console 响应")
        }

        guard let access = decoded.access, let meters = access.meters else {
            throw QuotaError.invalidResponse("缺少 access.meters")
        }

        let mapping: [(QuotaWindow, String)] = [
            (.fiveHour, QuotaWindow.fiveHour.consoleKey),
            (.weekly, QuotaWindow.weekly.consoleKey),
            (.monthly, QuotaWindow.monthly.consoleKey)
        ]

        var windows: [WindowQuota] = []
        for (window, key) in mapping {
            guard let meter = meters[key],
                  let limitMicro = meter.limitMicroCents,
                  let usedMicro = meter.usedMicroCents else {
                continue
            }
            let resetText = meter.resetsAt ?? access.endsAt
            guard let resetText, let resetsAt = ISO8601.parse(resetText) else {
                continue
            }

            let limitUSD = limitMicro.value / Decimal(100_000_000)
            let usedUSD = usedMicro.value / Decimal(100_000_000)
            let limit = NSDecimalNumber(decimal: limitUSD).doubleValue
            let used = NSDecimalNumber(decimal: usedUSD).doubleValue
            let percent: Double
            if limit > 0 {
                percent = min(100, max(0, used / limit * 100))
            } else {
                percent = used > 0 ? 100 : 0
            }

            windows.append(
                WindowQuota(
                    window: window,
                    percentUsed: percent,
                    resetsAt: resetsAt,
                    usedUSD: usedUSD,
                    limitUSD: limitUSD
                )
            )
        }

        guard !windows.isEmpty else {
            throw QuotaError.invalidResponse("没有可用的额度窗口")
        }

        var plan: PlanInfo?
        if decoded.product != nil || decoded.termEndsAt != nil || decoded.renewalCheckout != nil {
            plan = PlanInfo(
                termEndsAt: decoded.termEndsAt.flatMap(ISO8601.parse),
                cancelAtPeriodEnd: decoded.cancelAtPeriodEnd,
                renewalUSD: decoded.renewalCheckout?.amountCents.map { $0.value / 100 },
                renewalCurrency: decoded.renewalCheckout?.currency,
                product: decoded.product
            )
        }

        return GoSnapshot(
            windows: windows,
            fetchedAt: now,
            source: .console,
            plan: plan
        )
    }

    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> GoSnapshot {
        let decoded: UsageResponse
        do {
            decoded = try JSONDecoder().decode(UsageResponse.self, from: data)
        } catch {
            throw QuotaError.invalidResponse("无法解析 usage 响应")
        }

        guard let usage = decoded.usage else {
            throw QuotaError.invalidResponse("缺少 usage 字段")
        }

        let mapping: [(QuotaWindow, String)] = [
            (.fiveHour, QuotaWindow.fiveHour.usageKey),
            (.weekly, QuotaWindow.weekly.usageKey),
            (.monthly, QuotaWindow.monthly.usageKey)
        ]

        var windows: [WindowQuota] = []
        for (window, key) in mapping {
            guard let item = usage[key],
                  let resetText = item.resetsAt,
                  let resetsAt = ISO8601.parse(resetText) else {
                continue
            }
            let percent = item.status == "rate-limited" ? 100 : (item.percent ?? 0)
            windows.append(
                WindowQuota(
                    window: window,
                    percentUsed: percent,
                    resetsAt: resetsAt
                )
            )
        }

        guard !windows.isEmpty else {
            throw QuotaError.invalidResponse("没有可用的额度窗口")
        }

        return GoSnapshot(
            windows: windows,
            fetchedAt: now,
            source: .apiKey
        )
    }
}
