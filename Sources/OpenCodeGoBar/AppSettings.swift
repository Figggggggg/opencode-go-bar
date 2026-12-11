import Foundation
import Combine
import OpenCodeGoCore

@MainActor
final class AppSettings: ObservableObject {
    struct RefreshOption: Identifiable, Equatable {
        let seconds: Int
        let label: String
        var id: Int { seconds }
    }

    static let refreshOptions: [RefreshOption] = [
        RefreshOption(seconds: 60, label: "1 分钟"),
        RefreshOption(seconds: 120, label: "2 分钟"),
        RefreshOption(seconds: 300, label: "5 分钟"),
        RefreshOption(seconds: 600, label: "10 分钟"),
        RefreshOption(seconds: 900, label: "15 分钟"),
        RefreshOption(seconds: 1800, label: "30 分钟")
    ]

    private enum Keys {
        static let metric = "menuBarMetric"
        static let refreshInterval = "refreshIntervalSeconds"
    }

    @Published var metric: MenuBarMetric {
        didSet {
            defaults.set(metric.rawValue, forKey: Keys.metric)
            onChange?()
        }
    }

    @Published var refreshIntervalSeconds: Int {
        didSet {
            defaults.set(refreshIntervalSeconds, forKey: Keys.refreshInterval)
            onChange?()
        }
    }

    var onChange: (() -> Void)?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedMetric = defaults.string(forKey: Keys.metric) ?? ""
        self.metric = MenuBarMetric(rawValue: storedMetric) ?? .fiveHour

        let storedInterval = defaults.integer(forKey: Keys.refreshInterval)
        let allowed = Self.refreshOptions.map(\.seconds)
        self.refreshIntervalSeconds = allowed.contains(storedInterval) ? storedInterval : 300
    }
}
