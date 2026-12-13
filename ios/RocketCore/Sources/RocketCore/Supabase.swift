import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Per-project app data settings (rules 17-20), in rocket-data/projects/<slug>/supabase.json.
public struct AppDataConfig: Codable, Equatable, Sendable {
    public var appId: String?
    public var schema: String?
    public var applied: [String] = []
    public var liveCreated: Bool = false
    public var liveApplied: [String] = []
    public var lastLiveBackupAt: Date? = nil
    public init(appId: String? = nil, schema: String? = nil, applied: [String] = [], liveCreated: Bool = false, liveApplied: [String] = [], lastLiveBackupAt: Date? = nil) {
        self.appId = appId; self.schema = schema; self.applied = applied
        self.liveCreated = liveCreated; self.liveApplied = liveApplied; self.lastLiveBackupAt = lastLiveBackupAt
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appId = try? c.decodeIfPresent(String.self, forKey: .appId)
        schema = try? c.decodeIfPresent(String.self, forKey: .schema)
        applied = (try? c.decode([String].self, forKey: .applied)) ?? []
        liveCreated = (try? c.decodeIfPresent(Bool.self, forKey: .liveCreated)) ?? false
        liveApplied = (try? c.decode([String].self, forKey: .liveApplied)) ?? []
        lastLiveBackupAt = try? c.decodeIfPresent(Date.self, forKey: .lastLiveBackupAt)
    }
    enum CodingKeys: String, CodingKey { case appId, schema, applied, liveCreated, liveApplied, lastLiveBackupAt }
}

public struct SupabaseProject: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var region: String?
    public var status: String?
    public var organizationId: String?

    public init(id: String, name: String, region: String? = nil, status: String? = nil, organizationId: String? = nil) {
        self.id = id; self.name = name; self.region = region; self.status = status; self.organizationId = organizationId
    }
}

public struct SupabaseOrg: Codable, Equatable, Sendable { public var id: String; public var name: String }

/// The Supabase Management API, used ONLY from the phone with the owner's access token (rule 17).
public struct SupabaseAPI: Sendable {
    public var token: String
    public var transport: HTTPTransport
    public var base = "https://api.supabase.com"
    public static let projectName = "rocket-apps"
    public static let region = "us-east-2"

    public init(token: String, transport: HTTPTransport = URLSessionTransport()) { self.token = token; self.transport = transport }

    func call(_ method: String, _ path: String, body: Any? = nil) async throws -> HTTPResponse {
        var req = URLRequest(url: URL(string: base + path)!)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let r = try await transport.send(req)
        if r.status == 401 { throw FriendlyError("Supabase says your access token isn't valid.", action: "Check the token in Settings", detail: r.text) }
        return r
    }

    static func decode<T: Decodable>(_ t: T.Type, _ r: HTTPResponse, _ what: String) throws -> T {
        guard r.ok, let v = try? JSONCoding.decoder.decode(T.self, from: r.body) else {
            throw FriendlyError("Supabase couldn't \(what).", detail: "HTTP \(r.status): \(r.text.prefix(300))")
        }
        return v
    }

    public func organizations() async throws -> [SupabaseOrg] { try Self.decode([SupabaseOrg].self, try await call("GET", "/v1/organizations"), "list your organizations") }
    public func projects() async throws -> [SupabaseProject] { try Self.decode([SupabaseProject].self, try await call("GET", "/v1/projects"), "list your projects") }

    public func findRocketApps() async throws -> SupabaseProject? { try await projects().first { $0.name == Self.projectName } }

    public func createRocketApps(organizationId: String, dbPassword: String) async throws -> SupabaseProject {
        let r = try await call("POST", "/v1/projects", body: ["name": Self.projectName, "organization_id": organizationId, "region": Self.region, "db_pass": dbPassword])
        return try Self.decode(SupabaseProject.self, r, "create rocket-apps")
    }

    /// "Wake rocket-apps": free projects pause after a week without use (rule 47).
    public func restore(ref: String) async throws {
        let r = try await call("POST", "/v1/projects/\(ref)/restore")
        guard r.ok else { throw FriendlyError("Supabase couldn't wake rocket-apps.", detail: r.text) }
    }

    @discardableResult
    public func query(ref: String, _ sql: String) async throws -> HTTPResponse {
        let r = try await call("POST", "/v1/projects/\(ref)/database/query", body: ["query": sql])
        guard r.ok else { throw FriendlyError("The database refused that change.", action: "See details", detail: r.text) }
        return r
    }

    public func exposeSchemas(ref: String, _ schemas: [String]) async throws {
        let r = try await call("PATCH", "/v1/projects/\(ref)/postgrest", body: ["db_schema": (["public", "graphql_public"] + schemas).joined(separator: ",")])
        guard r.ok else { throw FriendlyError("Supabase couldn't share the app's data.", detail: r.text) }
    }

    public func publishableKey(ref: String) async throws -> String? {
        struct K: Decodable { var name: String?; var apiKey: String?; var type: String? }
        let keys = try Self.decode([K].self, try await call("GET", "/v1/projects/\(ref)/api-keys?reveal=false"), "read the app keys")
        return (keys.first { $0.type == "publishable" } ?? keys.first { $0.name == "anon" })?.apiKey
    }
}

/// Keeping rocket-apps awake (rule 47): a check-in every 6 hours from a scheduled job in the
/// private rocket-data repo, plus the free-plan usage meter.
public enum KeepAlive {
    public static let workflowPath = ".github/workflows/rocket-apps-keepalive.yml"
    public static let statusPath = "keepalive/status.json"
    public static let version = "rocket-keepalive v1"

    /// A function the check-in calls: a few real queries, nothing private returned.
    public static let functionSQL = """
    create or replace function public.rocket_keepalive() returns json language sql stable security invoker set search_path = '' as $$
      select json_build_object('at', now(), 'schemas', (select count(*) from pg_catalog.pg_namespace), 'tables', (select count(*) from pg_catalog.pg_class where relkind = 'r'));
    $$;
    revoke all on function public.rocket_keepalive() from public;
    grant execute on function public.rocket_keepalive() to anon;
    """

    /// The scheduled job, at an odd minute. The publishable key is the one apps ship to browsers anyway.
    public static func workflow(ref: String, publishableKey: String) -> String {
        """
        # \(version): keeps the free rocket-apps Supabase project from pausing. Made by Rocket.
        name: rocket-apps check-in
        on:
          schedule:
            - cron: "17 */6 * * *"
          workflow_dispatch:
        permissions:
          contents: write
        concurrency:
          group: rocket-keepalive
        jobs:
          check-in:
            runs-on: ubuntu-latest
            timeout-minutes: 5
            steps:
              - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
              - name: Check in with rocket-apps
                env:
                  URL: https://\(ref).supabase.co
                  KEY: \(publishableKey)
                run: |
                  ok=false
                  for i in 1 2 3; do
                    if curl -fsS -m 30 -X POST "$URL/rest/v1/rpc/rocket_keepalive" -H "apikey: $KEY" -H "Content-Type: application/json" -d '{}' -o /tmp/r.json; then ok=true; break; fi
                    sleep 20
                  done
                  prev=$(jq -r '.failures_in_a_row // 0' keepalive/status.json 2>/dev/null || echo 0)
                  if [ "$ok" = true ]; then fails=0; else fails=$((prev + 1)); fi
                  mkdir -p keepalive
                  printf '{"at":"%s","ok":%s,"failures_in_a_row":%s}\\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$ok" "$fails" > keepalive/status.json
                  git config user.name "rocket"
                  git config user.email "rocket@users.noreply.github.com"
                  git add keepalive/status.json
                  git commit -qm "rocket-apps check-in" && git push -q || true
                  [ "$ok" = true ]
        """
    }

    public struct Status: Codable, Equatable, Sendable {
        public var at: Date
        public var ok: Bool
        public var failuresInARow: Int
        public init(at: Date, ok: Bool, failuresInARow: Int) { self.at = at; self.ok = ok; self.failuresInARow = failuresInARow }
        /// Two failed check-ins in a row: tell the owner.
        public var needsAttention: Bool { failuresInARow >= 2 }
    }

    /// Free plan limits: 500 MB database, 1 GB file storage.
    public static let databaseLimit: Int64 = 500 * 1_000_000
    public static let storageLimit: Int64 = 1_000 * 1_000_000
    public static let usageSQL = "select pg_database_size(current_database())::bigint as db, coalesce((select sum((metadata->>'size')::bigint) from storage.objects), 0)::bigint as files;"

    public enum Level: Equatable, Sendable { case fine, warn, block }
    /// Warn at 70% of the database limit; block new data-heavy features at 90%.
    public static func level(databaseBytes: Int64) -> Level {
        let f = Double(databaseBytes) / Double(databaseLimit)
        return f >= 0.9 ? .block : f >= 0.7 ? .warn : .fine
    }
}

public struct SupabaseUsage: Equatable, Sendable {
    public var databaseBytes: Int64
    public var fileBytes: Int64
    public init(databaseBytes: Int64, fileBytes: Int64) { self.databaseBytes = databaseBytes; self.fileBytes = fileBytes }
    public var level: KeepAlive.Level { KeepAlive.level(databaseBytes: databaseBytes) }
}

extension SupabaseAPI {
    public func project(ref: String) async throws -> SupabaseProject {
        try Self.decode(SupabaseProject.self, try await call("GET", "/v1/projects/\(ref)"), "read rocket-apps")
    }

    public func usage(ref: String) async throws -> SupabaseUsage {
        let r = try await query(ref: ref, KeepAlive.usageSQL)
        struct Row: Decodable { var db: Int64?; var files: Int64? }
        // The query API returns numbers or numeric strings depending on size.
        if let rows = try? JSONDecoder().decode([Row].self, from: r.body), let row = rows.first {
            return SupabaseUsage(databaseBytes: row.db ?? 0, fileBytes: row.files ?? 0)
        }
        let any = (try? JSONSerialization.jsonObject(with: r.body)) as? [[String: Any]]
        func n(_ v: Any?) -> Int64 { (v as? NSNumber)?.int64Value ?? Int64(v as? String ?? "") ?? 0 }
        return SupabaseUsage(databaseBytes: n(any?.first?["db"]), fileBytes: n(any?.first?["files"]))
    }
}

/// SQL Rocket runs itself (never the AI): the per-app schema, its login role, members and is_member() (rules 17, 47).
public enum AppDataSQL {
    public static func appId(for slug: String) -> String {
        String(slug.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "_" }).prefix(30).description
    }

    public static func schema(_ appId: String, live: Bool = false) -> String { "app_\(appId)_\(live ? "live" : "test")" }

    public static func setup(appId: String, live: Bool = false) -> String {
        let s = schema(appId, live: live)
        let fn = live ? "is_member_\(appId)_live" : "is_member_\(appId)"
        return """
        create schema if not exists private;
        create schema if not exists \(s);
        do $$ begin
          if not exists (select 1 from pg_roles where rolname = '\(s)_owner') then
            create role \(s)_owner nologin;
          end if;
        end $$;
        alter schema \(s) owner to \(s)_owner;
        create table if not exists \(s).members (user_id uuid primary key references auth.users on delete cascade, added_at timestamptz not null default now());
        alter table \(s).members enable row level security;
        create or replace function private.\(fn)() returns boolean language sql stable set search_path = '' as $$
          select exists (select 1 from \(s).members m where m.user_id = (select auth.uid()));
        $$;
        drop policy if exists "members see themselves" on \(s).members;
        create policy "members see themselves" on \(s).members for select to authenticated using (user_id = (select auth.uid()));
        grant usage on schema \(s) to authenticated, anon;
        grant usage on schema private to authenticated;
        grant execute on function private.\(fn)() to authenticated;
        create table if not exists \(s)._rocket_migrations (name text primary key, applied_at timestamptz not null default now());
        revoke all on \(s)._rocket_migrations from anon, authenticated;
        """
    }

    /// Run one migration and record it, in one transaction so a failure rolls back (rule 19).
    public static func apply(appId: String, name: String, sql: String, live: Bool = false) -> String {
        let s = schema(appId, live: live)
        let safeName = name.replacingOccurrences(of: "'", with: "''")
        return "begin;\nset local search_path = \(s);\n\(sql)\ninsert into \(s)._rocket_migrations(name) values ('\(safeName)');\ncommit;"
    }

    /// The member / non-member / anonymous check (rule 19): every table with data has RLS on.
    public static func rlsCheck(appId: String) -> String {
        let s = schema(appId)
        return "select c.relname as table_name, c.relrowsecurity as rls from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = '\(s)' and c.relkind = 'r' and c.relname <> '_rocket_migrations';"
    }

    /// The member / non-member / anonymous check reads rows as each role and must see only what it may.
    public static func roleProbe(appId: String, table: String, role: String) -> String {
        let s = schema(appId)
        return "begin; set local role \(role); select count(*) from \(s).\(table); rollback;"
    }

    public static func isDestructive(_ sql: String) -> Bool {
        let s = sql.replacingOccurrences(of: #"--[^\n]*"#, with: "", options: .regularExpression)
        let patterns = [#"\bdrop\s+(table|schema|column|view|function|policy|type|index|role)\b"#, #"\btruncate\b"#,
                        #"\balter\s+table\b[^;]*\bdrop\b"#, #"\bdelete\s+from\b(?![^;]*\bwhere\b)"#]
        return patterns.contains { s.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }

    /// Plain-English data layout for the Plan tab (step 6).
    public static func layout(_ files: [String]) -> [(table: String, columns: [String])] {
        var order: [String] = []
        var tables: [String: [String]] = [:]
        let create = try! NSRegularExpression(pattern: #"create\s+table\s+(?:if\s+not\s+exists\s+)?(?:[a-z0-9_]+\.)?"?([a-z0-9_]+)"?\s*\(([\s\S]*?)\);"#, options: [.caseInsensitive])
        for sql in files {
            let ns = sql as NSString
            for m in create.matches(in: sql, range: NSRange(location: 0, length: ns.length)) {
                let name = ns.substring(with: m.range(at: 1))
                let body = ns.substring(with: m.range(at: 2))
                let cols = body.components(separatedBy: ",").compactMap { part -> String? in
                    let w = part.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").first.map(String.init)?.replacingOccurrences(of: "\"", with: "")
                    guard let w, !w.isEmpty, !["primary", "foreign", "unique", "constraint", "check"].contains(w.lowercased()), !w.contains("(") , !w.contains(")") else { return nil }
                    return w
                }
                if tables[name] == nil { order.append(name) }
                tables[name] = cols
            }
        }
        return order.compactMap { t in tables[t].map { (t, $0) } }
    }
}
