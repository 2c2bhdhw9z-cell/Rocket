import Foundation

/// One service Fly.io can connect to Rocket's computer (its connector catalog, read by the worker at GET /connectors).
public struct FlyConnector: Codable, Equatable, Identifiable, Sendable {
    public var provider: String
    public var name: String
    public var description: String
    public var categories: [String]
    /// Fly's page that connects it to Rocket's computer (sign in there, approve or paste the key once).
    public var setupUrl: String?
    public var authKind: String?
    /// An AI provider (its models can run Rocket's chats).
    public var ai: Bool
    public var id: String { provider }

    public init(provider: String, name: String, description: String = "", categories: [String] = [], setupUrl: String? = nil, authKind: String? = nil, ai: Bool = false) {
        self.provider = provider; self.name = name; self.description = description; self.categories = categories
        self.setupUrl = setupUrl; self.authKind = authKind; self.ai = ai
    }
}

/// A service the owner connected. The key stays with Fly.io; Rocket's computer calls it at `gatewayBaseUrl`.
public struct FlyConnection: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var provider: String
    public var name: String
    public var account: String?
    public var description: String
    public var categories: [String]
    public var gatewayBaseUrl: String
    public var manageUrl: String?
    public var ai: Bool
    /// Rocket's own (its AI key and git access), set up ahead of time: not shown as the owner's.
    public var rocket: Bool
    /// A custom connection's address, and which picture it gets (deepseek, openrouter…).
    public var host: String?
    public var logo: String?
    /// Why an AI provider shows no models ("empty": it lists none for this key yet).
    public var aiProblem: String?
    /// Who it's connected as. The name Rocket itself suggests on Fly.io's page ("rocket-ai-…") says nothing to you.
    public var connectedAs: String? { account.flatMap { $0.hasPrefix("rocket-ai-") ? nil : $0 } }

    public init(id: String, provider: String, name: String, account: String? = nil, description: String = "", categories: [String] = [],
                gatewayBaseUrl: String, manageUrl: String? = nil, ai: Bool = false, rocket: Bool = false) {
        self.id = id; self.provider = provider; self.name = name; self.account = account; self.description = description
        self.categories = categories; self.gatewayBaseUrl = gatewayBaseUrl; self.manageUrl = manageUrl; self.ai = ai; self.rocket = rocket
    }
}

/// A well-known AI provider Fly.io has no ready-made connector for: added as a Fly.io custom connection.
public struct MoreAIProvider: Codable, Equatable, Identifiable, Sendable {
    public var key: String
    public var name: String
    public var baseUrl: String
    public var keysUrl: String?
    public var description: String
    public var id: String { key }
    public init(key: String, name: String, baseUrl: String, keysUrl: String? = nil, description: String = "") {
        self.key = key; self.name = name; self.baseUrl = baseUrl; self.keysUrl = keysUrl; self.description = description
    }
}

public struct FlyCatalog: Codable, Equatable, Sendable {
    public var available: [FlyConnector]
    public var connected: [FlyConnection]
    /// Well-known AI providers to add as custom connections (from Rocket's computer).
    public var more: [MoreAIProvider]?

    public init(available: [FlyConnector] = [], connected: [FlyConnection] = []) {
        self.available = available; self.connected = connected
    }

    public static func parse(_ data: Data) -> FlyCatalog? {
        try? JSONDecoder().decode(FlyCatalog.self, from: data)
    }

    /// What the owner connected themselves (Rocket's own connectors left out).
    public var yours: [FlyConnection] { connected.filter { !$0.rocket } }
    public var yourAIProviders: [FlyConnection] { yours.filter(\.ai) }
    public var yourServices: [FlyConnection] { yours.filter { !$0.ai } }

    public func connections(for provider: String) -> [FlyConnection] { yours.filter { $0.provider == provider } }
    public func isConnected(_ provider: String) -> Bool { !connections(for: provider).isEmpty }

    /// Services (not AI providers) in a category, matching a search, connected ones first, then by name.
    public func services(category: String?, query: String) -> [FlyConnector] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return available.filter { c in
            !c.ai && (category == nil || c.categories.contains(category!))
                && (q.isEmpty || c.name.lowercased().contains(q) || c.description.lowercased().contains(q) || c.provider.contains(q))
        }
        .sorted { a, b in
            let ca = isConnected(a.provider), cb = isConnected(b.provider)
            return ca != cb ? ca : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    /// Fly.io's page for a custom connection (address and key typed in there).
    public var customSetupUrl: String? { available.first { $0.provider == "custom_api" }?.setupUrl }

    /// The well-known extra providers not connected yet (by their address).
    public var moreToAdd: [MoreAIProvider] {
        (more ?? []).filter { m in
            let host = URL(string: m.baseUrl)?.host?.lowercased()
            return !yours.contains { $0.host == host || $0.logo == m.key }
        }
    }

    /// AI providers that can be added, the best known first.
    public func aiProviders(query: String = "") -> [FlyConnector] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let first = ["anthropic", "openai", "gemini", "mistral", "moonshot_ai", "zai", "minimax", "together_ai", "fireworks", "deepinfra", "huggingface", "cerebras"]
        return available.filter { $0.ai && (q.isEmpty || $0.name.lowercased().contains(q) || $0.description.lowercased().contains(q)) }
            .sorted { a, b in
                let ia = first.firstIndex(of: a.provider) ?? 99, ib = first.firstIndex(of: b.provider) ?? 99
                return ia != ib ? ia < ib : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
    }

    /// The category chips: the ones with the most services first ("All" is added by the screen).
    public var serviceCategories: [String] {
        var count: [String: Int] = [:]
        for c in available where !c.ai { for k in c.categories where !Self.aiCategories.contains(k) { count[k, default: 0] += 1 } }
        return count.keys.sorted { (count[$0]!, Self.title(category: $1)) > (count[$1]!, Self.title(category: $0)) }
    }

    static let aiCategories: Set<String> = ["ai-inference", "ai-models", "ai"]

    public static func title(category: String) -> String {
        switch category {
        case "developer-tools": return "Developer tools"
        case "storage-databases": return "Databases & storage"
        case "web-scraping": return "Web scraping"
        case "data-enrichment": return "Data"
        case "crm": return "CRM"
        case "ai-inference", "ai-models", "ai": return "AI"
        default:
            let words = category.replacingOccurrences(of: "-", with: " ")
            return words.prefix(1).uppercased() + words.dropFirst()
        }
    }
}

/// Models from an AI provider connected through Fly.io sit in the model list as "fly/<connection>/<model>", so a model
/// both OneProvider and, say, Anthropic offer appears twice and each runs through its own provider.
public enum FlyModels {
    public static func id(connection: String, model: String) -> String { "fly/\(connection)/\(model)" }

    /// The connection and the provider's own model id, for an id made by `id(connection:model:)`.
    public static func split(_ id: String) -> (connection: String, model: String)? {
        guard id.hasPrefix("fly/") else { return nil }
        let rest = id.dropFirst(4)
        guard let slash = rest.firstIndex(of: "/") else { return nil }
        let c = String(rest[..<slash]), m = String(rest[rest.index(after: slash)...])
        return c.isEmpty || m.isEmpty ? nil : (c, m)
    }
}
