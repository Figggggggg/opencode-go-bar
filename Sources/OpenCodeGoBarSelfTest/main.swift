import Foundation
import SQLite3
import OpenCodeGoCore

/// A tiny assertion harness because the Command Line Tools do not ship XCTest.
/// Run with `swift run OpenCodeGoBarSelfTest` (or `./scripts/test.sh`).

var checks = 0
var failures = 0

func check(_ condition: Bool, _ name: String, _ detail: String = "") {
    checks += 1
    if !condition {
        failures += 1
        print("FAIL  \(name)\(detail.isEmpty ? "" : " — \(detail)")")
    }
}

func equal<T: Equatable>(_ actual: T, _ expected: T, _ name: String) {
    check(actual == expected, name, "got \(actual), expected \(expected)")
}

func approx(_ actual: Double, _ expected: Double, _ tolerance: Double, _ name: String) {
    check(abs(actual - expected) <= tolerance, name, "got \(actual), expected \(expected) ± \(tolerance)")
}

func unwrap<T>(_ value: T?, _ name: String) -> T? {
    checks += 1
    if value == nil {
        failures += 1
        print("FAIL  \(name) — value is nil")
    }
    return value
}

final class FailureBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: String?

    func set(_ newValue: String) {
        lock.lock()
        value = newValue
        lock.unlock()
    }

    func get() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

// MARK: - Fixtures

let consoleJSON = """
{
  "product": "go",
  "termEndsAt": "2026-12-13T11:16:11.000Z",
  "cancelAtPeriodEnd": false,
  "renewalCheckout": { "amountCents": 800, "currency": "usd" },
  "access": {
    "endsAt": "2026-12-13T11:16:11.000Z",
    "meters": {
      "fiveHour": {
        "limitMicroCents": "1200000000",
        "usedMicroCents": "35956322",
        "resetsAt": "2026-12-11T11:52:15.000Z"
      },
      "week": {
        "limitMicroCents": "3000000000",
        "usedMicroCents": "820196209",
        "resetsAt": "2026-12-14T00:00:00.000Z"
      },
      "month": {
        "limitMicroCents": "6000000000",
        "usedMicroCents": "4025792402",
        "resetsAt": "2026-12-13T11:16:11.000Z"
      }
    }
  }
}
""".data(using: .utf8)!

let usageJSON = """
{
  "usage": {
    "rolling": { "status": "ok", "percent": 3, "resetsAt": "2026-12-11T11:52:15.000Z" },
    "weekly": { "status": "ok", "percent": 27, "resetsAt": "2026-12-14T00:00:00.000Z" },
    "monthly": { "status": "rate-limited", "percent": 67, "resetsAt": "2026-12-13T11:16:11.000Z" }
  }
}
""".data(using: .utf8)!

let fixedNow = Date(timeIntervalSince1970: 1_796_970_000)

// MARK: - Parsing

do {
    let snapshot = try OpenCodeGoClient.parseConsole(consoleJSON, now: fixedNow)
    equal(snapshot.source, .console, "console source")
    equal(snapshot.windows.count, 3, "console window count")
    equal(snapshot.windows.map(\.window), [.fiveHour, .weekly, .monthly], "console window order")

    if let five = unwrap(snapshot.window(.fiveHour), "console five-hour window") {
        approx(five.percentUsed, 2.996, 0.01, "console five-hour used percent")
        approx(five.percentRemaining, 97.004, 0.01, "console five-hour remaining")
        if let limit = five.limitUSD {
            approx(NSDecimalNumber(decimal: limit).doubleValue, 12, 0.0001, "console five-hour limit USD")
        } else {
            check(false, "console five-hour limit USD", "nil")
        }
        if let used = five.usedUSD {
            approx(NSDecimalNumber(decimal: used).doubleValue, 0.35956322, 0.0000001, "console five-hour used USD")
        } else {
            check(false, "console five-hour used USD", "nil")
        }
    }

    equal(snapshot.plan?.product, "go", "console plan product")
    equal(snapshot.plan?.cancelAtPeriodEnd, false, "console cancelAtPeriodEnd")
    if let renewal = snapshot.plan?.renewalUSD {
        approx(NSDecimalNumber(decimal: renewal).doubleValue, 8, 0.0001, "console renewal USD")
    } else {
        check(false, "console renewal USD", "nil")
    }
    equal(snapshot.plan?.renewalCurrency, "usd", "console renewal currency")
} catch {
    check(false, "console parsing", "\(error)")
}

do {
    let snapshot = try OpenCodeGoClient.parseUsage(usageJSON, now: fixedNow)
    equal(snapshot.source, .apiKey, "usage source")
    equal(snapshot.windows.count, 3, "usage window count")
    if let five = snapshot.window(.fiveHour) {
        approx(five.percentRemaining, 97, 0.001, "usage five-hour remaining")
    }
    if let weekly = snapshot.window(.weekly) {
        approx(weekly.percentRemaining, 73, 0.001, "usage weekly remaining")
    }
    if let monthly = snapshot.window(.monthly) {
        approx(monthly.percentRemaining, 0, 0.001, "usage monthly rate-limited")
        check(monthly.usedUSD == nil, "usage has no dollar amounts")
    }
    equal(snapshot.lowestRemaining?.window, .monthly, "usage lowest window")
} catch {
    check(false, "usage parsing", "\(error)")
}

// MARK: - Formatting

equal(QuotaFormat.usd(12), "$12.00", "format whole dollars")
equal(QuotaFormat.usd(Decimal(string: "0.36")!), "$0.36", "format cents")
equal(QuotaFormat.percent(97.4), "97%", "format percent")
equal(QuotaFormat.percent(96.5), "97%", "format percent rounds")

let countdownNow = Date(timeIntervalSince1970: 1_000_000)
equal(QuotaFormat.countdown(to: countdownNow.addingTimeInterval(-5), now: countdownNow), "即将重置", "countdown passed")
equal(QuotaFormat.countdown(to: countdownNow.addingTimeInterval(90), now: countdownNow), "1 分钟后重置", "countdown minutes")
equal(QuotaFormat.countdown(to: countdownNow.addingTimeInterval(7200), now: countdownNow), "2 小时后重置", "countdown hours")
equal(QuotaFormat.countdown(to: countdownNow.addingTimeInterval(7200 + 720), now: countdownNow), "2 小时 12 分后重置", "countdown hours and minutes")
equal(QuotaFormat.countdown(to: countdownNow.addingTimeInterval(30 * 3600), now: countdownNow), "1 天 6 小时后重置", "countdown days")

equal(QuotaFormat.updatedAgo(countdownNow.addingTimeInterval(-5), now: countdownNow), "刚刚", "updated now")
equal(QuotaFormat.updatedAgo(countdownNow.addingTimeInterval(-120), now: countdownNow), "2 分钟前", "updated minutes")
equal(QuotaFormat.updatedAgo(countdownNow.addingTimeInterval(-7200), now: countdownNow), "2 小时前", "updated hours")
equal(
    QuotaFormat.updatedAgo(countdownNow.addingTimeInterval(-90_000), now: countdownNow),
    QuotaFormat.dayOnly(countdownNow.addingTimeInterval(-90_000)),
    "updated days"
)

do {
    let snapshot = try OpenCodeGoClient.parseUsage(usageJSON)
    equal(QuotaFormat.menuBarText(snapshot: snapshot, metric: .fiveHour), "5h 97%", "menu bar five-hour text")
    equal(QuotaFormat.menuBarText(snapshot: nil, metric: .weekly), "周 --", "menu bar empty text")
} catch {
    check(false, "menu bar formatting", "\(error)")
}

// MARK: - JSONC

do {
    let source = """
    {
      // line comment
      "provider": {
        "opencode-go": {
          "options": { "apiKey": "oc_sk_test" }, /* block */
        },
      },
    }
    """
    let data = unwrap(JSONC.strip(source).data(using: .utf8), "JSONC data")!
    let object = unwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any], "JSONC object")!
    let provider = unwrap(object["provider"] as? [String: Any], "JSONC provider")!
    let go = unwrap(provider["opencode-go"] as? [String: Any], "JSONC go provider")!
    let options = unwrap(go["options"] as? [String: Any], "JSONC options")!
    equal(options["apiKey"] as? String, "oc_sk_test", "JSONC api key")

    let stringSource = #"{"server":"https://opencode.ai/console","path":"a//b"}"#
    let stringData = unwrap(JSONC.strip(stringSource).data(using: .utf8), "JSONC string data")!
    let stringObject = unwrap(try JSONSerialization.jsonObject(with: stringData) as? [String: Any], "JSONC string object")!
    equal(stringObject["server"] as? String, "https://opencode.ai/console", "JSONC keeps URL slashes")
    equal(stringObject["path"] as? String, "a//b", "JSONC keeps string slashes")
} catch {
    check(false, "JSONC stripping", "\(error)")
}

// MARK: - Credential discovery and database

let temporaryDirectory = FileManager.default.temporaryDirectory
    .appendingPathComponent("OpenCodeGoBarSelfTest-\(UUID().uuidString)", isDirectory: true)
try? FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

func makeDatabase(at url: URL, goValue: String) throws {
    var database: OpaquePointer?
    guard sqlite3_open(url.path, &database) == SQLITE_OK else {
        throw NSError(domain: "selftest", code: 1, userInfo: [NSLocalizedDescriptionKey: "open db failed"])
    }
    defer { sqlite3_close(database) }

    let schema = """
    CREATE TABLE credential (
      id text PRIMARY KEY,
      integration_id text,
      label text NOT NULL,
      value text NOT NULL,
      connector_id text,
      method_id text,
      active integer,
      time_created integer NOT NULL,
      time_updated integer NOT NULL
    );
    """
    try exec(schema, database: database)

    let consoleValue = #"{"type":"oauth","access":"st_test","refresh":"rt_test","expires":9999999999999,"metadata":{"server":"https://opencode.ai/console","orgID":"wrk_test","email":"test@example.com"}}"#
    try insert(id: "1", integration: "opencode-go", label: "OpenCode Go", value: goValue, updated: 2, database: database)
    try insert(id: "2", integration: "opencode", label: "Test", value: consoleValue, updated: 3, database: database)
}

func exec(_ sql: String, database: OpaquePointer?) throws {
    var message: UnsafeMutablePointer<CChar>?
    if sqlite3_exec(database, sql, nil, nil, &message) != SQLITE_OK {
        let text = message.map { String(cString: $0) } ?? "sqlite error"
        sqlite3_free(message)
        throw NSError(domain: "selftest", code: 2, userInfo: [NSLocalizedDescriptionKey: text])
    }
}

func insert(id: String,
            integration: String,
            label: String,
            value: String,
            updated: Int,
            database: OpaquePointer?) throws {
    let sql = """
    INSERT INTO credential (id, integration_id, label, value, active, time_created, time_updated)
    VALUES ('\(id)', '\(integration)', '\(label)', '\(value)', 1, 0, \(updated));
    """
    try exec(sql, database: database)
}

let databaseURL = temporaryDirectory.appendingPathComponent("opencode.db")
do {
    try makeDatabase(at: databaseURL, goValue: #"{"type":"key","key":"oc_sk_test"}"#)
    let paths = DiscoveryPaths(
        databaseURL: databaseURL,
        configDirectory: temporaryDirectory,
        legacyAccountURL: temporaryDirectory.appendingPathComponent("account.json")
    )

    let bundle = CredentialDiscovery.discover(paths: paths, environment: [:])
    equal(bundle.goAPIKey, "oc_sk_test", "database Go key")
    equal(bundle.keySource, "opencode.db", "database key source")
    equal(bundle.console?.accessToken, "st_test", "database console token")
    equal(bundle.console?.orgID, "wrk_test", "database console org")
    equal(bundle.console?.email, "test@example.com", "database console email")
    check(bundle.console?.isUsable() == true, "database console token usable")

    let envBundle = CredentialDiscovery.discover(
        paths: paths,
        environment: ["OPENCODE_GO_API_KEY": "oc_sk_env"]
    )
    equal(envBundle.goAPIKey, "oc_sk_env", "environment key overrides database")
    equal(envBundle.keySource, "环境变量 OPENCODE_GO_API_KEY", "environment key source")
} catch {
    check(false, "database credential discovery", "\(error)")
}

do {
    let config = """
    {
      "provider": {
        "opencode-go": { "options": { "apiKey": "oc_sk_config" } }
      }
    }
    """
    try config.write(
        to: temporaryDirectory.appendingPathComponent("opencode.json"),
        atomically: true,
        encoding: .utf8
    )
    let paths = DiscoveryPaths(
        databaseURL: temporaryDirectory.appendingPathComponent("missing.db"),
        configDirectory: temporaryDirectory,
        legacyAccountURL: temporaryDirectory.appendingPathComponent("account.json")
    )
    let bundle = CredentialDiscovery.discover(paths: paths, environment: [:])
    equal(bundle.goAPIKey, "oc_sk_config", "config Go key")
    equal(bundle.keySource, "opencode.json", "config key source")
} catch {
    check(false, "config credential discovery", "\(error)")
}

do {
    let paths = DiscoveryPaths(
        databaseURL: temporaryDirectory.appendingPathComponent("missing.db"),
        configDirectory: temporaryDirectory.appendingPathComponent("empty", isDirectory: true),
        legacyAccountURL: temporaryDirectory.appendingPathComponent("account.json")
    )
    let bundle = CredentialDiscovery.discover(paths: paths, environment: [:])
    equal(bundle.goAPIKey, nil, "missing key")
    equal(bundle.console, nil, "missing console")
    check(!bundle.hasAnyCredential, "missing has no credentials")
    check(!bundle.notes.isEmpty, "missing produces notes")
}

// MARK: - Cache

do {
    let cacheDirectory = temporaryDirectory.appendingPathComponent("cache", isDirectory: true)
    try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    let snapshot = GoSnapshot(
        windows: [
            WindowQuota(
                window: .fiveHour,
                percentUsed: 3,
                resetsAt: Date(timeIntervalSince1970: 1_800_000_000),
                usedUSD: Decimal(string: "0.36"),
                limitUSD: 12
            )
        ],
        fetchedAt: Date(timeIntervalSince1970: 1_796_970_000),
        source: .console,
        plan: PlanInfo(termEndsAt: Date(timeIntervalSince1970: 1_800_000_000), renewalUSD: 8)
    )

    let store = SnapshotStore(directory: cacheDirectory)
    store.save(snapshot)
    if let loaded = unwrap(store.load(), "cache load") {
        equal(loaded.source, .cache, "cache source")
        equal(loaded.windows, snapshot.windows, "cache windows")
        equal(loaded.plan, snapshot.plan, "cache plan")
        approx(loaded.fetchedAt.timeIntervalSince1970, snapshot.fetchedAt.timeIntervalSince1970, 0.001, "cache date")
    }
}

// MARK: - Optional live check

if CommandLine.arguments.contains("--live") {
    let bundle = CredentialDiscovery.discover()
    print("live credentials: \(CredentialDiscovery.summary(bundle))")
    if !bundle.notes.isEmpty {
        print("live notes: \(bundle.notes.joined(separator: " | "))")
    }

    let semaphore = DispatchSemaphore(value: 0)
    let failureBox = FailureBox()

    Task {
        do {
            let snapshot = try await OpenCodeGoClient().fetch(bundle: bundle)
            print("live source: \(snapshot.source.displayName)")
            for window in snapshot.sortedWindows {
                print("  \(window.window.displayName): 剩余 \(QuotaFormat.percent(window.percentRemaining)), \(QuotaFormat.countdown(to: window.resetsAt))")
            }
            if let plan = snapshot.plan, let term = plan.termEndsAt {
                print("  plan term: \(QuotaFormat.dayOnly(term))")
            }
        } catch {
            failureBox.set(error.localizedDescription)
        }
        semaphore.signal()
    }

    if semaphore.wait(timeout: .now() + 30) == .timedOut {
        checks += 1
        failures += 1
        print("FAIL  live fetch — timed out")
    } else if let liveFailure = failureBox.get() {
        checks += 1
        failures += 1
        print("FAIL  live fetch — \(liveFailure)")
    } else {
        checks += 1
    }
}

// MARK: - Summary

print("")
if failures == 0 {
    print("✓ All \(checks) checks passed")
    exit(0)
} else {
    print("✗ \(failures) of \(checks) checks failed")
    exit(1)
}
