import Foundation

/// Rocket builds its own E2B templates from the phone with the owner's key, so there is
/// nothing to set up on GitHub: no workflow, no repository secret. The recipe matches
/// worker/scripts/templates.ts, but the code comes from a pinned commit of the public repo
/// instead of an upload (rule 2: pinned).
public enum E2BTemplates {
    public static let repo = "https://github.com/2c2bhdhw9z-cell/Rocket"
    public static let workerName = "rocket-worker"
    public static let previewName = "rocket-preview"

    /// A commit is 40 hex characters; anything else (e.g. a branch name in a local build) is used as a branch.
    static func checkout(_ ref: String) -> String {
        let r = ref.trimmingCharacters(in: .whitespacesAndNewlines)
        let safe = r.range(of: #"^[A-Za-z0-9._/-]{1,100}$"#, options: .regularExpression) != nil ? r : "main"
        return "mkdir -p /opt/rocket && git init -q /opt/rocket/src && cd /opt/rocket/src && git remote add origin \(repo) && git fetch -q --depth 1 origin \(safe) && git checkout -q FETCH_HEAD"
    }

    static func run(_ cmd: String, root: Bool = true) -> [String: Any] {
        ["type": "RUN", "args": root ? [cmd, "root"] : [cmd], "force": false]
    }
    static func env(_ k: String, _ v: String) -> [String: Any] { ["type": "ENV", "args": [k, v], "force": false] }
    static func workdir(_ d: String) -> [String: Any] { ["type": "WORKDIR", "args": [d], "force": false] }
    static func ready(port: Int) -> String { "[ -n \"$(ss -Htuln sport = :\(port))\" ]" }

    static let apt = "apt-get update && DEBIAN_FRONTEND=noninteractive DEBCONF_NOWARNINGS=yes apt-get install -y "

    /// The build computer: Node 24, git and zip tools, the worker built from this commit, the built-in skills.
    public static func worker(ref: String) -> [String: Any] {
        [
            "fromImage": "node:24",
            "startCmd": "node /opt/rocket/worker/dist/main.js",
            "readyCmd": ready(port: 8080),
            "force": false,
            "steps": [
                run(apt + "git ca-certificates zip unzip poppler-utils"),
                run(checkout(ref)),
                run("rm -rf /opt/rocket/worker /opt/rocket/skills && cp -r /opt/rocket/src/worker /opt/rocket/worker && cp -r /opt/rocket/src/skills /opt/rocket/skills"),
                run("cd /opt/rocket/worker && npm ci --ignore-scripts && npm run build && npm prune --omit=dev && (chown -R user:user /opt/rocket || chmod -R a+rwX /opt/rocket)"),
                env("NODE_EXTRA_CA_CERTS", "/etc/ssl/certs/ca-certificates.crt"),
                env("PORT", "8080"),
                env("NODE_ENV", "production"),
                workdir("/opt/rocket/worker"),
            ],
        ]
    }

    /// Preview computers (each project's own computer): Node 24 with the starter app and the preview agent beside Vite,
    /// plus the tools to build and test any project: Rust (cargo, clippy, rustfmt), Python 3, gcc, cmake and sudo,
    /// so the AI can install whatever else it needs.
    public static func preview(ref: String) -> [String: Any] {
        [
            "fromImage": "node:24",
            "startCmd": "(node /opt/rocket/worker/dist/previewAgent.js &) && npm run dev",
            "readyCmd": ready(port: 5173),
            "force": false,
            "steps": [
                run(apt + "git ca-certificates postgresql-client sudo build-essential cmake pkg-config libssl-dev python3 python3-pip python3-venv"),
                run("echo 'user ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/rocket-user && chmod 0440 /etc/sudoers.d/rocket-user"),
                env("RUSTUP_HOME", "/usr/local/rustup"),
                env("CARGO_HOME", "/usr/local/cargo"),
                run("curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path -c rustfmt -c clippy && chmod -R a+rwX /usr/local/rustup /usr/local/cargo"),
                env("PATH", "/usr/local/cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"),
                // A project's own vite.config can leave E2B's address out of allowedHosts; Vite adds this one anyway.
                env("__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS", ".e2b.app"),
                run(checkout(ref)),
                run("rm -rf /opt/rocket/worker && cp -r /opt/rocket/src/worker /opt/rocket/worker && cd /opt/rocket/worker && npm ci --ignore-scripts && npm run build && npm prune --omit=dev"),
                run("mkdir -p /home/user && rm -rf /home/user/app && cp -r /opt/rocket/src/templates/preview-starter /home/user/app && cd /home/user/app && npm ci --ignore-scripts && (npx -y playwright@1 install --with-deps chromium || true) && (chown -R user:user /home/user/app /opt/rocket || chmod -R a+rwX /home/user/app /opt/rocket)"),
                workdir("/home/user/app"),
            ],
        ]
    }

    public static let inspectorName = "rocket-inspector"

    /// The sealed inspector for Canvas files: no keys, no internet at runtime.
    public static func inspector() -> [String: Any] {
        ["fromImage": "ubuntu:24.04", "force": false,
         "steps": [run(apt + "unzip python3 poppler-utils ffmpeg aapt")]]
    }
}

public struct E2BBuildStatus: Sendable, Equatable {
    public var status: String
    public var lines: [String]
    public var reason: String?
}

extension E2BAPI {
    /// True when this team already has a template with this name whose last build is ready.
    public func templateExists(name: String) async throws -> Bool {
        let r = try await call("GET", "/templates")
        guard r.ok, let list = (try? JSONSerialization.jsonObject(with: r.body)) as? [[String: Any]] else { return false }
        return list.contains { t in
            let names = ((t["names"] as? [String]) ?? []) + ((t["aliases"] as? [String]) ?? [])
            let ok = names.contains { $0 == name || $0.hasSuffix("/\(name)") || $0.hasPrefix("\(name):") }
            let status = (t["buildStatus"] as? String) ?? "ready"
            return ok && status != "error" && status != "building" && status != "waiting"
        }
    }

    /// Asks E2B to build a template from a recipe and returns its ids (POST /v3/templates, then the v2 build).
    public func startTemplateBuild(name: String, cpuCount: Int, memoryMB: Int, template: [String: Any]) async throws -> (templateID: String, buildID: String) {
        let r = try await call("POST", "/v3/templates", body: ["name": name, "cpuCount": cpuCount, "memoryMB": memoryMB])
        guard r.ok, let o = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any],
              let tid = o["templateID"] as? String, let bid = o["buildID"] as? String else {
            throw FriendlyError("E2B wouldn't start building \(name): \(Self.e2bMessage(r)).", action: "Try again", detail: "HTTP \(r.status): \(r.text.prefix(400))")
        }
        let b = try await call("POST", "/v2/templates/\(tid)/builds/\(bid)", body: template)
        guard b.ok else {
            throw FriendlyError("E2B refused the \(name) recipe: \(Self.e2bMessage(b)).", action: "Try again", detail: "HTTP \(b.status): \(b.text.prefix(400))")
        }
        return (tid, bid)
    }

    public func templateBuildStatus(templateID: String, buildID: String, logsOffset: Int) async throws -> E2BBuildStatus {
        let r = try await call("GET", "/templates/\(templateID)/builds/\(buildID)/status?logsOffset=\(logsOffset)")
        guard r.ok, let o = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any] else {
            throw FriendlyError("E2B didn't say how the build is going: \(Self.e2bMessage(r)).", detail: "HTTP \(r.status)")
        }
        var lines = ((o["logEntries"] as? [[String: Any]]) ?? []).compactMap { $0["message"] as? String }
        if lines.isEmpty { lines = (o["logs"] as? [String]) ?? [] }
        let reason = (o["reason"] as? [String: Any]).flatMap { $0["message"] as? String }
        return E2BBuildStatus(status: o["status"] as? String ?? "building", lines: lines, reason: reason)
    }

    /// Builds the template and waits for it, reporting each new log line. Throws E2B's own reason on failure.
    public func buildTemplate(name: String, cpuCount: Int, memoryMB: Int, template: [String: Any],
                              poll: Duration = .seconds(3), timeout: Duration = .seconds(1500),
                              onLine: @Sendable (String) async -> Void) async throws {
        let ids = try await startTemplateBuild(name: name, cpuCount: cpuCount, memoryMB: memoryMB, template: template)
        var offset = 0
        var last: [String] = []
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        var misses = 0
        while clock.now < deadline {
            // The build keeps going on E2B while the phone's connection blips (a network change, the phone asleep):
            // a few missed status checks in a row are waited out, not reported as a failed build.
            let s: E2BBuildStatus
            do {
                s = try await templateBuildStatus(templateID: ids.templateID, buildID: ids.buildID, logsOffset: offset)
                misses = 0
            } catch {
                misses += 1
                if misses > 8 { throw error }
                try await Task.sleep(for: poll * misses)
                continue
            }
            offset += s.lines.count
            for l in s.lines where !l.trimmingCharacters(in: .whitespaces).isEmpty {
                last = Array((last + [l]).suffix(6))
                await onLine(l)
            }
            switch s.status {
            case "ready": return
            case "error":
                let tail = last.suffix(3).joined(separator: "\n")
                throw FriendlyError("E2B couldn't build \(name): \(s.reason ?? "the build failed").", action: "Try again",
                                    detail: tail.isEmpty ? (s.reason ?? "") : tail)
            default: try await Task.sleep(for: poll)
            }
        }
        throw FriendlyError("Building \(name) on E2B is taking too long. Try again in a few minutes.", action: "Try again")
    }

    static func e2bMessage(_ r: HTTPResponse) -> String {
        if let o = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any], let m = o["message"] as? String, !m.isEmpty { return m }
        let t = r.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "HTTP \(r.status)" : String(t.prefix(200))
    }
}
