import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { env, scripted } from './helpers.js'
import { Budget } from '../src/ai/spending.js'
import { newMilestone } from '../src/features/roadmap.js'
import { allTasksPassed, buildAll, parseTasks, specDir, type StepResult } from '../src/features/guided.js'
import { checkChoices, checkFor, runCheck } from '../src/features/checks.js'
import { quickFile, readQuickChecklist, runQuickChecklist } from '../src/features/quickChecklist.js'

type Call = { name: string; input: Record<string, any> }

const RUST = { 'Cargo.toml': '[package]\nname = "tally"\nversion = "0.1.0"\nedition = "2021"\n', 'src/lib.rs': 'pub fn one() -> i32 { 1 }\n' }
const IPHONE = { 'Club.xcodeproj/project.pbxproj': '// !$*UTF8*$!\n', 'Club/ClubApp.swift': 'import SwiftUI\n' }
const WEB = { 'package.json': JSON.stringify({ name: 'shop', scripts: { build: 'vite build', test: 'vitest run' } }), 'tsconfig.json': '{}' }

/** Stands in for the project's computer: npm works only where there's a package.json, cargo only where there's a Cargo.toml, and there's no Mac. */
function computer(dir: string, ran: string[]) {
  return async (cmd: string) => {
    ran.push(cmd)
    if (ran.length > 12) throw new Error('runaway: the same item keeps being built')
    const cd = cmd.match(/^cd '([^']+)' && (.+)$/)
    const at = cd ? path.join(dir, cd[1]) : dir
    const tool = (cd ? cd[2] : cmd).split(' ')[0]
    const has = (f: string) => fs.existsSync(path.join(at, f))
    if ((tool === 'npm' || tool === 'npx') && has('package.json')) return 'exit 0\nbuilt'
    if (tool === 'npm' || tool === 'npx') return 'exit 254\nnpm ERR! enoent Could not read package.json'
    if (tool === 'cargo' && has('Cargo.toml')) return 'exit 0\ntest result: ok. 1 passed; 0 failed'
    if (tool === 'cargo') return 'exit 101\nerror: could not find `Cargo.toml`'
    return `exit 127\nbash: ${tool}: command not found`
  }
}

function project(files: Record<string, string>, tasks: string) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'checks-'))
  const milestone = newMilestone({ title: 'Tally', description: 'Done when it counts.' })
  const slug = 'tally'
  const spec = specDir(dir, slug)
  const status = JSON.stringify({ kind: 'feature', approved: { requirements: 'x', design: 'x', tasks: 'x' } })
  const all: Record<string, string> = { ...files, [path.relative(dir, quickFile(dir, milestone.id))]: tasks,
    [path.relative(dir, path.join(spec, 'tasks.md'))]: tasks, [path.relative(dir, path.join(spec, 'status.json'))]: status }
  for (const [rel, text] of Object.entries(all)) {
    fs.mkdirSync(path.dirname(path.join(dir, rel)), { recursive: true })
    fs.writeFileSync(path.join(dir, rel), text)
  }
  const git = (...a: string[]) => execFileSync('git', a, { cwd: dir, env }).toString().trim()
  git('init', '-q', '-b', 'main'); git('add', '-A'); git('commit', '-qm', 'start')
  const ran: string[] = []
  const builds = { count: 0 }
  /** Each build writes one new file, plus whatever `extra` does to the checklist. */
  const input = (extra: (build: number) => Call[] = () => []) => {
    let step = 0
    return {
      projectDir: dir, milestone, slug, rules: '', projectNotes: '', autoRun: true, askFirst: false, approve: async () => true,
      model: { ...scripted([]), step: async () => {
        const building = step++ % 2 === 0
        if (building) builds.count++
        const calls = building ? [{ name: 'write_file', input: { path: `work-${builds.count}.txt`, content: 'x' } }, ...extra(builds.count)] : []
        return { text: building ? '' : 'Did it.', toolCalls: calls.map((c, k) => ({ id: `c${step}-${k}`, ...c })), finish: building ? 'tool_calls' as const : 'stop' as const,
          usage: { input: 100, output: 20, cacheRead: 0, cacheWrite: 0 } }
      } },
      budget: new Budget({ capUsd: 50, spentUsd: 0 } as any), onEvent: () => {}, onLedger: () => {}, runCommand: computer(dir, ran),
    }
  }
  return { dir, milestone, slug, ran, builds, input, git, quick: path.relative(dir, quickFile(dir, milestone.id)), guided: path.relative(dir, path.join(spec, 'tasks.md')) }
}

const one = (check: string) => `- [ ] 1. Count things\n  - Changes: work.txt\n  - Check: ${check}\n`
const two = '- [ ] 1. First\n  - Check: npm test\n- [ ] 2. Second\n  - Check: npm test\n'

describe('checks fit the kind of project', () => {
  for (const check of ['cargo test', 'npm run build', 'see that it works']) {
    it(`good work on a Rust project passes (check: ${check})`, async () => {
      const q = project(RUST, one(check))
      expect((await runQuickChecklist(q.input())).status).toBe('passed')
      expect(q.ran).toEqual(['cargo test'])
      const g = project(RUST, one(check))
      expect((await buildAll(g.input(), () => {})).status).toBe('passed')
      expect(g.ran).toEqual(['cargo test'])
      expect(await allTasksPassed(g.dir, g.slug)).toBe(true)
    })
  }

  it('good work on an iPhone project is kept, never called failed', async () => {
    const q = project(IPHONE, one('xcodebuild build'))
    const r = await runQuickChecklist(q.input())
    expect(r.status).not.toBe('failed')
    expect(r.text).toContain('Not checked: building an iPhone app needs a Mac')
    expect(fs.existsSync(path.join(q.dir, 'work-1.txt'))).toBe(true)
    expect(q.builds.count).toBe(1) // no paid retry for a check that can't run
    expect(q.ran).toEqual([])
    // Built, but not proven: the milestone doesn't turn green by itself.
    const g = project(IPHONE, `${one('npm run build')}- [ ] 2. Show them\n  - Check: xcodebuild build\n`)
    expect((await buildAll(g.input(), () => {})).remaining).toBe(0)
    expect(g.builds.count).toBe(2)
    const tasks = parseTasks(fs.readFileSync(path.join(g.dir, g.guided), 'utf8'))
    expect(tasks.map((t) => [t.done, !!t.notChecked])).toEqual([[true, true], [true, true]])
    expect(await allTasksPassed(g.dir, g.slug)).toBe(false)
  })

  it('a web project keeps its web checks', async () => {
    const q = project(WEB, one('npm test'))
    expect((await runQuickChecklist(q.input())).status).toBe('passed')
    const other = project(WEB, one('rm -rf /'))
    expect((await runQuickChecklist(other.input())).status).toBe('passed')
    expect([...q.ran, ...other.ran]).toEqual(['npm test', 'npm run build'])
    expect(await checkChoices(q.dir)).toBe('npm run build | npm test | npx tsc --noEmit')
  })

  it('a check that really fails still fails, after one retry', async () => {
    const q = project(RUST, one('cargo test'))
    const r = await runQuickChecklist({ ...q.input(), runCommand: async () => 'exit 101\ntest result: FAILED. 0 passed; 1 failed' })
    expect(r.status).toBe('failed')
    expect(q.builds.count).toBe(2)
    expect(fs.existsSync(path.join(q.dir, 'work-1.txt'))).toBe(false)
  })

  it('picks the check from the files, in the project folder or a copied-in repository', async () => {
    const pick = async (files: Record<string, string>, check: string) => checkFor(project(files, '').dir, parseTasks(one(check))[0])
    const copied = { 'Continuum-/Cargo.toml': '[package]\n' }
    expect(await pick(copied, 'cargo test -p continuum-gb')).toEqual({ cmd: "cd 'Continuum-' && cargo test -p continuum-gb" })
    expect(await pick(copied, '`cd Continuum- && cargo clippy -- -D warnings`')).toEqual({ cmd: "cd 'Continuum-' && cargo clippy -- -D warnings" })
    expect(await pick({ ...WEB, ...copied }, 'cargo build')).toEqual({ cmd: "cd 'Continuum-' && cargo build" })
    expect(await pick({ ...WEB, ...copied }, 'npm test')).toEqual({ cmd: 'npm test' })
    expect(await pick(RUST, 'cargo test; rm -rf /')).toEqual({ cmd: 'cargo test' })
    expect(await pick(RUST, 'cargo test --config evil')).toEqual({ cmd: 'cargo test' })
    expect(await pick({}, 'cargo test')).toEqual({ cmd: 'cargo test' })
    expect(await pick({ 'Package.swift': '' }, 'npm test')).toEqual({ cmd: 'swift build' })
    expect(await pick({ 'project.yml': 'name: Club\ntargets:\n  Club:\n' }, 'npm test')).toHaveProperty('unavailable')
    expect(await pick({ 'package.json': '{}', 'ios/Club.xcodeproj/project.pbxproj': '' }, 'npm test')).toEqual({ cmd: 'npm test' })
  })

  it('reads cargo by its exit code, and a missing Swift as not checked', async () => {
    const t = parseTasks(one('cargo test'))[0]
    expect(await runCheck(project(RUST, '').dir, t, async () => 'exit 0\nwarning: constant `STATUS_FAILED` is never used')).toEqual({ ok: true })
    expect(await runCheck(project({ 'Package.swift': '' }, '').dir, t, async () => 'exit 127\nswift: command not found')).toHaveProperty('notChecked')
  })
})

describe('an item is never built over and over', () => {
  const moved = (file: string) => (n: number): Call[] => [{ name: 'write_file', input: { path: file, content: `${'Notes on the work.\n'.repeat(n)}${two}` } }]

  it('Quick: the AI rewriting the checklist while it works does not repeat items', async () => {
    const q = project(WEB, two)
    const r = await runQuickChecklist(q.input(moved(q.quick)))
    expect(q.builds.count).toBe(2)
    expect(r.status).toBe('passed')
    expect((await readQuickChecklist(q.dir, q.milestone.id)).map((t) => t.done)).toEqual([true, true])
  })

  it('the AI ticking its own item does not count as passing', async () => {
    const g = project(WEB, one('npm test'))
    const ticked = (): Call[] => [{ name: 'write_file', input: { path: g.guided, content: one('npm test').replace('[ ]', '[x]') } }]
    const r = await buildAll({ ...g.input(ticked), autoRun: false, runCommand: async () => 'exit 1\nFAIL' }, () => {})
    expect(r.status).toBe('failed')
    expect(await allTasksPassed(g.dir, g.slug)).toBe(false)
    expect(g.git('status', '--porcelain')).toBe('')
  })

  it('Guided: same for Build All', async () => {
    const g = project(WEB, two)
    const steps: StepResult[] = []
    const r = await buildAll(g.input(moved(g.guided)), (s) => steps.push(s))
    expect(g.builds.count).toBe(2)
    expect(r.status).toBe('passed')
    expect(steps.map((s) => s.task?.n)).toEqual([1, 2])
    expect(parseTasks(fs.readFileSync(path.join(g.dir, g.guided), 'utf8')).every((t) => t.done)).toBe(true)
  })
})
