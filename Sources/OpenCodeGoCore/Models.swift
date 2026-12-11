import Foundation

/// One OpenCode Go quota window.
public enum QuotaWindow: String, Codable, CaseIterable, Sendable {
    case fiveHour = "five_hour"
    case weekly = "weekly"
    case monthly = "monthly"

    /// Key used by `/zen/go/v1/usage`.
    public var usageKey: String {
        switch self {
        case .fiveHour: return "rolling"
        case .weekly: return "weekly"
        case .monthly: return "monthly"
        }
    }

    /// Key used by `/console/api/go/status`.
    public var consoleKey: String {
        switch self {
        case .fiveHour: return "fiveHour"
        case .weekly: return "week"
        case .monthly: return "month"
        }
    }

    public var displayName: String {
        switch self {
        case .fiveHour: return "5 小时"
        case .weekly: return "本周"
        case .monthly: return "本月"
        }
    }

    public var shortName: String {
        switch self {
        case .fiveHour: return "5h"
        case .weekly: return "周"
        case .monthly: return "月"
        }
    }

    public var order: Int {
        switch self {
        case .fiveHour: return 0
        case .weekly: return 1
        case .monthly: return 2
        }
    }
}

/// One window with its provider-reported usage.
public struct WindowQuota: Codable, Equatable, Identifiable, Sendable {
    public var window: QuotaWindow
    /// Provider-reported used percentage, clamped to 0...100.
    public var percentUsed: Double
    public var resetsAt: Date
    /// Present when the data came from the Console API.
    public var usedUSD: Decimal?
    /// Present when the data came from the Console API.
    public var limitUSD: Decimal?

    public var id: QuotaWindow { window }

    public var percentRemaining: Double {
        max(0, min(100, 100 - percentUsed))
    }

    public init(window: QuotaWindow,
                percentUsed: Double,
                resetsAt: Date,
                usedUSD: Decimal? = nil,
                limitUSD: Decimal? = nil) {
        self.window = window
        self.percentUsed = max(0, min(100, percentUsed))
        self.resetsAt = resetsAt
        self.usedUSD = usedUSD
        self.limitUSD = limitUSD
    }
}

/// Subscription details the Console API exposes. Absent on the API-key fallback.
public struct PlanInfo: Codable, Equatable, Sendable {
    public var termEndsAt: Date?
    public var cancelAtPeriodEnd: Bool?
    public var renewalUSD: Decimal?
    public var renewalCurrency: String?
    public var product: String?

    public init(termEndsAt: Date? = nil,
                cancelAtPeriodEnd: Bool? = nil,
                renewalUSD: Decimal? = nil,
                renewalCurrency: String? = nil,
                product: String? = nil) {
        self.termEndsAt = termEndsAt
        self.cancelAtPeriodEnd = cancelAtPeriodEnd
        self.renewalUSD = renewalUSD
        self.renewalCurrency = renewalCurrency
        self.product = product
    }
}

public enum DataSource: String, Codable, Sendable {
    case console
    case apiKey
    case cache

    public var displayName: String {
        switch self {
        case .console: return "Console"
        case .apiKey: return "Go API Key"
        case .cache: return "本地缓存"
        }
    }
}

/// Everything the menu bar and popover need for one render.
public struct GoSnapshot: Codable, Equatable, Sendable {
    public var windows: [WindowQuota]
    public var fetchedAt: Date
    public var source: DataSource
    public var plan: PlanInfo?

    public init(windows: [WindowQuota],
                fetchedAt: Date,
                source: DataSource,
                plan: PlanInfo? = nil) {
        self.windows = windows
        self.fetchedAt = fetchedAt
        self.source = source
        self.plan = plan
    }

    public var sortedWindows: [WindowQuota] {
        windows.sorted { $0.window.order < $1.window.order }
    }

    public func window(_ window: QuotaWindow) -> WindowQuota? {
        windows.first { $0.window == window }
    }

    public var lowestRemaining: WindowQuota? {
        windows.min { $0.percentRemaining < $1.percentRemaining }
    }
}

public enum MenuBarMetric: String, Codable, CaseIterable, Sendable {
    case fiveHour
    case weekly
    case monthly
    case lowest

    public var displayName: String {
        switch self {
        case .fiveHour: return "5 小时窗口"
        case .weekly: return "本周"
        case .monthly: return "本月"
        case .lowest: return "三者中最低"
        }
    }

    public var menuPrefix: String {
        switch self {
        case .fiveHour: return "5h"
        case .weekly: return "周"
        case .monthly: return "月"
        case .lowest: return "低"
        }
    }
}
