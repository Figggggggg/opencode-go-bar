import Foundation
import AppKit
import Combine
import OpenCodeGoCore

@MainActor
final class AppModel: ObservableObject {
    let settings: AppSettings

    @Published private(set) var snapshot: GoSnapshot?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var credentialSummary = "正在检测凭据…"
    @Published private(set) var credentialNotes: [String] = []
    @Published private(set) var lastAttemptAt: Date?

    var onUpdate: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    private let client: OpenCodeGoClient
    private let store: SnapshotStore
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var started = false

    init(client: OpenCodeGoClient = OpenCodeGoClient(),
         store: SnapshotStore = SnapshotStore(),
         settings: AppSettings? = nil) {
        self.client = client
        self.store = store
        self.settings = settings ?? AppSettings()

        self.settings.onChange = { [weak self] in
            guard let self else { return }
            self.scheduleTimer()
            self.onUpdate?()
        }
    }

    func start() {
        guard !started else { return }
        started = true

        if let cached = store.load() {
            snapshot = cached
            AppLog.write("loaded cache from \(cached.fetchedAt)")
        }
        onUpdate?()

        scheduleTimer()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }

        AppLog.write("app started")
        refresh()
    }

    func refresh() {
        guard !isLoading else { return }
        isLoading = true
        onUpdate?()

        Task { [weak self] in
            guard let self else { return }

            let bundle = await Task.detached(priority: .utility) {
                CredentialDiscovery.discover()
            }.value

            self.credentialSummary = CredentialDiscovery.summary(bundle)
            self.credentialNotes = bundle.notes

            do {
                let snapshot = try await self.client.fetch(bundle: bundle)
                self.snapshot = snapshot
                self.errorMessage = nil
                self.store.save(snapshot)
                if snapshot.source == .apiKey, bundle.console != nil {
                    AppLog.write("console unavailable, using API key fallback")
                }
                let windows = snapshot.windows
                    .map { "\($0.window.rawValue)=\(Int($0.percentRemaining.rounded()))%" }
                    .joined(separator: " ")
                AppLog.write("refresh ok source=\(snapshot.source.rawValue) \(windows)")
            } catch {
                self.errorMessage = error.localizedDescription
                AppLog.write("refresh failed: \(error.localizedDescription)")
            }

            self.lastAttemptAt = Date()
            self.isLoading = false
            self.onUpdate?()
        }
    }

    /// The popover asks for fresh data if the last successful read is old.
    func refreshIfStale() {
        guard let snapshot else {
            refresh()
            return
        }
        if snapshot.source == .cache || Date().timeIntervalSince(snapshot.fetchedAt) > 30 {
            refresh()
        }
    }

    func openSettings() {
        onOpenSettings?()
    }

    /// A model for the offscreen preview renderer; it never starts networking.
    static func preview(snapshot: GoSnapshot, error: String? = nil) -> AppModel {
        let model = AppModel(settings: AppSettings())
        model.snapshot = snapshot
        model.errorMessage = error
        model.credentialSummary = "Console 已登录"
        return model
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let interval = TimeInterval(max(60, settings.refreshIntervalSeconds))
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}
