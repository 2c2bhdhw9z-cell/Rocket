import { describe, it, expect } from 'vitest'
import { withBackup, switchable } from '../src/ai/backup.js'
import { oneProviderDrawer } from '../src/features/pictures.js'
import { startApp, scripted, money } from './helpers.js'
import type { ModelClient } from '../src/ai/harness.js'

const reply = (text: string) => ({ text, toolCalls: [], usage: { input: 1, output: 1, cacheRead: 0, cacheWrite: 0 }, finish: 'stop' as const })
function client(id: string, fail?: any): ModelClient & { calls: number } {
  const c = { id, price: { input: 1, output: 1 }, calls: 0, async step() { c.calls++; if (fail) throw fail; return reply(id) } }
  return c as any
}

describe('backup AI connection', () => {
  it('a busy or down main connection switches the turn to the backup and stays there', async () => {
    const main = client('main', Object.assign(new Error('Service Unavailable'), { statusCode: 503 }))
    const backup = client('backup')
    const why: string[] = []
    const m = withBackup(main, backup, (w) => why.push(w))
    expect((await m.step({} as any)).text).toBe('backup')
    expect((await m.step({} as any)).text).toBe('backup')
    expect(main.calls).toBe(1)
    expect(m.id).toBe('backup')
    expect(why).toHaveLength(1)
  })

  it('a bad request is a real error, not a reason to switch', async () => {
    const m = withBackup(client('main', Object.assign(new Error('bad'), { statusCode: 400 })), client('backup'))
    await expect(m.step({} as any)).rejects.toThrow('bad')
    expect(switchable({ statusCode: 401 })).toBe(true)
    expect(switchable({ statusCode: 429, data: { error: { type: 'insufficient_balance' } } })).toBe(true)
    expect(switchable(new Error('fetch failed'))).toBe(true)
    expect(switchable(new Error('a bug'))).toBe(false)
  })

  it('no backup set: the main connection only', () => {
    const main = client('main')
    expect(withBackup(main, undefined)).toBe(main)
  })
})

describe('planning and picture models', () => {
  it('plans use the planning model; builds keep the builder', async () => {
    const ids: string[] = []
    const t = await startApp({ model: () => scripted([]), makeModel: (_c: any, id: string) => { ids.push(id); return scripted([() => ({ text: 'ok' })]) } } as any)
    await t.waitFor((await t.call('POST', '/plan', { slug: 'demo', message: 'plan it', model: { id: 'builder-x' }, planner: { id: 'planner-y' }, ...money })).body.jobId)
    expect(ids).toContain('planner-y')
    expect(ids).not.toContain('builder-x')
    ids.length = 0
    await t.waitFor((await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'make it', model: { id: 'builder-x' }, planner: { id: 'planner-y' }, ...money })).body.jobId)
    expect(ids).toContain('builder-x')
    expect(ids).not.toContain('planner-y')
    t.close()
  })

  it('the picture model and its prices come from the owner\'s pick', async () => {
    let sent: any
    const PNG = Buffer.from('89504e470d0a1a0a0000000d49484452', 'hex')
    const fake = (async (_u: string, init: any) => { sent = JSON.parse(init.body); return new Response(JSON.stringify({ data: [{ b64_json: PNG.toString('base64') }], usage: { input_tokens: 1000, output_tokens: 1000 } }), { status: 200 }) }) as unknown as typeof fetch
    const r = await oneProviderDrawer(fake)('x', { id: 'flux-3', price: { input: 2, output: 4 } })
    expect(sent.model).toBe('flux-3')
    expect(r.model).toBe('flux-3')
    expect(r.usd).toBeCloseTo(1000 * 2 / 1e6 + 1000 * 4 / 1e6, 6)
  })
})
