import Foundation

/// Intelligence (version 2, PLAN step 7 and rule 9): a daily job in the private rocket-data repo
/// fetches the public pages the owner watches and saves what changed. It never gets an AI key;
/// the build computer writes the notes the next time the app opens.
public enum Intelligence {
    public static let workflowPath = ".github/workflows/rocket-intelligence.yml"
    public static let version = "rocket-intelligence v1"

    /// Runs on GitHub's computer with plain Node: robots.txt respected, public pages only, text only.
    /// It writes only to intelligence/pages, intelligence/changes.jsonl and intelligence/status.json.
    // FETCH-SCRIPT-START
    public static let fetchScript = ##"""
// Rocket watch: fetch each watched public page, save its text and what changed. No AI, no keys.
import fs from 'node:fs/promises'
const UA = 'rocket-watch/1 (a personal page-change checker)'
const DIR = 'intelligence'
const local = process.env.ROCKET_WATCH_ALLOW_LOCAL === '1'
const read = async (f, d) => { try { return JSON.parse(await fs.readFile(f, 'utf8')) } catch { return d } }
const watch = await read(`${DIR}/watch.json`, { links: [] })
const status = await read(`${DIR}/status.json`, {})
await fs.mkdir(`${DIR}/pages`, { recursive: true })

function privateHost(h) {
  h = h.toLowerCase().replace(/^\[|\]$/g, '')
  return h === 'localhost' || h.endsWith('.localhost') || h.endsWith('.local') || h.endsWith('.internal') ||
    /^(127|10|0)\./.test(h) || /^192\.168\./.test(h) || /^169\.254\./.test(h) || /^172\.(1[6-9]|2\d|3[01])\./.test(h) ||
    h === '::1' || /^f[cd]/.test(h) || /^fe80/.test(h) || !h.includes('.') && !h.includes(':')
}

function parseRobots(text) {
  const groups = []
  let cur = null, agentRun = false
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.replace(/#.*/, '').trim()
    const i = line.indexOf(':')
    if (!line || i < 0) continue
    const k = line.slice(0, i).trim().toLowerCase(), v = line.slice(i + 1).trim()
    if (k === 'user-agent') {
      if (!agentRun || !cur) { cur = { agents: [], rules: [] }; groups.push(cur) }
      cur.agents.push(v.toLowerCase()); agentRun = true; continue
    }
    agentRun = false
    if (cur && (k === 'allow' || k === 'disallow') && v) cur.rules.push({ allow: k === 'allow', path: v })
  }
  const mine = groups.filter((g) => g.agents.some((a) => a.startsWith('rocket')))
  return (mine.length ? mine : groups.filter((g) => g.agents.includes('*'))).flatMap((g) => g.rules)
}

function robotsAllow(rules, pathAndQuery) {
  let best = null
  for (const r of rules) {
    const re = new RegExp('^' + r.path.replace(/[.+?^{}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*').replace(/\\\$$|\$$/, '$'))
    if (!re.test(pathAndQuery)) continue
    if (!best || r.path.length > best.path.length || (r.path.length === best.path.length && r.allow)) best = r
  }
  return !best || best.allow
}

const robots = new Map()
async function allowed(u) {
  if (!robots.has(u.origin)) {
    let rules = []
    try {
      const r = await fetch(`${u.origin}/robots.txt`, { headers: { 'user-agent': UA }, signal: AbortSignal.timeout(15000) })
      if (r.ok) rules = parseRobots((await r.text()).slice(0, 500000))
      else if (r.status === 401 || r.status === 403) rules = [{ allow: false, path: '/' }]
    } catch {}
    robots.set(u.origin, rules)
  }
  return robotsAllow(robots.get(u.origin), u.pathname + u.search)
}

function textOf(html) {
  const ent = { nbsp: ' ', amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", '#39': "'" }
  return html
    .replace(/<(script|style|noscript|svg|template)[\s\S]*?<\/\1>/gi, ' ')
    .replace(/<!--[\s\S]*?-->/g, ' ')
    .replace(/<(br|\/p|\/div|\/li|\/h[1-6]|\/tr|\/section|\/article|\/header|\/footer)\b[^>]*>/gi, '\n')
    .replace(/<[^>]+>/g, ' ')
    .replace(/&(nbsp|amp|lt|gt|quot|apos|#39);/g, (_, e) => ent[e])
    .split('\n').map((l) => l.replace(/\s+/g, ' ').trim()).filter(Boolean).join('\n')
}

const lineSet = (t) => new Set(t.split('\n'))
let changes = []
for (const link of (watch.links ?? []).slice(0, 20)) {
  const at = new Date().toISOString()
  const id = String(link.id ?? '')
  if (!/^[a-z0-9-]{1,40}$/.test(id)) continue
  let u
  try { u = new URL(link.url) } catch { status[id] = { at, ok: false, error: 'not a web address' }; continue }
  if (!/^https?:$/.test(u.protocol) || (!local && privateHost(u.hostname))) { status[id] = { at, ok: false, error: 'only public web pages can be watched' }; continue }
  try {
    if (!(await allowed(u))) { status[id] = { at, ok: false, error: "the site's robots.txt asks not to be checked" }; continue }
    const r = await fetch(u, { headers: { 'user-agent': UA, accept: 'text/html,text/plain' }, redirect: 'follow', signal: AbortSignal.timeout(30000) })
    const type = r.headers.get('content-type') ?? ''
    if (!r.ok) { status[id] = { at, ok: false, error: `the site answered ${r.status}` }; continue }
    if (!/text\/(html|plain)|application\/xhtml/.test(type)) { status[id] = { at, ok: false, error: 'that address is not a web page' }; continue }
    const body = (await r.text()).slice(0, 2_000_000)
    const text = (/html/.test(type) ? textOf(body) : body).slice(0, 200_000)
    const file = `${DIR}/pages/${id}.txt`
    const old = await fs.readFile(file, 'utf8').catch(() => null)
    if (old !== null && old !== text) {
      const was = lineSet(old), now = lineSet(text)
      const added = [...now].filter((l) => !was.has(l)).slice(0, 200).map((l) => l.slice(0, 300))
      const removed = [...was].filter((l) => !now.has(l)).slice(0, 200).map((l) => l.slice(0, 300))
      if (added.length || removed.length) changes.push({ id, url: link.url, at, added, removed })
    }
    await fs.writeFile(file, text)
    status[id] = { at, ok: true, changed: old !== null && old !== text, first: old === null }
  } catch (e) {
    status[id] = { at, ok: false, error: `couldn't reach the page (${String(e?.name ?? 'error')})` }
  }
}
const logFile = `${DIR}/changes.jsonl`
const prev = (await fs.readFile(logFile, 'utf8').catch(() => '')).split('\n').filter(Boolean)
await fs.writeFile(logFile, [...prev, ...changes.map((c) => JSON.stringify(c))].slice(-500).join('\n') + '\n')
await fs.writeFile(`${DIR}/status.json`, JSON.stringify(status, null, 2) + '\n')
console.log(`checked ${(watch.links ?? []).length} page(s), ${changes.length} changed`)
"""##
    // FETCH-SCRIPT-END

    /// Once a day at an odd minute (GitHub may delay or drop runs at the top of the hour).
    public static func workflow() -> String {
        let body = fetchScript.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.isEmpty ? "" : "          " + $0 }.joined(separator: "\n")
        return """
        # \(version): checks the public pages you watch in Rocket, once a day. Made by Rocket. No AI key here.
        name: Rocket watch
        on:
          schedule:
            - cron: "41 6 * * *"
          workflow_dispatch:
        permissions:
          contents: write
        concurrency:
          group: rocket-intelligence
        jobs:
          watch:
            runs-on: ubuntu-latest
            timeout-minutes: 15
            steps:
              - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
              - name: Check watched pages
                run: |
                  [ -f intelligence/watch.json ] || exit 0
                  node --input-type=module <<'ROCKET_EOF'
        \(body)
                  ROCKET_EOF
                  git config user.name "rocket"
                  git config user.email "rocket@users.noreply.github.com"
                  git add intelligence/pages intelligence/changes.jsonl intelligence/status.json
                  git diff --cached --quiet && exit 0
                  git commit -qm "rocket watch: pages checked"
                  for i in 1 2 3; do git push -q && break; git pull -q --rebase; done
        """
    }

    public struct Link: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var url: String
        public var slug: String
        public init(id: String, url: String, slug: String) { self.id = id; self.url = url; self.slug = slug }
        public var host: String { URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? url }
    }

    public struct Status: Codable, Equatable, Sendable {
        public var at: String
        public var ok: Bool
        public var error: String?
        public var changed: Bool?
        public init(at: String, ok: Bool, error: String? = nil, changed: Bool? = nil) { self.at = at; self.ok = ok; self.error = error; self.changed = changed }
    }

    public struct Note: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var linkId: String
        public var url: String
        public var slug: String
        public var at: String
        public var text: String
        public var milestoneId: String?
        enum CodingKeys: String, CodingKey { case id, url, slug, at, text, linkId = "link_id", milestoneId = "milestone_id" }
        public init(id: String, linkId: String, url: String, slug: String, at: String, text: String, milestoneId: String? = nil) {
            self.id = id; self.linkId = linkId; self.url = url; self.slug = slug; self.at = at; self.text = text; self.milestoneId = milestoneId
        }
    }

    public struct Snapshot: Codable, Equatable, Sendable {
        public var links: [Link]
        public var status: [String: Status]
        public var notes: [Note]
        public init(links: [Link] = [], status: [String: Status] = [:], notes: [Note] = []) { self.links = links; self.status = status; self.notes = notes }
    }
}
