import Foundation

enum ISO8601 {
    static func parse(_ string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: string) {
            return date
        }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }
}

public enum QuotaFormat {
    public static func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }

    public static func usd(_ value: Decimal) -> String {
        let number = NSDecimalNumber(decimal: value).doubleValue
        return String(format: "$%.2f", number)
    }

    /// "3 小时 12 分后重置" / "12月14日 00:00 重置"
    public static func countdown(to date: Date, now: Date = Date()) -> String {
        let interval = date.timeIntervalSince(now)
        if interval <= 0 {
            return "即将重置"
        }
        if interval >= 36 * 3600 {
            return "\(dayAndTime(date)) 重置"
        }

        if interval >= 24 * 3600 {
            let totalHours = max(1, Int(interval / 3600))
            let days = totalHours / 24
            let hours = totalHours % 24
            return hours > 0 ? "\(days) 天 \(hours) 小时后重置" : "\(days) 天后重置"
        }

        let totalMinutes = max(1, Int(interval / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes > 0 ? "\(hours) 小时 \(minutes) 分后重置" : "\(hours) 小时后重置"
        }
        return "\(totalMinutes) 分钟后重置"
    }

    public static func updatedAgo(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 60 {
            return "刚刚"
        }
        if seconds < 3600 {
            return "\(max(1, Int(seconds / 60))) 分钟前"
        }
        if seconds < 86_400 {
            return "\(Int(seconds / 3600)) 小时前"
        }
        return dayOnly(date)
    }

    public static func dayOnly(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    public static func dayAndTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    public static func selectedWindow(snapshot: GoSnapshot?, metric: MenuBarMetric) -> WindowQuota? {
        guard let snapshot else { return nil }
        switch metric {
        case .fiveHour: return snapshot.window(.fiveHour)
        case .weekly: return snapshot.window(.weekly)
        case .monthly: return snapshot.window(.monthly)
        case .lowest: return snapshot.lowestRemaining
        }
    }

    public static func menuBarText(snapshot: GoSnapshot?, metric: MenuBarMetric) -> String {
        guard let quota = selectedWindow(snapshot: snapshot, metric: metric) else {
            return "\(metric.menuPrefix) --"
        }
        return "\(metric.menuPrefix) \(percent(quota.percentRemaining))"
    }
}
