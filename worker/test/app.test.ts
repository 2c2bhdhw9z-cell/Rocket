import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { createApp } from '../src/app.js'
import { createServer } from '../src/server.js'
import { bareRepo } from './helpers.js'
import type { ModelClient } from '../src/ai/harness.js'
import { WebSocket } from 'ws'

function remoteWithFile() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'app-'))
  const bare = path.join(root, 'me', 'rocket-p-demo.git')
  fs.mkdirSync(path.dirname(bare), { recursive: true })
  execFileSync('git', ['init', '-q', '--bare', '-b', 'main', bare])
  const seed = path.join(root, 'seed')
  execFileSync('git', ['clone', '-q', bare, seed])
  fs.writeFileSync(path.join(seed, 'index.html'), '<h1>Hi</h1>\n')
  fs.mkdirSync(path.join(seed, '.rocket'))
  fs.writeFileSync(path.join(seed, '.rocket', 'rules.md'), 'Big readable buttons.\n')
  const env = { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' }
  execFileSync('git', ['add', '-A'], { cwd: seed, env })
  execFileSync('git', ['commit', '-qm', 'start'], { cwd: seed, env })
  execFileSync('git', ['push', '-q', 'origin', 'main'], { cwd: seed, env })
  return { root, bare }
}

const fakeModel = (seen: string[]): ModelClient => {
  let i = 0
  return {
    id: 'fake', price: { input: 3, output: 15, cacheRead: 0.3, cacheWrite: 3.75 }, contextWindow: 200_000,
    async step({ system }) {
      seen.push(system)
      i++
      if (i === 1) return { text: '', toolCalls: [{ id: '1', name: 'write_file', input: { path: 'index.html', content: '<h1>Bigger</h1>\n' } }], usage: { input: 100, output: 50, cacheRead: 0, cacheWrite: 0 }, finish: 'tool_calls' }
      return { text: 'Made it bigger.', toolCalls: [], usage: { input: 100, output: 20, cacheRead: 0, cacheWrite: 0 }, finish: 'stop' }
    },
  }
}

describe('build computer API', () => {
  it('opens a project, runs a Quick Build, pushes one commit, and streams progress over the WebSocket', async () => {
    const { root, bare } = remoteWithFile()
    const seen: string[] = []
    const events: any[] = []
    let broadcast: (e: unknown) => void = () => {}
    const dataBare = bareRepo(root, 'me', 'rocket-data', { 'settings.json': '{}\n' })
    const app = createApp({ root: path.join(root, 'bc'), broadcast: (e) => broadcast(e), remote: (_, repo) => 'file://' + (repo === 'rocket-data' ? dataBare : bare),
      makeModel: () => fakeModel(seen), allowFileProtocol: true })
    const srv = createServer('s3cret', app)
    broadcast = srv.broadcast
    await new Promise<void>((r) => srv.server.listen(0, r))
    const port = (srv.server.address() as any).port
    const call = async (method: string, p: string, body?: unknown, secret = 's3cret') => {
      const r = await fetch(`http://127.0.0.1:${port}${p}`, { method, headers: { 'x-rocket-secret': secret, 'content-type': 'application/json' }, body: body ? JSON.stringify(body) : undefined })
      return { status: r.status, body: await r.json() }
    }
    expect((await call('GET', '/status', undefined, 'wrong')).status).toBe(401)

    const ws = new WebSocket(`ws://127.0.0.1:${port}/events`, { headers: { 'x-rocket-secret': 's3cret' } })
    await new Promise((r) => ws.on('open', r))
    ws.on('message', (m) => events.push(JSON.parse(String(m))))

    expect((await call('POST', '/data/open', { owner: 'me' })).status).toBe(200)
    expect((await call('POST', '/projects/open', { owner: 'me', repo: 'rocket-p-demo', slug: 'demo' })).status).toBe(200)
    // No monthly cap: the OneProvider balance is the limit.
    const started = await call('POST', '/quick-build', { slug: 'demo', message: 'Make the heading bigger', model: { id: 'fake' } })
    expect(started.status).toBe(202)
    for (let i = 0; i < 100 && !events.some((e) => e.type === 'done' || e.type === 'failed'); i++) await new Promise((r) => setTimeout(r, 50))
    const done = events.find((e) => e.type === 'done')
    expect(done?.text).toBe('Made it bigger.')
    expect(done?.commitSha).toMatch(/^[0-9a-f]{40}$/)
    expect(events.some((e) => e.type === 'progress' && e.event.type === 'tool')).toBe(true)
    expect(seen[0]).toContain('Big readable buttons.') // Rules go in every prompt

    const remoteLog = execFileSync('git', ['--git-dir', bare, 'log', '--oneline']).toString()
    expect(remoteLog.split('\n').filter(Boolean).length).toBe(2)

    const h = await call('GET', '/projects/demo/history')
    expect(h.body.checkpoints.length).toBe(2)
    const restored = await call('POST', '/projects/demo/restore', { sha: h.body.checkpoints[1].sha })
    expect(restored.status).toBe(200)
    expect(fs.readFileSync(path.join(root, 'bc', 'projects', 'demo', 'index.html'), 'utf8')).toBe('<h1>Hi</h1>\n')
    ws.close()
    srv.server.close()
  })
})

describe('claiming the connection secret', () => {
  it('lets the first caller claim, then requires it', async () => {
    const { createServer } = await import('../src/server.js')
    let s: string | null = null
    const srv = createServer({ get: () => s, claim: (v) => { s = v } }, { route: async () => ({ status: 200, body: { hi: 1 } }) })
    await new Promise<void>((r) => srv.server.listen(0, r))
    const port = (srv.server.address() as any).port
    const base = `http://127.0.0.1:${port}`
    const good = 'a'.repeat(40)
    expect((await fetch(`${base}/x`, { headers: { 'x-rocket-secret': good } })).status).toBe(401)
    expect((await fetch(`${base}/claim`, { method: 'POST', headers: { 'x-rocket-secret': 'short' } })).status).toBe(400)
    expect((await fetch(`${base}/claim`, { method: 'POST', headers: { 'x-rocket-secret': good } })).status).toBe(200)
    expect((await fetch(`${base}/claim`, { method: 'POST', headers: { 'x-rocket-secret': 'b'.repeat(40) } })).status).toBe(409)
    expect((await fetch(`${base}/x`, { headers: { 'x-rocket-secret': good } })).status).toBe(200)
    srv.server.close()
  })
})
