import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'
import { spawn } from 'node:child_process'

/**
 * Rocket's computer on Fly.io (a Sprite): one persistent machine with the projects, the AI's commands and
 * Rocket itself. No keys live on it: the AI service and GitHub are reached through Fly's Connectors (a gateway
 * that adds the stored key to each request), so the machine only knows the gateway addresses.
 */
export interface SpriteConfig {
  /** The owner's GitHub login: the only one who may pair a phone with this computer. */
  owner: string
  /** Gateway base for OneProvider (it replaces https://api.oneprovider.dev). */
  aiGateway: string
  /** Gateway base for git on github.com (it replaces https://github.com). */
  gitGateway: string
  /** Where Rocket's releases live (releases/<commit>, current → the running one). */
  appDir: string
}

export function readSpriteConfig(file = process.env.ROCKET_SPRITE_CONFIG ?? '/home/sprite/rocket/config.json'): SpriteConfig | null {
  try {
    const c = JSON.parse(fs.readFileSync(file, 'utf8'))
    if (typeof c.owner === 'string' && typeof c.aiGateway === 'string' && typeof c.gitGateway === 'string') return { appDir: path.dirname(file), ...c }
  } catch { /* not a Sprite */ }
  return null
}

const AI_HOST = 'https://api.oneprovider.dev'

/**
 * Sends OneProvider requests through the gateway, without the placeholder key headers (the gateway adds the real
 * one). Everything else goes out as it is. Returns the original fetch, for calls that must carry their own key.
 */
export function routeThroughGateway(cfg: SpriteConfig): typeof fetch {
  const direct = globalThis.fetch.bind(globalThis)
  const routed = (async (input: any, init?: any) => {
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input?.url
    if (typeof url !== 'string' || !url.startsWith(AI_HOST + '/')) return direct(input, init)
    const headers = new Headers(init?.headers ?? (typeof input === 'object' && !(input instanceof URL) ? input.headers : undefined))
    headers.delete('authorization'); headers.delete('x-api-key')
    const req = typeof input === 'object' && !(input instanceof URL) ? input : undefined
    return direct(cfg.aiGateway.replace(/\/+$/, '') + url.slice(AI_HOST.length), {
      method: init?.method ?? req?.method, body: init?.body ?? req?.body, signal: init?.signal ?? req?.signal, headers,
      ...(init?.body || req?.body ? { duplex: 'half' } : {}),
    } as RequestInit)
  }) as typeof fetch
  globalThis.fetch = routed
  return direct
}

/** Checks a GitHub token belongs to the owner (asked of GitHub directly, never through the gateway). */
export function ownerCheck(owner: string, direct: typeof fetch) {
  const ok = new Map<string, number>()
  return async (token: string) => {
    if (!/^[A-Za-z0-9_.-]{20,255}$/.test(token)) return false
    if ((ok.get(token) ?? 0) > Date.now()) return true
    const r = await direct('https://api.github.com/user', { headers: { authorization: `Bearer ${token}`, accept: 'application/vnd.github+json', 'user-agent': 'rocket' }, signal: AbortSignal.timeout(15_000) })
    if (!r.ok) return false
    const login = String(((await r.json()) as { login?: string }).login ?? '')
    if (login.toLowerCase() !== owner.toLowerCase()) return false
    ok.set(token, Date.now() + 10 * 60_000)
    return true
  }
}

/** The Sprite's own API (unix socket): holds that keep it running while a job works with nobody connected. */
function spriteApi(method: string, p: string, body?: unknown): Promise<number> {
  return new Promise((resolve) => {
    const data = body === undefined ? undefined : JSON.stringify(body)
    const req = http.request({ socketPath: '/.sprite/api.sock', host: 'sprite', path: p, method, headers: data ? { 'content-type': 'application/json', 'content-length': Buffer.byteLength(data) } : {} }, (res) => { res.resume(); resolve(res.statusCode ?? 0) })
    req.on('error', () => resolve(0))
    req.setTimeout(10_000, () => { req.destroy(); resolve(0) })
    if (data) req.write(data)
    req.end()
  })
}

/** While a job runs, a 5-minute hold refreshed every minute; released when the last job ends. */
export function keepAwake() {
  let timer: ReturnType<typeof setInterval> | undefined
  const hold = async () => {
    if ((await spriteApi('PUT', '/v1/tasks/rocket-job', { expire: '5m' })) === 404) await spriteApi('POST', '/v1/tasks', { name: 'rocket-job', expire: '5m' })
  }
  return (busy: boolean) => {
    clearInterval(timer)
    timer = undefined
    if (busy) { void hold(); timer = setInterval(() => void hold(), 60_000) }
    else void spriteApi('DELETE', '/v1/tasks/rocket-job')
  }
}

/** The commit this release was built from. */
export function runningCommit(cfg: SpriteConfig): string {
  try { return fs.readFileSync(path.join(cfg.appDir, 'current', 'COMMIT'), 'utf8').trim() } catch { return '' }
}

/** Updates Rocket on this computer to a commit of the public repo, then restarts it (in the background). */
export function startUpdate(cfg: SpriteConfig, commit: string): boolean {
  if (!/^[0-9a-f]{40}$/.test(commit)) return false
  const script = path.join(cfg.appDir, 'current', 'worker', 'scripts', 'sprite-update.sh')
  const log = fs.openSync(path.join(cfg.appDir, 'update.log'), 'a')
  const child = spawn('bash', [script, commit], { cwd: cfg.appDir, detached: true, stdio: ['ignore', log, log], env: { ...process.env, ROCKET_APP_DIR: cfg.appDir } })
  child.unref()
  return true
}
