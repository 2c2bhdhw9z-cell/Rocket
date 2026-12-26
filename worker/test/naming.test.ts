import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { startApp, scripted, money, show, env } from './helpers.js'
import { cleanName, firstSentence, namingText, parseNames, splitNote, versionLabel } from '../src/features/naming.js'
import type { ModelClient } from '../src/ai/harness.js'

/** The light calls (no tools) answer with `names`; the builder follows its script. */
function namer(names: (system: string, text: string) => string, build: () => ModelClient = () => scripted([])): () => ModelClient {
  return () => {
    const b = build()
    return { ...b, async step(i) {
      if (/write names for|line for an app's history/.test(i.system)) return { text: names(i.system, i.messages.map((m) => (m as any).text).join('\n')), toolCalls: [], usage: { input: 100, output: 20, cacheRead: 0, cacheWrite: 0 }, finish: 'stop' }
      return b.step(i)
    } }
  }
}
const subjects = (bare: string) => execFileSync('git', ['--git-dir', bare, 'log', '--pretty=%s'], { env }).toString().trim().split('\n')
const PELICAN = 'Make a single self-contained HTML file with a 3D pelican riding a bike at sunset.'

describe('names (25 Dec: a pelican on a bike was called "Single Self Contained")', () => {
  it('the AI names the app and the chat from what was asked, and the cost is recorded', async () => {
    let sent = ''
    const t = await startApp({ model: namer((_, text) => { sent = text; return 'IDEA: yes\nAPP: **Pelican Riding a Bike**\nCHAT: "Build a pelican riding a bike."' }) })
    const r = await t.call('POST', '/names', { messages: [{ role: 'user', content: PELICAN }], taken: ['Tip Calculator'], ...money })
    expect(r.status).toBe(200)
    expect(r.body).toMatchObject({ app: 'Pelican Riding a Bike', chat: 'Build a pelican riding a bike', idea: true })
    expect(r.body.costUsd).toBeGreaterThan(0)
    expect(sent).toContain('Tip Calculator')
    await expect.poll(() => show(t.dataBare, 'HEAD')).toContain('"job":"names"')
    t.close()
  })

  it('a chat in an app that has its name can say it; an app without one is never guessed', async () => {
    expect(namingText([{ role: 'user', text: 'Get up to date with the whole repo.' }], [], 'Continuum')).toContain('Continuum')
    expect(namingText([{ role: 'user', text: 'hi' }])).not.toContain('app-this-chat-is-in')
  })

  it('no answer, or one that is no name, is an error the phone can ignore; the owner sees nothing', async () => {
    const t = await startApp({ model: namer(() => "I'm sorry, I can't help with that.") })
    expect((await t.call('POST', '/names', { messages: [{ role: 'user', content: 'x' }], ...money })).status).toBe(502)
    expect((await t.call('POST', '/names', { messages: [], ...money })).status).toBe(400)
    // Over the spending limit: not asked at all.
    expect((await t.call('POST', '/names', { messages: [{ role: 'user', content: 'x' }], ...money, capUsd: 0.001 })).status).toBe(502)
    t.close()
  })

  it('a saved change is called what changed, not the first words of the request', async () => {
    const build = () => scripted([
      () => ({ calls: [{ name: 'write_file', input: { path: 'bike.txt', content: 'red\n' } }] }),
      () => ({ text: "Done! The pelican's bike is red now." }),
    ])
    const t = await startApp({ model: namer(() => "Made the pelican's bike red.", build) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'ok so like can you maybe make it red', ...money })
    const done = await t.waitFor(q.body.jobId)
    expect(done.type).toBe('done')
    expect(subjects(t.projBare)[0]).toBe("Made the pelican's bike red")
    // Naming never counts as the chat's size (the context meter reads the builder's own last call).
    expect(done.contextTokens).toBe(120)
    t.close()
  })

  it("falls back to the builder's own words when the AI gives no name", async () => {
    const build = () => scripted([
      () => ({ calls: [{ name: 'write_file', input: { path: 'bike.txt', content: 'red\n' } }] }),
      () => ({ text: "Done! The pelican's bike is red now." }),
    ])
    const t = await startApp({ model: namer(() => '', build) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', message: 'make it red', ...money })
    expect((await t.waitFor(q.body.jobId)).type).toBe('done')
    expect(subjects(t.projBare)[0]).toBe("The pelican's bike is red now")
    t.close()
  })

  it("the build computer never puts back a chat's old name over one the owner typed on the phone", async () => {
    const t = await startApp({ model: () => scripted([() => ({ text: 'Goals: a pelican.' })]) })
    await t.call('POST', '/chats/hide', { slug: 'demo', threadId: 'demo', ids: ['a1b2c3d4-0000-4000-8000-000000000002'] })
    // The phone renames the chat straight on GitHub.
    const phone = `${t.root}/phone`
    execFileSync('git', ['clone', '-q', t.dataBare, phone], { env })
    const file = `${phone}/projects/demo/chats.json`
    const fs = await import('node:fs')
    const f = JSON.parse(fs.readFileSync(file, 'utf8'))
    f.chats[0].title = 'My pelican'; f.chats[0].title_source = 'owner'
    fs.writeFileSync(file, JSON.stringify(f))
    execFileSync('git', ['commit', '-qam', 'rocket: rename chat'], { cwd: phone, env })
    execFileSync('git', ['push', '-q'], { cwd: phone, env })

    const r = await t.call('POST', '/chats/continue', { slug: 'demo', fromThread: 'demo', history: [{ role: 'user', content: 'Make a pelican' }], ...money })
    expect(r.body.title).toBe('My pelican (part 2)')
    const saved = JSON.parse(show(t.dataBare, 'HEAD:projects/demo/chats.json')).chats
    expect(saved[0]).toMatchObject({ id: 'demo', title: 'My pelican', title_source: 'owner', continued_in: r.body.threadId, hidden: ['a1b2c3d4-0000-4000-8000-000000000002'] })
    expect(saved).toHaveLength(2)
    t.close()
  })

  it('reads names out of untidy answers and turns down what is no name', () => {
    expect(cleanName('  “Grocery List”. ')).toBe('Grocery List')
    expect(cleanName('`Tip Calculator`\nmore words')).toBe('Tip Calculator')
    expect(cleanName('N/A')).toBeNull()
    expect(cleanName('🎉')).toBeNull()
    expect(cleanName('I would call this app something like a grocery list that you can share with your wife')).toBeNull()
    expect(cleanName('Extremely Detailed Intergalactic Transportation Scheduler')).toBe('Extremely Detailed Intergalactic Transportation')
    expect(parseNames('**IDEA:** no\n- APP: Which AI Model Rocket Uses\nCHAT: Check which AI model Rocket uses')).toEqual({ idea: false, app: 'Which AI Model Rocket Uses', chat: 'Check which AI model Rocket uses' })
    expect(firstSentence('Done!\n\n```\ncode here now\n```\n- **Added** a dark mode switch. It is in Settings.')).toBe('Added a dark mode switch')
    expect(firstSentence('Done.')).toBeNull()
    expect(splitNote('NAME: Season Rules\nMatches are 2 x 20 minutes.')).toEqual({ name: 'Season Rules', summary: 'Matches are 2 x 20 minutes.' })
    expect(splitNote('Just a summary.')).toEqual({ name: null, summary: 'Just a summary.' })
  })

  it("History reads in plain words, also for what the phone and older versions saved", async () => {
    expect(versionLabel('rocket: start What S Your')).toBe('Started the app')
    expect(versionLabel('rocket: save index.html')).toBe('Saved index.html')
    expect(versionLabel('Added a timer')).toBe('Added a timer')
    const t = await startApp({ model: () => scripted([]) })
    const first = (await t.call('GET', '/projects/demo/history')).body.checkpoints[0]
    await t.call('POST', '/projects/demo/restore', { sha: first.sha })
    await t.call('POST', '/projects/demo/restore', { sha: (await t.call('GET', '/projects/demo/history')).body.checkpoints[0].sha })
    expect((await t.call('GET', '/projects/demo/history')).body.checkpoints.map((c: any) => c.subject)).toEqual(['Went back to: start', 'Went back to: start', 'start'])
    t.close()
  })
})
