import Foundation

/// Integrations (rules 66-71), stored in rocket-data/integrations.json. Keys live in the Keychain and as
/// E2B Secrets injected only for that host.
public struct Allowance: Codable, Equatable, Hashable, Sendable {
    public var tool: String
    public var project: String
    public var until: Date
    public init(tool: String, project: String, until: Date) { self.tool = tool; self.project = project; self.until = until }
}

public struct Integration: Codable, Equatable, Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case webapi, mcp }
    public var id: String
    public var kind: Kind
    public var name: String
    public var baseUrl: String?
    public var docsUrl: String?
    public var url: String?
    public var projects: [String]
    public var pins: [String: String]
    public var allowed: [Allowance]
    public var keyHeader: String
    public var keyPrefix: String
    /// A key was stored for it (as an E2B Secret, injected only for its host). The value never comes back.
    public var hasKey: Bool = false

    public init(id: String = String(UUID().uuidString.prefix(8)).lowercased(), kind: Kind, name: String, baseUrl: String? = nil, docsUrl: String? = nil,
                url: String? = nil, projects: [String] = [], pins: [String: String] = [:], allowed: [Allowance] = [],
                keyHeader: String = "Authorization", keyPrefix: String = "Bearer ") {
        self.id = id; self.kind = kind; self.name = name; self.baseUrl = baseUrl; self.docsUrl = docsUrl; self.url = url
        self.projects = projects; self.pins = pins; self.allowed = allowed; self.keyHeader = keyHeader; self.keyPrefix = keyPrefix
    }

    public var host: String? { URL(string: baseUrl ?? url ?? "")?.host?.lowercased() }
    public var secretName: String { "rocket_int_\(id)" }

    enum CodingKeys: String, CodingKey { case id, kind, name, baseUrl, docsUrl, url, projects, pins, allowed, keyHeader, keyPrefix, hasKey }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decode(Kind.self, forKey: .kind)
        name = (try? c.decode(String.self, forKey: .name)) ?? id
        baseUrl = try? c.decodeIfPresent(String.self, forKey: .baseUrl)
        docsUrl = try? c.decodeIfPresent(String.self, forKey: .docsUrl)
        url = try? c.decodeIfPresent(String.self, forKey: .url)
        projects = (try? c.decode([String].self, forKey: .projects)) ?? []
        pins = (try? c.decode([String: String].self, forKey: .pins)) ?? [:]
        allowed = (try? c.decode([Allowance].self, forKey: .allowed)) ?? []
        keyHeader = (try? c.decode(String.self, forKey: .keyHeader)) ?? "Authorization"
        keyPrefix = (try? c.decode(String.self, forKey: .keyPrefix)) ?? "Bearer "
        hasKey = (try? c.decode(Bool.self, forKey: .hasKey)) ?? false
    }
}

public struct IntegrationsFile: Codable, Equatable, Sendable {
    public var items: [Integration] = []
    public init(items: [Integration] = []) { self.items = items }

    /// The network secrets for the current project: only enabled integrations' hosts join allowOut (rule 66).
    public func secrets(for slug: String?) -> [IntegrationSecret] {
        items.filter { i in slug.map { i.projects.contains($0) } ?? false }.compactMap { i in
            i.host.map { IntegrationSecret(host: $0, header: i.keyHeader, secretName: i.secretName, prefix: i.keyPrefix) }
        }
    }

    /// One build computer serves every project, so it may reach any integration that's on somewhere;
    /// the worker still only offers a project its own enabled ones.
    public var liveSecrets: [IntegrationSecret] {
        items.filter { !$0.projects.isEmpty && $0.hasKey }.compactMap { i in
            i.host.map { IntegrationSecret(host: $0, header: i.keyHeader, secretName: i.secretName, prefix: i.keyPrefix) }
        }
    }
    public var liveOpenHosts: [String] {
        items.filter { !$0.projects.isEmpty && !$0.hasKey }.compactMap(\.host)
    }
}

/// Per-project switches (rule 70), in rocket-data/projects/<slug>/switches.json.
public struct ProjectSwitches: Codable, Equatable, Sendable {
    public var skillsOff: [String] = []
    public init(skillsOff: [String] = []) { self.skillsOff = skillsOff }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        skillsOff = (try? c.decode([String].self, forKey: .skillsOff)) ?? []
    }
    enum CodingKeys: String, CodingKey { case skillsOff }
}

/// Rule 66/67/74: https only, public hosts only, before anything is saved.
public enum IntegrationCheck {
    public static func check(url raw: String) -> String? {
        guard let u = URL(string: raw.trimmingCharacters(in: .whitespaces)), let host = u.host?.lowercased() else { return "That isn't a web address." }
        if u.scheme != "https" { return "Only https addresses work." }
        if URLSafety.isPrivateHost(host) { return "Private or internal addresses can't be used." }
        return nil
    }
}
