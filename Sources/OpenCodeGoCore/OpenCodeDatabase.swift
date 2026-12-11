import Foundation
import SQLite3

struct DatabaseCredentials {
    var goAPIKey: String?
    var console: ConsoleCredential?
}

enum DatabaseError: LocalizedError {
    case cannotOpen(String)
    case query(String)

    var errorDescription: String? {
        switch self {
        case .cannotOpen(let detail): return "无法读取数据库：\(detail)"
        case .query(let detail): return "数据库查询失败：\(detail)"
        }
    }
}

/// Read-only access to opencode's credential table.
/// The database belongs to another running app, so every query is short and side-effect free.
enum OpenCodeDatabase {
    static func read(url: URL) throws -> DatabaseCredentials {
        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        let openResult = sqlite3_open_v2(url.path, &database, flags, nil)
        guard openResult == SQLITE_OK, let database else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "sqlite3_open_v2 failed"
            if let database { sqlite3_close(database) }
            throw DatabaseError.cannotOpen(message)
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 1_500)

        var credentials = DatabaseCredentials()

        let goRows = try rows(
            database: database,
            sql: "SELECT value FROM credential WHERE integration_id = 'opencode-go' ORDER BY active DESC, time_updated DESC LIMIT 10;"
        )
        for value in goRows {
            if let key = parseGoKey(value) {
                credentials.goAPIKey = key
                break
            }
        }

        let consoleRows = try rows(
            database: database,
            sql: "SELECT value FROM credential WHERE integration_id = 'opencode' ORDER BY active DESC, time_updated DESC LIMIT 10;"
        )
        var expiredConsole: ConsoleCredential?
        for value in consoleRows {
            guard let credential = parseConsole(value) else { continue }
            if credential.isUsable() {
                credentials.console = credential
                break
            }
            if expiredConsole == nil {
                expiredConsole = credential
            }
        }
        if credentials.console == nil {
            credentials.console = expiredConsole
        }

        return credentials
    }

    private static func rows(database: OpaquePointer, sql: String) throws -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw DatabaseError.query(String(cString: sqlite3_errmsg(database)))
        }
        defer { sqlite3_finalize(statement) }

        var values: [String] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_ROW {
                if let text = sqlite3_column_text(statement, 0) {
                    values.append(String(cString: text))
                }
            } else if result == SQLITE_DONE {
                break
            } else {
                throw DatabaseError.query(String(cString: sqlite3_errmsg(database)))
            }
        }
        return values
    }

    private static func jsonObject(_ value: String) -> [String: Any]? {
        guard let data = value.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }

    private static func parseGoKey(_ value: String) -> String? {
        guard let object = jsonObject(value) else { return nil }
        if let type = object["type"] as? String, type != "key" {
            return nil
        }
        guard let key = object["key"] as? String else { return nil }
        return CredentialDiscovery.normalizeKey(key)
    }

    private static func parseConsole(_ value: String) -> ConsoleCredential? {
        guard let object = jsonObject(value) else { return nil }
        guard let type = object["type"] as? String, type == "oauth" else { return nil }
        guard let access = object["access"] as? String else { return nil }
        let normalized = access.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }

        let refresh = object["refresh"] as? String

        var expiresAt: Date?
        if let number = object["expires"] as? Double {
            expiresAt = Date(timeIntervalSince1970: number / 1000)
        } else if let number = object["expires"] as? Int {
            expiresAt = Date(timeIntervalSince1970: Double(number) / 1000)
        } else if let text = object["expires"] as? String,
                  let number = Double(text) {
            expiresAt = Date(timeIntervalSince1970: number / 1000)
        }

        let metadata = object["metadata"] as? [String: Any]
        let serverString = (metadata?["server"] as? String) ?? "https://opencode.ai/console"
        let server = URL(string: serverString) ?? URL(string: "https://opencode.ai/console")!
        let orgID = metadata?["orgID"] as? String
        let email = metadata?["email"] as? String

        return ConsoleCredential(
            accessToken: normalized,
            refreshToken: refresh,
            expiresAt: expiresAt,
            orgID: orgID,
            server: server,
            email: email
        )
    }
}
