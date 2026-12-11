import Foundation

public enum QuotaError: LocalizedError, Equatable {
    case credentialsNotFound
    case notSubscribed
    case unauthorized
    case rateLimited
    case http(Int)
    case invalidResponse(String)
    case network(String)
    case allSourcesFailed([String])

    public var errorDescription: String? {
        switch self {
        case .credentialsNotFound:
            return "没有找到本机 opencode 凭据。请先运行 `opencode auth login opencode`。"
        case .notSubscribed:
            return "当前账号没有 OpenCode Go 订阅。"
        case .unauthorized:
            return "凭据已失效或没有权限。请运行 `opencode auth login opencode` 后重试。"
        case .rateLimited:
            return "请求过于频繁，请稍后重试。"
        case .http(let code):
            return "接口返回 HTTP \(code)。"
        case .invalidResponse(let detail):
            return "接口响应格式异常：\(detail)"
        case .network(let detail):
            return "网络请求失败：\(detail)"
        case .allSourcesFailed(let messages):
            return messages.joined(separator: "\n")
        }
    }
}
