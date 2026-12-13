import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct E2BSandbox: Codable, Equatable, Sendable {
    public var sandboxID: String
    public var templateID: String?
    public var domain: String?
    public var envdAccessToken: String?
    public var trafficAccessToken: String?
    public var state: String?
    public var metadata: [String: String]?

    enum CodingKeys: String, CodingKey {
        case sandboxID, templateID, domain, envdAccessToken, trafficAccessToken, state, metadata
    }

    /// Public URL for a port: https://<port>-<id>.<domain>
    public func url(port: Int) -> URL? {
        URL(string: "https://\(port)-\(sandboxID).\(domain ?? "e2b.app")")
    }
}

/// The names of the E2B Secrets Rocket uses (see docs/secrets-budget.md). Hobby allows 10 per project.
public enum SecretName {
    public static let oneprovider = "rocket_oneprovider_key"
    public static let githubBearer = "rocket_github_token"
    public static let githubBasic = "rocket_github_basic"
    public static let e2bSandboxesKey = "rocket_e2b_sandboxes_key"
    public static let all = [oneprovider, githubBearer, githubBasic, e2bSandboxesKey]
    public static let warnAt = 8
}

/// Rule 2: the build computer's network config. E2B replaces the whole config on every update,
/// so this always builds the full list including every secret rule.
/// A key for one integration host, injected only for that host (rules 66-67).
public struct IntegrationSecret: Sendable, Equatable {
    public var host: String
    public var header: String
    public var secretName: String
    public var prefix: String
    public init(host: String, header: String = "Authorization", secretName: String, prefix: String = "Bearer ") {
        self.host = host; self.header = header; self.secretName = secretName; self.prefix = prefix
    }
}

public struct BuildComputerNetwork: Sendable {
    public var aiHosts: [String]
    public var integrationHosts: [String]
    public var integrationSecrets: [IntegrationSecret]
    public var previewHosts: [String]

    public init(aiHosts: [String] = ["api.oneprovider.dev"], integrationHosts: [String] = [], integrationSecrets: [IntegrationSecret] = [],
                previewHosts: [String] = []) {
        self.aiHosts = aiHosts; self.integrationHosts = integrationHosts; self.integrationSecrets = integrationSecrets
        self.previewHosts = previewHosts.filter { !$0.contains("*") }
    }

    static func fill(_ name: String) -> String { "${e2b.secrets.\(name)}" }

    public var allowOut: [String] {
        var hosts = aiHosts + ["github.com", "api.github.com", "uploads.github.com", "api.e2b.app",
                          // Canvas file downloads redirect to signed URLs (no key is sent there).
                          "objects.githubusercontent.com", "release-assets.githubusercontent.com"]
        // Never a *.e2b.app wildcard: each preview's own agent host is added when it exists (rule 2).
        hosts += previewHosts
        hosts += integrationHosts + integrationSecrets.map(\.host)
        var seen = Set<String>()
        return hosts.map { $0.lowercased() }.filter { seen.insert($0).inserted }
    }

    public var rules: [String: [[String: Any]]] {
        var r: [String: [[String: Any]]] = [:]
        for host in aiHosts {
            r[host] = [["transform": ["headers": [
                "Authorization": "Bearer \(Self.fill(SecretName.oneprovider))",
                "x-api-key": Self.fill(SecretName.oneprovider),
            ]]]]
        }
        // Rule 50: the build computer gets git only. No GitHub API key is added for api.github.com or
        // uploads.github.com, so nothing on it can change repository settings, delete a repository or
        // publish one, whatever the sign-in itself may do. Canvas files go through the phone instead.
        // Git over HTTPS: a pre-encoded Basic "x-access-token:<token>" header (rule 42).
        r["github.com"] = [["transform": ["headers": ["Authorization": "Basic \(Self.fill(SecretName.githubBasic))"]]]]
        r["api.e2b.app"] = [["transform": ["headers": ["X-API-Key": Self.fill(SecretName.e2bSandboxesKey)]]]]
        for s in integrationSecrets where r[s.host.lowercased()] == nil {
            r[s.host.lowercased()] = [["transform": ["headers": [s.header: "\(s.prefix)\(Self.fill(s.secretName))"]]]]
        }
        return r
    }

    /// The full network object for POST /sandboxes or PUT /sandboxes/{id}/network.
    public var json: [String: Any] {
        [
            "allowPublicTraffic": false,
            "allowOut": allowOut,
            "denyOut": ["0.0.0.0/0"],
            // The sandbox's /etc/resolv.conf always points at 8.8.8.8, and dnsServers only opens the
            // firewall: listing any other server blocked every name lookup (git clone failed → HTTP 500).
            "dnsServers": ["8.8.8.8"],
            "rules": rules,
        ]
    }
}

public struct E2BAPI: Sendable {
    public var apiKey: String
    public var transport: HTTPTransport
    public var base = "https://api.e2b.app"

    public init(apiKey: String, transport: HTTPTransport = URLSessionTransport()) {
        self.apiKey = apiKey; self.transport = transport
    }

    func call(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> HTTPResponse {
        var req = URLRequest(url: URL(string: base + path)!)
        req.httpMethod = method
        req.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let r = try await transport.send(req)
        if r.status == 401 || r.status == 403 {
            throw FriendlyError("E2B didn't accept your key.", action: "Check your E2B key", detail: r.text)
        }
        if r.status == 402 || (r.status == 429 && r.text.lowercased().contains("credit")) || r.text.lowercased().contains("spending limit") {
            throw FriendlyError("Your E2B credit is used up: add a card or raise the E2B limit.", action: "Open E2B", detail: r.text)
        }
        return r
    }

    /// A cheap call to prove the key works.
    public func check() async throws {
        let r = try await call("GET", "/sandboxes")
        guard r.ok else { throw FriendlyError("E2B didn't answer as expected.", detail: r.text) }
    }

    public func list() async throws -> [E2BSandbox] {
        let r = try await call("GET", "/v2/sandboxes?state=running,paused")
        guard r.ok else { return [] }
        return (try? JSONDecoder().decode([E2BSandbox].self, from: r.body)) ?? []
    }

    public func get(_ id: String) async throws -> E2BSandbox? {
        let r = try await call("GET", "/sandboxes/\(id)")
        if r.status == 404 { return nil }
        return try? JSONDecoder().decode(E2BSandbox.self, from: r.body)
    }

    /// The build computer: 1 vCPU / 1 GiB template, pauses on timeout, wakes on traffic (rule 2).
    public func createBuildComputer(templateID: String, network: BuildComputerNetwork, env: [String: String],
                                    metadata: [String: String]) async throws -> E2BSandbox {
        let body: [String: Any] = [
            "templateID": templateID,
            "timeout": 600,
            "autoPause": true,
            "autoResume": ["enabled": true],
            "envVars": env,
            "metadata": metadata,
            "network": network.json,
        ]
        let r = try await call("POST", "/sandboxes", body: body)
        guard r.ok, let s = try? JSONDecoder().decode(E2BSandbox.self, from: r.body) else {
            throw FriendlyError("Rocket couldn't start your build computer.", detail: "HTTP \(r.status): \(r.text.prefix(300))")
        }
        return s
    }

    /// Wake (resume) a paused sandbox and extend its timeout.
    public func connect(_ id: String, timeout: Int = 600) async throws -> E2BSandbox {
        let r = try await call("POST", "/v2/sandboxes/\(id)/connect", body: ["timeout": timeout])
        guard r.ok, let s = try? JSONDecoder().decode(E2BSandbox.self, from: r.body) else {
            throw FriendlyError("Your build computer didn't wake up.", detail: r.text)
        }
        return s
    }

    public func pause(_ id: String) async throws { _ = try await call("POST", "/sandboxes/\(id)/pause") }
    public func kill(_ id: String) async throws { _ = try await call("DELETE", "/sandboxes/\(id)") }

    /// Network updates replace everything (rule 2), so callers pass the whole config every time.
    public func updateNetwork(_ id: String, _ network: BuildComputerNetwork) async throws {
        let r = try await call("PUT", "/sandboxes/\(id)/network", body: network.json)
        guard r.ok else { throw FriendlyError("Rocket couldn't update your build computer's internet rules.", detail: r.text) }
    }

    // MARK: Secrets (values are write-only; reads never return them)

    public func secretExists(_ name: String) async throws -> Bool {
        let r = try await call("GET", "/secrets/\(name)")
        return r.ok
    }

    public func secretNames() async throws -> [String] {
        // 100 a page (E2B's maximum); X-Next-Token points at the next page.
        struct S: Decodable { var name: String }
        var names: [String] = [], next: String? = nil, pages = 0
        repeat {
            var path = "/secrets?limit=100"
            if let next { path += "&nextToken=\(next.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? next)" }
            let r = try await call("GET", path)
            names += ((try? JSONDecoder().decode([S].self, from: r.body)) ?? []).map(\.name)
            next = r.headers["x-next-token"].flatMap { $0.isEmpty ? nil : $0 }
            pages += 1
        } while next != nil && pages < 50
        return names
    }

    /// DELETE /secrets/{name}: 204 deleted, 404 already gone. It doesn't revoke the key at its provider.
    public func deleteSecret(_ name: String) async throws {
        let r = try await call("DELETE", "/secrets/\(name)")
        guard r.ok || r.status == 404 else { throw FriendlyError("E2B couldn't remove a locked key.", detail: "HTTP \(r.status)") }
    }

    /// The computers running right now, with their size and start time (for the credit estimate).
    public func runningForCredit() async throws -> [E2BCreditLedger.Running] {
        let r = try await call("GET", "/v2/sandboxes?state=running&limit=100")
        guard r.ok else { return [] }
        return E2BCreditLedger.parseRunning(r.body)
    }

    /// Create the secret, or append a new version if it exists (Secret.update).
    public func putSecret(_ name: String, value: String) async throws {
        if try await secretExists(name) {
            let r = try await call("POST", "/secrets/\(name)", body: ["value": value])
            guard r.ok else { throw FriendlyError("E2B couldn't update a locked key.", detail: "HTTP \(r.status)") }
        } else {
            let r = try await call("POST", "/secrets", body: ["name": name, "value": value])
            guard r.ok else { throw FriendlyError("E2B couldn't store a locked key.", detail: "HTTP \(r.status)") }
        }
    }
}
