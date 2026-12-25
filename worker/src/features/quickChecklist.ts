import fs from 'node:fs/promises'
import path from 'node:path'
import { runTurn, type HarnessEvent, type ModelClient } from '../ai/harness.js'
import { FileTools, toolsFor, type ToolSpec } from '../ai/tools.js'
import { parseTasks, tickTask, keepChecklist, commitAll, type Task } from './guided.js'
import { checkBrief, checkChoices, runCheck } from './checks.js'
import { quickBuild, type QuickBuildInput } from '../runner.js'
import type { Budget } from '../ai/spending.js'
import type { Milestone } from './roadmap.js'

export const quickDir = (projectDir: string, milestoneId: string) => path.join(projectDir, '.rocket', 'quick', milestoneId)
export const quickFile = (projectDir: string, milestoneId: string) => path.join(quickDir(projectDir, milestoneId), 'tasks.md')

export async function readQuickChecklist(projectDir: string, milestoneId: string): Promise<Task[]> {
  try { return parseTasks(await fs.readFile(quickFile(projectDir, milestoneId), 'utf8')) } catch { return [] }
}

const prompt = (checks: string) => `Write a short checklist of 1 to 3 items for this milestone. Each item: "- [ ] N. Title", then "  - Changes: <files>" and "  - Check: <one of: ${checks}>". Every item must have a Check. No other text.`

export async function writeQuickChecklist(i: {
  projectDir: string; milestone: Milestone; model: ModelClient; cheap?: ModelClient; budget: Budget
  onEvent: (e: HarnessEvent) => void; onLedger: QuickBuildInput['onLedger']; allowFileProtocol?: boolean
}): Promise<{ tasks: Task[]; commitSha?: string; text: string; status: string }> {
  const dir = quickDir(i.projectDir, i.milestone.id)
  await fs.mkdir(dir, { recursive: true })
  const files = new FileTools(i.projectDir)
  const tool: ToolSpec = { name: 'checklist_write', description: 'Write the 1–3 item checklist as tasks.md.', write: true,
    input: { type: 'object', properties: { content: { type: 'string' } }, required: ['content'], additionalProperties: false } }
  const r = await runTurn({
    system: `You are writing a short Quick Build checklist. ${prompt(await checkChoices(i.projectDir))} Use checklist_write once, then reply with one plain sentence.`,
    protectedParts: [`Roadmap milestone: ${i.milestone.title}\n${i.milestone.description}`],
    history: [{ role: 'user', provenance: 'owner', text: 'Write the short checklist.' }],
    tools: [...toolsFor('build').filter((t) => !t.write), tool],
    model: i.model, cheap: i.cheap, budget: i.budget, onEvent: i.onEvent, onLedger: i.onLedger,
    execute: async ({ name, input }) => {
      if (name === 'checklist_write') { await fs.writeFile(path.join(dir, 'tasks.md'), String(input.content)); return 'wrote tasks.md' }
      if (name === 'list_files') return files.list(input.dir ?? '.')
      if (name === 'search_files') return files.search(input.query, input.dir)
      if (name === 'read_file') return files.read(input.path, input.from)
      throw new Error(`no such tool ${name}`)
    },
  })
  if (r.status !== 'done') return { tasks: await readQuickChecklist(i.projectDir, i.milestone.id), text: r.text, status: r.status }
  let tasks = await readQuickChecklist(i.projectDir, i.milestone.id)
  if (tasks.length < 1 || tasks.length > 3 || tasks.some((t) => !t.check)) {
    return { tasks, text: r.text || 'The checklist was not 1 to 3 items with a test each. Try again.', status: 'failed' }
  }
  const sha = await commitAll(i.projectDir, `Quick checklist for ${i.milestone.title}`, i.milestone.id, i.allowFileProtocol)
  return { tasks, commitSha: sha, text: r.text || `Here's a short checklist of ${tasks.length} item${tasks.length === 1 ? '' : 's'}, each with its test. Tap Start building when you're ready.`, status: 'done' }
}

export type QuickRunInput = Omit<QuickBuildInput, 'message' | 'history' | 'system' | 'commitSubject'> & {
  milestone: Milestone
  runCommand: (cmd: string) => Promise<string>
  autoRun?: boolean
  shouldStop?: () => boolean
}

export async function runQuickChecklist(i: QuickRunInput): Promise<{ status: string; text: string; commitShas: string[]; costUsd: number; tasks: Task[] }> {
  const file = quickFile(i.projectDir, i.milestone.id)
  const shas: string[] = []
  let cost = 0
  const lines: string[] = []
  for (;;) {
    if (i.shouldStop?.()) return { status: 'stopped', text: 'Stopped.', commitShas: shas, costUsd: cost, tasks: await readQuickChecklist(i.projectDir, i.milestone.id) }
    const md = await fs.readFile(file, 'utf8').catch(() => '')
    const tasks = parseTasks(md)
    const t = tasks.find((x) => !x.done)
    if (!t) return { status: 'passed', text: lines.join('\n') || (tasks.some((x) => x.notChecked) ? 'Every item is built, but not every check could run here.' : 'Every item passed its check.'), commitShas: shas, costUsd: cost, tasks }
    const g = { allowFileProtocol: i.allowFileProtocol }
    const { git } = await import('../git.js')
    const before = await git(i.projectDir, ['rev-parse', 'HEAD'], g)
    let failure = ''
    const brief = await checkBrief(i.projectDir, t)
    let ok = false
    for (let attempt = 0; attempt < 2; attempt++) {
      const msg = attempt === 0
        ? `Do checklist item ${t.n}: ${t.title}. Changes: ${t.changes || 'as needed'}. ${brief}`
        : `The check failed. Fix it, keeping to item ${t.n}.\n${failure}`
      const r = await quickBuild({ ...i, message: msg, history: [], commitSubject: `Task ${t.n}: ${t.title}`,
        system: 'You are doing one item from a short Quick Build checklist. Change only what the item needs, then reply in one plain sentence.',
        extraProtected: [`Roadmap milestone: ${i.milestone.title}\n${i.milestone.description}`, ...(i.extraProtected ?? [])], milestoneId: i.milestone.id })
      cost += r.costUsd
      if (r.commitSha) shas.push(r.commitSha)
      const kept = await keepChecklist(i, file, md)
      if (kept) shas.push(kept)
      if (r.status === 'paused_cap') return { status: 'paused_cap', text: 'Paused: the spending limit was reached.', commitShas: shas, costUsd: cost, tasks: await readQuickChecklist(i.projectDir, i.milestone.id) }
      if (r.status !== 'done') return { status: r.status, text: r.text, commitShas: shas, costUsd: cost, tasks: await readQuickChecklist(i.projectDir, i.milestone.id) }
      const out = await runCheck(i.projectDir, t, i.runCommand)
      if (out.ok) {
        await fs.writeFile(file, tickTask(md, t, out.notChecked))
        const tick = await commitAll(i.projectDir, `Task ${t.n} ${out.notChecked ? 'built, not checked' : 'checked'}: ${t.title}`, i.milestone.id, i.allowFileProtocol)
        if (tick) shas.push(tick)
        lines.push(`${r.text || `Item ${t.n} done.`}${out.notChecked ? ` Not checked: ${out.notChecked}.` : ''}`)
        ok = true
        break
      }
      failure = out.output.slice(-3000)
    }
    if (!ok) {
      if (i.autoRun) { await git(i.projectDir, ['reset', '-q', '--hard', before], g); shas.length = 0 }
      return { status: 'failed', commitShas: shas, costUsd: cost, tasks: await readQuickChecklist(i.projectDir, i.milestone.id),
        text: `Item ${t.n} (${t.title}) still fails its check after one retry. ${i.autoRun ? 'I went back to the last working version.' : 'Your files are as I left them; say what to try, or restore the last checkpoint.'}` }
    }
  }
}
