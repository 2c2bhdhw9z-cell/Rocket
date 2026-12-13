import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// GitHub App sign-in with the device flow (rule 42, 50).
public struct DeviceCode: Codable, Equatable, Sendable {
    public var deviceCode: String
    public var userCode: String
    public var verificationUri: String
    public var expiresIn: Int
    public var interval: Int
}

public struct GitHubToken: Codable, Equatable, Sendable {
    public var accessToken: String
    public var expiresAt: Date?
    public var refreshToken: String?
    public var refreshExpiresAt: Date?
    /// "app" for the GitHub App device flow, "pat" for a pasted token.
    public var kind: String

    public init(accessToken: String, expiresAt: Date? = nil, refreshToken: String? = nil,
                refreshExpiresAt: Date? = nil, kind: String) {
        self.accessToken = accessToken; self.expiresAt = expiresAt; self.refreshToken = refreshToken
        self.refreshExpiresAt = refreshExpiresAt; self.kind = kind
    }

    /// The kind GitHub's own token prefix shows: "ghu_" is a GitHub App user sign-in; "ghp_" and
    /// "github_pat_" are pasted personal tokens. nil when the prefix doesn't say.
    public static func kindFromPrefix(_ token: String) -> String? {
        if token.hasPrefix("ghu_") { return "app" }
        if token.hasPrefix("ghp_") || token.hasPrefix("github_pat_") { return "pat" }
        return nil
    }

    /// The kind to trust: GitHub's prefix first, then what was saved.
    public var resolvedKind: String { Self.kindFromPrefix(accessToken) ?? kind }

    public var isGitHubApp: Bool { resolvedKind != "pat" }

    /// Refresh when under 60 minutes remain (rule 42).
    public func needsRefresh(now: Date = Date()) -> Bool {
        guard let expiresAt, refreshToken != nil else { return false }
        return expiresAt.timeIntervalSince(now) < 3600
    }
}

public enum DevicePollResult: Equatable, Sendable {
    case pending
    case slowDown(newInterval: Int)
    case token(GitHubToken)
    case expired
    case denied
    case failed(String)
}

public struct GitHubDeviceFlow: Sendable {
    public var clientId: String
    public var transport: HTTPTransport

    public init(clientId: String, transport: HTTPTransport = URLSessionTransport()) {
        self.clientId = clientId; self.transport = transport
    }

    public func start() async throws -> DeviceCode {
        var req = URLRequest(url: URL(string: "https://github.com/login/device/code")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = FormEncoding.encode([("client_id", clientId)])
        let r = try await transport.send(req)
        guard r.ok, let code = try? JSONCoding.decoder.decode(DeviceCode.self, from: r.body) else {
            throw FriendlyError("GitHub didn't accept Rocket's sign-in request. Check the GitHub App's client ID and that device flow is switched on.",
                                action: "Try again", detail: r.text)
        }
        return code
    }

    public func poll(deviceCode: String, currentInterval: Int, now: Date = Date()) async throws -> DevicePollResult {
        var req = URLRequest(url: URL(string: "https://github.com/login/oauth/access_token")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 15   // a stuck request is dropped and asked again, never waited on for a minute
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = FormEncoding.encode([
            ("client_id", clientId), ("device_code", deviceCode),
            ("grant_type", "urn:ietf:params:oauth:grant-type:device_code"),
        ])
        let r = try await transport.send(req)
        // GitHub itself having a bad moment (a 5xx page, not its JSON) is a missed check, not the end of sign-in.
        if r.status >= 500 || r.status == 429 { throw FriendlyError("GitHub didn't answer just now.", detail: "HTTP \(r.status)") }
        return Self.parsePoll(r.body, currentInterval: currentInterval, now: now)
    }

    public static func parsePoll(_ data: Data, currentInterval: Int, now: Date) -> DevicePollResult {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failed("unreadable reply")
        }
        if let err = obj["error"] as? String {
            switch err {
            case "authorization_pending": return .pending
            case "slow_down":
                let next = (obj["interval"] as? Int) ?? (currentInterval + 5)
                return .slowDown(newInterval: next)
            case "expired_token": return .expired
            case "access_denied": return .denied
            default: return .failed(err)
            }
        }
        return parseToken(obj, now: now).map { .token($0) } ?? .failed("no token")
    }

    static func parseToken(_ obj: [String: Any], now: Date) -> GitHubToken? {
        guard let access = obj["access_token"] as? String else { return nil }
        let exp = (obj["expires_in"] as? Int).map { now.addingTimeInterval(TimeInterval($0)) }
        let rexp = (obj["refresh_token_expires_in"] as? Int).map { now.addingTimeInterval(TimeInterval($0)) }
        return GitHubToken(accessToken: access, expiresAt: exp, refreshToken: obj["refresh_token"] as? String,
                           refreshExpiresAt: rexp, kind: GitHubToken.kindFromPrefix(access) ?? "app")
    }

    /// A refresh token works once; using it ends the old access token (rule 42).
    public func refresh(_ token: GitHubToken, now: Date = Date()) async throws -> GitHubToken {
        guard let rt = token.refreshToken else { return token }
        var req = URLRequest(url: URL(string: "https://github.com/login/oauth/access_token")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = FormEncoding.encode([("client_id", clientId), ("grant_type", "refresh_token"), ("refresh_token", rt)])
        let r = try await transport.send(req)
        let obj = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any]
        if let obj, let t = Self.parseToken(obj, now: now) { return t }
        // Only GitHub refusing the refresh token means signing in again; anything else keeps the sign-in.
        if let e = obj?["error"] as? String, ["bad_refresh_token", "unauthorized_client", "invalid_grant"].contains(e) {
            throw FriendlyError("Your GitHub sign-in ran out.", action: FriendlyError.signInAgainAction, detail: r.text)
        }
        throw FriendlyError("Rocket couldn't renew your GitHub sign-in right now.", detail: r.text)
    }
}

/// Checks what the owner pasted into the GitHub App Client ID field before device flow starts.
public enum GitHubClientID {
    public static let fingerprintMessage = "That's a private key fingerprint, not the Client ID. The Client ID is near the top of the app's page and starts with Iv."

    /// Trimmed value, or a plain-English problem.
    public static func validate(_ raw: String) -> Result<String, FriendlyError> {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return .failure(FriendlyError("Paste the Client ID first.", action: "OK")) }
        if clean.uppercased().hasPrefix("SHA256:") { return .failure(FriendlyError(fingerprintMessage, action: "OK")) }
        if !clean.hasPrefix("Iv") {
            return .failure(FriendlyError("That doesn't look like a GitHub App Client ID. It's near the top of the app's page and starts with Iv.", action: "OK"))
        }
        if clean.contains(where: { $0.isWhitespace }) || clean.count > 40 {
            return .failure(FriendlyError("The Client ID is one short word starting with Iv, with no spaces.", action: "OK"))
        }
        return .success(clean)
    }
}
