import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { FileTools, toolsFor } from '../src/ai/tools.js'
import { quickBuild } from '../src/runner.js'
import { Budget } from '../src/ai/spending.js'
import { shell } from '../src/previewAgent.js'
import { scripted, env } from './helpers.js'

function repo() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'bash-'))
  execFileSync('git', ['init', '-q', '-b', 'main'], { cwd: dir, env })
  fs.writeFileSync(path.join(dir, 'app.txt'), 'one\ntwo\ntwo\n')
  execFileSync('git', ['add', '-A'], { cwd: dir, env })
  execFileSync('git', ['commit', '-qm', 'start'], { cwd: dir, env })
  return dir
}

describe('the bash-first tools (one machine)', () => {
  it('builds with bash, write_file and edit_file; plans with the read-only file tools', () => {
    expect(toolsFor('build', { bash: true }).map((t) => t.name)).toEqual(['bash', 'write_file', 'edit_file', 'view_image'])
    expect(toolsFor('plan', { bash: true }).map((t) => t.name)).toContain('read_file')
    expect(toolsFor('build').map((t) => t.name)).toContain('run_command')
  })

  it('edit_file changes the one place, and says what to do when the text is missing or appears twice', async () => {
    const dir = repo()
    const f = new FileTools(dir)
    await expect(f.edit('app.txt', 'two', 'x')).rejects.toThrow(/2 times/)
    await expect(f.edit('app.txt', 'three', 'x')).rejects.toThrow(/isn't in app.txt/)
    expect(await f.edit('app.txt', 'one\n', 'ONE\n')).toBe('edited app.txt (1 place)')
    expect(await f.edit('app.txt', 'two', 'TWO', true)).toBe('edited app.txt (2 places)')
    expect(fs.readFileSync(path.join(dir, 'app.txt'), 'utf8')).toBe('ONE\nTWO\nTWO\n')
  })

  it('a reply that changes files with bash and edit_file becomes one commit', async () => {
    const dir = repo()
    const model = scripted([
      () => ({ calls: [{ name: 'bash', input: { command: 'echo hello > notes.txt && wc -l app.txt' } }, { name: 'edit_file', input: { path: 'app.txt', old_text: 'one', new_text: 'first' } }] }),
      () => ({ text: 'Done: notes.txt added, app.txt edited.' }),
    ])
    const r = await quickBuild({ projectDir: dir, message: 'x', history: [], rules: '', projectNotes: '', model, budget: new Budget(0, null), askFirst: false, bashTools: true,
      approve: async () => true, runCommand: async (c) => { const o = await shell(c, dir); return `exit ${o.code}\n${o.output}` }, onEvent: () => {}, onLedger: () => {} })
    expect(r.commitSha).toMatch(/^[0-9a-f]{40}$/)
    const files = execFileSync('git', ['show', '--name-only', '--format=', 'HEAD'], { cwd: dir }).toString().trim().split('\n').sort()
    expect(files).toEqual(['app.txt', 'notes.txt'])
  })
})
