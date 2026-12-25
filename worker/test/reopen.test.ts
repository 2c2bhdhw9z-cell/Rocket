import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'
import { startApp, money } from './helpers.js'
import type { ModelClient } from '../src/ai/harness.js'

describe('the phone comes back after the app was closed mid-run (19 Dec: the chat came back empty)', () => {
  it('reads the chat as this computer has it and the runs still going; keeps crash reports; serves a sent file', async () => {
    let release: () => void = () => {}
    const gate = new Promise<void>((r) => { release = r })
    const turns: (() => any)[] = [
      () => ({ calls: [{ name: 'bash', input: { command: 'printf IPA > app.ipa' } }] }),
      () => ({ calls: [{ name: 'send_file', input: { path: 'app.ipa', name: 'Orbitra.ipa' } }] }),
      () => ({ text: 'Here it is.' }),
    ]
    let i = 0
    const model: ModelClient = {
      id: 'm', contextWindow: 200_000, price: { input: 1, output: 1 },
      async step() {
        if (i === 0) await gate
        const r = turns[i++]?.() ?? { text: 'Done.' }
        const calls = (r.calls ?? []).map((c: any, k: number) => ({ id: `c${i}-${k}`, ...c }))
        return { text: r.text ?? '', toolCalls: calls, usage: { input: 100, output: 20, cacheRead: 0, cacheWrite: 0 }, finish: calls.length ? 'tool_calls' : 'stop' } as any
      },
    }
    const t = await startApp({ model: () => model, localCommands: true })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', messageId: 'm-owner-1', message: 'build it', ...money })
    for (let k = 0; k < 200 && !(await t.call('GET', '/jobs')).body.jobs.length; k++) await new Promise((r) => setTimeout(r, 10))
    const running = (await t.call('GET', '/jobs')).body.jobs
    expect(running[0]).toMatchObject({ id: q.body.jobId, slug: 'demo', threadId: 'demo' })
    // The owner's message is on this computer straight away, before the run ends.
    let texts: string[] = []
    for (let k = 0; k < 200 && !texts.includes('build it'); k++) { texts = (await t.call('GET', '/threads/demo')).body.messages.map((m: any) => m.text); await new Promise((r) => setTimeout(r, 10)) }
    expect(texts).toContain('build it')
    expect((await t.call('GET', '/jobs')).body.jobs).toHaveLength(1)
    release()
    const done = await t.waitFor(q.body.jobId)
    expect(done.type).toBe('done')
    expect(done.files).toEqual([expect.objectContaining({ name: 'Orbitra.ipa', size: 3 })])
    const saved = (await t.call('GET', '/threads/demo')).body.messages.at(-1)
    expect(saved.files[0].name).toBe('Orbitra.ipa')
    const r = await fetch(`http://127.0.0.1:${t.port}/files/${done.files[0].id}`, { headers: { 'x-rocket-secret': 's3cret' } })
    expect(await r.text()).toBe('IPA')
    expect((await t.call('GET', '/jobs')).body.jobs).toEqual([])
    expect((await t.call('POST', '/diagnostics', { reports: ['{"crashDiagnostics":[]}'] })).body.saved).toBe(1)
    expect(fs.readdirSync(path.join(t.root, 'bc', 'diagnostics')).length).toBe(1)
    // Delete all my data takes the crash reports too.
    expect((await t.call('POST', '/data/wipe', { confirm: 'DELETE' })).status).toBe(200)
    expect(fs.existsSync(path.join(t.root, 'bc', 'diagnostics'))).toBe(false)
    t.close()
  })
})
