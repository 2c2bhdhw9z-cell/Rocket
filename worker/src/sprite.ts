import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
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
  /** This computer's public address (https://rocket-….sprites.app), for preview links. */
  url?: string
}

export function readSpriteConfig(file = process.env.ROCKET_SPRITE_CONFIG ?? '/home/sprite/rocket/config.json'): SpriteConfig | null {
  try {
    const c = JSON.parse(fs.readFileSync(file, 'utf8'))
    if (typeof c.owner === 'string' && typeof c.aiGateway === 'string' && typeof c.gitGateway === 'string') return { appDir: path.dirname(file), ...c }
  } catch { /* not a Sprite */ }
  return null
}

const AI_HOST = 'https://api.oneprovider.dev'

/** The gateway's root (https://api.sprites.dev/v1/gateway), from the OneProvider connector's address. */
export function gatewayRoot(cfg: SpriteConfig): string {
  const m = /^(https:\/\/[^/]+\/v1\/gateway)\//.exec(cfg.aiGateway)
  return m ? m[1] : 'https://api.sprites.dev/v1/gateway'
}

/** Placeholder key headers the AI SDKs always send; the gateway adds the real key, so they never go out. */
const KEY_HEADERS = ['authorization', 'x-api-key', 'x-goog-api-key', 'api-key']

/**
 * Sends OneProvider requests through the gateway, and lets every other gateway request (connectors, other AI
 * providers) go out without the placeholder key headers (the gateway adds the real key). Everything else goes out
 * as it is. Returns the original fetch, for calls that must carry their own key.
 */
export function routeThroughGateway(cfg: SpriteConfig): typeof fetch {
  const direct = globalThis.fetch.bind(globalThis)
  const root = gatewayRoot(cfg) + '/'
  const routed = (async (input: any, init?: any) => {
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input?.url
    const toAI = typeof url === 'string' && url.startsWith(AI_HOST + '/')
    if (typeof url !== 'string' || (!toAI && !url.startsWith(root))) return direct(input, init)
    const headers = new Headers(init?.headers ?? (typeof input === 'object' && !(input instanceof URL) ? input.headers : undefined))
    for (const h of KEY_HEADERS) headers.delete(h)
    const req = typeof input === 'object' && !(input instanceof URL) ? input : undefined
    return direct(toAI ? cfg.aiGateway.replace(/\/+$/, '') + url.slice(AI_HOST.length) : url, {
      method: init?.method ?? req?.method, body: init?.body ?? req?.body, signal: init?.signal ?? req?.signal, headers,
      redirect: init?.redirect ?? req?.redirect,
      ...(init?.body || req?.body ? { duplex: 'half' } : {}),
    } as RequestInit)
  }) as typeof fetch
  globalThis.fetch = routed
  return direct
}

/**
 * Fly's connector catalog as this Sprite sees it (GET <gateway>/list, no key needed from inside a Sprite): what
 * can be connected (with the dashboard link that connects it to this Sprite) and what already is. Kept a minute.
 */
export function gatewayCatalog(cfg: SpriteConfig, direct: typeof fetch, ttlMs = 60_000) {
  let cached: { at: number; body: unknown } | undefined
  return async (fresh = false): Promise<unknown> => {
    if (!fresh && cached && Date.now() - cached.at < ttlMs) return cached.body
    const r = await direct(gatewayRoot(cfg) + '/list', { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(20_000) })
    if (!r.ok) throw new Error(`Fly.io's connector list answered ${r.status}`)
    const body = await r.json()
    cached = { at: Date.now(), body }
    return body
  }
}

/** This computer's size and room, for the Build computer page. */
export function machineInfo(dir: string) {
  let disk: { freeGB: number; totalGB: number } | undefined
  try {
    const st = fs.statfsSync(dir)
    disk = { freeGB: Math.round((st.bavail * st.bsize) / 1e9), totalGB: Math.round((st.blocks * st.bsize) / 1e9) }
  } catch { /* unknown */ }
  return { cpus: os.cpus().length, memoryGB: Math.round(os.totalmem() / 1e9), ...(disk ? { disk } : {}), os: osName(), uptimeS: Math.round(os.uptime()) }
}

function osName(): string {
  try {
    const m = /^PRETTY_NAME="?([^"\n]+)"?/m.exec(fs.readFileSync('/etc/os-release', 'utf8'))
    if (m) return m[1]
  } catch { /* not Linux */ }
  return `${os.type()} ${os.release()}`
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

// ---- Fly connectors: what the owner can connect, and AI providers among them ----

/** How each AI provider's API is reached behind the gateway: its wire format and the path its OpenAI-style API starts at. */
export const AI_ROUTES: Record<string, { protocol: 'openai' | 'anthropic'; path: string }> = {
  openai: { protocol: 'openai', path: '/v1' },
  anthropic: { protocol: 'anthropic', path: '/v1' },
  claude: { protocol: 'anthropic', path: '/v1' },
  gemini: { protocol: 'openai', path: '/v1beta/openai' },
  mistral: { protocol: 'openai', path: '/v1' },
  moonshot_ai: { protocol: 'openai', path: '/v1' },
  minimax: { protocol: 'openai', path: '/v1' },
  zai: { protocol: 'openai', path: '/api/paas/v4' },
  together_ai: { protocol: 'openai', path: '/v1' },
  fireworks: { protocol: 'openai', path: '/inference/v1' },
  deepinfra: { protocol: 'openai', path: '/v1/openai' },
  cerebras: { protocol: 'openai', path: '/v1' },
  huggingface: { protocol: 'openai', path: '/v1' },
  ollama: { protocol: 'openai', path: '/v1' },
  cohere: { protocol: 'openai', path: '/compatibility/v1' },
  novita_ai: { protocol: 'openai', path: '/v3/openai' },
  venice: { protocol: 'openai', path: '/api/v1' },
  friendliai: { protocol: 'openai', path: '/serverless/v1' },
}
/** Listed with AI services but not chat models (search indexes, pictures, video, jobs, other APIs). */
const NOT_CHAT = new Set(['pinecone', 'jina_ai', 'meshy', 'heygen', 'recraft', 'replicate', 'nebius_jobs', 'ampcode', 'bedrock', 'typesafe', 'perplexity'])

export const isAiProvider = (provider: string, categories: string[] = []) =>
  provider in AI_ROUTES || (!NOT_CHAT.has(provider) && categories.some((c) => c === 'ai-inference' || c === 'ai-models'))

export const aiRoute = (provider: string, aiPath?: string) =>
  provider === 'custom_api' ? { protocol: 'openai' as const, path: aiPath ?? '' } : AI_ROUTES[provider] ?? { protocol: 'openai' as const, path: '/v1' }

/** True for an OpenAI-style model list ({data: [{id}]}). */
function isModelList(j: any): boolean {
  return Array.isArray(j?.data) && j.data.length > 0 && j.data.every((m: any) => typeof m?.id === 'string')
}

/**
 * The owner's custom connections that are AI providers: each one is asked for its model list once (at /models, then
 * /v1/models, behind the gateway), and remembered. Nothing to tick: any address that lists models counts.
 */
export function detectCustomAI(f: typeof fetch = fetch) {
  // A provider that lists models is remembered for ten minutes; one that lists none (or doesn't answer yet) is asked
  // again after 30 seconds, so models added on the provider's site show up by themselves.
  const seen = new Map<string, { path: string | null; problem?: string; at: number }>()
  return async (connected: ConnectedEntry[]) => {
    await Promise.all(connected.filter((c) => c.provider === 'custom_api' && !c.rocket).map(async (c) => {
      const had = seen.get(c.id)
      const fresh = had && Date.now() - had.at < (had.path !== null && !had.problem ? 600_000 : 30_000)
      if (!fresh) {
        let found: { path: string | null; problem?: string } = { path: null }
        for (const path of ['', '/v1']) {
          try {
            const r = await f(c.gatewayBaseUrl.replace(/\/+$/, '') + path + '/models', { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(15_000) })
            const j: any = await r.json().catch(() => null)
            if (r.ok && isModelList(j)) { found = { path }; break }
            // An OpenAI-style answer with no models in it (Vilao lists only the models added to the key).
            if (r.ok && j && typeof j === 'object' && (j.object === 'list' || 'data' in j)) { found = { path, problem: 'empty' }; break }
          } catch { /* not answering */ }
        }
        seen.set(c.id, { ...found, at: Date.now() })
      }
      const got = seen.get(c.id)!
      if (got.path !== null) {
        c.ai = true
        c.aiPath = got.path
        if (got.problem) c.aiProblem = got.problem
      }
    }))
    return connected
  }
}

export interface ConnectorEntry { provider: string; name: string; description: string; categories: string[]; setupUrl?: string; authKind?: string; ai: boolean; setup?: string }
export interface ConnectedEntry {
  id: string; provider: string; name: string; account?: string; description: string; categories: string[]; gatewayBaseUrl: string; manageUrl?: string; ai: boolean; rocket: boolean; usage?: string
  /** A custom connection's own address (custom_api), and the picture to show for it. */
  host?: string; logo?: string
  /** A custom connection that answers with a model list: where its OpenAI-style API starts behind the gateway ('' or '/v1'). */
  aiPath?: string
  /** Why an AI provider shows no models: 'empty' (it lists none for this key) or what it answered. */
  aiProblem?: string
}

/**
 * Well-known AI providers that Fly.io has no ready-made connector for. Each is added as a Fly.io custom connection
 * (its address and the owner's key, typed in on Fly.io's page); Rocket then finds its models by itself.
 */
export const MORE_AI = [
  { key: 'openrouter', name: 'OpenRouter', baseUrl: 'https://openrouter.ai/api/v1', keysUrl: 'https://openrouter.ai/keys', description: 'Hundreds of models from every maker, one key' },
  { key: 'deepseek', name: 'DeepSeek', baseUrl: 'https://api.deepseek.com', keysUrl: 'https://platform.deepseek.com/api_keys', description: 'DeepSeek models direct' },
  { key: 'xai', name: 'xAI (Grok)', baseUrl: 'https://api.x.ai/v1', keysUrl: 'https://console.x.ai', description: 'Grok models direct' },
  { key: 'groq', name: 'Groq', baseUrl: 'https://api.groq.com/openai/v1', keysUrl: 'https://console.groq.com/keys', description: 'Very fast open models' },
  { key: 'qwen', name: 'Qwen (Alibaba Cloud)', baseUrl: 'https://dashscope-intl.aliyuncs.com/compatible-mode/v1', keysUrl: 'https://www.alibabacloud.com/help/en/model-studio/get-api-key', description: 'Qwen models direct' },
  { key: 'nvidia', name: 'NVIDIA', baseUrl: 'https://integrate.api.nvidia.com/v1', keysUrl: 'https://build.nvidia.com', description: 'Open models on NVIDIA' },
  { key: 'sambanova', name: 'SambaNova', baseUrl: 'https://api.sambanova.ai/v1', keysUrl: 'https://cloud.sambanova.ai/apis', description: 'Fast open models' },
  { key: 'chutes', name: 'Chutes', baseUrl: 'https://llm.chutes.ai/v1', keysUrl: 'https://chutes.ai/app/api', description: 'Open models, pay as you go' },
  { key: 'requesty', name: 'Requesty', baseUrl: 'https://router.requesty.ai/v1', keysUrl: 'https://app.requesty.ai/api-keys', description: 'One key for many providers' },
  { key: 'hyperbolic', name: 'Hyperbolic', baseUrl: 'https://api.hyperbolic.xyz/v1', keysUrl: 'https://app.hyperbolic.xyz/settings', description: 'Open models' },
  { key: 'vilao', name: 'Vilao AI', baseUrl: 'https://api.vilao.ai/v1', keysUrl: 'https://vilao.ai/docs/api-keys', description: '300+ models, one key (add the models to the key on Vilao)' },
  { key: 'vercel_ai', name: 'Vercel AI Gateway', baseUrl: 'https://ai-gateway.vercel.sh/v1', keysUrl: 'https://vercel.com/dashboard', description: 'One key for many providers' },
]

/** A custom connection's address told apart: one of MORE_AI, or just its host. */
function knownCustom(base: string): { name?: string; logo?: string; host?: string } {
  let host: string | undefined
  try { host = new URL(base).host.toLowerCase() } catch { return {} }
  const hit = MORE_AI.find((m) => { try { return new URL(m.baseUrl).host === host } catch { return false } })
  return hit ? { name: hit.name, logo: hit.key, host } : { host }
}

/** The gateway's list, cut down to what the phone shows; Rocket's own connectors (its AI key and git) are marked. */
export function shapeCatalog(raw: any, cfg?: Pick<SpriteConfig, 'aiGateway' | 'gitGateway'>): { available: ConnectorEntry[]; connected: ConnectedEntry[]; more: typeof MORE_AI } {
  const names = new Map<string, string>()
  const available: ConnectorEntry[] = (Array.isArray(raw?.available) ? raw.available : []).map((a: any) => {
    const provider = String(a.provider ?? '')
    const name = String(a.display_name ?? provider)
    names.set(provider, name)
    const categories = Array.isArray(a.categories) ? a.categories.map(String) : []
    return { provider, name, description: String(a.description ?? ''), categories, setupUrl: typeof a.setup_url === 'string' ? a.setup_url : undefined,
      authKind: typeof a.auth_kind === 'string' ? a.auth_kind : undefined, ai: isAiProvider(provider, categories), ...(typeof a.setup === 'string' ? { setup: a.setup } : {}) }
  }).filter((a: ConnectorEntry) => a.provider && a.provider !== 'fly')
  const own = [cfg?.aiGateway, cfg?.gitGateway].filter(Boolean).map((g) => String(g).replace(/\/+$/, ''))
  const connected: ConnectedEntry[] = (Array.isArray(raw?.connections) ? raw.connections : []).map((c: any) => {
    const provider = String(c.provider ?? '')
    const base = String(c.gateway_base_url ?? '')
    const categories = Array.isArray(c.categories) ? c.categories.map(String) : []
    const rocket = own.includes(base.replace(/\/+$/, '')) || /^Rocket: /.test(String(c.description ?? ''))
    const account = c.provider_account_name ?? c.username ?? undefined
    // A custom connection goes by what it points at (DeepSeek, OpenRouter…) or the name the owner gave it.
    const custom = provider === 'custom_api' ? knownCustom(String(c.base_api_url ?? '')) : {}
    // A name Rocket suggested ("rocket-ai-api.example.com") reads as the service's address ("example.com").
    const given = String(c.display_name ?? c.name ?? '')
    const plain = /^rocket-ai-/.test(given) && custom.host ? custom.host.replace(/^api\./, '') : given
    const name = provider === 'custom_api' ? (custom.name ?? (plain || custom.host || 'Custom API')) : names.get(provider) ?? String(c.display_name ?? provider)
    return { id: String(c.id ?? ''), provider, name, ...(account ? { account: String(account) } : {}), ...(custom.host ? { host: custom.host } : {}), ...(custom.logo ? { logo: custom.logo } : {}),
      description: String(c.description ?? ''), categories, gatewayBaseUrl: base, manageUrl: typeof c.manage_url === 'string' ? c.manage_url : undefined,
      ai: isAiProvider(provider, categories), rocket, ...(typeof c.usage_snippet === 'string' ? { usage: c.usage_snippet.slice(0, 600) } : {}) }
  }).filter((c: ConnectedEntry) => c.id && c.gatewayBaseUrl)
  return { available, connected, more: MORE_AI }
}

/** The models an AI provider the owner connected through Fly offers, and the connection Rocket's AI calls it with. */
export async function connectorModels(entry: ConnectedEntry, f: typeof fetch = fetch) {
  const r0 = aiRoute(entry.provider, entry.aiPath)
  const baseURL = entry.gatewayBaseUrl.replace(/\/+$/, '') + r0.path
  const headers: Record<string, string> = { accept: 'application/json' }
  if (r0.protocol === 'anthropic') headers['anthropic-version'] = '2023-06-01'
  const r = await f(baseURL + '/models' + (r0.protocol === 'anthropic' ? '?limit=1000' : ''), { headers, signal: AbortSignal.timeout(30_000) })
  const text = await r.text()
  if (!r.ok) throw Object.assign(new Error(`${entry.name} answered ${r.status}: ${text.slice(0, 200)}`), { friendly: `${entry.name} didn't list its models (it answered ${r.status}).`, httpStatus: 502 })
  let models: unknown
  try { models = JSON.parse(text) } catch { throw Object.assign(new Error('not JSON'), { friendly: `${entry.name} sent back a model list Rocket can't read.`, httpStatus: 502 }) }
  if (entry.host === 'api.vilao.ai') models = await vilaoModels(models, f)
  return { connection: { id: `fly-${entry.id}`, preset: 'custom', protocol: r0.protocol, baseURL, name: entry.name }, models }
}

/** Vilao's prices are in Vietnamese dong per million tokens; its own site counts 25,000 to the dollar. */
const VND_PER_USD = 25_000
const vilaoListings = new Map<string, { at: number; rows: any[] }>()

/**
 * A Vilao key lists the models added to it with their price for that key, but not how much they can read. Vilao's
 * public marketplace has that per provider (tinb's gpt-6.3-astra reads 872K, jpt's 1M), so it's looked up there.
 * The list goes on in the usual shape (context_length, prices per token), one entry per model id: with the same model
 * from several providers on the key, the smallest window and the highest price count (Vilao picks among them).
 */
export async function vilaoModels(raw: any, f: typeof fetch = fetch): Promise<unknown> {
  const rows: any[] = Array.isArray(raw?.data) ? raw.data : []
  const listing = async (modelId: string): Promise<any[]> => {
    const had = vilaoListings.get(modelId)
    if (had && Date.now() - had.at < 3_600_000) return had.rows
    try {
      const r = await f(`https://vilao.ai/api/v1/llm/marketplace/models?page=1&limit=100&search=${encodeURIComponent(modelId)}`, { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(15_000) })
      const j: any = await r.json()
      const list = Array.isArray(j?.data) ? j.data : []
      vilaoListings.set(modelId, { at: Date.now(), rows: list })
      return list
    } catch { return had?.rows ?? [] }
  }
  const byId = new Map<string, any>()
  for (const m of rows) {
    const id = String(m?.id ?? m?.model_id ?? '')
    if (!id || (m.model_type && m.model_type !== 'text')) continue
    const listed = (await listing(m.model_id ?? id)).find((x) => x.provider_prefix === m.provider_prefix && x.model_id === (m.model_id ?? id))
    const ctx = Number(listed?.max_context_length) || undefined
    const usd = (v: unknown) => (Number.isFinite(Number(v)) ? Number(v) / VND_PER_USD / 1_000_000 : undefined)
    const input = usd(m.price_per_input_token ?? listed?.price_per_input_token)
    const output = usd(m.price_per_output_token ?? listed?.price_per_output_token)
    const cacheRead = usd(m.cached_input_price ?? listed?.price_per_cached_read_token)
    const opts = m.model_options ?? listed?.options ?? {}
    const prev = byId.get(id)
    const entry = {
      id,
      ...(ctx ? { context_length: prev?.context_length ? Math.min(prev.context_length, ctx) : ctx } : prev?.context_length ? { context_length: prev.context_length } : {}),
      ...(input !== undefined && output !== undefined ? { pricing: {
        prompt: Math.max(input, prev?.pricing?.prompt ?? 0), completion: Math.max(output, prev?.pricing?.completion ?? 0),
        ...(cacheRead !== undefined ? { input_cache_read: Math.max(cacheRead, prev?.pricing?.input_cache_read ?? 0) } : {}),
      } } : prev?.pricing ? { pricing: prev.pricing } : {}),
      capabilities: { tools: (prev?.capabilities?.tools ?? true) && opts.supports_tools !== false, vision: !!prev?.capabilities?.vision || opts.supports_vision === true },
      owned_by: 'vilao',
    }
    byId.set(id, entry)
  }
  return { object: 'list', data: [...byId.values()] }
}

/** What the AI is told about the services the owner connected (it calls them with curl; the gateway adds the key). */
export function connectorsPrompt(connected: ConnectedEntry[], root: string): string | undefined {
  const shown = connected.filter((c) => !c.rocket && !c.ai)
  if (!shown.length) return undefined
  const lines = shown.slice(0, 40).map((c) => `- ${c.name}${c.account ? ` (${c.account})` : ''}: ${c.gatewayBaseUrl}${c.usage ? `\n  ${c.usage.split('\n').filter((l) => l.trim()).slice(0, 4).join('\n  ')}` : ''}`)
  return `# Connected services
The owner connected these services through Fly.io. Call them from your command tool with curl at the address shown, followed by the service's own API path. The gateway adds the owner's key, so never send an Authorization header or ask for a key. ${root}/list lists them all. Before anything that sends a message, spends money, deletes something or changes data outside this project, ask the owner in your reply first.
${lines.join('\n')}`
}
