import http from 'node:http'
import fs from 'node:fs'
import fsp from 'node:fs/promises'
import { pipeline } from 'node:stream'
import { WebSocketServer, type WebSocket } from 'ws'
import { secretMatches } from './auth.js'
import { scrub } from './security/scrub.js'

export const VERSION = '0.1.0'

export interface Handlers {
  route(method: string, path: string, body: any): Promise<{ status: number; body: unknown }>
  /** GET of a file kept on this computer (a file sent in a chat, a Canvas file): its place on disk and its name. */
  file?(path: string): Promise<{ path: string; name: string } | undefined>
}

/**
 * The build computer's service: authenticated HTTP plus a WebSocket for live progress.
 * The sandbox itself refuses outside traffic without E2B's traffic token (allowPublicTraffic: false);
 * this secret is a second lock, compared in constant time.
 */
export interface SecretStore {
  get(): string | null
  /** First claim wins. Only the phone can reach the sandbox (E2B traffic token), so it is the first caller. */
  claim(s: string): void
}

export function fixedSecret(s: string): SecretStore {
  return { get: () => s, claim: () => { throw new Error('already set') } }
}

/**
 * `verifyOwner`: on a computer anyone can reach (a Sprite with a public URL), pairing needs proof that it's the
 * owner: the phone's GitHub sign-in, checked with GitHub. A proven owner may pair again (a new install), which
 * replaces the old secret.
 */
export interface ServerOptions {
  verifyOwner?: (githubToken: string) => Promise<boolean>
  /** The phone's live preview on this computer (see spritePreview.ts): its requests carry a preview cookie, never the secret. */
  preview?: {
    handles(req: http.IncomingMessage): boolean
    serve(req: http.IncomingMessage, res: http.ServerResponse): void
    upgrade(req: http.IncomingMessage, socket: import('node:stream').Duplex, head: Buffer): boolean
  }
}

export function createServer(secrets: string | SecretStore, handlers: Handlers, opts: ServerOptions = {}) {
  const store = typeof secrets === 'string' ? fixedSecret(secrets) : secrets
  const sockets = new Set<WebSocket>()
  const handle = async (req: http.IncomingMessage, res: http.ServerResponse) => {
    const send = (status: number, body: unknown) => { res.writeHead(status, { 'content-type': 'application/json' }); res.end(JSON.stringify(body)) }
    const url = URL.parse(req.url ?? '/', 'http://localhost')
    if (!url) return send(400, { error: 'bad address' })
    if (opts.preview?.handles(req)) return opts.preview.serve(req, res)
    if (url.pathname === '/health') return send(200, { ok: true, version: VERSION, claimed: store.get() !== null })
    if (url.pathname === '/claim' && req.method === 'POST') {
      const offered = req.headers['x-rocket-secret']
      if (opts.verifyOwner) {
        const gh = req.headers['x-github-token']
        if (typeof gh !== 'string' || !(await opts.verifyOwner(gh).catch(() => false))) return send(401, { error: 'Sign in to GitHub as this computer\'s owner first.' })
        if (typeof offered !== 'string' || offered.length < 32) return send(400, { error: 'secret too short' })
        store.claim(offered)
        return send(200, { claimed: true })
      }
      const current = store.get()
      if (current !== null) return secretMatches(offered, current) ? send(200, { claimed: true }) : send(409, { error: 'already claimed' })
      if (typeof offered !== 'string' || offered.length < 32) return send(400, { error: 'secret too short' })
      store.claim(offered)
      return send(200, { claimed: true })
    }
    const secret = store.get()
    if (secret === null || !secretMatches(req.headers['x-rocket-secret'], secret)) {
      res.writeHead(401, { 'content-type': 'application/json' })
      res.end(JSON.stringify({ error: 'not allowed' }))
      return
    }
    if (req.method === 'GET' && handlers.file) {
      const f = await handlers.file(url.pathname).catch(() => undefined)
      if (f) {
        try {
          const st = await fsp.stat(f.path)
          res.writeHead(200, { 'content-type': 'application/octet-stream', 'content-length': String(st.size),
            'content-disposition': `attachment; filename*=UTF-8''${encodeURIComponent(f.name)}` })
          pipeline(fs.createReadStream(f.path), res, () => { /* a failed read or a phone that left: the answer just ends */ })
        } catch { send(404, { error: 'That file is gone.' }) }
        return
      }
    }
    // Bytes first, text once: a letter split across two network chunks (emoji, Chinese, accents) stays whole.
    const parts: Buffer[] = []
    let size = 0
    for await (const chunk of req) { parts.push(chunk); size += chunk.length; if (size > 64_000_000) { res.writeHead(413); res.end(); return } }
    const raw = Buffer.concat(parts).toString('utf8')
    let body: any = undefined
    try { body = raw ? JSON.parse(raw) : undefined } catch { res.writeHead(400); res.end(JSON.stringify({ error: 'bad json' })); return }
    try {
      const r = await handlers.route(req.method ?? 'GET', url.pathname, body)
      res.writeHead(r.status, { 'content-type': 'application/json' })
      res.end(JSON.stringify(r.body))
    } catch (e) {
      // Keep the real reason (secrets removed) so the phone can show it under Details.
      const detail = scrub(String((e as any)?.stderr || (e as Error)?.message || e)).trim().slice(0, 800)
      console.error(`${req.method} ${url.pathname} failed: ${detail}`)
      const status = typeof (e as any)?.httpStatus === 'number' ? (e as any).httpStatus : 500
      res.writeHead(status, { 'content-type': 'application/json' })
      res.end(JSON.stringify({ error: (e as any)?.friendly ?? 'Something went wrong. Try again.', detail }))
    }
  }
  // One bad request only ever fails itself: an error nobody catches would stop this computer and every running job.
  const server = http.createServer((req, res) => {
    handle(req, res).catch((e) => {
      console.error(`${req.method} request failed: ${scrub(String((e as Error)?.message ?? e)).slice(0, 300)}`)
      if (res.headersSent || res.destroyed) { res.destroy(); return }
      res.writeHead(500, { 'content-type': 'application/json' })
      res.end(JSON.stringify({ error: 'Something went wrong. Try again.' }))
    })
  })
  const wss = new WebSocketServer({ noServer: true })
  server.on('upgrade', (req, socket, head) => {
    socket.on('error', () => socket.destroy())
    try {
      if (opts.preview?.upgrade(req, socket, head)) return
      const secret = store.get()
      if (secret === null || !secretMatches(req.headers['x-rocket-secret'], secret)) { socket.write('HTTP/1.1 401 Unauthorized\r\n\r\n'); socket.destroy(); return }
      wss.handleUpgrade(req, socket, head, (ws) => {
        sockets.add(ws)
        ws.on('error', () => ws.terminate())
        ws.on('close', () => sockets.delete(ws))
      })
    } catch (e) {
      console.error(`connection failed: ${scrub(String((e as Error)?.message ?? e)).slice(0, 300)}`)
      socket.destroy()
    }
  })
  return {
    server,
    broadcast(event: unknown) {
      const s = JSON.stringify(event)
      for (const ws of sockets) if (ws.readyState === ws.OPEN) ws.send(s)
    },
    get clients() { return sockets.size },
  }
}
