import fs from 'node:fs/promises'
import path from 'node:path'
import { randomBytes } from 'node:crypto'
import { git } from './git.js'
import { listFiles } from './previewAgent.js'
import { previewAllowOut } from './previews.js'

/** The build computer's side of previews: one preview computer per active project (rule 3). */
export class NeedsNetwork extends Error { constructor(readonly host: string) { super(`add ${host} to the build computer's network`) } }

export interface PreviewHost {
  ensure(slug: string): Promise<{ url: string; created: boolean }>
  /** The preview agent's host, which the phone adds to the build computer's allowOut (never a wildcard). */
  agentHost?(slug: string): string | null
  sync(slug: string, projectDir: string, changed?: string[]): Promise<void>
  run(slug: string, command: string): Promise<string>
  /** The same, plus the files the command created, changed or deleted in the project folder (to save them). */
  runCollect?(slug: string, command: string): Promise<{ text: string; files: { path: string; b64: string }[]; deletes: string[]; skipped: string[] }>
  /** Builds the app for publishing and returns the site's files. */
  exportSite?(slug: string, base: string): Promise<{ built: boolean; files: { path: string; b64: string }[] }>
  pause(slug: string): Promise<void>
  url(slug: string): string | null
  /** The running preview's address on this computer, for the AI to check its own work (a Sprite). */
  localUrl?(slug: string): string | null
}

interface Entry { sandboxId: string; domain: string; agentSecret: string; traffic?: string; claimed?: boolean }

/** Talks to the preview agent over HTTP. `agentBase` turns an entry into the agent's base URL. */
export abstract class AgentPreviewHost implements PreviewHost {
  protected entries = new Map<string, Entry>()
  abstract ensure(slug: string): Promise<{ url: string; created: boolean }>
  abstract pause(slug: string): Promise<void>
  abstract url(slug: string): string | null
  protected abstract agentBase(e: Entry): string
  protected async setInstalling(_e: Entry, _on: boolean): Promise<void> {}

  /** Keeps the preview computer from pausing while a long command runs. */
  protected async keepAwake(_e: Entry, _seconds: number): Promise<void> {}

  protected async agent(slug: string, p: string, body?: unknown, timeoutMs = 10 * 60_000): Promise<any> {
    const e = this.entries.get(slug)
    if (!e) throw new Error('no preview computer for this project yet')
    const headers: Record<string, string> = { 'content-type': 'application/json', 'x-rocket-secret': e.agentSecret }
    if (e.traffic) headers['e2b-traffic-access-token'] = e.traffic
    const r = await fetch(this.agentBase(e) + p, { method: body === undefined ? 'GET' : 'POST', headers, body: body === undefined ? undefined : JSON.stringify(body), signal: AbortSignal.timeout(timeoutMs) })
    const j = await r.json().catch(() => ({}))
    if (!r.ok) throw new Error((j as any).error ?? `preview computer answered ${r.status}`)
    return j
  }

  protected async claim(slug: string, tries = 30) {
    const e = this.entries.get(slug)!
    if (e.claimed) return
    let healthy = false
    for (let i = 0; i < tries; i++) {
      try {
        const h = await fetch(this.agentBase(e) + '/health', { headers: e.traffic ? { 'e2b-traffic-access-token': e.traffic } : {}, signal: AbortSignal.timeout(10_000) })
        if (h.ok) { healthy = true; break }
      } catch { /* starting, or not reachable yet */ }
      await new Promise((r) => setTimeout(r, 1000))
    }
    if (!healthy) throw new NeedsNetwork(new URL(this.agentBase(e)).host)
    const r = await fetch(this.agentBase(e) + '/claim', { method: 'POST', headers: { 'x-rocket-secret': e.agentSecret }, signal: AbortSignal.timeout(30_000) })
    if (!r.ok) throw new Error('the preview computer is locked to someone else')
    e.claimed = true
  }

  /** Sync the whole tracked tree (changed = undefined) or only the changed paths. */
  async sync(slug: string, projectDir: string, changed?: string[]) {
    const tracked = (await git(projectDir, ['ls-files'])).split('\n').filter(Boolean)
    const want = changed ? changed : tracked
    const files: { path: string; b64: string }[] = []
    const deletes: string[] = []
    let bytes = 0
    for (const rel of want) {
      if (rel.startsWith('.rocket/') || /(^|\/)\.env/.test(rel)) continue
      try {
        const buf = await fs.readFile(path.join(projectDir, rel))
        bytes += buf.length
        files.push({ path: rel, b64: buf.toString('base64') })
        if (bytes > 3_000_000) { await this.agent(slug, '/sync', { files: files.splice(0), deletes: [] }); bytes = 0 }
      } catch { deletes.push(rel) }
    }
    await this.agent(slug, '/sync', { files, deletes, full: !changed })
  }

  async exportSite(slug: string, base: string) {
    return this.agent(slug, '/export-site', { base })
  }

  /** Any command; the internet is open while it runs (installs, downloads), and closed again after. */
  async run(slug: string, command: string): Promise<string> {
    return (await this.runCollect(slug, command, false)).text
  }

  async runCollect(slug: string, command: string, collect = true) {
    const e = this.entries.get(slug)
    if (e) { await this.keepAwake(e, 25 * 60); await this.setInstalling(e, true) }
    try {
      const r = await this.agent(slug, '/run', { command, collect }, 22 * 60_000)
      const list = (v: unknown) => (Array.isArray(v) ? v : [])
      return { text: `exit ${r.code}\n${r.output}`, files: list(r.files), deletes: list(r.deletes).map(String), skipped: list(r.skipped).map(String) }
    } finally {
      if (e) await this.setInstalling(e, false)
    }
  }
}

/**
 * Preview computers on E2B, created by the build computer with the "sandboxes" project key,
 * which E2B's egress proxy adds to api.e2b.app requests (rule 1). Public URL, no keys inside.
 */
export class E2BPreviewHost extends AgentPreviewHost {
  constructor(private stateFile: string, private api = 'https://api.e2b.app') { super() }

  private async call(method: string, p: string, body?: unknown) {
    const r = await fetch(this.api + p, { method, headers: { 'content-type': 'application/json', 'x-api-key': 'injected-by-e2b-egress-proxy' }, body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(60_000) })
    const j: any = await r.json().catch(() => ({}))
    if (r.status === 401 || r.status === 403) throw new Error('Your E2B sandboxes key is missing on the build computer. Add it in Settings → Keys.')
    if (!r.ok) throw new Error(`E2B answered ${r.status}`)
    return j
  }

  private async load() {
    if (this.entries.size) return
    try { for (const [k, v] of Object.entries(JSON.parse(await fs.readFile(this.stateFile, 'utf8')))) this.entries.set(k, v as Entry) } catch { /* none yet */ }
  }
  private async store() { await fs.writeFile(this.stateFile, JSON.stringify(Object.fromEntries(this.entries)), { mode: 0o600 }) }

  async ensure(slug: string) {
    await this.load()
    const e = this.entries.get(slug)
    if (e) {
      try {
        const s = await this.call('POST', `/v2/sandboxes/${e.sandboxId}/connect`, { timeout: 900 })
        e.domain = s.domain ?? e.domain
      } catch { this.entries.delete(slug) }
    }
    if (this.entries.has(slug)) {
      await this.claim(slug, 5)
      await this.store()
      return { url: this.url(slug)!, created: false }
    }
    const s = await this.call('POST', '/sandboxes', {
      templateID: 'rocket-preview', timeout: 900, autoPause: true,
      metadata: { app: 'rocket', kind: 'preview', slug },
      network: { allowPublicTraffic: true, allowOut: previewAllowOut(false), denyOut: ['0.0.0.0/0'], dnsServers: ['8.8.8.8'] },
    })
    this.entries.set(slug, { sandboxId: s.sandboxID, domain: s.domain ?? 'e2b.app', agentSecret: randomBytes(32).toString('base64url') })
    await this.store()
    await this.claim(slug, 5)
    await this.store()
    return { url: this.url(slug)!, created: true }
  }

  protected agentBase(e: Entry) { return `https://8081-${e.sandboxId}.${e.domain}` }
  agentHost(slug: string) { const e = this.entries.get(slug); return e ? `8081-${e.sandboxId}.${e.domain}` : null }
  url(slug: string) { const e = this.entries.get(slug); return e ? `https://5173-${e.sandboxId}.${e.domain}` : null }

  /** While a command runs: the whole internet (no deny list); otherwise nothing out. */
  protected async setInstalling(e: Entry, on: boolean) {
    const put = (network: Record<string, unknown>) => this.call('PUT', `/sandboxes/${e.sandboxId}/network`, network)
    if (!on) { await put({ allowPublicTraffic: true, allowOut: previewAllowOut(false), denyOut: ['0.0.0.0/0'], dnsServers: ['8.8.8.8'] }).catch(() => undefined); return }
    // No deny list is E2B's default (all traffic); if that's refused, every web address on ports 80 and 443 (E2B's catch-all).
    await put({ allowPublicTraffic: true, allowOut: [], denyOut: [] })
      .catch(() => put({ allowPublicTraffic: true, allowOut: ['*'], denyOut: ['0.0.0.0/0'], dnsServers: ['8.8.8.8'] }))
      .catch(() => undefined)
  }

  protected async keepAwake(e: Entry, seconds: number) {
    await this.call('POST', `/sandboxes/${e.sandboxId}/timeout`, { timeout: seconds }).catch(() => undefined)
  }

  async pause(slug: string) {
    const e = this.entries.get(slug)
    if (e) await this.call('POST', `/sandboxes/${e.sandboxId}/pause`).catch(() => undefined)
  }
}

/** For tests and local runs: the preview agent on localhost. */
export class LocalPreviewHost extends AgentPreviewHost {
  constructor(private agentUrl: string, private previewUrl: string, private secret = randomBytes(32).toString('base64url')) { super() }
  async ensure(slug: string) {
    const created = !this.entries.has(slug)
    if (created) { this.entries.set(slug, { sandboxId: 'local', domain: 'localhost', agentSecret: this.secret }); await this.claim(slug) }
    return { url: this.previewUrl, created }
  }
  protected agentBase() { return this.agentUrl }
  url() { return this.previewUrl }
  async pause() {}
}

export { listFiles }
