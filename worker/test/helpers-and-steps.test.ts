import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { quickBuild } from '../src/runner.js'
import { stepDetail, type HarnessEvent, type ModelClient, type StepResult } from '../src/ai/harness.js'
import { Budget } from '../src/ai/spending.js'
import { shell } from '../src/previewAgent.js'
import { env } from './helpers.js'

function repo() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'helper-'))
  execFileSync('git', ['init', '-q', '-b', 'main'], { cwd: dir, env })
  fs.writeFileSync(path.join(dir, 'a.txt'), 'a\n')
  execFileSync('git', ['add', '-A'], { cwd: dir, env })
  execFileSync('git', ['commit', '-qm', 'start'], { cwd: dir, env })
  return dir
}
const usage = { input: 1, output: 1, cacheRead: 0, cacheWrite: 0 }

describe('helpers (sub-agents)', () => {
  it('a helper gets a fresh memory and the tools minus helpers, its edits are committed, and its report comes back', async () => {
    const dir = repo()
    const seen: { system: string; first: string; tools: string[] }[] = []
    const model: ModelClient = { id: 'm', price: { input: 1, output: 1 }, contextWindow: 200_000, async step(i): Promise<StepResult> {
      const first = (i.messages[0] as any).text as string
      const last = i.messages.at(-1) as any
      seen.push({ system: i.system, first, tools: i.tools.map((t) => t.name) })
      if (first.startsWith('Task from')) {
        if (last.role === 'tool') return { text: 'Wrote b.txt; 3 lines.', toolCalls: [], usage, finish: 'stop' }
        return { text: '', toolCalls: [{ id: 'h1', name: 'bash', input: { command: 'printf "1\\n2\\n3\\n" > b.txt' } }], usage, finish: 'tool_calls' }
      }
      if (last.role === 'tool') return { text: `Done. ${String(last.result).includes('3 lines') ? 'Helper reported 3 lines.' : ''}`, toolCalls: [], usage, finish: 'stop' }
      return { text: '', toolCalls: [{ id: 'm1', name: 'agent', input: { task: 'Make b.txt with three lines and report', label: 'Make b.txt' } }], usage, finish: 'tool_calls' }
    } }
    const events: HarnessEvent[] = []
    const r = await quickBuild({ projectDir: dir, message: 'go', history: [], rules: '', projectNotes: '', model, budget: new Budget(0, null), askFirst: false, bashTools: true,
      approve: async () => true, runCommand: async (c) => { const o = await shell(c, dir); return `exit ${o.code}\n${o.output}` }, onEvent: (e) => events.push(e), onLedger: () => {} })
    const helper = seen.find((s) => s.first.startsWith('Task from'))!
    expect(helper.tools).not.toContain('agent')
    expect(helper.tools).toContain('bash')
    expect(seen[0].tools).toContain('agent')
    expect(r.text).toContain('Helper reported 3 lines.')
    expect(r.commitSha).toMatch(/^[0-9a-f]{40}$/)
    expect(fs.readFileSync(path.join(dir, 'b.txt'), 'utf8')).toBe('1\n2\n3\n')
    // The chat sees a note when it starts and the step with its report, not the helper's own steps.
    expect(events.some((e) => e.type === 'text' && e.text === 'A helper is working on: Make b.txt')).toBe(true)
    const tools = events.filter((e): e is Extract<HarnessEvent, { type: 'tool' }> => e.type === 'tool')
    expect(tools.map((t) => t.name)).toEqual(['agent'])
    expect(tools[0].output).toContain('Wrote b.txt')
  })
})

describe('step details (tap a step to open it)', () => {
  it('keeps the whole command and the end of its output, with secrets removed', () => {
    const long = Array.from({ length: 2000 }, (_, k) => `line ${k}`).join('\n')
    const d = stepDetail('bash', { command: 'cargo test -p continuum-gb' }, long)
    expect(d.input).toBe('cargo test -p continuum-gb')
    expect(d.output!.endsWith('line 1999')).toBe(true)
    expect(d.output!.length).toBeLessThanOrEqual(4001)
    expect(stepDetail('read_file', { path: 'a.rs' }, 'fn main() {}').output).toBe('fn main() {}')
    expect(stepDetail('bash', { command: 'echo ghp_abcdefghijklmnopqrstuvwxyz0123456789' }, '').input).not.toContain('ghp_abcdefghijklmnopqrstuvwxyz0123456789')
  })
})
