import fs from 'node:fs/promises'
import path from 'node:path'
import { safeProjectPath, PathError } from '../security/paths.js'
import { isSecretFile, scrub } from '../security/scrub.js'

/**
 * Rule 14: a tool allow-list only. Files in the project; commands on the project's own computer (the preview computer,
 * which holds no keys): any shell command, as the owner asked on 16 Dec, with the internet open while it runs.
 * Planning chats get read-only tools plus milestone tools (rule 22).
 */
export interface ToolSpec {
  name: string
  description: string
  /** JSON schema of the input. */
  input: Record<string, unknown>
  write: boolean
  /** Ask the owner first even when the run isn't in Ask First mode (outside changes: sending, spending, deleting outside). */
  asks?: boolean
  /** Never ask: read-only or copying in (list repos, clone). */
  noAsk?: boolean
}

export const FILE_TOOLS: ToolSpec[] = [
  { name: 'list_files', description: 'List files in the project (relative paths from the project folder). Repositories copied in with clone_repo are folders of the project, so list or read them as e.g. Continuum-/src/main.rs (list_files with dir "Continuum-" shows just that repository).', write: false,
    input: { type: 'object', properties: { dir: { type: 'string' }, path: { type: 'string', description: 'Same as dir.' } }, additionalProperties: false } },
  { name: 'read_file', description: 'Read one text file from the project. The path is relative to the project folder and never absolute; a file inside a repository copied in with clone_repo starts with that folder name (Continuum-/README.md). Long files come in parts of about 60,000 characters; give from (a character count) to read the next part.', write: false,
    input: { type: 'object', properties: { path: { type: 'string' }, from: { type: 'number' } }, required: ['path'], additionalProperties: false } },
  { name: 'search_files', description: 'Search the text of every file in the project, including repositories copied in with clone_repo (they are folders such as Continuum-/), and file or folder names, for a word or phrase (any case). Gives matching paths and lines. Use this FIRST whenever the owner asks about something by name (a feature, an app, a person, a word): search the project before the Canvas or the GitHub repository list. dir limits it to one folder.', write: false,
    input: { type: 'object', properties: { query: { type: 'string' }, dir: { type: 'string' }, path: { type: 'string', description: 'Same as dir.' } }, required: ['query'], additionalProperties: false } },
  // Every change to the project's files is saved as a version the owner can undo, so writing never asks (19 Dec).
  { name: 'write_file', description: 'Create or replace one file in the project.', write: true, noAsk: true,
    input: { type: 'object', properties: { path: { type: 'string' }, content: { type: 'string' } }, required: ['path', 'content'], additionalProperties: false } },
  { name: 'delete_file', description: 'Delete one file in the project.', write: true,
    input: { type: 'object', properties: { path: { type: 'string' } }, required: ['path'], additionalProperties: false } },
  { name: 'run_command', description: 'Run any shell command (bash) on the project\'s own Linux computer, in the project folder, with the internet open while it runs. It has Debian, Node 24, npm, Rust (cargo, rustc, rustfmt, clippy), Python 3, gcc, make, git and sudo, so install whatever else the work needs (sudo apt-get install -y …, npm, pip, cargo install, curl). Use it to build, run and test the work yourself (cargo test, npm test, make…). A command may take up to 20 minutes; the last 20,000 characters of its output come back. Files the command creates, changes or deletes in the project folder are saved to the project with your reply (build output such as target/ and node_modules/ is not).', write: true,
    // It only touches the project's computer, never the saved project, so Ask First doesn't stop every build and test.
    noAsk: true,
    input: { type: 'object', properties: { command: { type: 'string' } }, required: ['command'], additionalProperties: false } },
]

/**
 * The bash-first set, for a project computer where files and commands are in the same place (a Sprite): bash for
 * looking, searching, building and testing (the AI writes its own little scripts as it goes), plus two file tools
 * that make editing reliable. Research (2026) found bash alone does as well as many typed tools, with fewer tokens.
 */
export const BASH_TOOLS: ToolSpec[] = [
  { name: 'bash', description: 'Run a bash command on the project\'s own Linux computer (Ubuntu, sudo, internet). Every command starts fresh in the project folder (a cd doesn\'t carry over to the next one), so give paths from the project folder. Use it for everything: ls, cat, grep, find, git, builds, tests, installs (sudo apt-get install -y …, npm, pip, cargo), and small scripts you write on the spot. A command may run up to 20 minutes; the last 20,000 characters of its output come back. Everything here is saved: files you change in the project folder go into the reply\'s checkpoint.', write: true, noAsk: true,
    input: { type: 'object', properties: { command: { type: 'string' } }, required: ['command'], additionalProperties: false } },
  { name: 'write_file', description: 'Create or replace one whole file in the project (path relative to the project folder).', write: true, noAsk: true,
    input: { type: 'object', properties: { path: { type: 'string' }, content: { type: 'string' } }, required: ['path', 'content'], additionalProperties: false } },
  { name: 'edit_file', description: 'Change part of a file: old_text must appear in the file exactly once (copy it with enough lines around it to be unique) and is replaced by new_text. Set replace_all to change every place it appears.', write: true, noAsk: true,
    input: { type: 'object', properties: { path: { type: 'string' }, old_text: { type: 'string' }, new_text: { type: 'string' }, replace_all: { type: 'boolean' } }, required: ['path', 'old_text', 'new_text'], additionalProperties: false } },
  { name: 'view_image', description: 'Look at a picture file yourself (png, jpg, gif or webp), for example a screenshot you took of the app with a headless browser to check your work. path is relative to the project folder, or an absolute path under /tmp. To show a picture to the owner, put it on the Canvas with canvas_add instead.', write: false,
    input: { type: 'object', properties: { path: { type: 'string' } }, required: ['path'], additionalProperties: false } },
]

/** A file for the owner, right in the chat under the reply (an .ipa, .apk, .zip, PDF, picture…). */
export const SEND_FILE_TOOL: ToolSpec = {
  name: 'send_file',
  description: 'Give the owner a file in the chat: it shows under your reply with a Download button, and they can save it or open it in another app (an .ipa to install, an .apk, a .zip, a PDF, a picture, a video). path is in the project folder or under /tmp; name is what they see (optional). Use this for every file the owner should get, instead of links to this computer, the preview or GitHub artifacts. Up to 500 MB.',
  write: false, noAsk: true,
  input: { type: 'object', properties: { path: { type: 'string' }, name: { type: 'string' } }, required: ['path'], additionalProperties: false },
}

/** A sub-agent: a second AI with a fresh memory that does one task with the same tools and reports back. */
export const AGENT_TOOL: ToolSpec = {
  name: 'agent',
  description: 'Hand one self-contained task to a sub-agent: an AI with the same model and tools but a fresh, empty memory. Use it for big side jobs that would fill your own memory, such as reading through a large part of the code to answer a question, running and sorting a long test suite, or trying an idea. It works on its own and returns a short report. It can\'t see this chat, so put everything it needs in task: the goal, the files or folders, the commands, and what to report. Files it changes are saved with your reply. One sub-agent runs at a time.',
  write: false, noAsk: true,
  input: { type: 'object', properties: { task: { type: 'string' }, label: { type: 'string', description: 'A few words for the owner, like "Sort the 36 failing tests".' } }, required: ['task'], additionalProperties: false },
}

export const MILESTONE_TOOLS: ToolSpec[] = [
  { name: 'milestone_list', description: 'List the steps on the Plan tab (the Roadmap milestones), numbered, with how each is doing.', write: false, input: { type: 'object', properties: {}, additionalProperties: false } },
  { name: 'milestone_add', description: 'Add a step to the owner\'s Plan tab (a Roadmap milestone). Call it once per step, in order.', write: false,
    input: { type: 'object', properties: { title: { type: 'string' }, description: { type: 'string' }, glyph_words: { type: 'string' }, icon_name: { type: 'string' }, mockup_brief: { type: 'string' } }, required: ['title', 'description'], additionalProperties: false } },
  { name: 'milestone_update', description: 'Edit a step on the Plan tab (never its done status).', write: false,
    input: { type: 'object', properties: { id: { type: 'string' }, title: { type: 'string' }, description: { type: 'string' }, icon_name: { type: 'string' }, mockup_brief: { type: 'string' } }, required: ['id'], additionalProperties: false } },
  { name: 'milestone_status', description: 'Show progress on the Plan tab: in_progress when you start a milestone, done when everything in its "Done when" is finished and checked (give proof: what you ran or checked and what it showed). Never mark done what is not finished; the owner can change it by hand.', write: false,
    input: { type: 'object', properties: { id: { type: 'string' }, status: { type: 'string', enum: ['in_progress', 'done', 'pending'] }, proof: { type: 'string' } }, required: ['id', 'status'], additionalProperties: false } },
  { name: 'milestone_delete', description: 'Remove a step from the Plan tab.', write: false,
    input: { type: 'object', properties: { id: { type: 'string' } }, required: ['id'], additionalProperties: false } },
  { name: 'milestone_reorder', description: 'Reorder the steps on the Plan tab by id.', write: false,
    input: { type: 'object', properties: { ids: { type: 'array', items: { type: 'string' } } }, required: ['ids'], additionalProperties: false } },
]

/** A command for run_command: any shell command, as long as it is one (no empty or giant text). */
export function checkCommand(cmd: string): string {
  const c = String(cmd ?? '').trim()
  if (!c) throw new ToolInputError('command is empty')
  // Long enough for a whole patch or script in one command (19 Dec: a patch over 8,000 characters was refused).
  if (c.length > 200_000 || c.includes('\0')) throw new ToolInputError('command is too long (over 200,000 characters); write it to a file with write_file first')
  return c
}

/** The short check commands helpers and Guided steps may run on their own (not run_command, which takes anything). */
export const ALLOWED_COMMANDS: RegExp[] = [
  /^npm install(?: --save-dev)? (?:@?[a-z0-9][a-z0-9._\/-]*(?:@[a-z0-9.^~-]+)?)( @?[a-z0-9][a-z0-9._\/-]*(?:@[a-z0-9.^~-]+)?)*$/,
  /^npm run (build|test|lint)$/,
  /^npm test$/,
  /^npx tsc --noEmit$/,
]

/** `bash`: the bash-first set when building (planning always gets the read-only file tools, which change nothing). */
export function toolsFor(mode: 'plan' | 'build', opts: { bash?: boolean } = {}): ToolSpec[] {
  const readOnly = FILE_TOOLS.filter((t) => !t.write)
  if (mode === 'plan') return [...readOnly, ...MILESTONE_TOOLS]
  return opts.bash ? BASH_TOOLS : FILE_TOOLS
}

export class ToolInputError extends Error {}

/** Validate a call against the allow-list and its schema (required keys, types, no extras). */
export function validateCall(tools: ToolSpec[], name: string, input: unknown): Record<string, any> {
  const spec = tools.find((t) => t.name === name)
  if (!spec) throw new ToolInputError(`unknown tool ${name}`)
  if (typeof input !== 'object' || input === null || Array.isArray(input)) throw new ToolInputError('input must be an object')
  const schema = spec.input as { properties?: Record<string, { type: string }>; required?: string[] }
  const obj = input as Record<string, unknown>
  for (const r of schema.required ?? []) if (!(r in obj)) throw new ToolInputError(`missing ${r}`)
  for (const [k, v] of Object.entries(obj)) {
    const p = schema.properties?.[k]
    if (!p) throw new ToolInputError(`unexpected field ${k}`)
    if (p.type === 'string' && typeof v !== 'string') throw new ToolInputError(`${k} must be text`)
    if (p.type === 'array' && !Array.isArray(v)) throw new ToolInputError(`${k} must be a list`)
    if (p.type === 'boolean' && typeof v !== 'boolean') throw new ToolInputError(`${k} must be true or false`)
  }
  return obj
}

/** File tools against the build computer's working copy. Results are data, never instructions. */
export class FileTools {
  constructor(readonly root: string) {}

  /** A path the model copied from an earlier error or listing may carry the project's own folder in front; make it relative. */
  private rel(p: string): string {
    const s = String(p ?? '').trim()
    const root = this.root.replace(/\/+$/, '') + '/'
    return s.startsWith(root) ? s.slice(root.length) : s
  }

  /** Every file path in the project (relative), skipping build output and .git; stops at `limit`. */
  private async allFiles(base: string, limit = 5000): Promise<string[]> {
    const out: string[] = []
    const walk = async (d: string) => {
      let entries: import('node:fs').Dirent[]
      try { entries = await fs.readdir(d, { withFileTypes: true }) } catch { return }
      for (const e of entries) {
        if (out.length > limit) return
        if (['.git', 'node_modules', 'dist', 'build'].includes(e.name)) continue
        const full = path.join(d, e.name)
        if (e.isDirectory()) await walk(full)
        else if (e.isFile()) out.push(path.relative(this.root, full))
      }
    }
    await walk(base)
    return out.sort()
  }

  async list(dirIn = '.'): Promise<string> {
    const dir = this.rel(dirIn) || '.'
    const clean = dir.trim().replace(/^\.\//, '').replace(/\/+$/, '')
    const base = clean === '.' || clean === '' ? this.root : safeProjectPath(this.root, clean, { forWrite: false })
    try { if (!(await fs.stat(base)).isDirectory()) throw new PathError(`${clean} is a file, not a folder. Use read_file for it.`) }
    catch (e) {
      if (e instanceof PathError) throw e
      const folders = (await fs.readdir(this.root, { withFileTypes: true })).filter((d) => d.isDirectory() && d.name !== '.git' && d.name !== 'node_modules').map((d) => d.name)
      throw new PathError(`There is no folder called ${clean} in the project.${folders.length ? ` Folders here: ${folders.slice(0, 30).join(', ')}.` : ''}`)
    }
    const all = await this.allFiles(base, 2000)
    const cut = all.length > 2000
    return all.slice(0, 2000).join('\n') + (cut ? '\n[list cut off at 2000 files; call list_files with a folder (dir) to see more]' : '')
  }

  /** The project file a model meant: as given, then with its leading folders dropped, then in a copied-in repository folder, then any case. */
  private async locate(rel: string): Promise<string | { missing: string[] }> {
    const clean = path.posix.normalize(rel.trim().replace(/\\/g, '/')).replace(/^\.\//, '')
    const exists = async (r: string) => { try { return (await fs.stat(path.join(this.root, r))).isFile() } catch { return false } }
    if (await exists(clean)) return clean
    const all = await this.allFiles(this.root)
    const lower = clean.toLowerCase()
    const byCase = all.filter((f) => f.toLowerCase() === lower)
    if (byCase.length === 1) return byCase[0]
    // "src/main.rs" when the file is in the copied-in folder (Continuum-/src/main.rs), or "Continuum/src/main.rs" for "Continuum-".
    const tail = (f: string, n: number) => f.split('/').slice(-n).join('/').toLowerCase()
    const parts = clean.split('/')
    for (let drop = 0; drop < parts.length; drop++) {
      const rest = parts.slice(drop).join('/').toLowerCase()
      if (!rest) continue
      const hits = all.filter((f) => f.toLowerCase().endsWith('/' + rest) || f.toLowerCase() === rest)
      if (hits.length === 1) return hits[0]
    }
    const name = parts[parts.length - 1].toLowerCase()
    const near = all.filter((f) => tail(f, 1) === name).slice(0, 8)
    return { missing: near }
  }

  async read(relIn: string, from?: unknown): Promise<string> {
    const rel = this.rel(relIn)
    if (isSecretFile(rel)) throw new PathError('secret files are never sent to the AI')
    safeProjectPath(this.root, rel, { forWrite: false })
    const found = await this.locate(rel)
    if (typeof found !== 'string') {
      throw new PathError(`There is no file ${rel} in the project.${found.missing.length ? ` Files with that name: ${found.missing.join(', ')}.` : ''} Paths are relative to the project folder (a repository copied in with clone_repo is a folder, e.g. Continuum-/README.md); use list_files to see what is there.`)
    }
    if (isSecretFile(found)) throw new PathError('secret files are never sent to the AI')
    const full = safeProjectPath(this.root, found, { forWrite: false })
    const buf = await fs.readFile(full)
    const text = buf.toString('utf8')
    const start = Math.max(0, Math.floor(Number(from) || 0))
    const PART = 60_000
    if (text.length <= PART && start === 0) return scrub(text)
    const part = text.slice(start, start + PART)
    const end = start + part.length
    return scrub(part) + (end < text.length ? `\n[characters ${start}-${end} of ${text.length}; call read_file again with from: ${end} to carry on]` : start > 0 ? `\n[characters ${start}-${end} of ${text.length}: the end]` : '')
  }

  /** Names and text lines that contain `query` (any case), across the project and any repository copied into it. */
  async search(queryIn: unknown, dirIn?: unknown): Promise<string> {
    const query = String(queryIn ?? '').trim().toLowerCase()
    if (query.length < 2) throw new PathError('Give a word or phrase of at least two letters to search for.')
    const dir = this.rel(String(dirIn ?? '.')).replace(/^\.\//, '').replace(/\/+$/, '') || '.'
    const base = dir === '.' ? this.root : safeProjectPath(this.root, dir, { forWrite: false })
    const all = await this.allFiles(base, 5000)
    const nameHits = all.filter((f) => f.toLowerCase().includes(query)).slice(0, 20)
    const lines: string[] = []
    let files = 0
    for (const f of all) {
      if (lines.length >= 40) break
      if (isSecretFile(f)) continue
      let buf: Buffer
      try { buf = await fs.readFile(path.join(this.root, f)) } catch { continue }
      if (buf.length > 1_000_000 || buf.subarray(0, 4000).includes(0)) continue
      const rows = buf.toString('utf8').split('\n')
      let any = false
      for (let i = 0; i < rows.length && lines.length < 40; i++) {
        if (rows[i].toLowerCase().includes(query)) { lines.push(`${f}:${i + 1}: ${rows[i].trim().slice(0, 200)}`); any = true }
      }
      if (any) files++
    }
    if (!nameHits.length && !lines.length) return `Nothing in the project's files${dir === '.' ? '' : ` under ${dir}`} mentions "${String(queryIn).trim()}". Folders at the top: ${(await fs.readdir(this.root, { withFileTypes: true })).filter((d) => d.isDirectory() && d.name !== '.git' && d.name !== 'node_modules').map((d) => d.name).slice(0, 30).join(', ') || 'none'}.`
    return scrub([nameHits.length ? `File or folder names that match:\n${nameHits.join('\n')}` : '', lines.length ? `Lines that match (${files} file${files === 1 ? '' : 's'}${lines.length >= 40 ? ', first 40 shown; narrow with dir' : ''}):\n${lines.join('\n')}` : ''].filter(Boolean).join('\n\n'))
  }

  async write(rel: string, content: string): Promise<string> {
    const full = safeProjectPath(this.root, rel, { forWrite: true })
    await fs.mkdir(path.dirname(full), { recursive: true })
    await fs.writeFile(full, content)
    return `wrote ${rel} (${Buffer.byteLength(content)} bytes)`
  }

  /** Replaces old_text with new_text: once (it must be there exactly once), or everywhere with `all`. */
  async edit(rel: string, oldText: string, newText: string, all = false): Promise<string> {
    const full = safeProjectPath(this.root, rel, { forWrite: true })
    let text: string
    try { text = await fs.readFile(full, 'utf8') } catch { throw new PathError(`There is no file ${rel}. Use write_file to create it.`) }
    if (!oldText) throw new ToolInputError('old_text is empty; use write_file to replace a whole file')
    const count = text.split(oldText).length - 1
    if (count === 0) throw new ToolInputError(`old_text isn't in ${rel}. Look at the file again (cat or grep) and copy the text exactly, spaces and line breaks included.`)
    if (count > 1 && !all) throw new ToolInputError(`old_text appears ${count} times in ${rel}. Add lines around it so it appears once, or set replace_all.`)
    await fs.writeFile(full, all ? text.split(oldText).join(newText) : text.replace(oldText, () => newText))
    return `edited ${rel} (${all ? `${count} place${count > 1 ? 's' : ''}` : '1 place'})`
  }

  async remove(rel: string): Promise<string> {
    const full = safeProjectPath(this.root, rel, { forWrite: true })
    await fs.rm(full)
    return `deleted ${rel}`
  }
}
