import fs from 'node:fs/promises'
import path from 'node:path'
import { git } from '../git.js'
import { quickBuild, type QuickBuildInput } from '../runner.js'
import { runTurn, type HarnessEvent, type ModelClient } from '../ai/harness.js'
import { FileTools, toolsFor, type ToolSpec } from '../ai/tools.js'
import { checkBrief, checkChoices, runCheck } from './checks.js'
import type { Budget } from '../ai/spending.js'
import type { Milestone } from './roadmap.js'

/**
 * Guided Build (step 5): per-milestone specs in .rocket/specs/<spec_slug>/ —
 * requirements.md, approve, design.md, approve, tasks.md, approve — then Run Next Step / Build All.
 * Approvals live in status.json, which the AI's file tools can never write (rule 51).
 */
export const PARTS = ['requirements', 'design', 'tasks'] as const
export type Part = (typeof PARTS)[number]
export interface SpecStatus { approved: Partial<Record<Part, string>>; kind: 'feature' | 'bugfix' }

export interface Task { n: number; title: string; done: boolean; changes: string; check: string; line: number; /** Why this finished item's check couldn't run here. */ notChecked?: string }

export function specSlug(title: string, taken: string[] = []): string {
  const base = title.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 40) || 'spec'
  let s = base, i = 2
  while (taken.includes(s)) s = `${base}-${i++}`
  return s
}

export const specDir = (projectDir: string, slug: string) => path.join(projectDir, '.rocket', 'specs', slug)

export async function readStatus(projectDir: string, slug: string): Promise<SpecStatus> {
  try { return JSON.parse(await fs.readFile(path.join(specDir(projectDir, slug), 'status.json'), 'utf8')) } catch { return { approved: {}, kind: 'feature' } }
}

async function writeStatus(projectDir: string, slug: string, s: SpecStatus) {
  await fs.mkdir(specDir(projectDir, slug), { recursive: true })
  await fs.writeFile(path.join(specDir(projectDir, slug), 'status.json'), JSON.stringify(s, null, 2) + '\n')
}

/** The next part to write, or null once all three are approved. A part can be written only after the previous one is approved. */
export function nextPart(s: SpecStatus): Part | null {
  for (const p of PARTS) if (!s.approved[p]) return p
  return null
}

/** Parse tasks.md: "- [ ] 1. Title" with "Changes:" and "Check:" lines under it. */
export function parseTasks(md: string): Task[] {
  const lines = md.split('\n')
  const tasks: Task[] = []
  lines.forEach((l, i) => {
    const m = l.match(/^\s*-\s*\[( |x|X)\]\s*(\d+)[.)]\s*(.+)$/)
    if (m) { tasks.push({ n: Number(m[2]), title: m[3].trim(), done: m[1] !== ' ', changes: '', check: '', line: i }); return }
    const t = tasks[tasks.length - 1]
    if (!t) return
    const c = l.match(/^\s+-\s*Changes?:\s*(.+)$/i)
    if (c) t.changes = c[1].trim()
    const k = l.match(/^\s+-\s*(?:Check|Checked by|How it is checked):\s*(.+)$/i)
    if (k) t.check = k[1].trim()
    const u = l.match(/^\s+-\s*Not checked:\s*(.+)$/i)
    if (u) t.notChecked = u[1].trim()
  })
  return tasks
}

/** Ticks an item off; `notChecked` says why its check couldn't run, right under it. */
export function tickTask(md: string, t: Task, notChecked?: string): string {
  const lines = md.split('\n')
  lines[t.line] = lines[t.line].replace(/\[ \]/, '[x]')
  if (notChecked) lines.splice(t.line + 1, 0, `  - Not checked: ${notChecked}`)
  return lines.join('\n')
}

/**
 * The checklist belongs to Rocket and the owner. The AI can reach the file while it builds an item, so put back
 * what was there before: a moved or unticked line would build (and pay for) the same item again, and a ticked one would skip its check.
 */
export async function keepChecklist(i: { projectDir: string; milestone: Milestone; allowFileProtocol?: boolean }, file: string, md: string): Promise<string | undefined> {
  if ((await fs.readFile(file, 'utf8').catch(() => null)) === md) return undefined
  await fs.mkdir(path.dirname(file), { recursive: true })
  await fs.writeFile(file, md)
  return commitAll(i.projectDir, 'Keep the checklist as it was', i.milestone.id, i.allowFileProtocol)
}

const PART_PROMPTS: Record<Part, string> = {
  requirements: 'Write requirements.md: what the milestone must do, as short numbered statements an owner can check ("When I tap Save, the match appears in the list"). No code.',
  design: 'Write design.md: which screens, files and data change, in plain words, following the approved requirements. Keep it short.',
  tasks: 'Write tasks.md as a checklist. Each task: "- [ ] N. Title", then "  - Changes: <files>" and "  - Check: <one of: CHECKS>". 3 to 8 tasks, each small.',
}
const BUGFIX_PROMPTS: Record<Part, string> = {
  requirements: 'Write requirements.md for a bug fix: what happens now, what should happen, and how to see it. No code.',
  design: 'Write design.md: the likely cause and the smallest fix, in plain words.',
  tasks: PART_PROMPTS.tasks + ' The first task reproduces the bug with a test.',
}

export interface SpecTurnInput {
  projectDir: string
  milestone: Milestone
  slug: string
  feedback?: string
  model: ModelClient
  cheap?: ModelClient
  budget: Budget
  onEvent: (e: HarnessEvent) => void
  onLedger: QuickBuildInput['onLedger']
  allowFileProtocol?: boolean
}

/** Write (or rewrite, with the owner's feedback from chat) the next spec part. One commit. */
export async function writeSpecPart(i: SpecTurnInput): Promise<{ part: Part | null; commitSha?: string; text: string; status: string }> {
  const st = await readStatus(i.projectDir, i.slug)
  const part = nextPart(st)
  if (!part) return { part: null, text: 'This spec is approved. Run Next Step or Build All.', status: 'done' }
  const dir = specDir(i.projectDir, i.slug)
  await fs.mkdir(dir, { recursive: true })
  const files = new FileTools(i.projectDir)
  const checks = await checkChoices(i.projectDir)
  const earlier = await Promise.all(PARTS.slice(0, PARTS.indexOf(part)).map(async (p) => `${p}.md (approved):\n${await fs.readFile(path.join(dir, `${p}.md`), 'utf8').catch(() => '')}`))
  const specTool: ToolSpec = { name: 'spec_write', description: `Write ${part}.md for this milestone's spec.`, write: true,
    input: { type: 'object', properties: { content: { type: 'string' } }, required: ['content'], additionalProperties: false } }
  const prompts = st.kind === 'bugfix' ? BUGFIX_PROMPTS : PART_PROMPTS
  const r = await runTurn({
    system: `You are writing one part of a spec for a milestone. ${prompts[part].replace('CHECKS', () => checks)} Use spec_write once, then reply with one plain sentence.`,
    protectedParts: [`Milestone: ${i.milestone.title}\n${i.milestone.description}`, ...earlier],
    history: [{ role: 'user', provenance: 'owner', text: i.feedback ? `Rewrite ${part}.md with this change: ${i.feedback}` : `Write ${part}.md.` }],
    tools: [...toolsFor('build').filter((t) => !t.write), specTool],
    model: i.model, cheap: i.cheap, budget: i.budget, onEvent: i.onEvent, onLedger: i.onLedger,
    execute: async ({ name, input }) => {
      if (name === 'spec_write') { await fs.writeFile(path.join(dir, `${part}.md`), String(input.content)); return `wrote ${part}.md` }
      if (name === 'list_files') return files.list(input.dir ?? '.')
      if (name === 'search_files') return files.search(input.query, input.dir)
      if (name === 'read_file') return files.read(input.path, input.from)
      throw new Error(`no such tool ${name}`)
    },
  })
  if (r.status !== 'done') return { part, text: r.text, status: r.status }
  const sha = await commitAll(i.projectDir, `Spec: ${part} for ${i.milestone.title}`, i.milestone.id, i.allowFileProtocol)
  return { part, commitSha: sha, text: r.text, status: 'done' }
}

/** Only the owner (through the phone) approves. */
export async function approvePart(projectDir: string, slug: string, part: Part, now = Date.now(), opts: { allowFileProtocol?: boolean; milestoneId?: string } = {}) {
  const st = await readStatus(projectDir, slug)
  if (nextPart(st) !== part) throw new Error(`approve ${nextPart(st) ?? 'nothing'} first`)
  try { await fs.access(path.join(specDir(projectDir, slug), `${part}.md`)) } catch { throw new Error(`${part}.md hasn't been written yet`) }
  st.approved[part] = new Date(now).toISOString()
  await writeStatus(projectDir, slug, st)
  return commitAll(projectDir, `Approve ${part}`, opts.milestoneId, opts.allowFileProtocol)
}

export async function startSpec(projectDir: string, slug: string, kind: 'feature' | 'bugfix') {
  const st = await readStatus(projectDir, slug)
  st.kind = kind
  await writeStatus(projectDir, slug, st)
}

export async function commitAll(dir: string, subject: string, milestoneId?: string, allowFileProtocol?: boolean): Promise<string | undefined> {
  const g = (a: string[]) => git(dir, a, { allowFileProtocol })
  await g(['add', '-A'])
  if (!(await g(['status', '--porcelain']))) return undefined
  await g(['commit', '-q', '-m', `${subject}${milestoneId ? `\n\nMilestone: ${milestoneId}` : ''}`])
  return g(['rev-parse', 'HEAD'])
}

export interface StepInput extends Omit<QuickBuildInput, 'message' | 'history' | 'system' | 'commitSubject'> {
  milestone: Milestone
  slug: string
  /** Auto-Run: restore the last checkpoint after a failed retry; Ask First: ask. */
  autoRun: boolean
}

export interface StepResult {
  status: 'passed' | 'failed' | 'nothing_left' | 'not_approved' | 'paused_cap' | 'stopped'
  task?: Task
  commitShas: string[]
  text: string
  costUsd: number
  remaining: number
}

/**
 * Run Next Step: build the first unticked task, run its check, retry once with the failure,
 * then stop and explain. Each passed task is one checkpoint with the Milestone trailer.
 */
export async function runNextStep(i: StepInput): Promise<StepResult> {
  const st = await readStatus(i.projectDir, i.slug)
  if (nextPart(st) !== null) return { status: 'not_approved', commitShas: [], text: 'Approve the spec first.', costUsd: 0, remaining: 0 }
  const file = path.join(specDir(i.projectDir, i.slug), 'tasks.md')
  const md = await fs.readFile(file, 'utf8')
  const tasks = parseTasks(md)
  const t = tasks.find((x) => !x.done)
  if (!t) return { status: 'nothing_left', commitShas: [], text: 'Every task is done.', costUsd: 0, remaining: 0 }
  const g = (a: string[]) => git(i.projectDir, a, { allowFileProtocol: i.allowFileProtocol })
  const before = await g(['rev-parse', 'HEAD'])
  const spec = await Promise.all(PARTS.map(async (p) => `${p}.md:\n${await fs.readFile(path.join(specDir(i.projectDir, i.slug), `${p}.md`), 'utf8').catch(() => '')}`))
  const shas: string[] = []
  let cost = 0
  let failure = ''
  const brief = await checkBrief(i.projectDir, t)
  for (let attempt = 0; attempt < 2; attempt++) {
    const msg = attempt === 0
      ? `Do task ${t.n}: ${t.title}. Changes: ${t.changes || 'as needed'}. ${brief}`
      : `The check failed. Fix it, keeping to task ${t.n}.\n${failure}`
    const r = await quickBuild({ ...i, message: msg, history: [], commitSubject: `Task ${t.n}: ${t.title}`,
      system: 'You are doing one task from an approved checklist. Change only what the task needs, then reply in one plain sentence.',
      extraProtected: [`Milestone: ${i.milestone.title}\n${i.milestone.description}`, ...spec, ...(i.extraProtected ?? [])], milestoneId: i.milestone.id })
    cost += r.costUsd
    if (r.commitSha) shas.push(r.commitSha)
    const kept = await keepChecklist(i, file, md)
    if (kept) shas.push(kept)
    if (r.status === 'paused_cap') return { status: 'paused_cap', task: t, commitShas: shas, text: 'Paused: the spending limit was reached.', costUsd: cost, remaining: tasks.filter((x) => !x.done).length }
    if (r.status !== 'done') return { status: 'stopped', task: t, commitShas: shas, text: r.text, costUsd: cost, remaining: tasks.filter((x) => !x.done).length }
    const out = await runCheck(i.projectDir, t, i.runCommand)
    if (out.ok) {
      await fs.writeFile(file, tickTask(md, t, out.notChecked))
      const tick = await commitAll(i.projectDir, `Task ${t.n} ${out.notChecked ? 'built, not checked' : 'checked'}: ${t.title}`, i.milestone.id, i.allowFileProtocol)
      if (tick) shas.push(tick)
      return { status: 'passed', task: t, commitShas: shas, text: `${r.text || `Task ${t.n} done.`}${out.notChecked ? ` Not checked: ${out.notChecked}.` : ''}`, costUsd: cost, remaining: tasks.filter((x) => !x.done).length - 1 }
    }
    failure = out.output.slice(-3000)
  }
  if (i.autoRun) {
    await g(['reset', '-q', '--hard', before])
    shas.length = 0
  }
  return { status: 'failed', task: t, commitShas: shas, costUsd: cost, remaining: tasks.filter((x) => !x.done).length,
    text: `Task ${t.n} (${t.title}) still fails its check after one retry. ${i.autoRun ? 'I went back to the last working version.' : 'Your files are as I left them; say what to try, or restore the last checkpoint.'}` }
}

/** Build All: Run Next Step until done, a failure, or the per-Build-All spending limit (shown before Start). */
export async function buildAll(i: StepInput, onStep: (r: StepResult) => void, shouldStop: () => boolean = () => false): Promise<StepResult> {
  let last: StepResult = { status: 'nothing_left', commitShas: [], text: '', costUsd: 0, remaining: 0 }
  const all: string[] = []
  let cost = 0
  for (;;) {
    if (shouldStop()) return { ...last, status: 'stopped', commitShas: all, costUsd: cost, text: 'Stopped.' }
    last = await runNextStep(i)
    all.push(...last.commitShas)
    cost += last.costUsd
    onStep(last)
    if (last.status !== 'passed' || last.remaining <= 0) return { ...last, commitShas: all, costUsd: cost }
  }
}

/** Every task ticked and really checked (for the done rule); the owner can still mark the rest done by hand. */
export async function allTasksPassed(projectDir: string, slug: string): Promise<boolean> {
  try {
    const tasks = parseTasks(await fs.readFile(path.join(specDir(projectDir, slug), 'tasks.md'), 'utf8'))
    return tasks.length > 0 && tasks.every((t) => t.done && !t.notChecked)
  } catch { return false }
}
