import { describe, it, expect } from 'vitest'
import { startApp, scripted, money } from './helpers.js'
import type { ModelClient } from '../src/ai/harness.js'

describe('needs you, seen from the background check-in', () => {
  it('a job waiting on an approval says so in GET /jobs/:id until it is answered', async () => {
    const t = await startApp({ model: () => scripted([() => ({ calls: [{ name: 'write_file', input: { path: 'a.txt', content: 'hi' } }] })]) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'add a file', askFirst: true, ...money })
    let ask: any
    for (let k = 0; k < 200 && !ask; k++) { ask = t.events.find((e: any) => e.type === 'needs_answer'); if (!ask) await new Promise((r) => setTimeout(r, 10)) }
    expect(ask).toBeTruthy()
    const j = await t.call('GET', `/jobs/${q.body.jobId}`)
    expect(j.body.waiting).toMatchObject({ requestId: ask.requestId, actionHash: ask.actionHash, action: 'write file', deletesData: false })
    // Approve from the Lock Screen (after Face ID on the phone).
    const a = await t.call('POST', `/approvals/${ask.requestId}`, { approve: true, actionHash: ask.actionHash, fromLockScreen: true })
    expect(a.status).toBe(200)
    const done = await t.waitFor(q.body.jobId)
    expect(done.type).toBe('done')
    expect((await t.call('GET', `/jobs/${q.body.jobId}`)).body.waiting).toBeUndefined()
    t.close()
  })

  it('Stop ends a job waiting on an approval, and the next job in the project still runs', async () => {
    const t = await startApp({ model: () => scripted([() => ({ calls: [{ name: 'write_file', input: { path: 'a.txt', content: 'hi' } }] })]) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'add a file', askFirst: true, ...money })
    for (let k = 0; k < 200 && !t.events.some((e: any) => e.type === 'needs_answer'); k++) await new Promise((r) => setTimeout(r, 10))
    await t.call('POST', `/jobs/${q.body.jobId}/stop`)
    expect((await t.waitFor(q.body.jobId)).message).toBe('Stopped.')
    const next = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'say hi', ...money })
    expect((await t.waitFor(next.body.jobId)).type).toBe('done')
    t.close()
  })

  it('Stop ends an AI call that is still thinking, instead of waiting for (and paying for) its reply', async () => {
    let gotSignal = false
    const thinking: ModelClient = {
      id: 'slow', price: { input: 3, output: 15 }, contextWindow: 200_000,
      step: (input) => new Promise((_, reject) => {
        gotSignal = !!input.signal
        input.signal?.addEventListener('abort', () => reject(new Error('stopped by owner')))
      }),
    }
    const t = await startApp({ model: () => thinking })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'think hard', ...money })
    for (let k = 0; k < 200 && !gotSignal; k++) await new Promise((r) => setTimeout(r, 10))
    expect(gotSignal).toBe(true)
    await t.call('POST', `/jobs/${q.body.jobId}/stop`)
    expect((await t.waitFor(q.body.jobId)).message).toBe('Stopped.')
    t.close()
  })

  it('a finished job reads as done in GET /jobs/:id even when the run paused, with how it ended as result', async () => {
    const t = await startApp({ model: () => scripted([() => ({ text: 'hi' })]) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'say hi', ...money })
    await t.waitFor(q.body.jobId)
    const j = (await t.call('GET', `/jobs/${q.body.jobId}`)).body
    expect(j.status).toBe('done')
    expect(j.result).toBe('done')
    expect(j.text).toBe('hi')
    t.close()
  })
})
