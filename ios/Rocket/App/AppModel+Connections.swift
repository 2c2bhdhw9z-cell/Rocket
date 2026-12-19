import Foundation
import RocketCore

/// More AI connections (OpenRouter, Anthropic, Custom) as a backup, the planning and picture models,
/// the E2B credit estimate and the daily OneProvider check.
extension AppModel {
    // MARK: Connections

    /// Checks the key by listing models straight from the phone, then locks it away (Keychain + E2B Secret).
    func addConnection(_ c: AIConnection, key: String) async throws {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard c.isValid else { throw FriendlyError("Use a secure https address for the service (no local or numeric addresses).") }
        guard !k.isEmpty else { throw FriendlyError("Paste the key first.") }
        let models: [String]
        if demo { models = ["anthropic/claude-sonnet-5", "openai/gpt-5.5"] } else {
            let (data, resp) = try await URLSession.shared.data(for: c.testRequest(key: k))
            switch AIConnection.readTest(status: (resp as? HTTPURLResponse)?.statusCode ?? 0, body: data) {
            case .ok(let ids): models = ids
            case .refused: throw FriendlyError("\(c.name) didn't accept that key. Check it and try again.")
            case .failed(let why): throw FriendlyError("\(c.name) didn't list its models, so Rocket didn't save the key.", detail: why)
            }
            if let first = models.first {
                let listed = ProviderModel(id: first)
                let probe = await ModelProbe.run(connection: c, key: k, model: listed, transport: URLSessionTransport())
                await updateSettings("rocket: model test") { $0.markPlanOnly(first, toolsWork: probe.tools) }
            }
            guard let e2bKey = Keychain.get(.e2bKeysProjectKey) else { throw FriendlyError("Add your E2B key in Settings first.") }
            let e2b = E2BAPI(apiKey: e2bKey)
            let names = try await e2b.secretNames()
            if !names.contains(c.secretName), names.count >= 10 {
                throw FriendlyError("E2B holds 10 keys per project and all 10 are used. Remove a service that has a key first.")
            }
            try await e2b.putSecret(c.secretName, value: k)
            Keychain.set(k, account: "ai.\(c.id)")
        }
        connectionModels[c.id] = models.sorted()
        await updateSettings("rocket: add \(c.name) connection") { s in
            s.connections.removeAll { $0.id == c.id }
            s.connections.append(c)
        }
        buildComputer.aiConnections = settings.connections
        try? await buildComputer.applyNetwork()
    }

    func removeConnection(_ c: AIConnection) async {
        if !demo, let e2bKey = Keychain.get(.e2bKeysProjectKey) {
            do { try await E2BAPI(apiKey: e2bKey).deleteSecret(c.secretName) } catch { show(error); return }
        }
        Keychain.set(nil, account: "ai.\(c.id)")
        connectionModels[c.id] = nil
        await updateSettings("rocket: remove \(c.name) connection") { s in
            s.connections.removeAll { $0.id == c.id }
            if s.backupConnection == c.id { s.backupConnection = nil; s.backupModel = nil }
        }
        buildComputer.aiConnections = settings.connections
        try? await buildComputer.applyNetwork()
    }

    /// The planner, backup and picture fields every AI job carries (the worker falls back when absent).
    func addModelChoices(_ slug: String?, to body: inout [String: Any]) {
        if let id = settings.planningModel, var p = modelPayload(id) {
            p["connection"] = connection(for: id)
            body["planner"] = p
        }
        if let cid = settings.backupConnection, let c = settings.connections.first(where: { $0.id == cid }), let mid = settings.backupModel {
            body["backup"] = ["connection": c.workerJSON, "model": ["id": mid, "name": ModelName.pretty(mid)]]
        }
        if let pic = pictureChoice { body["pictureModel"] = pic }
    }

    var pictureChoice: [String: Any]? {
        guard let id = settings.pictureModel else { return nil }
        var m: [String: Any] = ["id": id]
        if let p = buildComputer.models.first(where: { $0.id == id })?.price { m["price"] = ["input": p.input, "output": p.output] }
        return m
    }

    /// Picture models in the catalog (those that make pictures).
    var pictureModels: [String] {
        buildComputer.models.filter { $0.supportsImages == true || $0.id.lowercased().contains("image") }.map(\.id)
    }

    var pictureCostLine: String {
        let id = settings.pictureModel ?? "gpt-image-2"
        let p = buildComputer.models.first(where: { $0.id == id })?.price
        return PictureCost.line(input: p?.input, output: p?.output)
    }

    // MARK: E2B credit and the daily check

    /// Notes what's running in both E2B projects and prices it (an estimate: E2B has no balance API).
    func refreshE2BCredit() async {
        // Rocket's computer on Fly.io isn't on E2B: nothing to count (and no E2B warning).
        guard !demo, !BuildComputer.machineURLSet else { return }
        var running: [E2BCreditLedger.Running] = []
        for item in [Keychain.Item.e2bKeysProjectKey, .e2bSandboxesProjectKey] {
            if let k = Keychain.get(item), let r = try? await E2BAPI(apiKey: k).runningForCredit() { running += r }
        }
        var l = e2bCredit
        l.record(running, now: Date())
        e2bCredit = l
    }

    func setStartingCredit(_ usd: Double) {
        guard usd > 0 else { return }
        var l = e2bCredit
        l.startingCredit = usd
        l.usedUsd = 0
        e2bCredit = l
    }

    /// Once a day: did the OneProvider balance drop by what Rocket recorded?
    func dailySpendCheck() async {
        guard !demo, let b = keyBalance?.balanceUsd else { return }
        let last = UserDefaults.standard.data(forKey: "spendCheck2").flatMap { try? JSONCoding.decoder.decode(SpendCheck.self, from: $0) }
        let now = Date()
        if let last, !last.isDue(now: now) { return }
        if let last { spendGap = last.gap(balanceNow: b, recordedNow: spentThisMonth) }
        let snap = SpendCheck(at: now, balance: b, recorded: spentThisMonth)
        UserDefaults.standard.set(try? JSONCoding.encoder.encode(snap), forKey: "spendCheck2")
    }
}
