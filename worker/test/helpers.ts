import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import type { ModelClient, StepResult, ToolCall } from '../src/ai/harness.js'
import { createApp, type AppDeps } from '../src/app.js'
import { createServer } from '../src/server.js'
import { WebSocket } from 'ws'

export const env = { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' }

export function bareRepo(root: string, owner: string, name: string, files: Record<string, string>) {
  const bare = path.join(root, owner, `${name}.git`)
  fs.mkdirSync(path.dirname(bare), { recursive: true })
  execFileSync('git', ['init', '-q', '--bare', '-b', 'main', bare])
  const seed = path.join(root, 'seed-' + name)
  execFileSync('git', ['clone', '-q', bare, seed], { env })
  for (const [rel, text] of Object.entries(files)) {
    fs.mkdirSync(path.dirname(path.join(seed, rel)), { recursive: true })
    fs.writeFileSync(path.join(seed, rel), text)
  }
  execFileSync('git', ['add', '-A'], { cwd: seed, env })
  execFileSync('git', ['commit', '-qm', 'start', '--allow-empty'], { cwd: seed, env })
  execFileSync('git', ['push', '-q', 'origin', 'main'], { cwd: seed, env })
  return bare
}

export function show(bare: string, rev: string): string {
  return execFileSync('git', ['--git-dir', bare, 'show', rev], { env }).toString()
}

type Turn = (input: { system: string; messages: any[]; tools: { name: string }[] }) => { text?: string; calls?: Omit<ToolCall, 'id'>[] }

/** A model that follows a script: each step returns text and/or tool calls. After the script, it says "Done." */
export function scripted(turns: Turn[], seen: string[] = []): ModelClient {
  let i = 0
  return {
    id: 'fake', price: { input: 3, output: 15, cacheRead: 0.3, cacheWrite: 3.75 }, contextWindow: 200_000,
    async step(input): Promise<StepResult> {
      seen.push(input.system)
      const t = turns[i++]
      const r = t ? t(input as any) : { text: 'Done.' }
      const calls = (r.calls ?? []).map((c, k) => ({ id: `c${i}-${k}`, ...c }))
      return { text: r.text ?? '', toolCalls: calls, usage: { input: 100, output: 20, cacheRead: 0, cacheWrite: 0 }, finish: calls.length ? 'tool_calls' : 'stop' }
    },
  }
}

export async function startApp(extra: Partial<AppDeps> & { model: () => ModelClient }) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'feat-'))
  const dataBare = bareRepo(root, 'me', 'rocket-data', { 'settings.json': '{}\n' })
  const projBare = bareRepo(root, 'me', 'rocket-p-demo', { 'index.html': '<h1>Hi</h1>\n', 'package.json': '{"name":"demo"}\n' })
  const events: any[] = []
  // One start of this computer's program. Starting it again on the same disk is what a cold wake does.
  const boot = async () => {
    let broadcast: (e: unknown) => void = () => {}
    const app = createApp({ root: path.join(root, 'bc'), broadcast: (e) => broadcast(e), remote: (o, r) => 'file://' + path.join(root, o, `${r}.git`),
      makeModel: () => extra.model(), allowFileProtocol: true, builtinSkillsDir: path.resolve(__dirname, '../../skills'), ...extra })
    const srv = createServer('s3cret', app)
    broadcast = (e) => { events.push(e); srv.broadcast(e) }
    await new Promise<void>((r) => srv.server.listen(0, r))
    return { srv, port: (srv.server.address() as any).port as number }
  }
  let { srv, port } = await boot()
  const call = async (method: string, p: string, body?: unknown) => {
    const r = await fetch(`http://127.0.0.1:${port}${p}`, { method, headers: { 'x-rocket-secret': 's3cret', 'content-type': 'application/json' }, body: body ? JSON.stringify(body) : undefined })
    return { status: r.status, body: await r.json() as any }
  }
  const waitFor = async (jobId: string) => {
    for (let k = 0; k < 400; k++) {
      const e = events.find((x) => x.jobId === jobId && (x.type === 'done' || x.type === 'failed'))
      if (e) return e
      await new Promise((r) => setTimeout(r, 15))
    }
    throw new Error('job never finished')
  }
  await call('POST', '/data/open', { owner: 'me' })
  await call('POST', '/projects/open', { owner: 'me', repo: 'rocket-p-demo', slug: 'demo' })
  const close = () => srv.server.close()
  /** The computer went cold and woke up: the disk is as it was, the program starts from nothing, and the phone hasn't noticed. */
  const coldWake = async () => { close(); ({ srv, port } = await boot()) }
  return { root, dataBare, projBare, events, call, waitFor, close, coldWake, port, WebSocket }
}

export const money = { capUsd: 50, spentUsd: 0, timeZone: 'America/New_York' }
