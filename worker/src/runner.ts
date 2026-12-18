import fs from 'node:fs/promises'
import path from 'node:path'
import { git } from './git.js'
import { runTurn, type HMessage, type ModelClient, type HarnessEvent, type TurnResult, type ImageInput , type ExecuteResult } from './ai/harness.js'
import { FileTools, toolsFor, checkCommand, type ToolSpec } from './ai/tools.js'
import { Budget } from './ai/spending.js'

export interface QuickBuildInput {
  projectDir: string
  message: string
  history: HMessage[]
  /** Pictures attached to this message. */
  images?: ImageInput[]
  rules: string
  projectNotes: string
  milestoneId?: string
  model: ModelClient
  cheap?: ModelClient
  budget: Budget
  askFirst: boolean
  approve: (call: { name: string; input: Record<string, any> }) => Promise<boolean>
  runCommand: (cmd: string) => Promise<string>
  onEvent: (e: HarnessEvent) => void
  onLedger: (e: { model: string; usd: number; usage: unknown; approximate: boolean }) => void
  allowFileProtocol?: boolean
  /** Replaces the default Quick Build instructions (Guided tasks, plan turns). */
  system?: string
  /** Milestone brief, spec, canvas index, skills list, Remember items (rule 32, 65). */
  extraProtected?: string[]
  /** Canvas, skill, integration and phone tools (rules 31, 65-73). */
  extraTools?: ToolSpec[]
  extraExecute?: (name: string, input: Record<string, any>) => Promise<ExecuteResult>
  /** Actions that always ask, even in Auto-Run: deleting owner canvas items, destructive SQL, write integrations. */
  mustAsk?: (call: { name: string; input: Record<string, any> }) => boolean
  commitSubject?: string
  /** Plan Mode: read and plan only; nothing changes until the owner taps Implement. */
  planOnly?: boolean
  /** The bash-first tools (bash, write_file, edit_file): files and commands are on the same computer. */
  bashTools?: boolean
  /** Steering messages for this run (see TurnOptions.inbox). */
  inbox?: () => string[]
}

/** Plan Mode keeps only tools that look, never ones that change something. */
export const READ_ONLY_TOOL = /^(list_files|read_file|search_files)$|(_list|_read|_get|_search|_find|_view|_status)$|^(list|read|get|search|find|view)_/
export const PLAN_SYSTEM = 'Plan Mode is on: change no files and run nothing. Look at whatever you need, then reply with a short numbered plan of exactly what you would change and why, in plain words. End by saying the owner can tap Implement to build it. The Roadmap is the plan, so when the owner asks for a roadmap or for the plan to be saved, save it with the milestone tools now (Plan Mode does not stop that).'

export const QUICK_SYSTEM = 'You are working on the owner\'s app in the project folder. Make the smallest change that does what the owner asked, then reply in one or two plain sentences.'

export interface QuickBuildResult extends TurnResult { commitSha?: string }

/**
 * Quick Build (build step 3): one reply that changes files becomes one commit and one checkpoint.
 * Commits inside a milestone carry the "Milestone: <id>" trailer (rule 24).
 */
export async function quickBuild(i: QuickBuildInput): Promise<QuickBuildResult> {
  const files = new FileTools(i.projectDir)
  // Plan Mode always looks with the read-only file tools; building gets bash when the computer has the files.
  const all = [...toolsFor('build', { bash: !!i.bashTools && !i.planOnly }), ...(i.extraTools ?? [])]
  // Plan Mode keeps the Roadmap tools: the roadmap is the plan itself, not a change to the app.
  const tools = i.planOnly ? all.filter((t) => (!t.write && READ_ONLY_TOOL.test(t.name)) || t.name.startsWith('milestone_')) : all
  const allowed = new Set(tools.map((t) => t.name))
  const result = await runTurn({
    system: i.planOnly ? `${i.system ?? QUICK_SYSTEM}\n\n${PLAN_SYSTEM}` : i.system ?? QUICK_SYSTEM,
    protectedParts: [i.rules ? `Owner's Rules:\n${i.rules}` : '', i.projectNotes ? `Project notes (drafted by the assistant):\n${i.projectNotes}` : '', ...(i.extraProtected ?? [])].filter(Boolean),
    history: [...i.history, { role: 'user', provenance: 'owner', text: i.message, ...(i.images?.length ? { images: i.images } : {}) }],
    tools,
    model: i.model,
    cheap: i.cheap,
    budget: i.budget,
    approve: i.askFirst ? i.approve : undefined,
    ask: i.approve,
    mustAsk: i.mustAsk,
    onEvent: i.onEvent,
    onLedger: i.onLedger,
    inbox: i.inbox,
    execute: async ({ name, input }) => {
      if (!allowed.has(name)) throw new Error('Plan Mode is on: nothing changes until the owner taps Implement')
      switch (name) {
        case 'list_files': return files.list(input.dir ?? input.path ?? '.')
        case 'search_files': return files.search(input.query, input.dir ?? input.path)
        case 'read_file': return files.read(input.path, input.from)
        case 'write_file': return files.write(input.path, input.content)
        case 'edit_file': return files.edit(input.path, input.old_text, input.new_text, input.replace_all === true)
        case 'bash': return i.runCommand(checkCommand(input.command))
        case 'delete_file': return files.remove(input.path)
        case 'run_command': {
          return i.runCommand(checkCommand(input.command))
        }
        default:
          if (i.extraExecute) return i.extraExecute(name, input)
          throw new Error(`no such tool ${name}`)
      }
    },
  })
  let commitSha: string | undefined
  if (result.writes > 0 && !i.planOnly) {
    const g = (a: string[]) => git(i.projectDir, a, { allowFileProtocol: i.allowFileProtocol })
    await g(['add', '-A'])
    if (await g(['status', '--porcelain'])) {
      const subject = (i.commitSubject ?? (i.message.split('\n')[0] || 'Change')).slice(0, 72)
      const trailer = i.milestoneId ? `\n\nMilestone: ${i.milestoneId}` : ''
      await g(['commit', '-q', '-m', `${subject}${trailer}`])
      commitSha = await g(['rev-parse', 'HEAD'])
    }
  }
  return { ...result, commitSha }
}

/** A restore is a new commit that puts the files back as they were at a checkpoint (step 2). */
export async function restoreTo(projectDir: string, sha: string, opts: { allowFileProtocol?: boolean } = {}): Promise<string> {
  const g = (a: string[]) => git(projectDir, a, opts)
  if (!/^[0-9a-f]{7,40}$/.test(sha)) throw new Error('bad checkpoint id')
  await g(['rm', '-r', '-q', '--cached', '.'])
  for (const e of await fs.readdir(projectDir)) if (e !== '.git') await fs.rm(path.join(projectDir, e), { recursive: true, force: true })
  await g(['checkout', sha, '--', '.'])
  await g(['add', '-A'])
  await g(['commit', '-q', '--allow-empty', '-m', `Restore to ${sha.slice(0, 7)}`])
  return g(['rev-parse', 'HEAD'])
}

/** History sheet: one line per checkpoint. */
export async function history(projectDir: string, limit = 50, opts: { allowFileProtocol?: boolean } = {}) {
  const out = await git(projectDir, ['log', `-${limit}`, '--pretty=format:%H%x09%cI%x09%s'], opts)
  return out ? out.split('\n').map((l) => { const [sha, at, subject] = l.split('\t'); return { sha, at, subject } }) : []
}
