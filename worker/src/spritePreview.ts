import http from 'node:http'
import net from 'node:net'
import fs from 'node:fs'
import fsp from 'node:fs/promises'
import path from 'node:path'
import { spawn, type ChildProcess } from 'node:child_process'
import { randomBytes } from 'node:crypto'
import { pipeline, type Duplex } from 'node:stream'
import type { PreviewHost } from './previewHost.js'
import { shell, commandEnv, exportSite } from './previewAgent.js'

/**
 * Live previews on Rocket's own computer (a Sprite). The project's dev server (`npm run dev`) runs right here on a
 * local port, or a plain site is served from its folder, and Rocket's public address passes the phone's preview
 * through to it: the phone opens /__preview/<slug>/<token>/ once, which sets a cookie and goes to /, and from then on
 * every request from that preview (no Rocket secret, with the cookie) reaches the project's server, live reload
 * included. Nothing else on this computer is reachable that way.
 */
interface Server { port: number; child?: ChildProcess; kind: 'dev' | 'static'; root: string; token: string; lastUsed: number; log: string }

const COOKIE = 'rocket_preview'
const SLUG = /^[a-z0-9][a-z0-9-]{0,62}$/
const IDLE_MS = 30 * 60_000
const TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.json': 'application/json', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.gif': 'image/gif', '.webp': 'image/webp',
  '.ico': 'image/x-icon', '.wasm': 'application/wasm', '.txt': 'text/plain; charset=utf-8', '.woff2': 'font/woff2', '.woff': 'font/woff', '.mp3': 'audio/mpeg', '.mp4': 'video/mp4', '.webmanifest': 'application/manifest+json',
}

export class SpritePreviewHost implements PreviewHost {
  private servers = new Map<string, Server>()
  private starting = new Map<string, Promise<Server>>()
  private nextPort: number

  constructor(private o: { projectDir: (slug: string) => string; logDir: string; publicUrl?: string; basePort?: number }) {
    this.nextPort = o.basePort ?? 5300
    setInterval(() => this.stopIdle(), 60_000).unref()
  }

  async ensure(slug: string) {
    if (!SLUG.test(slug)) throw new Error('bad project')
    const had = this.servers.get(slug)
    if (had && (await this.alive(had))) { had.lastUsed = Date.now(); return { url: this.url(slug)!, created: false } }
    let p = this.starting.get(slug)
    if (!p) {
      p = this.start(slug).finally(() => this.starting.delete(slug))
      this.starting.set(slug, p)
    }
    await p
    return { url: this.url(slug)!, created: true }
  }

  url(slug: string): string | null {
    const s = this.servers.get(slug)
    return s ? `${(this.o.publicUrl ?? '').replace(/\/+$/, '')}/__preview/${slug}/${s.token}/` : null
  }

  localUrl(slug: string): string | null {
    const s = this.servers.get(slug)
    return s && s.kind === 'dev' ? `http://127.0.0.1:${s.port}/` : null
  }

  async sync() { /* the project folder is the preview's folder: the dev server sees every change itself */ }

  async run(slug: string, command: string) {
    const r = await shell(command, this.o.projectDir(slug))
    return `exit ${r.code}\n${r.output}`
  }

  async runCollect(slug: string, command: string) {
    return { text: await this.run(slug, command), files: [], deletes: [], skipped: [] }
  }

  async exportSite(slug: string, base: string) {
    return exportSite(this.o.projectDir(slug), base)
  }

  async pause(slug: string) {
    const s = this.servers.get(slug)
    this.servers.delete(slug)
    if (s?.child?.pid) { try { process.kill(-s.child.pid, 'SIGTERM') } catch { /* gone */ } }
  }

  private stopIdle() {
    for (const [slug, s] of this.servers) if (Date.now() - s.lastUsed > IDLE_MS) void this.pause(slug)
  }

  private async alive(s: Server): Promise<boolean> {
    if (s.kind === 'static') return true
    if (!s.child || s.child.exitCode !== null) return false
    return portOpen(s.port)
  }

  private async freePort(): Promise<number> {
    for (let i = 0; i < 200; i++) {
      const port = this.nextPort++
      if (this.nextPort > 5999) this.nextPort = 5300
      if ([...this.servers.values()].some((s) => s.port === port)) continue
      if (!(await portOpen(port))) return port
    }
    throw new Error('no free port for the preview')
  }

  private async start(slug: string): Promise<Server> {
    await this.pause(slug)
    const dir = this.o.projectDir(slug)
    const token = randomBytes(18).toString('base64url')
    const pkg = await fsp.readFile(path.join(dir, 'package.json'), 'utf8').then(JSON.parse).catch(() => null)
    await fsp.mkdir(this.o.logDir, { recursive: true })
    const log = path.join(this.o.logDir, `${slug}.log`)
    if (pkg?.scripts?.dev) {
      if (!fs.existsSync(path.join(dir, 'node_modules'))) {
        const r = await shell('npm install --include=dev --no-audit --no-fund', dir, 10 * 60_000)
        if (r.code !== 0) throw friendly(`The preview couldn't install the app's packages:\n${r.output.slice(-600)}`)
      }
      const port = await this.freePort()
      const out = fs.openSync(log, 'w')
      // Vite and most dev servers take these; PORT covers the rest. Only this computer can reach it directly.
      const child = spawn('npm', ['run', 'dev', '--', '--port', String(port), '--strictPort', '--host', '127.0.0.1'], {
        cwd: dir, detached: true, stdio: ['ignore', out, out],
        env: { ...commandEnv(), PORT: String(port), HOST: '127.0.0.1', BROWSER: 'none', FORCE_COLOR: '0' },
      })
      child.unref()
      const s: Server = { port, child, kind: 'dev', root: dir, token, lastUsed: Date.now(), log }
      for (let i = 0; i < 120; i++) {
        if (child.exitCode !== null) break
        if (await portOpen(port)) { this.servers.set(slug, s); return s }
        await new Promise((r) => setTimeout(r, 500))
      }
      try { if (child.pid) process.kill(-child.pid, 'SIGTERM') } catch { /* gone */ }
      const tail = await fsp.readFile(log, 'utf8').catch(() => '')
      throw friendly(`The app's dev server didn't start:\n${tail.slice(-800)}`)
    }
    // A plain site: index.html in the project, or a built one in dist/ or build/.
    for (const sub of ['', 'dist', 'build', 'public']) {
      const root = path.join(dir, sub)
      if (fs.existsSync(path.join(root, 'index.html'))) {
        const s: Server = { port: 0, kind: 'static', root, token, lastUsed: Date.now(), log }
        this.servers.set(slug, s)
        return s
      }
    }
    throw friendly("This project has no web page to preview yet (no index.html and no dev script). Ask Rocket to make one.")
  }

  // ---- The phone's preview requests ----

  private fromCookie(req: http.IncomingMessage): { slug: string; s: Server } | undefined {
    const c = String(req.headers.cookie ?? '').split(/;\s*/).find((x) => x.startsWith(COOKIE + '='))
    if (!c) return undefined
    const [slug, token] = (decoded(c.slice(COOKIE.length + 1)) ?? '').split('.')
    const s = slug ? this.servers.get(slug) : undefined
    return s && token && safeEqual(token, s.token) ? { slug, s } : undefined
  }

  /** True when this request is the phone's preview, not a call to Rocket itself (those always carry Rocket's secret). */
  handles(req: http.IncomingMessage): boolean {
    if (req.headers['x-rocket-secret']) return false
    const p = (req.url ?? '/').split('?')[0]
    return p.startsWith('/__preview/') || !!this.fromCookie(req)
  }

  serve(req: http.IncomingMessage, res: http.ServerResponse) {
    const p = (req.url ?? '/').split('?')[0]
    const m = /^\/__preview\/([a-z0-9-]+)\/([A-Za-z0-9_-]+)\/?/.exec(p)
    if (m) {
      const s = this.servers.get(m[1])
      if (!s || !safeEqual(m[2], s.token)) { res.writeHead(404, { 'content-type': 'text/plain' }); res.end('This preview has ended. Open the Preview tab in Rocket again.'); return }
      res.writeHead(302, { location: '/', 'set-cookie': `${COOKIE}=${encodeURIComponent(`${m[1]}.${s.token}`)}; Path=/; Secure; HttpOnly; SameSite=Lax`, 'cache-control': 'no-store' })
      res.end()
      return
    }
    const hit = this.fromCookie(req)
    if (!hit) { res.writeHead(401); res.end(); return }
    hit.s.lastUsed = Date.now()
    if (hit.s.kind === 'static') { serveStatic(hit.s.root, p, res).catch(() => res.destroy()); return }
    const up = http.request({ host: '127.0.0.1', port: hit.s.port, method: req.method, path: req.url, headers: { ...req.headers, host: `127.0.0.1:${hit.s.port}` } }, (r) => {
      res.writeHead(r.statusCode ?? 502, r.headers)
      pipeline(r, res, () => { /* either side left: the answer just ends */ })
    })
    up.on('error', () => { if (!res.headersSent) { res.writeHead(502, { 'content-type': 'text/plain' }); res.end('The preview server stopped. Open the Preview tab in Rocket again.') } else res.end() })
    req.pipe(up)
  }

  /** Live reload and the app's own WebSockets, passed straight through. */
  upgrade(req: http.IncomingMessage, socket: Duplex, head: Buffer): boolean {
    if (!this.handles(req)) return false
    const hit = this.fromCookie(req)
    if (!hit || hit.s.kind !== 'dev') { socket.write('HTTP/1.1 401 Unauthorized\r\n\r\n'); socket.destroy(); return true }
    hit.s.lastUsed = Date.now()
    const up = net.connect(hit.s.port, '127.0.0.1', () => {
      const headers = { ...req.headers, host: `127.0.0.1:${hit.s.port}` }
      const lines = [`${req.method} ${req.url} HTTP/1.1`, ...Object.entries(headers).flatMap(([k, v]) => (Array.isArray(v) ? v : [v]).filter((x) => x !== undefined).map((x) => `${k}: ${x}`))]
      up.write(lines.join('\r\n') + '\r\n\r\n')
      if (head.length) up.write(head)
      up.pipe(socket)
      socket.pipe(up)
    })
    const close = () => { up.destroy(); socket.destroy() }
    up.on('error', close); socket.on('error', close)
    return true
  }
}

/** Text from a request with its %-codes decoded, or undefined when they are malformed (decodeURIComponent throws). */
function decoded(text: string): string | undefined {
  try { return decodeURIComponent(text) } catch { return undefined }
}

async function serveStatic(root: string, urlPath: string, res: http.ServerResponse) {
  const asked = decoded(urlPath)
  if (asked === undefined) { res.writeHead(400); res.end(); return }
  let rel = asked.replace(/^\/+/, '')
  if (!rel || rel.endsWith('/')) rel += 'index.html'
  let full = path.resolve(root, rel)
  if (!full.startsWith(path.resolve(root) + path.sep) || rel.split('/').some((x) => x === '.git' || x.startsWith('.env'))) { res.writeHead(404); res.end(); return }
  let st = await fsp.stat(full).catch(() => null)
  if (st?.isDirectory()) { full = path.join(full, 'index.html'); st = await fsp.stat(full).catch(() => null) }
  // An address of the app's own (hash or history routing): its main page.
  if (!st && !path.extname(full)) { full = path.join(root, 'index.html'); st = await fsp.stat(full).catch(() => null) }
  if (!st) { res.writeHead(404, { 'content-type': 'text/plain' }); res.end('Not found'); return }
  res.writeHead(200, { 'content-type': TYPES[path.extname(full).toLowerCase()] ?? 'application/octet-stream', 'cache-control': 'no-cache' })
  pipeline(fs.createReadStream(full), res, () => { /* a failed read or a phone that left: the answer just ends */ })
}

function portOpen(port: number): Promise<boolean> {
  return new Promise((resolve) => {
    const s = net.connect(port, '127.0.0.1')
    s.once('connect', () => { s.destroy(); resolve(true) })
    s.once('error', () => resolve(false))
    s.setTimeout(1000, () => { s.destroy(); resolve(false) })
  })
}

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false
  let d = 0
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i)
  return d === 0
}

function friendly(message: string) { return Object.assign(new Error(message), { friendly: message.split('\n')[0], httpStatus: 422 }) }
