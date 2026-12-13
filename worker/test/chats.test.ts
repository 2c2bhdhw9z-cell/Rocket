import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { startApp, scripted, money, show, env } from './helpers.js'

describe('chats', () => {
  it('continue in a new chat carries a summary, links both chats and records the cost', async () => {
    const t = await startApp({ model: () => scripted([() => ({ text: 'Goals: a score app.\nDecisions: green buttons.' })]) })
    const r = await t.call('POST', '/chats/continue', { slug: 'demo', fromThread: 'demo', history: [{ role: 'user', content: 'Make a score app' }, { role: 'assistant', content: 'Built it.' }], ...money })
    expect(r.status).toBe(200)
    expect(r.body.summary).toMatch(/green buttons/)
    const list = await t.call('GET', '/projects/demo/chats')
    const first = list.body.chats.find((c: any) => c.id === 'demo')
    const next = list.body.chats.find((c: any) => c.id === r.body.threadId)
    expect(first.continued_in).toBe(r.body.threadId)
    expect(next.continued_from).toBe('demo')
    const thread = show(t.dataBare, `HEAD:threads/${r.body.threadId}/1.jsonl`)
    expect(thread).toMatch(/Continued from/)
    expect(show(t.dataBare, 'HEAD:threads/demo/1.jsonl')).toMatch(/Continued in/)
    t.close()
  })

  it('a fork gets its own copy of the app; building there never touches the main app', async () => {
    const t = await startApp({ model: () => scripted([
      () => ({ calls: [{ name: 'write_file', input: { path: 'fork.txt', content: 'only in the fork\n' } }] }),
      () => ({ text: 'Added it in the fork.' }),
    ]) })
    const r = await t.call('POST', '/chats/fork', { slug: 'demo', fromThread: 'demo', at: new Date().toISOString(), messages: [{ role: 'owner', text: 'Make a score app' }, { role: 'assistant', text: 'Built it.' }] })
    expect(r.status).toBe(200)
    expect(r.body.branch).toMatch(/^rocket-fork-/)
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: r.body.threadId, message: 'add fork.txt', ...money })
    const done = await t.waitFor(q.body.jobId)
    expect(done.type).toBe('done')
    expect(show(t.projBare, `${r.body.branch}:fork.txt`)).toContain('only in the fork')
    expect(() => show(t.projBare, 'main:fork.txt')).toThrow()
    const head = execFileSync('git', ['rev-parse', '--abbrev-ref', 'HEAD'], { cwd: `${t.root}/bc/projects/demo`, env }).toString().trim()
    expect(head).toBe('main')
    t.close()
  })

  it('compact sums up the older part in place and remembers where it stops', async () => {
    const t = await startApp({ model: () => scripted([() => ({ text: 'Goals: a score app. Decided: green.' })]) })
    const r = await t.call('POST', '/chats/compact', { slug: 'demo', threadId: 'demo', throughId: 'a1b2c3d4-0000-4000-8000-000000000001', history: [{ role: 'user', content: 'Make a score app' }, { role: 'assistant', content: 'Built it.' }], ...money })
    expect(r.status).toBe(200)
    expect(r.body.summary).toMatch(/green/)
    const first = (await t.call('GET', '/projects/demo/chats')).body.chats.find((c: any) => c.id === 'demo')
    expect(first.compact_summary).toMatch(/score app/)
    expect(first.compacted_through).toBe('a1b2c3d4-0000-4000-8000-000000000001')
    t.close()
  })

  it('hide keeps taken-back messages out of the chat', async () => {
    const t = await startApp({ model: () => scripted([]) })
    const r = await t.call('POST', '/chats/hide', { slug: 'demo', threadId: 'demo', ids: ['a1b2c3d4-0000-4000-8000-000000000002'] })
    expect(r.status).toBe(200)
    const first = (await t.call('GET', '/projects/demo/chats')).body.chats.find((c: any) => c.id === 'demo')
    expect(first.hidden).toEqual(['a1b2c3d4-0000-4000-8000-000000000002'])
    t.close()
  })

  it('a chat reply reports the real token count for the context meter', async () => {
    const t = await startApp({ model: () => scripted([() => ({ text: 'Hi.' })]) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'hello', ...money })
    const done = await t.waitFor(q.body.jobId)
    expect(done.contextTokens).toBe(120)
    t.close()
  })

  it('Plan Mode reads and plans but changes nothing; Implement then builds', async () => {
    const seen: string[] = []
    const t = await startApp({ model: () => scripted([
      (inp: any) => { seen.push(inp.tools.map((x: any) => x.name).join(',')); return { calls: [{ name: 'write_file', input: { path: 'plan.txt', content: 'no\n' } }] } },
      () => ({ text: 'Added it.' }),
    ]) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'add plan.txt', planOnly: true, ...money })
    const done = await t.waitFor(q.body.jobId)
    expect(done.type).toBe('done')
    expect(done.plan).toBe(true)
    expect(done.commitSha).toBeUndefined()
    expect(seen[0]).not.toMatch(/write_file|delete_file|run_command/)
    expect(() => show(t.projBare, 'main:plan.txt')).toThrow()
    const q2 = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'Implement the plan above.', ...money })
    const d2 = await t.waitFor(q2.body.jobId)
    expect(d2.commitSha).toBeTruthy()
    expect(show(t.projBare, 'main:plan.txt')).toContain('no')
    t.close()
  })

  it('steering reaches the running agent at the next step without stopping it', async () => {
    let release: () => void = () => {}
    const gate = new Promise<void>((r) => { release = r })
    const seen: string[] = []
    const t = await startApp({ model: () => ({
      id: 'fake', price: { input: 3, output: 15 }, contextWindow: 200_000,
      async step(input: any) {
        seen.push(input.messages.filter((m: any) => m.role === 'user').map((m: any) => m.text).join(' | '))
        if (seen.length === 1) { await gate; return { text: '', toolCalls: [{ id: 'c1', name: 'list_files', input: {} }], usage: { input: 10, output: 1, cacheRead: 0, cacheWrite: 0 }, finish: 'tool_calls' } }
        return { text: 'Made it blue.', toolCalls: [], usage: { input: 10, output: 1, cacheRead: 0, cacheWrite: 0 }, finish: 'stop' }
      },
    }) as any })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'make a button', ...money })
    for (let k = 0; k < 100 && !seen.length; k++) await new Promise((r) => setTimeout(r, 10))
    const s = await t.call('POST', `/jobs/${q.body.jobId}/steer`, { text: 'make it blue', threadId: 'demo' })
    expect(s.status).toBe(200)
    release()
    const done = await t.waitFor(q.body.jobId)
    expect(done.type).toBe('done')
    expect(seen[1]).toMatch(/steering.*make it blue/)
    expect(t.events.some((e: any) => e.type === 'progress' && e.event?.type === 'steered')).toBe(true)
    expect(show(t.dataBare, 'HEAD:threads/demo/1.jsonl')).toMatch(/Steering: make it blue/)
    const late = await t.call('POST', `/jobs/${q.body.jobId}/steer`, { text: 'too late' })
    expect(late.status).toBe(409)
    t.close()
  })
})
