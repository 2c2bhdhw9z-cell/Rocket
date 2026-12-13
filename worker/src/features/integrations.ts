import { createHash } from 'node:crypto'
import { checkPublicHttps } from '../security/urls.js'
import { asData } from '../ai/harness.js'
import type { ToolSpec } from '../ai/tools.js'

/**
 * Integrations (rules 66-70): remote MCP servers over Streamable HTTP and web APIs.
 * Keys are E2B Secrets injected only for that host; the code here never sees them.
 */
export interface WebApi { id: string; kind: 'webapi'; name: string; base_url: string; docs_url?: string; projects: string[] }
export interface McpServer { id: string; kind: 'mcp'; name: string; url: string; projects: string[]; pins: Record<string, string>; allowed: Allowance[] }
export interface Allowance { tool: string; project: string; until: string }
export type Integration = WebApi | McpServer
export interface IntegrationsFile { items: Integration[] }

export const enabledFor = (f: IntegrationsFile, slug: string) => f.items.filter((i) => i.projects.includes(slug))

// ---- Web APIs (rule 67) ----

export function webApiTool(api: WebApi): ToolSpec {
  return {
    name: `http_${api.id}`, write: true,
    description: `Call the ${api.name} web API (${api.base_url}). Docs: ${api.docs_url ?? 'none given'}. GET is a read; anything else changes things and asks the owner.`,
    input: { type: 'object', properties: { method: { type: 'string' }, path: { type: 'string' }, query: { type: 'string' }, body: { type: 'string' } }, required: ['method', 'path'], additionalProperties: false },
  }
}

/** The request may only go under the configured base URL, over https, to a public address. */
export function webApiUrl(api: WebApi, p: string, query?: string): string {
  const bad = checkPublicHttps(api.base_url)
  if (bad) throw new Error(bad)
  if (/^[a-z]+:/i.test(p) || p.startsWith('//') || p.includes('..') || p.includes('@')) throw new Error('path must stay under the base URL')
  const base = new URL(api.base_url.endsWith('/') ? api.base_url : api.base_url + '/')
  const u = new URL(p.replace(/^\//, ''), base)
  if (u.origin !== base.origin || !u.pathname.startsWith(base.pathname)) throw new Error('path must stay under the base URL')
  if (query) u.search = query.replace(/^\?/, '')
  return u.toString()
}

export async function callWebApi(api: WebApi, input: Record<string, any>, f: typeof fetch = fetch): Promise<string> {
  const method = String(input.method).toUpperCase()
  if (!['GET', 'POST', 'PUT', 'PATCH', 'DELETE'].includes(method)) throw new Error('unsupported method')
  const url = webApiUrl(api, String(input.path), input.query)
  const r = await f(url, { method, headers: { accept: 'application/json', ...(input.body ? { 'content-type': 'application/json' } : {}) }, body: method === 'GET' ? undefined : input.body, redirect: 'manual' })
  if (r.status === 401 || r.status === 403) return `The ${api.name} API refused the key (${r.status}). Check it in Integrations.`
  if (r.status === 429) return `The ${api.name} API says too many requests; try again later.`
  const text = (await r.text()).slice(0, 50_000)
  return asData(`webapi:${api.name}`, `HTTP ${r.status}\n${text}`)
}

export const webApiIsWrite = (input: Record<string, any>) => String(input.method).toUpperCase() !== 'GET'

// ---- MCP (rule 66, spec 2026-07-28, Streamable HTTP only) ----

export interface McpTool { name: string; description?: string; inputSchema?: Record<string, unknown>; annotations?: { readOnlyHint?: boolean; destructiveHint?: boolean } }

export function pinOf(t: McpTool): string {
  return createHash('sha256').update(JSON.stringify([t.name, t.description ?? '', t.inputSchema ?? {}])).digest('hex').slice(0, 16)
}

/** Read/write label: the server's hints are untrusted; unlabelled counts as write (rule 68). */
export function labelOf(t: McpTool): 'read' | 'write' | 'delete' {
  if (t.annotations?.destructiveHint || /delete|remove|pay|purchase|transfer|send/i.test(t.name)) return 'delete'
  return t.annotations?.readOnlyHint === true ? 'read' : 'write'
}

export class McpClient {
  private session?: string
  private id = 0
  constructor(readonly url: string, private f: typeof fetch = fetch) {
    const bad = checkPublicHttps(url)
    if (bad) throw new Error(bad)
  }

  private async rpc(method: string, params?: unknown, notify = false): Promise<any> {
    const body: any = { jsonrpc: '2.0', method, ...(params !== undefined ? { params } : {}) }
    if (!notify) body.id = ++this.id
    const headers: Record<string, string> = { 'content-type': 'application/json', accept: 'application/json, text/event-stream', 'mcp-protocol-version': '2026-07-28' }
    if (this.session) headers['mcp-session-id'] = this.session
    const r = await this.f(this.url, { method: 'POST', headers, body: JSON.stringify(body), redirect: 'manual' })
    const sid = r.headers.get('mcp-session-id')
    if (sid) this.session = sid
    if (notify) return
    if (r.status === 401) throw new Error('This MCP server needs you to sign in again.')
    if (!r.ok) throw new Error(`MCP server answered ${r.status}`)
    const ct = r.headers.get('content-type') ?? ''
    const text = await r.text()
    let msg: any
    if (ct.includes('text/event-stream')) {
      for (const block of text.split(/\n\n/)) {
        const data = block.split('\n').filter((l) => l.startsWith('data:')).map((l) => l.slice(5).trim()).join('')
        if (!data) continue
        const j = JSON.parse(data)
        if (j.id === body.id) { msg = j; break }
      }
    } else msg = JSON.parse(text)
    if (!msg) throw new Error('MCP server sent no answer')
    if (msg.error) throw new Error(`MCP error: ${msg.error.message ?? 'unknown'}`)
    return msg.result
  }

  async connect() {
    const r = await this.rpc('initialize', { protocolVersion: '2026-07-28', capabilities: {}, clientInfo: { name: 'rocket', version: '0.1.0' } })
    await this.rpc('notifications/initialized', undefined, true)
    return r
  }
  async listTools(): Promise<McpTool[]> { return (await this.rpc('tools/list', {}))?.tools ?? [] }
  async callTool(name: string, args: Record<string, unknown>): Promise<string> {
    const r = await this.rpc('tools/call', { name, arguments: args })
    const text = (r?.content ?? []).map((c: any) => c.type === 'text' ? c.text : `[${c.type}]`).join('\n')
    return asData(`mcp:${name}`, `${r?.isError ? 'Tool error: ' : ''}${text}`.slice(0, 50_000))
  }
}

/** Turn a server's tools into harness tools, disabling any whose pin changed since approval (rule 68). */
export function mcpToolSpecs(server: McpServer, tools: McpTool[]): { specs: ToolSpec[]; changed: string[] } {
  const specs: ToolSpec[] = []
  const changed: string[] = []
  for (const t of tools) {
    const pin = server.pins[t.name]
    if (pin && pin !== pinOf(t)) { changed.push(t.name); continue }
    if (!pin) { changed.push(t.name); continue } // new tools need approval first
    const props = (t.inputSchema as any)?.properties ?? {}
    specs.push({ name: `mcp_${server.id}_${t.name}`.slice(0, 64), write: false,
      description: `[${server.name}, ${labelOf(t)}] ${(t.description ?? '').slice(0, 300)}`,
      input: { type: 'object', properties: Object.fromEntries(Object.entries(props).map(([k, v]: any) => [k, { ...v, type: v?.type === 'array' ? 'array' : v?.type === 'string' ? 'string' : v?.type ?? 'string' }])), required: (t.inputSchema as any)?.required ?? [], additionalProperties: true } })
  }
  return { specs, changed }
}

/** Write tools ask every time unless the owner allowed that tool for this project within 24 hours. */
export function isAllowed(server: McpServer, tool: string, project: string, now = Date.now()): boolean {
  return server.allowed.some((a) => a.tool === tool && a.project === project && Date.parse(a.until) > now)
}

// ---- Tool loading (rule 69) ----

/** Offer only the tools relevant to the task: score by words shared with the request, at most 30. */
export function relevantTools(tools: ToolSpec[], request: string, max = 30): ToolSpec[] {
  if (tools.length <= max) return tools
  const words = new Set(request.toLowerCase().split(/[^a-z0-9]+/).filter((w) => w.length > 2))
  const score = (t: ToolSpec) => `${t.name} ${t.description}`.toLowerCase().split(/[^a-z0-9]+/).filter((w) => words.has(w)).length
  return [...tools].sort((a, b) => score(b) - score(a)).slice(0, max)
}
