import Foundation
import RocketCore

/// How Rocket's AI reaches one AI provider connected through Fly.io (its gateway address; the key stays with Fly).
struct FlyAIRoute: Equatable {
    var wire: String
    var baseURL: String
    var name: String
}

/// Connectors and AI providers through Fly.io: the catalog from Rocket's computer, and the connected providers' models.
extension AppModel {
    /// Reads the catalog (and then each connected AI provider's models). Safe to call often: `quietly` skips it when it
    /// ran in the last 20 seconds (coming back to the app, opening the model menu).
    func loadFly(quietly: Bool = false) async {
        guard !demo, BuildComputer.machineURLSet else { return }
        if quietly, let last = flyLoadedAt, Date().timeIntervalSince(last) < 20 { return }
        flyLoadedAt = Date()
        guard await buildComputer.ensureReady(self) else {
            flyProblem = "Rocket's computer isn't connected yet. Try again in a moment."
            return
        }
        do {
            let r = try await buildComputer.call("GET", "/connectors")
            let data = try JSONSerialization.data(withJSONObject: r)
            guard let c = FlyCatalog.parse(data) else { flyProblem = "Fly.io sent back a list Rocket can't read."; return }
            flyCatalog = c
            flyProblem = nil
        } catch {
            flyProblem = (error as? FriendlyError)?.message ?? "Rocket couldn't read Fly.io's connectors just now."
            return
        }
        await loadFlyModels()
    }

    /// The models of every AI provider the owner connected through Fly.io, added to the model menu.
    func loadFlyModels() async {
        guard let c = flyCatalog else { return }
        var models: [ProviderModel] = []
        var routes: [String: FlyAIRoute] = [:]
        var problems: [String: String] = [:]
        for p in c.yourAIProviders {
            do {
                let r = try await buildComputer.call("POST", "/connectors/models", ["id": p.id])
                guard let conn = r["connection"] as? [String: Any], let base = conn["baseURL"] as? String else { continue }
                routes[p.id] = FlyAIRoute(wire: conn["protocol"] as? String ?? "openai", baseURL: base, name: conn["name"] as? String ?? p.name)
                let listed = (r["models"]).flatMap { try? JSONSerialization.data(withJSONObject: $0) }.map(ModelCatalog.parse) ?? []
                let chat = listed.filter { Self.isChatModel($0.id) }
                if chat.isEmpty { problems[p.id] = Self.noModels(p) }
                models += chat.map { m in
                    var x = m
                    x.id = FlyModels.id(connection: p.id, model: m.id)
                    return x
                }
            } catch {
                problems[p.id] = (error as? FriendlyError)?.message ?? "\(p.name) didn't list its models."
            }
        }
        flyRoutes = routes
        flyModelProblems = problems
        buildComputer.flyModels = models
    }

    /// What to say when a provider lists no models for the key (Vilao lists only the models added to the key).
    static func noModels(_ p: FlyConnection) -> String {
        if p.logo == "vilao" || p.host == "api.vilao.ai" {
            return "No models on this key yet. On Vilao: API Keys › your key › Subscriptions › Subscribe More Models. They show up here by themselves."
        }
        return "\(p.name) lists no models for this key yet. Add models to the key on \(p.name)'s site; they show up here by themselves."
    }

    /// Provider lists mix in models that can't chat (pictures, speech, embeddings, moderation).
    static func isChatModel(_ id: String) -> Bool {
        let l = id.lowercased()
        return !["embed", "tts", "whisper", "dall-e", "image", "audio", "realtime", "moderation", "transcribe", "speech", "rerank", "sora", "veo", "imagen"]
            .contains { l.contains($0) }
    }

    /// The AI provider a model in the menu comes from ("Anthropic"), for one connected through Fly.io.
    func flyProviderName(_ modelId: String) -> String? {
        guard let f = FlyModels.split(modelId) else { return nil }
        return flyRoutes[f.connection]?.name ?? flyCatalog?.connected.first(where: { $0.id == f.connection })?.name
    }
}
