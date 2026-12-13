import { describe, it, expect } from 'vitest'
import * as fs from 'node:fs'
import * as path from 'node:path'
import * as os from 'node:os'
import { FileTools, toolsFor } from '../src/ai/tools.js'
import { BASE_RULES } from '../src/ai/harness.js'
import { READ_ONLY_TOOL } from '../src/runner.js'

describe('finding something the owner names', () => {
  it('search_files finds a name inside a cloned folder, by file name and by text', async () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'sf-'))
    fs.mkdirSync(path.join(root, 'Continuum-/docs'), { recursive: true })
    fs.writeFileSync(path.join(root, 'Continuum-/docs/status.md'), '# Status\nCboy emulator: 70% done\n')
    fs.writeFileSync(path.join(root, 'Continuum-/cboy.rs'), 'fn main() {}')
    const ft = new FileTools(root)
    const out = await ft.search('cboy')
    expect(out).toContain('Continuum-/cboy.rs')
    expect(out).toContain('Continuum-/docs/status.md:2: Cboy emulator: 70% done')
    expect(await ft.search('nothing-like-this')).toMatch(/Nothing in the project's files/)
    expect(await ft.search('cboy', 'Continuum-/docs')).not.toContain('cboy.rs')
  })

  it('is a read-only tool, available in plan mode, and the rules say to search the project first', () => {
    const t = toolsFor('build').find((x) => x.name === 'search_files')!
    expect(t.write).toBe(false)
    expect(toolsFor('plan').map((x) => x.name)).toContain('search_files')
    expect(READ_ONLY_TOOL.test('search_files')).toBe(true)
    expect(BASE_RULES).toMatch(/search the current project's files FIRST/)
    expect(BASE_RULES).toMatch(/Never ask the owner where something is before/)
  })
})
