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
    /// Reads the catalog (and then each connected AI provider's models). Safe to call often.
    func loadFly() async {
        guard !demo, BuildComputer.machineURLSet else { return }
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
                if chat.isEmpty { problems[p.id] = "\(p.name) listed no chat models." }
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
