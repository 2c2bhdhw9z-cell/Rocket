import fs from 'node:fs/promises'
import path from 'node:path'
import { git } from './git.js'
import { runTurn, type HMessage, type ModelClient, type HarnessEvent, type EventSink, type TurnResult, type ImageInput, type ExecuteResult } from './ai/harness.js'
import { FileTools, toolsFor, checkCommand, AGENT_TOOL, type ToolSpec } from './ai/tools.js'
import { Budget } from './ai/spending.js'
import { firstSentence, versionLabel } from './features/naming.js'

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
  approve: (call: { name: string; input: Record<string, any> }) => Promise<boolean | 'later'>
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
  /** Names a saved change from what was asked and what was done (undefined when the AI couldn't). */
  nameVersion?: (asked: string, did: string) => Promise<string | undefined>
  /** Plan Mode: read and plan only; nothing changes until the owner taps Implement. */
  planOnly?: boolean
  /** The bash-first tools (bash, write_file, edit_file): files and commands are on the same computer. */
  bashTools?: boolean
  /** Steering messages for this run (see TurnOptions.inbox). */
  inbox?: () => string[]
}

/** Plan Mode keeps only tools that look, never ones that change something. */
export const READ_ONLY_TOOL = /^(list_files|read_file|search_files)$|(_list|_read|_get|_search|_find|_view|_status)$|^(list|read|get|search|find|view)_/
export const PLAN_SYSTEM = 'Plan Mode is on: change no files and run nothing. Look at whatever you need, then reply with a short numbered plan of exactly what you would change and why, in plain words. End by saying the owner can tap Build this plan. Rocket shows that button under a reply with numbered steps, so number only the steps of a plan you could build now: when you answer a question, ask one, or can\'t do what was asked, write plain sentences and don\'t mention the button. The Plan tab (the Roadmap) stays open to you: when the owner asks for a roadmap, milestones or a saved plan, save it there with the milestone tools now, then say so in plain sentences.'

export const QUICK_SYSTEM = 'You are working on the owner\'s app in the project folder. Make the smallest change that does what the owner asked, then reply in one or two plain sentences.'

const PICTURE_TYPES: Record<string, string> = { '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.gif': 'image/gif', '.webp': 'image/webp' }

/** A picture file the AI looks at itself: in the project folder or under /tmp (where it keeps its own screenshots). */
export async function viewImage(projectDir: string, p: string): Promise<ExecuteResult> {
  const root = path.resolve(projectDir)
  const full = p.startsWith('/') ? path.resolve(p) : path.resolve(root, p)
  if (!(full.startsWith(root + path.sep) || full.startsWith('/tmp/'))) throw new Error('give a path in the project folder or under /tmp')
  const mime = PICTURE_TYPES[path.extname(full).toLowerCase()]
  if (!mime) throw new Error('view_image opens png, jpg, gif and webp pictures')
  const bytes = await fs.readFile(full)
  if (bytes.length > 8_000_000) throw new Error('that picture is over 8 MB; make a smaller one')
  return { text: `${path.basename(full)}, ${Math.round(bytes.length / 1024)} KB. The picture is attached so you can look at it.`, images: [{ mime, b64: bytes.toString('base64') }] }
}

export interface QuickBuildResult extends TurnResult {
  commitSha?: string
  /** False when the commit only holds what came with the chat (.rocket/, such as attached photos): the app is as it was. */
  appChanged?: boolean
}

/**
 * Quick Build (build step 3): one reply that changes files becomes one commit and one checkpoint.
 * Commits inside a milestone carry the "Milestone: <id>" trailer (rule 24).
 */
export async function quickBuild(i: QuickBuildInput): Promise<QuickBuildResult> {
  const files = new FileTools(i.projectDir)
  // Plan Mode always looks with the read-only file tools; building gets bash when the computer has the files.
  const all = [...toolsFor('build', { bash: !!i.bashTools && !i.planOnly }), AGENT_TOOL, ...(i.extraTools ?? [])]
  // Plan Mode keeps the Roadmap tools: the roadmap is the plan itself, not a change to the app.
  const tools = i.planOnly ? all.filter((t) => (!t.write && READ_ONLY_TOOL.test(t.name)) || t.name.startsWith('milestone_')) : all
  const allowed = new Set(tools.map((t) => t.name))
  const system = i.planOnly ? `${i.system ?? QUICK_SYSTEM}\n\n${PLAN_SYSTEM}` : i.system ?? QUICK_SYSTEM
  const protectedParts = [i.rules ? `Owner's Rules:\n${i.rules}` : '', i.projectNotes ? `Project notes (drafted by the assistant):\n${i.projectNotes}` : '', ...(i.extraProtected ?? [])].filter(Boolean)
  let subAgentWrites = 0
  const execute = async ({ name, input }: { name: string; input: Record<string, any> }): Promise<ExecuteResult> => {
      if (!allowed.has(name)) throw new Error('Plan Mode is on: nothing changes until the owner taps Implement')
      switch (name) {
        case 'agent': {
          // A sub-agent with its own fresh memory and the same tools (no sub-agents of its own). Only its spending and
          // the Stop button reach the chat; its report comes back as this step's result.
          const task = String(input.task ?? '').trim()
          if (!task) throw new Error('task is empty: say what the sub-agent should do and report')
          const label = String(input.label ?? '').trim().slice(0, 80) || task.split('\n')[0].slice(0, 80)
          i.onEvent({ type: 'text', text: `A sub-agent is working on: ${label}` })
          const sink = Object.assign((e: HarnessEvent) => { if (e.type === 'cost') i.onEvent(e) }, { signal: (i.onEvent as EventSink).signal })
          const r = await runTurn({
            system: `${system}\n\nYou are a sub-agent of Rocket's builder, working for the owner on one task. Do it fully with your tools, then reply with a short, plain report: what you did, what you found (exact numbers, files and lines), and anything left. Nobody can answer questions while you work.`,
            protectedParts, history: [{ role: 'user', provenance: 'owner', text: `Task from Rocket's builder (working for the owner):\n${task}` }],
            tools: tools.filter((t) => t.name !== 'agent'), model: i.model, cheap: i.cheap, budget: i.budget,
            approve: i.askFirst ? i.approve : undefined, ask: i.approve, mustAsk: i.mustAsk, onEvent: sink, onLedger: i.onLedger, execute,
          })
          subAgentWrites += r.writes
          return `Sub-agent's report (${r.status === 'done' ? 'finished' : r.status.replace(/_/g, ' ')}):\n${r.text || '(no report)'}`
        }
        case 'list_files': return files.list(input.dir ?? input.path ?? '.')
        case 'search_files': return files.search(input.query, input.dir ?? input.path)
        case 'read_file': return files.read(input.path, input.from)
        case 'write_file': return files.write(input.path, input.content)
        case 'edit_file': return files.edit(input.path, input.old_text, input.new_text, input.replace_all === true)
        case 'bash': return i.runCommand(checkCommand(input.command))
        case 'view_image': return viewImage(i.projectDir, String(input.path ?? ''))
        case 'delete_file': return files.remove(input.path)
        case 'run_command': {
          return i.runCommand(checkCommand(input.command))
        }
        default:
          if (i.extraExecute) return i.extraExecute(name, input)
          throw new Error(`no such tool ${name}`)
      }
  }
  const result = await runTurn({
    system, protectedParts,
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
    execute,
  })
  let commitSha: string | undefined
  let appChanged: boolean | undefined
  if (result.writes + subAgentWrites > 0 && !i.planOnly) {
    const g = (a: string[]) => git(i.projectDir, a, { allowFileProtocol: i.allowFileProtocol })
    await g(['add', '-A'])
    if (await g(['status', '--porcelain'])) {
      // What changed, never the first words of the request: that's how the owner finds a version again in History.
      const subject = (i.commitSubject ?? (await i.nameVersion?.(i.message, result.text)) ?? firstSentence(result.text) ?? 'Changed the app').slice(0, 72)
      const trailer = i.milestoneId ? `\n\nMilestone: ${i.milestoneId}` : ''
      await g(['commit', '-q', '-m', `${subject}${trailer}`])
      commitSha = await g(['rev-parse', 'HEAD'])
      appChanged = (await g(['show', '--name-only', '--pretty=format:', 'HEAD'])).split('\n').some((f) => f && !f.startsWith('.rocket/'))
    }
  }
  return { ...result, commitSha, appChanged }
}

/** A restore is a new commit that puts the files back as they were at a checkpoint (step 2). */
export async function restoreTo(projectDir: string, sha: string, opts: { allowFileProtocol?: boolean } = {}): Promise<string> {
  const g = (a: string[]) => git(projectDir, a, opts)
  if (!/^[0-9a-f]{7,40}$/.test(sha)) throw new Error('bad checkpoint id')
  await g(['rm', '-r', '-q', '--cached', '.'])
  for (const e of await fs.readdir(projectDir)) if (e !== '.git') await fs.rm(path.join(projectDir, e), { recursive: true, force: true })
  await g(['checkout', sha, '--', '.'])
  await g(['add', '-A'])
  const was = versionLabel(await g(['log', '-1', '--pretty=format:%s', sha])).replace(/^Went back to: /, '')
  await g(['commit', '-q', '--allow-empty', '-m', `Went back to: ${was}`.slice(0, 100)])
  return g(['rev-parse', 'HEAD'])
}

/** History sheet: one line per checkpoint. */
export async function history(projectDir: string, limit = 50, opts: { allowFileProtocol?: boolean } = {}) {
  const out = await git(projectDir, ['log', `-${limit}`, '--pretty=format:%H%x09%cI%x09%s'], opts)
  return out ? out.split('\n').map((l) => { const [sha, at, ...subject] = l.split('\t'); return { sha, at, subject: versionLabel(subject.join(' ')) } }) : []
}
