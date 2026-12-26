import fs from 'node:fs/promises'
import path from 'node:path'
import { git, cloneWithRetry } from '../git.js'
import { scrub } from '../security/scrub.js'
import { WriteQueue } from './writeQueue.js'
import { applyRoadmapOps, type RoadmapOp } from '../features/roadmap.js'
import { applyCanvasOps, type CanvasOp } from '../features/canvas.js'
import { applyChatOps, type ChatOp, type ChatsFile } from '../features/chats.js'

/**
 * rocket-data on the build computer (rule 43): append-only files saved with the git CLI.
 * Changes are recorded as operations; after a rejected push the copy is reset to the remote
 * and the operations re-applied. Never a text rebase of JSON, never a force-push.
 */
export type Op =
  | { kind: 'add_message'; threadId: string; message: Record<string, unknown> }
  | { kind: 'write_bytes'; file: string; b64: string }
  | { kind: 'usage'; month: string; entry: Record<string, unknown> }
  | { kind: 'write_json'; file: string; value: unknown }
  | { kind: 'error_log'; entry: Record<string, unknown> }
  | { kind: 'roadmap'; slug: string; ops: RoadmapOp[] }
  /** Canvas changes re-applied to the newest canvas.json (never a whole stale copy). */
  | { kind: 'canvas'; slug: string; ops: CanvasOp[] }
  /** Chat list changes re-applied to the newest chats.json, so a name the owner typed on the phone is never put back. */
  | { kind: 'chats'; slug: string; ops: ChatOp[] }
  | { kind: 'json_patch'; file: string; merge: Record<string, unknown> }

export const ROLL_BYTES = 512 * 1024

export class DataRepo {
  private pending: Op[] = []
  private lastPush = 0

  constructor(
    readonly dir: string,
    private readonly queue = new WriteQueue(),
    private readonly opts: { allowFileProtocol?: boolean; minPushGapMs?: number; now?: () => number } = {},
  ) {}

  private g(args: string[]) { return git(this.dir, args, { allowFileProtocol: this.opts.allowFileProtocol }) }

  /** Fresh build computers clone shallow and blob-less (rule 43). */
  static async clone(remote: string, dir: string, opts: { allowFileProtocol?: boolean } = {}) {
    await fs.mkdir(path.dirname(dir), { recursive: true })
    await cloneWithRetry(path.dirname(dir), ['--filter=blob:none', '--depth=1', remote, dir], 'your rocket-data repository', opts)
    return new DataRepo(dir, new WriteQueue(), opts)
  }

  /** One at a time with the files here, so what's committed and what still waits (`pending`) always match. */
  private files: Promise<unknown> = Promise.resolve()
  private withFiles<T>(fn: () => Promise<T>): Promise<T> {
    const next = this.files.then(fn)
    this.files = next.catch(() => undefined)
    return next
  }

  apply(op: Op): Promise<void> {
    return this.withFiles(async () => {
      this.pending.push(op)
      await this.applyToDisk(op)
    })
  }

  /** deleted.json (written by the phone): projects and chats that are gone. Nothing here brings them back. */
  async deletedIds(): Promise<{ projects: Set<string>; chats: Set<string> }> {
    const d = await this.readJson<{ projects?: string[]; chats?: string[] }>('deleted.json', {})
    return { projects: new Set(d.projects ?? []), chats: new Set(d.chats ?? []) }
  }

  /** True when GitHub's newest deleted.json lists this project. Only reads: the working copy and unsaved changes stay as they are. */
  async projectDeleted(slug: string): Promise<boolean> {
    if ((await this.deletedIds()).projects.has(slug)) return true
    return this.queue.run(async () => {
      try {
        await this.g(['fetch', '-q', '--depth=1', 'origin'])
        const branch = await this.g(['rev-parse', '--abbrev-ref', 'HEAD'])
        const d = JSON.parse(await this.g(['show', `origin/${branch}:deleted.json`])) as { projects?: string[] }
        return (d.projects ?? []).includes(slug)
      } catch { return false /* offline, or nothing was ever deleted */ }
    })
  }

  /** True when an operation would write into a deleted project or chat (a stale copy resurrecting it). */
  private async touchesDeleted(op: Op): Promise<boolean> {
    const gone = await this.deletedIds()
    if (!gone.projects.size && !gone.chats.size) return false
    if (op.kind === 'add_message') return gone.chats.has(op.threadId)
    if (op.kind === 'roadmap' || op.kind === 'canvas' || op.kind === 'chats') return gone.projects.has(op.slug)
    if (op.kind === 'write_json' || op.kind === 'json_patch' || op.kind === 'write_bytes') {
      const m = /^projects\/([^/]+)\//.exec(op.file) ?? /^threads\/([^/]+)\//.exec(op.file)
      if (!m) return false
      return op.file.startsWith('projects/') ? gone.projects.has(m[1]) : gone.chats.has(m[1])
    }
    return false
  }

  private async applyToDisk(op: Op) {
    if (await this.touchesDeleted(op)) return
    // A chat list written from an older copy never lists a deleted chat again.
    if (op.kind === 'write_json' && /^projects\/[^/]+\/chats\.json$/.test(op.file)) {
      const gone = await this.deletedIds()
      const v = op.value as { chats?: Array<{ id?: string }> }
      if (gone.chats.size && Array.isArray(v?.chats)) op = { ...op, value: { ...v, chats: v.chats.filter((c) => !gone.chats.has(String(c?.id))) } }
    }
    switch (op.kind) {
      case 'add_message': {
        // "Try again" sends the same message (same id) again: it goes into the chat's log once.
        const id = (op.message as { id?: unknown }).id
        if (typeof id === 'string' && id && (await this.hasMessage(op.threadId, id))) break
        const safe = JSON.parse(scrub(JSON.stringify(op.message)))
        await this.appendRolling(`threads/${op.threadId}`, safe)
        break
      }
      case 'usage':
        await this.appendRolling(`usage/${op.month}`, op.entry)
        break
      case 'error_log':
        await this.appendRolling('errors', op.entry)
        break
      case 'roadmap': {
        const file = `projects/${op.slug}/roadmap.json`
        const cur = await this.readJson(file, { milestones: [] })
        await this.writeFile(file, applyRoadmapOps(cur, op.ops))
        break
      }
      case 'canvas': {
        const file = `projects/${op.slug}/canvas.json`
        await this.writeFile(file, applyCanvasOps(await this.readJson(file, { items: [] }), op.ops))
        break
      }
      case 'chats': {
        const file = `projects/${op.slug}/chats.json`
        const gone = (await this.deletedIds()).chats
        await this.writeFile(file, applyChatOps(await this.readJson<ChatsFile>(file, { chats: [] }), op.slug, op.ops.filter((o) => !gone.has(o.id))))
        break
      }
      case 'json_patch': {
        const cur = await this.readJson<Record<string, unknown>>(op.file, {})
        await this.writeFile(op.file, { ...cur, ...op.merge })
        break
      }
      case 'write_bytes': {
        const full = path.join(this.dir, op.file)
        if (!full.startsWith(this.dir + path.sep)) break
        await fs.mkdir(path.dirname(full), { recursive: true })
        await fs.writeFile(full, Buffer.from(op.b64, 'base64'))
        break
      }
      case 'write_json': {
        const full = path.join(this.dir, op.file)
        await fs.mkdir(path.dirname(full), { recursive: true })
        await fs.writeFile(full, JSON.stringify(op.value, null, 2) + '\n')
        break
      }
    }
  }

  /** True when the chat's log already holds a message with this id (a bad line is skipped, not fatal). */
  private async hasMessage(threadId: string, id: string): Promise<boolean> {
    const dir = path.join(this.dir, `threads/${threadId}`)
    let files: string[] = []
    try { files = (await fs.readdir(dir)).filter((f) => f.endsWith('.jsonl')) } catch { return false }
    for (const f of files) {
      const text = await fs.readFile(path.join(dir, f), 'utf8').catch(() => '')
      for (const l of text.split('\n')) {
        if (!l.includes(id)) continue
        try { if (JSON.parse(l)?.id === id) return true } catch { /* a bad line is not this message */ }
      }
    }
    return false
  }

  /** <dir>/<seq>.jsonl, starting a new file at about 512 KB. */
  private async appendRolling(rel: string, value: unknown) {
    const dir = path.join(this.dir, rel)
    await fs.mkdir(dir, { recursive: true })
    const files = (await fs.readdir(dir)).filter((f) => /^\d+\.jsonl$/.test(f)).sort((a, b) => parseInt(a) - parseInt(b))
    let seq = files.length ? parseInt(files[files.length - 1]) : 1
    const line = JSON.stringify(value) + '\n'
    const cur = path.join(dir, `${seq}.jsonl`)
    try {
      const st = await fs.stat(cur)
      if (st.size + Buffer.byteLength(line) > ROLL_BYTES) seq++
    } catch { /* new file */ }
    await fs.appendFile(path.join(dir, `${seq}.jsonl`), line)
  }

  private async writeFile(rel: string, value: unknown) {
    const full = path.join(this.dir, rel)
    await fs.mkdir(path.dirname(full), { recursive: true })
    await fs.writeFile(full, JSON.stringify(value, null, 2) + '\n')
  }

  /** GitHub's copy, with what isn't saved yet on top. */
  private async startFromOrigin() {
    const branch = await this.g(['rev-parse', '--abbrev-ref', 'HEAD'])
    await this.g(['reset', '-q', '--hard', `origin/${branch}`])
    for (const op of this.pending) await this.applyToDisk(op)
  }

  /** Take the latest copy from GitHub (the phone also writes here). Re-applies anything not yet saved. Returns why it couldn't. */
  async refresh(): Promise<Error | undefined> {
    return this.queue.run(async () => {
      try {
        await this.g(['fetch', '-q', '--depth=1', 'origin'])
        await this.withFiles(() => this.startFromOrigin())
        return undefined
      } catch (e) { return e as Error /* offline: keep the local copy */ }
    })
  }

  async readJson<T>(file: string, fallback: T): Promise<T> {
    try { return JSON.parse(await fs.readFile(path.join(this.dir, file), 'utf8')) as T } catch { return fallback }
  }

  async readLines(rel: string): Promise<any[]> {
    const dir = path.join(this.dir, rel)
    let files: string[] = []
    try { files = (await fs.readdir(dir)).filter((f) => f.endsWith('.jsonl')).sort((a, b) => parseInt(a) - parseInt(b)) } catch { return [] }
    const out: any[] = []
    for (const f of files) {
      for (const l of (await fs.readFile(path.join(dir, f), 'utf8')).split('\n')) if (l.trim()) out.push(JSON.parse(l))
    }
    return out
  }

  /** Save at step boundaries; while streaming, at most once every 60 s. */
  async save(message: string, opts: { force?: boolean } = {}): Promise<boolean> {
    const now = (this.opts.now ?? Date.now)()
    if (!opts.force && now - this.lastPush < (this.opts.minPushGapMs ?? 60_000)) return false
    if (!this.pending.length) return false
    return this.queue.run(async () => {
      for (let attempt = 0; attempt < 5; attempt++) {
        const saving = await this.withFiles(async () => {
          await this.g(['add', '-A'])
          const status = await this.g(['status', '--porcelain'])
          if (status) await this.g(['commit', '-q', '-m', message])
          return new Set(this.pending)
        })
        try {
          await this.g(['push', '-q', 'origin', 'HEAD'])
          // Anything that came in while this was being sent waits for the next save.
          this.pending = this.pending.filter((op) => !saving.has(op))
          this.lastPush = now
          return true
        } catch {
          // Someone else saved first: take theirs, then re-apply our operations on top.
          await this.g(['fetch', '-q', '--depth=1', 'origin'])
          await this.withFiles(() => this.startFromOrigin())
        }
      }
      throw new Error('could not save to rocket-data after 5 tries')
    })
  }

  get pendingCount() { return this.pending.length }
}
