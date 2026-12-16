import { describe, it, expect } from 'vitest'
import * as fs from 'node:fs'
import { aiSdkClient, describeServiceFailure, isTransientError, ONEPROVIDER_ANTHROPIC } from '../src/ai/providers.js'
import { startApp, scripted, bareRepo, show, money } from './helpers.js'

const price = { input: 0.1, output: 0.5 }
const ask = { system: 's', messages: [{ role: 'user' as const, text: 'Clone my Continuum- repo.' }], tools: [], maxTokens: 32000 }
const down = () => new Response(JSON.stringify({ type: 'error', error: { type: 'server_error', message: 'Service temporarily unavailable; retry later' } }), { status: 503, headers: { 'content-type': 'application/json' } })
const ok = () => new Response([
  ['message_start', { type: 'message_start', message: { id: 'x', type: 'message', role: 'assistant', model: 'm', content: [], stop_reason: null, usage: { input_tokens: 1, output_tokens: 0 } } }],
  ['content_block_start', { type: 'content_block_start', index: 0, content_block: { type: 'text', text: '' } }],
  ['content_block_delta', { type: 'content_block_delta', index: 0, delta: { type: 'text_delta', text: 'ok' } }],
  ['content_block_stop', { type: 'content_block_stop', index: 0 }],
  ['message_delta', { type: 'message_delta', delta: { stop_reason: 'end_turn' }, usage: { output_tokens: 1 } }],
  ['message_stop', { type: 'message_stop' }],
].map(([n, e]) => `event: ${n}\ndata: ${JSON.stringify(e)}\n\n`).join(''), { status: 200, headers: { 'content-type': 'text/event-stream' } })

describe('OneProvider hiccups', () => {
  it('sends Claude Haiku 5.5 at Max exactly as Anthropic documents (model id, output_config.effort)', async () => {
    const bodies: any[] = []
    const fetch = (async (_u: any, init: any) => { bodies.push(JSON.parse(String(init.body))); return ok() }) as typeof globalThis.fetch
    await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-haiku-5-5', price, 1_000_000, 'max', fetch).step(ask as any)
    expect(bodies[0]).toMatchObject({ model: 'claude-haiku-5-5', output_config: { effort: 'max' }, stream: true, max_tokens: 32000 })
    // Haiku 5.5 thinks anyway; "summarized" has it send what it thought, for the reply's Thought rows.
    expect(bodies[0].thinking).toEqual({ type: 'adaptive', display: 'summarized' })
  })

  it('tries a 503 again by itself, waiting 1s, 2s, 4s between tries', async () => {
    let n = 0; const waits: number[] = []
    const fetch = (async () => (++n < 3 ? down() : ok())) as typeof globalThis.fetch
    const r = await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-haiku-5-5', price, undefined, 'max', fetch, async (ms) => { waits.push(ms) }).step(ask as any)
    expect(r.text).toBe('ok')
    expect(n).toBe(3)
    expect(waits.map((w) => Math.round(w / 1000))).toEqual([1, 2])
  })

  it('gives up after five tries and says which model, what the service said and how many tries', async () => {
    let n = 0
    const fetch = (async () => { n++; return down() }) as typeof globalThis.fetch
    const err: any = await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-haiku-5-5', price, undefined, 'max', fetch, async () => {}).step(ask as any).catch((e) => e)
    expect(n).toBe(5)
    expect(err.statusCode).toBe(503)
    const said = describeServiceFailure(err, 'claude-haiku-5-5')!
    expect(said).toContain('claude-haiku-5-5')
    expect(said).toContain('after 5 tries')
    expect(said).toContain('error 503')
    expect(said).toContain('Service temporarily unavailable; retry later')
    expect(said).toMatch(/key and this chat are fine/)
  })

  it('gives up on a stream that goes quiet and tries again, instead of hanging the job', async () => {
    let n = 0
    const silent = (signal: AbortSignal) => new Response(new ReadableStream({ start(c) { signal?.addEventListener('abort', () => c.error(new Error('aborted'))) } }), { status: 200, headers: { 'content-type': 'text/event-stream' } })
    const fetch = (async (_u: any, init: any) => (++n === 1 ? silent(init.signal) : ok())) as typeof globalThis.fetch
    const r = await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-haiku-5-5', price, undefined, 'max', fetch, async () => {}, { firstMs: 60, gapMs: 60 }).step(ask as any)
    expect(r.text).toBe('ok')
    expect(n).toBe(2)
  })

  it('does not retry a bad request, a refused key or an empty balance', async () => {
    for (const [status, body] of [[400, { type: 'error', error: { type: 'invalid_request_error', message: 'bad' } }], [401, { type: 'error', error: { type: 'authentication_error', message: 'Invalid API key' } }], [429, { type: 'error', error: { type: 'insufficient_balance', code: 'insufficient_quota', message: 'Top up' } }]] as const) {
      let n = 0
      const fetch = (async () => { n++; return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } }) }) as typeof globalThis.fetch
      await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-haiku-5-5', price, undefined, undefined, fetch, async () => {}).step(ask as any).catch(() => undefined)
      expect(n).toBe(1)
    }
    expect(isTransientError({ statusCode: 429, responseHeaders: { 'x-should-retry': 'false' } })).toBe(false)
    expect(isTransientError({ statusCode: 429, data: { error: { type: 'rate_limit_error' } } })).toBe(true)
  })

  it('a job that hits a lasting 503 fails with the plain message, not "Service temporarily unavailable"', async () => {
    const err = Object.assign(new Error('Service temporarily unavailable; retry later'), { statusCode: 503, rocketTries: 5 })
    const t = await startApp({ model: () => ({ id: 'claude-haiku-5-5', price, async step() { throw err } }) as any })
    const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'Clone my Continuum- repo.', model: { id: 'claude-haiku-5-5', effort: 'max' }, ...money })
    const done = await t.waitFor(r.body.jobId)
    expect(done.type).toBe('failed')
    expect(done.message).toMatch(/OneProvider couldn't run claude-haiku-5-5 after 5 tries: error 503/)
    expect(done.message).toMatch(/Try again in a minute, or pick another model/)
    t.close()
  })
})

describe('cloning "Continuum-"', () => {
  it('finds the repo from a name with a trailing dash and copies it', async () => {
    const t = await startApp({ repoListWaitMs: 50, listRepos: async () => ['me/rocket-data', 'me/rocket-p-demo', 'me/Continuum-', 'me/ContinuumSym', 'me/MAIPA-G'], model: () => scripted([
      () => ({ calls: [{ name: 'clone_repo', input: { repo: 'Continuum-' } }] }),
      () => ({ text: 'Copied.' }),
    ]) })
    bareRepo(t.root, 'me', 'Continuum-', { 'README.md': '# Continuum\n' })
    const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'Clone my Continuum- repo.', ...money })
    const done = await t.waitFor(r.body.jobId)
    expect(done.type).toBe('done')
    expect(show(t.projBare, 'HEAD:Continuum-/README.md')).toContain('# Continuum')
    t.close()
  })
})

describe('the model knows which model it is', () => {
  it('puts the chosen model name and provider in the system prompt, whatever the model', async () => {
    const seen: string[] = []
    const t = await startApp({ model: () => scripted([(input: any) => { seen.push(input.system); return { text: 'GPT-6.2 Sol.' } }]) })
    const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'What model are you?', model: { id: 'gpt-6-2-sol', name: 'GPT-6.2 Sol' }, connection: { id: 'oneprovider-openai', preset: 'oneprovider', protocol: 'openai', baseURL: 'https://api.oneprovider.dev/v1' }, ...money })
    expect((await t.waitFor(r.body.jobId)).type).toBe('done')
    expect(seen[0]).toContain('picked GPT-6.2 Sol (model id gpt-6-2-sol) through OneProvider')
    expect(seen[0]).toContain("I'm GPT-6.2 Sol, through OneProvider")
    // Plain facts only: no "overrides who you are" wording for a model to argue with.
    expect(seen[0]).not.toContain('overrides')
    expect(seen[0]).toContain('Earlier replies in this chat may have come from other models')
    expect(seen[0]).toContain('Never send the owner to another tool')
    expect(seen[0]).toContain('Always reply in the language the owner writes in')
    t.close()
  })
})

describe('switching from a GPT chat to Claude partway', () => {
  it('sends the earlier tool calls and results as valid Anthropic blocks', async () => {
    const bodies: any[] = []
    const fetch = (async (_u: any, init: any) => { bodies.push(JSON.parse(String(init.body))); return ok() }) as typeof globalThis.fetch
    const history = [
      { role: 'user', provenance: 'owner', text: 'Clone my Continuum- repo.' },
      { role: 'assistant', text: '', toolCalls: [{ id: 'call_Zq81XyAbC', name: 'list_repos', input: { query: 'Continuum-' } }] },
      { role: 'tool', toolCallId: 'call_Zq81XyAbC', toolName: 'list_repos', result: '1 repository: me/Continuum-', isError: false },
      { role: 'assistant', text: 'Found it.', toolCalls: [{ id: 'fc_0a1b|call_2', name: 'clone_repo', input: { repo: 'Continuum-' } }] },
      { role: 'tool', toolCallId: 'fc_0a1b|call_2', toolName: 'clone_repo', result: 'Copied me/Continuum-', isError: false },
      { role: 'assistant', text: 'Cloned.' },
      { role: 'user', provenance: 'owner', text: 'What model are you?' },
    ]
    const tools = [{ name: 'list_repos', description: 'd', input: { type: 'object', properties: {} } }, { name: 'clone_repo', description: 'd', input: { type: 'object', properties: { repo: { type: 'string' } } } }]
    await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-opus-5-5', price, undefined, 'medium', fetch).step({ system: 's', messages: history as any, tools: tools as any, maxTokens: 8000 })
    const b = bodies[0]
    fs.writeFileSync('/tmp/switch-body.json', JSON.stringify(b, null, 1))
    // Anthropic: every tool_use id must match ^[a-zA-Z0-9_-]+$ and be answered by a tool_result with the same id in the next user turn.
    const uses: string[] = []; const results: string[] = []
    for (const m of b.messages) for (const c of Array.isArray(m.content) ? m.content : []) { if (c.type === 'tool_use') uses.push(c.id); if (c.type === 'tool_result') results.push(c.tool_use_id) }
    expect(uses.length).toBe(2)
    for (const id of uses) expect(id).toMatch(/^[a-zA-Z0-9_-]+$/)
    expect(results).toEqual(uses)
    for (const m of b.messages) expect(Array.isArray(m.content) ? m.content.length : String(m.content).length).toBeGreaterThan(0)
    expect(b.messages.map((m: any) => m.role)).toEqual(['user', 'assistant', 'user', 'assistant', 'user', 'assistant', 'user'])
  })
})

describe('switching model mid-chat', () => {
  it('each message goes out with the model picked for it, and the model is told its new name', async () => {
    const sent: { model: string; system: string }[] = []
    const fetch = (async (_u: any, init: any) => {
      const b = JSON.parse(String(init.body))
      sent.push({ model: b.model, system: typeof b.system === 'string' ? b.system : JSON.stringify(b.system ?? b.messages?.[0]) })
      return new Response(['data: ' + JSON.stringify({ id: 'x', object: 'chat.completion.chunk', created: 0, model: 'm', choices: [{ index: 0, delta: { role: 'assistant', content: 'ok' }, finish_reason: null }] }) + '\n\n', 'data: ' + JSON.stringify({ id: 'x', object: 'chat.completion.chunk', created: 0, model: 'm', choices: [{ index: 0, delta: {}, finish_reason: 'stop' }], usage: { prompt_tokens: 1, completion_tokens: 1, total_tokens: 2 } }) + '\n\n', 'data: [DONE]\n\n'].join(''), { status: 200, headers: { 'content-type': 'text/event-stream' } })
    }) as typeof globalThis.fetch
    const t = await startApp({ model: () => { throw new Error('unused') }, makeModel: (c, id, p, ctx, effort) => aiSdkClient(c, id, p, ctx, effort, fetch) })
    const openai = { id: 'oneprovider-openai', preset: 'oneprovider', protocol: 'openai', baseURL: 'https://api.oneprovider.dev/v1' }
    for (const [id, name] of [['qwen3.8-max', 'Qwen 3.8 Max'], ['glm-5.4', 'GLM 5.4']]) {
      const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'What model are you?', model: { id, name }, connection: openai, ...money })
      expect((await t.waitFor(r.body.jobId)).type).toBe('done')
    }
    expect(sent.map((s) => s.model)).toEqual(['qwen3.8-max', 'glm-5.4'])
    expect(sent[0].system).toContain('picked Qwen 3.8 Max (model id qwen3.8-max)')
    expect(sent[1].system).toContain('picked GLM 5.4 (model id glm-5.4)')
    expect(sent[1].system).not.toContain('Qwen')
    t.close()
  })
})

describe('reading a cloned repository', () => {
  it('finds files in a copied-in folder however the model wrote the path, and never shows the build computer\'s own folders', async () => {
    const { FileTools } = await import('../src/ai/tools.js')
    const nodefs = await import('node:fs'); const nodepath = await import('node:path'); const os = await import('node:os')
    const root = nodefs.mkdtempSync(nodepath.join(os.tmpdir(), 'ft-'))
    nodefs.mkdirSync(nodepath.join(root, 'Continuum-/src/core'), { recursive: true })
    nodefs.writeFileSync(nodepath.join(root, 'Continuum-/README.md'), '# Continuum')
    nodefs.writeFileSync(nodepath.join(root, 'Continuum-/src/core/cpu.rs'), 'fn cpu() {}')
    const ft = new FileTools(root)
    expect(await ft.read('Continuum-/README.md')).toContain('# Continuum')
    expect(await ft.read('src/core/cpu.rs')).toContain('fn cpu')            // folder left off
    expect(await ft.read('Continuum/src/core/cpu.rs')).toContain('fn cpu')   // dash left off
    expect(await ft.read('continuum-/readme.md')).toContain('# Continuum')   // any case
    expect(await ft.read(`${root}/Continuum-/README.md`)).toContain('# Continuum') // the project's own absolute folder
    expect(await ft.list('Continuum-/')).toBe('Continuum-/README.md\nContinuum-/src/core/cpu.rs')
    const err: any = await ft.read('Continuum-/src/missing.rs').catch((e) => e)
    expect(err.message).toMatch(/There is no file Continuum-\/src\/missing.rs in the project/)
    expect(err.message).not.toContain(root)
    const dirErr: any = await ft.list('Nope').catch((e) => e)
    expect(dirErr.message).toMatch(/Folders here: Continuum-/)
    expect(dirErr.message).not.toContain(root)
  })
})

describe('summing up earlier messages', () => {
  it('does not fire at 12% of a 1M window, pages big files, and runs once (not every step) when it does fire', async () => {
    const { runTurn, capToolResult } = await import('../src/ai/harness.js')
    const { toolsFor } = await import('../src/ai/tools.js')
    const { Budget } = await import('../src/ai/spending.js')
    const mk = (win: number, calls: number) => {
      let i = 0
      return { id: 'fake', price: { input: 0.1, output: 0.5 }, contextWindow: win,
        async step(input: any) {
          const summarising = input.tools.length === 0
          if (summarising) return { text: 'A short summary.', toolCalls: [], usage: { input: 1, output: 1, cacheRead: 0, cacheWrite: 0 }, finish: 'stop' as const }
          i++
          return i <= calls ? { text: '', toolCalls: [{ id: 'c' + i, name: 'read_file', input: { path: 'big.txt' } }], usage: { input: 1, output: 1, cacheRead: 0, cacheWrite: 0 }, finish: 'tool_calls' as const }
            : { text: 'Done.', toolCalls: [], usage: { input: 1, output: 1, cacheRead: 0, cacheWrite: 0 }, finish: 'stop' as const }
        } }
    }
    const big = 'x'.repeat(400_000)
    const run = async (win: number, calls: number) => {
      const events: any[] = []
      await runTurn({ system: '', protectedParts: [], history: [{ role: 'user', provenance: 'owner', text: 'read it' }], tools: toolsFor('build'), model: mk(win, calls) as any,
        budget: new Budget(0, 1000), execute: async () => big, onEvent: (e) => events.push(e), maxTurns: 60 })
      return events.filter((e) => e.type === 'compacted').length
    }
    expect(await run(1_050_000, 8)).toBe(0)            // 8 whole-file reads: tool results are cut, and 840K is far away
    expect(await run(100_000, 40)).toBeLessThanOrEqual(8) // a small window may sum up, but not on every one of 40 steps
    expect(capToolResult('y'.repeat(100_000))).toMatch(/cut off after 60000 of 100000/)
    const { FileTools } = await import('../src/ai/tools.js')
    const nodefs = await import('node:fs'); const nodepath = await import('node:path'); const os = await import('node:os')
    const root = nodefs.mkdtempSync(nodepath.join(os.tmpdir(), 'ft-'))
    nodefs.writeFileSync(nodepath.join(root, 'big.txt'), 'a'.repeat(130_000))
    const ft = new FileTools(root)
    const first = await ft.read('big.txt')
    expect(first).toContain('call read_file again with from: 60000')
    const last = await ft.read('big.txt', 120_000)
    expect(last).toContain('characters 120000-130000 of 130000: the end')
  })
})
