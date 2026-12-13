import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(Security)
import Security
#endif

/// MCP 2026-07-28 authorization: Protected Resource Metadata, resource parameter, iss check,
/// Client ID Metadata Documents, SSRF refusal, PKCE, and refresh/expiry.
public enum MCPOAuth {
    public static let redirectURI = "rocket://mcp-oauth"
    public static let callbackScheme = "rocket"

    public struct ResourceMetadata: Equatable, Sendable {
        public var resource: String
        public var authorizationServers: [String]
        public var scopesSupported: [String]
        public init(resource: String, authorizationServers: [String], scopesSupported: [String] = []) {
            self.resource = resource; self.authorizationServers = authorizationServers; self.scopesSupported = scopesSupported
        }
    }

    public struct ServerMetadata: Equatable, Sendable {
        public var issuer: String
        public var authorizationEndpoint: String
        public var tokenEndpoint: String
        public var registrationEndpoint: String?
        public var issParameterSupported: Bool
        public var cimdSupported: Bool
        public init(issuer: String, authorizationEndpoint: String, tokenEndpoint: String,
                    registrationEndpoint: String? = nil, issParameterSupported: Bool = false, cimdSupported: Bool = false) {
            self.issuer = issuer; self.authorizationEndpoint = authorizationEndpoint; self.tokenEndpoint = tokenEndpoint
            self.registrationEndpoint = registrationEndpoint; self.issParameterSupported = issParameterSupported
            self.cimdSupported = cimdSupported
        }
    }

    public struct Tokens: Equatable, Sendable {
        public var accessToken: String
        public var refreshToken: String?
        public var expiresAt: Date?
        public var tokenType: String
        public init(accessToken: String, refreshToken: String? = nil, expiresAt: Date? = nil, tokenType: String = "Bearer") {
            self.accessToken = accessToken; self.refreshToken = refreshToken; self.expiresAt = expiresAt; self.tokenType = tokenType
        }
        public func isExpired(now: Date = Date(), leeway: TimeInterval = 60) -> Bool {
            guard let expiresAt else { return false }
            return expiresAt.addingTimeInterval(-leeway) <= now
        }
    }

    public struct AuthRequest: Equatable, Sendable {
        public var authorizationURL: URL
        public var codeVerifier: String
        public var state: String
        public var resource: String
        public var issuer: String
        public var tokenEndpoint: String
        public var clientId: String
        public init(authorizationURL: URL, codeVerifier: String, state: String, resource: String, issuer: String, tokenEndpoint: String, clientId: String) {
            self.authorizationURL = authorizationURL; self.codeVerifier = codeVerifier; self.state = state
            self.resource = resource; self.issuer = issuer; self.tokenEndpoint = tokenEndpoint; self.clientId = clientId
        }
    }

    /// Canonical MCP resource URI (RFC 8707 / MCP 2026-07-28): no fragment, no trailing slash unless meaningful.
    public static func canonicalResource(_ raw: String) throws -> String {
        if let err = URLSafety.check(raw) { throw err }
        guard var u = URL(string: raw), u.scheme?.lowercased() == "https" else {
            throw FriendlyError("The tool's address must be a secure https address.")
        }
        if u.fragment != nil { throw FriendlyError("The tool's address can't include a fragment.") }
        var s = u.absoluteString
        if s.hasSuffix("/") && u.path == "/" { s.removeLast() }
        if s.hasSuffix("/") && u.path.split(separator: "/").count == 0 { s.removeLast() }
        if s.hasSuffix("/") { s.removeLast() }
        return s
    }

    public static func protectedResourceURLs(for resource: String) -> [String] {
        guard let u = URL(string: resource) else { return [] }
        let path = u.path
        var out: [String] = []
        if !path.isEmpty && path != "/" {
            out.append("\(u.scheme!)://\(u.host!)\(u.port.map { ":\($0)" } ?? "")/.well-known/oauth-protected-resource\(path)")
        }
        out.append("\(u.scheme!)://\(u.host!)\(u.port.map { ":\($0)" } ?? "")/.well-known/oauth-protected-resource")
        return out
    }

    public static func parseWWWAuthenticate(_ header: String) -> String? {
        // resource_metadata="https://..."
        guard let r = header.range(of: "resource_metadata=") else { return nil }
        var s = String(header[r.upperBound...]).trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("\"") {
            s.removeFirst()
            if let end = s.firstIndex(of: "\"") { return String(s[..<end]) }
        }
        return s.split(whereSeparator: { ",; ".contains($0) }).first.map(String.init)
    }

    public static func parseResourceMetadata(resource: String, data: Data) throws -> ResourceMetadata {
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let res = o["resource"] as? String else {
            throw FriendlyError("That service didn't return usable sign-in details.")
        }
        // RFC 9728: the resource value MUST be identical to the identifier we asked about.
        guard res == resource else { throw FriendlyError("That service's sign-in details didn't match its address.") }
        let servers = (o["authorization_servers"] as? [String]) ?? []
        guard !servers.isEmpty else { throw FriendlyError("That service didn't name a sign-in server.") }
        for s in servers { if let err = URLSafety.check(s) { throw err } }
        return ResourceMetadata(resource: res, authorizationServers: servers, scopesSupported: (o["scopes_supported"] as? [String]) ?? [])
    }

    public static func parseServerMetadata(issuer: String, data: Data) throws -> ServerMetadata {
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let iss = o["issuer"] as? String,
              let auth = o["authorization_endpoint"] as? String,
              let token = o["token_endpoint"] as? String else {
            throw FriendlyError("The sign-in server didn't return usable details.")
        }
        if iss != issuer { throw FriendlyError("The sign-in server's name didn't match.") }
        if let err = URLSafety.check(auth) ?? URLSafety.check(token) { throw err }
        if let reg = o["registration_endpoint"] as? String, let err = URLSafety.check(reg) { throw err }
        return ServerMetadata(
            issuer: iss, authorizationEndpoint: auth, tokenEndpoint: token,
            registrationEndpoint: o["registration_endpoint"] as? String,
            issParameterSupported: (o["authorization_response_iss_parameter_supported"] as? Bool) ?? false,
            cimdSupported: (o["client_id_metadata_document_supported"] as? Bool) ?? false
        )
    }

    public static func authorizationServerMetadataURLs(issuer: String) throws -> [String] {
        if let err = URLSafety.check(issuer) { throw err }
        guard let u = URL(string: issuer) else { throw FriendlyError("The sign-in server's address isn't valid.") }
        let path = u.path
        let host = "\(u.scheme!)://\(u.host!)\(u.port.map { ":\($0)" } ?? "")"
        var out: [String] = []
        if !path.isEmpty && path != "/" {
            out.append("\(host)/.well-known/oauth-authorization-server\(path)")
            out.append("\(host)/.well-known/openid-configuration\(path)")
        }
        out.append("\(host)/.well-known/oauth-authorization-server")
        out.append("\(host)/.well-known/openid-configuration")
        return out
    }

    /// RFC 9207: compare iss with simple string comparison, no normalization.
    public static func checkIss(expected: String, iss: String?, advertised: Bool) throws {
        if let iss {
            if iss != expected { throw FriendlyError("The sign-in reply didn't come from the expected server.") }
            return
        }
        if advertised { throw FriendlyError("The sign-in reply was missing its server name.") }
    }

    public static func randomCode(_ count: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        #if canImport(Security)
        _ = bytes.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, count, $0.baseAddress!) }
        #else
        for i in 0..<count { bytes[i] = UInt8.random(in: 0...255) }
        #endif
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func challenge(for verifier: String) -> String {
        #if canImport(CryptoKit)
        return Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        #else
        return verifier
        #endif
    }

    public static func pkce(verifier: String? = nil) -> (verifier: String, challenge: String) {
        let v = verifier ?? randomCode(32)
        return (v, challenge(for: v))
    }

    public static func authorizationRequest(resource: String, server: ServerMetadata, clientId: String, scopes: [String],
                                            verifier: String? = nil, state: String? = nil) throws -> AuthRequest {
        if let err = URLSafety.check(server.authorizationEndpoint) { throw err }
        let pkce = pkce(verifier: verifier)
        let state = state ?? randomCode(16)
        guard var comps = URLComponents(string: server.authorizationEndpoint) else {
            throw FriendlyError("The sign-in address isn't valid.")
        }
        comps.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "resource", value: resource),
            URLQueryItem(name: "state", value: state),
        ]
        if !scopes.isEmpty {
            comps.queryItems?.append(URLQueryItem(name: "scope", value: scopes.joined(separator: " ")))
        }
        guard let url = comps.url else { throw FriendlyError("The sign-in address isn't valid.") }
        return AuthRequest(authorizationURL: url, codeVerifier: pkce.verifier, state: state, resource: resource,
                           issuer: server.issuer, tokenEndpoint: server.tokenEndpoint, clientId: clientId)
    }

    public static func tokenBody(code: String, request: AuthRequest) -> String {
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s }
        return [
            "grant_type=authorization_code",
            "code=\(enc(code))",
            "redirect_uri=\(enc(redirectURI))",
            "client_id=\(enc(request.clientId))",
            "code_verifier=\(enc(request.codeVerifier))",
            "resource=\(enc(request.resource))",
        ].joined(separator: "&")
    }

    public static func refreshBody(refreshToken: String, request: AuthRequest) -> String {
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s }
        return [
            "grant_type=refresh_token",
            "refresh_token=\(enc(refreshToken))",
            "client_id=\(enc(request.clientId))",
            "resource=\(enc(request.resource))",
        ].joined(separator: "&")
    }

    public static func parseTokens(data: Data, now: Date = Date()) throws -> Tokens {
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = o["access_token"] as? String, !access.isEmpty else {
            throw FriendlyError("The sign-in server didn't return an access token.")
        }
        let expires: Date?
        if let s = o["expires_in"] as? Double { expires = now.addingTimeInterval(s) }
        else if let s = o["expires_in"] as? Int { expires = now.addingTimeInterval(TimeInterval(s)) }
        else { expires = nil }
        return Tokens(accessToken: access, refreshToken: o["refresh_token"] as? String,
                      expiresAt: expires, tokenType: (o["token_type"] as? String) ?? "Bearer")
    }

    public static func queryItem(_ url: URL, _ name: String) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == name })?.value
    }
}
