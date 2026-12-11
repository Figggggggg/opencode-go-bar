import Foundation

/// A Console (OAuth) login stored by opencode.
public struct ConsoleCredential: Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date?
    public var orgID: String?
    public var server: URL
    public var email: String?

    public init(accessToken: String,
                refreshToken: String? = nil,
                expiresAt: Date? = nil,
                orgID: String? = nil,
                server: URL = URL(string: "https://opencode.ai/console")!,
                email: String? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.orgID = orgID
        self.server = server
        self.email = email
    }

    /// The token is refreshed by opencode itself; leave a little headroom.
    public func isUsable(at date: Date = Date()) -> Bool {
        guard !accessToken.isEmpty else { return false }
        guard let expiresAt else { return true }
        return expiresAt > date.addingTimeInterval(60)
    }
}

public struct CredentialBundle: Sendable {
    public var goAPIKey: String?
    public var keySource: String?
    public var console: ConsoleCredential?
    public var notes: [String]

    public init(goAPIKey: String? = nil,
                keySource: String? = nil,
                console: ConsoleCredential? = nil,
                notes: [String] = []) {
        self.goAPIKey = goAPIKey
        self.keySource = keySource
        self.console = console
        self.notes = notes
    }

    public var hasAnyCredential: Bool {
        goAPIKey != nil || console != nil
    }
}

public struct DiscoveryPaths: Sendable {
    public var databaseURL: URL
    public var configDirectory: URL
    public var legacyAccountURL: URL

    public init(databaseURL: URL, configDirectory: URL, legacyAccountURL: URL) {
        self.databaseURL = databaseURL
        self.configDirectory = configDirectory
        self.legacyAccountURL = legacyAccountURL
    }

    public static func standard(environment: [String: String] = ProcessInfo.processInfo.environment,
                                home: URL = FileManager.default.homeDirectoryForCurrentUser) -> DiscoveryPaths {
        let dataDirectory: URL
        if let custom = environment["OPENCODE_DATA_DIR"], !custom.isEmpty {
            dataDirectory = URL(fileURLWithPath: (custom as NSString).expandingTildeInPath)
        } else {
            dataDirectory = home.appendingPathComponent(".local/share/opencode", isDirectory: true)
        }

        let configDirectory: URL
        if let custom = environment["OPENCODE_CONFIG_DIR"], !custom.isEmpty {
            configDirectory = URL(fileURLWithPath: (custom as NSString).expandingTildeInPath)
        } else {
            configDirectory = home.appendingPathComponent(".config/opencode", isDirectory: true)
        }

        return DiscoveryPaths(
            databaseURL: dataDirectory.appendingPathComponent("opencode.db"),
            configDirectory: configDirectory,
            legacyAccountURL: dataDirectory.appendingPathComponent("account.json")
        )
    }
}

public enum CredentialDiscovery {
    /// Finds credentials in the same places opencode and opencode-quota use.
    /// Order: environment, explicit config, opencode database, legacy account.json.
    public static func discover(paths: DiscoveryPaths = .standard(),
                                environment: [String: String] = ProcessInfo.processInfo.environment) -> CredentialBundle {
        var bundle = CredentialBundle()
        let fileManager = FileManager.default

        if let raw = environment["OPENCODE_GO_API_KEY"], let key = normalizeKey(raw) {
            bundle.goAPIKey = key
            bundle.keySource = "环境变量 OPENCODE_GO_API_KEY"
        }

        if bundle.goAPIKey == nil,
           let key = readConfigKey(directory: paths.configDirectory) {
            bundle.goAPIKey = key
            bundle.keySource = "opencode.json"
        }

        if fileManager.fileExists(atPath: paths.databaseURL.path) {
            do {
                let database = try OpenCodeDatabase.read(url: paths.databaseURL)
                if bundle.goAPIKey == nil, let key = database.goAPIKey {
                    bundle.goAPIKey = key
                    bundle.keySource = "opencode.db"
                }
                bundle.console = database.console
            } catch {
                bundle.notes.append("读取 opencode.db 失败：\(error.localizedDescription)")
            }
        } else {
            bundle.notes.append("未找到 opencode.db")
        }

        if bundle.goAPIKey == nil,
           let key = readLegacyAccountKey(url: paths.legacyAccountURL) {
            bundle.goAPIKey = key
            bundle.keySource = "旧版 account.json"
        }

        if bundle.console == nil {
            bundle.notes.append("未找到 Console 登录")
        }
        if bundle.goAPIKey == nil {
            bundle.notes.append("未找到 Go API Key")
        }

        return bundle
    }

    public static func summary(_ bundle: CredentialBundle) -> String {
        var parts: [String] = []
        if let console = bundle.console {
            parts.append(console.isUsable() ? "Console 已登录" : "Console 登录已过期")
        }
        if let source = bundle.keySource {
            parts.append("Go Key：\(source)")
        }
        return parts.isEmpty ? "未找到可用凭据" : parts.joined(separator: " · ")
    }

    // MARK: - Key helpers

    static func normalizeKey(_ raw: String) -> String? {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return key.isEmpty ? nil : key
    }

    static func readConfigKey(directory: URL) -> String? {
        let candidates = ["opencode.jsonc", "opencode.json"]
        for name in candidates {
            let url = directory.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url),
                  let text = String(data: data, encoding: .utf8) else { continue }
            let cleaned = JSONC.strip(text)
            guard let cleanedData = cleaned.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: cleanedData) as? [String: Any],
                  let providers = root["provider"] as? [String: Any],
                  let go = providers["opencode-go"] as? [String: Any] else { continue }

            if let options = go["options"] as? [String: Any],
               let key = options["apiKey"] as? String,
               let normalized = normalizeKey(key) {
                return normalized
            }
            if let key = go["apiKey"] as? String, let normalized = normalizeKey(key) {
                return normalized
            }
        }
        return nil
    }

    static func readLegacyAccountKey(url: URL) -> String? {
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accounts = root["accounts"] as? [String: Any],
              let active = root["active"] as? [String: Any],
              let id = active["opencode-go"] as? String,
              let account = accounts[id] as? [String: Any],
              let credential = account["credential"] as? [String: Any],
              let key = credential["key"] as? String else {
            return nil
        }
        return normalizeKey(key)
    }
}

/// Removes `//` / `/* */` comments and trailing commas outside strings,
/// so opencode's JSONC config can be read with JSONSerialization.
public enum JSONC {
    public static func strip(_ text: String) -> String {
        var output = ""
        var inString = false
        var escaped = false
        var index = text.startIndex

        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)

            if inString {
                output.append(character)
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
                index = next
                continue
            }

            if character == "\"" {
                inString = true
                output.append(character)
                index = next
                continue
            }

            if character == "/", next < text.endIndex, text[next] == "/" {
                while index < text.endIndex && text[index] != "\n" {
                    index = text.index(after: index)
                }
                continue
            }

            if character == "/", next < text.endIndex, text[next] == "*" {
                index = text.index(after: next)
                while index < text.endIndex {
                    let after = text.index(after: index)
                    if text[index] == "*", after < text.endIndex, text[after] == "/" {
                        index = text.index(after: after)
                        break
                    }
                    index = after
                }
                continue
            }

            output.append(character)
            index = next
        }

        // Drop a comma that only precedes a closing brace/bracket.
        let characters = Array(output)
        var result = ""
        result.reserveCapacity(characters.count)
        var cursor = 0
        while cursor < characters.count {
            let character = characters[cursor]
            if character == "," {
                var lookahead = cursor + 1
                while lookahead < characters.count, characters[lookahead].isWhitespace {
                    lookahead += 1
                }
                if lookahead < characters.count, characters[lookahead] == "}" || characters[lookahead] == "]" {
                    cursor += 1
                    continue
                }
            }
            result.append(character)
            cursor += 1
        }
        return result
    }
}
