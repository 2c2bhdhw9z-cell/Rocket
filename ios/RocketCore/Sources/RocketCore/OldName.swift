import Foundation

/// Before it was called Rocket, the app had an older name: "rocket" spelled backwards. That version
/// saved locked keys, computers and templates in E2B under the old name. A fresh Rocket install
/// removes them once, so they never count against E2B's limits (10 locked keys on Hobby), keep an
/// old computer around, or get mixed up with Rocket's own.
public enum OldName {
    public static let name = String("rocket".reversed())
    public static var secretPrefix: String { name + "_" }
    public static var templates: [String] { ["worker", "preview", "inspector"].map { "\(name)-\($0)" } }
}

extension E2BAPI {
    /// Removes the old version's locked keys, computers and templates from this E2B project.
    /// Best effort: true when nothing is left, false when something should be tried again later.
    public func removeOldNameLeftovers() async -> Bool {
        var clean = true
        if let names = try? await secretNames() {
            for n in names where n.hasPrefix(OldName.secretPrefix) {
                do { try await deleteSecret(n) } catch { clean = false }
            }
        } else {
            clean = false
        }
        for s in (try? await list()) ?? [] where s.metadata?["app"] == OldName.name {
            do { try await kill(s.sandboxID) } catch { clean = false }
        }
        for t in OldName.templates {
            let gone = (try? await deleteTemplates(named: t)) ?? false
            if !gone { clean = false }
        }
        return clean
    }

    /// DELETE /templates/{templateID} for every template with this name. True when none is left.
    public func deleteTemplates(named name: String) async throws -> Bool {
        let r = try await call("GET", "/templates")
        guard r.ok, let list = (try? JSONSerialization.jsonObject(with: r.body)) as? [[String: Any]] else { return false }
        var ok = true
        for t in list {
            let names = ((t["names"] as? [String]) ?? []) + ((t["aliases"] as? [String]) ?? [])
            guard names.contains(where: { $0 == name || $0.hasSuffix("/\(name)") || $0.hasPrefix("\(name):") }),
                  let id = t["templateID"] as? String, !id.isEmpty else { continue }
            let safe = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id
            let d = try await call("DELETE", "/templates/\(safe)")
            if !(d.ok || d.status == 404) { ok = false }
        }
        return ok
    }
}
