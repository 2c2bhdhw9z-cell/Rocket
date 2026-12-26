import { describe, it, expect, afterEach } from 'vitest'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import http from 'node:http'
import { routeThroughGateway, shapeCatalog, connectorsPrompt, connectorModels, gatewayRoot, detectCustomAI, vilaoModels, MORE_AI, type SpriteConfig } from '../src/sprite.js'
import { inCallOrder } from '../src/ai/providers.js'
import { SpritePreviewHost } from '../src/spritePreview.js'
import { createServer } from '../src/server.js'
import { commandEnv } from '../src/previewAgent.js'
import { viewImage } from '../src/runner.js'

const cfg: SpriteConfig = { owner: 'me', aiGateway: 'https://api.sprites.dev/v1/gateway/custom_api/AI1', gitGateway: 'https://api.sprites.dev/v1/gateway/custom_api/GIT1', appDir: '/tmp' }

describe("Rocket's computer on Fly.io", () => {
  const real = globalThis.fetch
  afterEach(() => { globalThis.fetch = real })

  it('sends OneProvider and every other gateway call without placeholder keys, and leaves other sites alone', async () => {
    const seen: { url: string; headers: Headers }[] = []
    globalThis.fetch = (async (u: any, init?: any) => { seen.push({ url: String(u), headers: new Headers(init?.headers) }); return new Response('{}') }) as typeof fetch
    routeThroughGateway(cfg)
    await fetch('https://api.oneprovider.dev/v1/models', { headers: { authorization: 'Bearer x' } })
    await fetch('https://api.sprites.dev/v1/gateway/anthropic/AB/v1/messages', { method: 'POST', body: '{}', headers: { 'x-api-key': 'placeholder', 'anthropic-version': '2023-06-01' } })
    await fetch('https://example.com/a', { headers: { authorization: 'Bearer mine' } })
    expect(seen[0].url).toBe('https://api.sprites.dev/v1/gateway/custom_api/AI1/v1/models')
    expect(seen[0].headers.get('authorization')).toBeNull()
    expect(seen[1].headers.get('x-api-key')).toBeNull()
    expect(seen[1].headers.get('anthropic-version')).toBe('2023-06-01')
    expect(seen[2].headers.get('authorization')).toBe('Bearer mine')
    expect(gatewayRoot(cfg)).toBe('https://api.sprites.dev/v1/gateway')
  })

  it('has a logo in the app for every AI service it adds itself', () => {
    const logos = fs.readdirSync(new URL('../../ios/tools/logos', import.meta.url)).map((f) => f.replace(/\.\w+$/, ''))
    expect([...MORE_AI.map((m) => m.key), 'oneprovider', 'custom_api'].filter((k) => !logos.includes(k))).toEqual([])
  })

  it("shapes Fly's catalog: AI providers marked, Rocket's own connectors marked, and the AI told how to call the rest", async () => {
    const raw = {
      available: [
        { provider: 'notion', display_name: 'Notion', description: 'Pages', categories: ['productivity'], setup_url: 'https://fly.io/x?type=notion', auth_kind: 'oauth' },
        { provider: 'anthropic', display_name: 'Anthropic', description: 'Claude', categories: ['ai-inference'], setup_url: 'https://fly.io/x?type=anthropic' },
        { provider: 'pinecone', display_name: 'Pinecone', description: 'Vectors', categories: ['ai-inference'] },
        { provider: 'fly', display_name: 'Fly', categories: [] },
      ],
      connections: [
        { id: 'AI1', provider: 'custom_api', description: 'Rocket: OneProvider AI models', gateway_base_url: 'https://api.sprites.dev/v1/gateway/custom_api/AI1' },
        { id: 'N1', provider: 'notion', provider_account_name: 'Owner', gateway_base_url: 'https://api.sprites.dev/v1/gateway/notion/N1', usage_snippet: 'curl "https://api.sprites.dev/v1/gateway/notion/N1/v1/search"', categories: ['productivity'] },
        { id: 'A1', provider: 'anthropic', gateway_base_url: 'https://api.sprites.dev/v1/gateway/anthropic/A1', categories: ['ai-inference'] },
      ],
    }
    const c = shapeCatalog(raw, cfg)
    expect(c.available.map((a) => [a.provider, a.ai])).toEqual([['notion', false], ['anthropic', true], ['pinecone', false]])
    expect(c.connected.find((x) => x.id === 'AI1')?.rocket).toBe(true)
    expect(c.connected.find((x) => x.id === 'N1')).toMatchObject({ name: 'Notion', account: 'Owner', ai: false, rocket: false })
    const p = connectorsPrompt(c.connected, 'https://api.sprites.dev/v1/gateway')!
    expect(p).toMatch(/Notion \(Owner\): https:\/\/api\.sprites\.dev\/v1\/gateway\/notion\/N1/)
    expect(p).not.toMatch(/AI1|anthropic/)
    const asked: string[] = []
    const r = await connectorModels(c.connected.find((x) => x.id === 'A1')!, (async (u: any, init?: any) => { asked.push(`${u} ${new Headers(init?.headers).get('anthropic-version')}`); return new Response('{"data":[{"id":"claude-opus-5-5"}]}') }) as typeof fetch)
    expect(asked[0]).toBe('https://api.sprites.dev/v1/gateway/anthropic/A1/v1/models?limit=1000 2023-06-01')
    expect(r.connection).toMatchObject({ protocol: 'anthropic', baseURL: 'https://api.sprites.dev/v1/gateway/anthropic/A1/v1', name: 'Anthropic' })
  })

  it("keeps Rocket's own settings out of the AI's commands (NODE_ENV=production hid devDependencies)", () => {
    const env = commandEnv({ NODE_ENV: 'production', PORT: '8080', ROCKET_HOME: '/x', PATH: '/bin', HOME: '/home/sprite' })
    expect(env).toEqual({ PATH: '/bin', HOME: '/home/sprite' })
  })

  it('shows the AI a picture from the project or /tmp, and nothing else', async () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'img-'))
    fs.writeFileSync(path.join(dir, 'shot.png'), Buffer.from([0x89, 0x50, 0x4e, 0x47]))
    const r = await viewImage(dir, 'shot.png') as any
    expect(r.images[0].mime).toBe('image/png')
    await expect(viewImage(dir, '/etc/passwd')).rejects.toThrow(/project folder or under \/tmp/)
    await expect(viewImage(dir, 'notes.txt')).rejects.toThrow(/png, jpg/)
  })

  it("previews a project through Rocket's own address with a one-time link and a cookie, and refuses anyone else", async () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'pv-'))
    fs.mkdirSync(path.join(root, 'projects', 'demo'), { recursive: true })
    fs.writeFileSync(path.join(root, 'projects', 'demo', 'index.html'), '<h1>Hello</h1>')
    const host = new SpritePreviewHost({ projectDir: (s) => path.join(root, 'projects', s), logDir: path.join(root, 'logs') })
    const srv = createServer('s'.repeat(40), { route: async () => ({ status: 200, body: { api: true } }) }, { preview: host })
    await new Promise<void>((r) => srv.server.listen(0, r))
    const port = (srv.server.address() as any).port
    const get = (p: string, headers: Record<string, string> = {}) => new Promise<{ status: number; headers: http.IncomingHttpHeaders; body: string }>((resolve) => {
      http.get({ port, path: p, headers }, (res) => { let b = ''; res.on('data', (c) => (b += c)); res.on('end', () => resolve({ status: res.statusCode!, headers: res.headers, body: b })) })
    })
    const { url } = await host.ensure('demo')
    expect(url).toMatch(/^\/__preview\/demo\/[A-Za-z0-9_-]+\/$/)
    const open = await get(url)
    expect(open.status).toBe(302)
    const cookie = String(open.headers['set-cookie']).split(';')[0]
    expect((await get('/', { cookie })).body).toBe('<h1>Hello</h1>')
    // Without the cookie (or with a wrong one) it is Rocket's own API, which needs the secret.
    expect((await get('/')).status).toBe(401)
    expect((await get('/', { cookie: 'rocket_preview=demo.wrong' })).status).toBe(401)
    expect((await get('/__preview/demo/wrong/')).status).toBe(404)
    // Rocket's own calls (with the secret) never go to the preview.
    expect((await get('/x', { cookie, 'x-rocket-secret': 's'.repeat(40) })).body).toBe('{"api":true}')
    srv.server.close()
  })

  it("finds the owner's custom connections that are AI providers (any address that lists models), named by what they point at", async () => {
    const c = shapeCatalog({ available: [], connections: [
      { id: 'D1', provider: 'custom_api', display_name: 'my-deepseek', base_api_url: 'https://api.deepseek.com', gateway_base_url: 'https://g/custom_api/D1' },
      { id: 'W1', provider: 'custom_api', display_name: 'weather', base_api_url: 'https://api.weather.example', gateway_base_url: 'https://g/custom_api/W1' },
      { id: 'AI1', provider: 'custom_api', display_name: 'rocket-oneprovider', base_api_url: 'https://api.oneprovider.dev', gateway_base_url: cfg.aiGateway },
    ] }, cfg)
    expect(c.connected.map((x) => [x.name, x.logo ?? null])).toEqual([['DeepSeek', 'deepseek'], ['weather', null], ['rocket-oneprovider', null]])
    expect(c.more.find((m) => m.key === 'openrouter')?.baseUrl).toBe('https://openrouter.ai/api/v1')
    const asked: string[] = []
    const f = (async (u: any) => {
      asked.push(String(u))
      if (String(u) === 'https://g/custom_api/D1/models') return new Response('{"data":[{"id":"deepseek-v4.1-pro"}]}')
      return new Response('{"error":"no"}', { status: 404 })
    }) as typeof fetch
    await detectCustomAI(f)(c.connected)
    expect(c.connected.find((x) => x.id === 'D1')).toMatchObject({ ai: true, aiPath: '' })
    expect(c.connected.find((x) => x.id === 'W1')?.ai).toBe(false)
    // A provider that answers with an empty list (a Vilao key with no models added) still shows, with the reason.
    const v = shapeCatalog({ available: [], connections: [{ id: 'V1', provider: 'custom_api', display_name: 'rocket-ai-api.vilao.ai', base_api_url: 'https://api.vilao.ai/v1', gateway_base_url: 'https://g/custom_api/V1' }] }, cfg)
    await detectCustomAI((async () => new Response('{"data":null,"object":"list"}')) as typeof fetch)(v.connected)
    expect(v.connected[0]).toMatchObject({ name: 'Vilao AI', ai: true, aiPath: '', aiProblem: 'empty' })
    expect(asked.some((u) => u.includes('AI1'))).toBe(false)
    const m = await connectorModels(c.connected.find((x) => x.id === 'D1')!, f)
    expect(m.connection).toMatchObject({ protocol: 'openai', baseURL: 'https://g/custom_api/D1', name: 'DeepSeek' })
  })

  it('sends tool results right after their call, even when pictures were saved in between', () => {
    const h: any[] = [
      { role: 'assistant', text: '', toolCalls: [{ id: 'a', name: 'view_image', input: {} }, { id: 'b', name: 'view_image', input: {} }] },
      { role: 'tool', toolCallId: 'a', toolName: 'view_image', result: 'x' },
      { role: 'user', provenance: 'external', text: 'pic a', images: [] },
      { role: 'tool', toolCallId: 'b', toolName: 'view_image', result: 'y' },
      { role: 'user', provenance: 'external', text: 'pic b', images: [] },
      { role: 'assistant', text: 'done' },
    ]
    expect(inCallOrder(h).map((m: any) => m.role === 'tool' ? `tool ${m.toolCallId}` : `${m.role} ${m.text}`)).toEqual(['assistant ', 'tool a', 'tool b', 'user pic a', 'user pic b', 'assistant done'])
  })

  it("gives Vilao's models their real window (from its marketplace) and their price in dollars", async () => {
    const key = { object: 'list', data: [
      { id: 'gpt-6.3-astra', model_id: 'gpt-6.3-astra', provider_prefix: 'tinb', price_per_input_token: 750, price_per_output_token: 3750, cached_input_price: 187.5, model_type: 'text', model_options: { supports_tools: true, supports_vision: true } },
      { id: 'gpt-6.3-astra', model_id: 'gpt-6.3-astra', provider_prefix: 'jpt', price_per_input_token: 800, price_per_output_token: 4000, model_type: 'text', model_options: { supports_tools: true } },
      { id: 'tts-9', model_id: 'tts-9', provider_prefix: 'x', model_type: 'audio' },
    ] }
    const asked: string[] = []
    const f = (async (u: any) => {
      asked.push(String(u))
      return new Response(JSON.stringify({ data: [
        { provider_prefix: 'tinb', model_id: 'gpt-6.3-astra', max_context_length: 872000 },
        { provider_prefix: 'jpt', model_id: 'gpt-6.3-astra', max_context_length: 1000000 },
      ] }))
    }) as typeof fetch
    const out: any = await vilaoModels(key, f)
    expect(out.data).toHaveLength(1)
    expect(out.data[0].context_length).toBe(872000)
    expect(out.data[0].pricing.prompt * 1e6).toBeCloseTo(0.032)
    expect(out.data[0].pricing.completion * 1e6).toBeCloseTo(0.16)
    expect(out.data[0].capabilities).toEqual({ tools: true, vision: true })
    expect(asked[0]).toMatch(/^https:\/\/vilao\.ai\/api\/v1\/llm\/marketplace\/models\?.*search=gpt-6\.3-astra/)
    expect(asked).toHaveLength(1)
  })

  it('streams a file kept on this computer to the phone (with the secret only), never anything else', async () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'files-'))
    fs.writeFileSync(path.join(dir, 'Orbitra.ipa'), 'IPA-BYTES')
    const srv = createServer('s'.repeat(40), { route: async () => ({ status: 404, body: {} }), file: async (p) => p === '/files/abc' ? { path: path.join(dir, 'Orbitra.ipa'), name: 'Orbitra.ipa' } : undefined })
    await new Promise<void>((r) => srv.server.listen(0, r))
    const port = (srv.server.address() as any).port
    const get = (p: string, headers: Record<string, string> = {}) => new Promise<{ status: number; headers: http.IncomingHttpHeaders; body: string }>((resolve) => {
      http.get({ port, path: p, headers }, (res) => { let b = ''; res.on('data', (c) => (b += c)); res.on('end', () => resolve({ status: res.statusCode!, headers: res.headers, body: b })) })
    })
    const ok = await get('/files/abc', { 'x-rocket-secret': 's'.repeat(40) })
    expect(ok.status).toBe(200)
    expect(ok.body).toBe('IPA-BYTES')
    expect(String(ok.headers['content-disposition'])).toContain('Orbitra.ipa')
    expect((await get('/files/abc')).status).toBe(401)
    srv.server.close()
  })
})
