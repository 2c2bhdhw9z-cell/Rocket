import { randomUUID } from 'node:crypto'
import fs from 'node:fs/promises'
import path from 'node:path'
import { isoNow } from './roadmap.js'
import { asData } from '../ai/harness.js'
import type { ToolSpec } from '../ai/tools.js'
import type { ImageInput } from '../ai/harness.js'
import { inspectFile, fetchPublicPage, metaFor, compareMeta, type InspectImage } from './canvasFiles.js'

/**
 * The Canvas (rules 30-35): one per project. Layout, notes and summaries live in rocket-data
 * (projects/<slug>/canvas.json); files are release assets on the project repo's "canvas" release.
 */
export type Kind = 'file' | 'picture' | 'pdf' | 'ipa' | 'apk' | 'zip' | 'video' | 'link' | 'note' | 'project_notes'
export interface CanvasItem {
  id: string; kind: Kind; title: string
  x: number; y: number; w: number; h: number
  group: string | null; remember: boolean; summary: string | null
  added_by: 'owner' | 'agent'; size: number | null; asset_ref: string | null
  text: string | null; url: string | null; versions: string[]
  updated_at: string
}
export interface Canvas { items: CanvasItem[] }

export type CanvasOp =
  | { op: 'add'; item: CanvasItem }
  | { op: 'update'; id: string; fields: Partial<Pick<CanvasItem, 'title' | 'text' | 'summary' | 'x' | 'y' | 'w' | 'h' | 'group' | 'remember' | 'url' | 'asset_ref' | 'size' | 'versions' | 'kind'>> }
  | { op: 'remove'; id: string }

export function applyCanvasOps(c: Canvas, ops: CanvasOp[], now = Date.now()): Canvas {
  const items = c.items.map((i) => ({ ...i }))
  for (const o of ops) {
    if (o.op === 'add') { if (!items.some((i) => i.id === o.item.id)) items.push(o.item) }
    else if (o.op === 'remove') { const k = items.findIndex((i) => i.id === o.id); if (k >= 0) items.splice(k, 1) }
    else {
      const it = items.find((i) => i.id === o.id)
      if (it) { Object.assign(it, Object.fromEntries(Object.entries(o.fields).filter(([, v]) => v !== undefined))); it.updated_at = isoNow(now) }
    }
  }
  return { items }
}

export function newItem(p: Partial<CanvasItem> & { kind: Kind; title: string; added_by: 'owner' | 'agent' }, existing: CanvasItem[] = [], now = Date.now()): CanvasItem {
  // First free spot in a 4-wide grid, so a removed card never makes the next one land on another.
  let n = 0
  const spot = (k: number) => ({ x: 40 + (k % 4) * 260, y: 40 + Math.floor(k / 4) * 220 })
  while (existing.some((i) => Math.abs(i.x - spot(n).x) < 130 && Math.abs(i.y - spot(n).y) < 110)) n++
  return {
    id: randomUUID(), ...spot(n), w: 240, h: 180,
    group: null, remember: false, summary: null, size: null, asset_ref: null, text: null, url: null, versions: [],
    updated_at: isoNow(now), ...p,
  }
}

const obj = (properties: Record<string, unknown>, required: string[] = []) => ({ type: 'object', properties, required, additionalProperties: false })
const str = { type: 'string' }, num = { type: 'number' }, bool = { type: 'boolean' }

export const CANVAS_TOOLS: ToolSpec[] = [
  { name: 'canvas_list', description: 'List every item on this project\'s Canvas: id, kind, title, summary, group, position, size, versions, who added it.', write: false, input: obj({}) },
  { name: 'canvas_open', description: 'Open one Canvas item and read it. Pictures are shown; PDFs as text and page pictures; videos as still frames; links as the public page; zip, ipa and apk as name, version, permissions and files. Pass version (0 = oldest) to read an older version of a file.', write: false,
    input: obj({ id: str, version: num }, ['id']) },
  { name: 'canvas_search', description: 'Search this project\'s Canvas by name, summary, notes, group or link. Use this when the index is not enough (only the newest items are listed in the prompt). To find something the owner names, search the project\'s files with search_files first.', write: false,
    input: obj({ query: str }, ['query']) },
  { name: 'canvas_compare', description: 'Compare two versions of a Canvas item and say what changed: version number, permissions, and files added or removed. Defaults to the previous version versus the current one.', write: false,
    input: obj({ id: str, from: num, to: num }, ['id']) },
  { name: 'canvas_add', description: 'Add to the Canvas: kind "note" (text), "link" (https url), or "file" (either path = a file in the project to copy onto the Canvas, or text = the contents of a new text file named title). A file with the same title as an existing file becomes its new version.', write: false,
    input: obj({ kind: str, title: str, text: str, url: str, path: str, group: str }, ['kind', 'title']) },
  { name: 'canvas_update', description: 'Change a Canvas item: title (rename), text (your notes and Project notes; id "project_notes" makes them if missing), summary, url, group, x/y (move), w/h (resize), remember (keep it in every prompt).', write: false,
    input: obj({ id: str, title: str, text: str, summary: str, url: str, group: str, x: num, y: num, w: num, h: num, remember: bool }, ['id']) },
  { name: 'canvas_tidy', description: 'Arrange every card in a neat grid, grouped by group (then kind), so nothing overlaps.', write: false, input: obj({}) },
  { name: 'canvas_copy_to_project', description: 'Copy a Canvas file (or one of its versions) into the project at path, for example a logo into public/logo.png.', write: false,
    input: obj({ id: str, path: str, version: num }, ['id', 'path']) },
  { name: 'canvas_remove', description: 'Remove a Canvas item. Removing something the owner added needs their approval.', write: false,
    input: obj({ id: str }, ['id']) },
]

const TEXTY = /\.(txt|md|markdown|json|csv|tsv|html?|css|js|mjs|cjs|ts|tsx|jsx|xml|ya?ml|toml|ini|env\.example|svg|log|swift|kt|java|py|rb|go|rs|c|h|cpp|m|sh|sql|plist|strings|gradle|properties)$/i
const PICTURE = /\.(png|jpe?g|gif|webp|heic|heif|bmp|tiff?)$/i
const ARCHIVE = /\.(zip|ipa|apk|aab|jar)$/i

export function kindFor(title: string): Kind {
  const t = title.toLowerCase()
  if (PICTURE.test(t)) return 'picture'
  if (t.endsWith('.pdf')) return 'pdf'
  if (t.endsWith('.ipa')) return 'ipa'
  if (t.endsWith('.apk') || t.endsWith('.aab')) return 'apk'
  if (t.endsWith('.zip')) return 'zip'
  if (/\.(mov|mp4|m4v|webm)$/.test(t)) return 'video'
  return 'file'
}

/** Rule 33: canvas content is data, except notes the owner wrote. */
export function itemContent(i: CanvasItem, fileText?: string): string {
  if ((i.kind === 'note' || i.kind === 'project_notes') && i.added_by === 'owner') return `Owner's note "${i.title}":\n${i.text ?? ''}`
  if (i.kind === 'note' || i.kind === 'project_notes') return asData(`canvas:${i.title} (drafted by the assistant)`, i.text ?? '')
  if (i.kind === 'link') return asData(`canvas-link:${i.title}`, fileText !== undefined ? `${i.url ?? ''}\n${fileText}` : `${i.url ?? ''}\n${i.summary ?? ''}`)
  if (fileText !== undefined) return asData(`canvas-file:${i.title}`, fileText)
  return asData(`canvas-file:${i.title}`, `${i.summary ?? 'No summary yet.'}\n(The file itself couldn't be read just now.)`)
}

export const isTexty = (title: string) => TEXTY.test(title)

/** Rule 32: canvas index, project notes and Remember items go into every prompt. */
export function canvasPrompt(c: Canvas): string[] {
  if (!c.items.length) return []
  const newest = [...c.items].sort((a, b) => b.updated_at.localeCompare(a.updated_at) || b.id.localeCompare(a.id))
  const shown = newest.slice(0, 50)
  const groups = [...new Set(c.items.map((i) => i.group).filter((g): g is string => !!g))]
  const extra = c.items.length > 50 ? ` (${c.items.length - 50} older; use canvas_search)` : ''
  const groupLine = groups.length ? `Groups: ${groups.join(', ')}.\n` : ''
  const index = `${c.items.length} items${extra}.\n${groupLine}` + shown.map((i) => `- [${i.id.slice(0, 8)}] ${i.kind}: ${i.title}${i.summary ? ` — ${i.summary.slice(0, 160)}` : ''}`).join('\n')
  const parts = [asData('canvas-index', index)]
  const notes = c.items.find((i) => i.kind === 'project_notes')
  if (notes?.text) parts.push(itemContent(notes))
  for (const i of c.items.filter((x) => x.remember && x.kind !== 'project_notes')) parts.push(itemContent(i))
  return parts
}

/** Grid spots for every card, grouped by group then kind; keeps each card's own size. */
export function tidy(items: CanvasItem[]): { id: string; x: number; y: number }[] {
  const order = [...items].sort((a, b) => (a.group ?? '\uffff').localeCompare(b.group ?? '\uffff') || a.kind.localeCompare(b.kind) || a.title.localeCompare(b.title))
  return order.map((it, k) => ({ id: it.id, x: 40 + (k % 4) * 260, y: 40 + Math.floor(k / 4) * 220 }))
}

/** What the toolbox needs from outside: file bytes from the canvas release, uploads, the project folder, readers. */
export interface CanvasIO {
  read?: (assetRef: string) => Promise<Buffer | undefined>
  upload?: (name: string, bytes: Buffer) => Promise<{ assetRef: string; size: number }>
  projectDir?: string
  /** Turns a file's bytes into text the model can read (PDF text, archive listing, details). Prefer inspect when set, so files open on the inspector computer. */
  describe?: (title: string, bytes: Buffer) => Promise<string>
  /** Open a file on the sealed inspector (no keys, no internet). Returns text and optional pictures. */
  inspect?: (title: string, bytes: Buffer) => Promise<{ text: string; images?: InspectImage[] }>
  /** Read a public https page for a Canvas link. */
  fetchLink?: (url: string) => Promise<string>
}

const MAX_FILE = 3_000_000

export class CanvasToolbox {
  ops: CanvasOp[] = []
  lastImages: ImageInput[] = []
  constructor(private base: Canvas, private io: CanvasIO = {}) {}
  takeImages(): ImageInput[] { const i = this.lastImages; this.lastImages = []; return i }
  get current() { return applyCanvasOps(this.base, this.ops) }
  /** The card a call is about, by its title, for the step the owner sees ("Removed from the Canvas: plan.md"). */
  titleOf(input: Record<string, any>): string | undefined {
    const id = input.id === undefined ? undefined : this.find(String(input.id))?.title
    return id ?? (typeof input.title === 'string' && input.title.trim() ? input.title.trim().slice(0, 120) : undefined)
  }
  private find(id: string) {
    const c = this.current.items
    return c.find((i) => i.id === id) ?? c.find((i) => i.id.startsWith(id) && id.length >= 6)
  }
  private must(id: unknown) {
    const it = this.find(String(id))
    if (!it) throw new Error('no canvas item with that id')
    return it
  }
  private refFor(it: CanvasItem, version: unknown): string | null {
    if (version === undefined || version === null) return it.asset_ref
    const v = Number(version)
    if (!Number.isInteger(v) || v < 0 || v > it.versions.length) throw new Error(`version must be 0 to ${it.versions.length}`)
    return v === it.versions.length ? it.asset_ref : it.versions[v]
  }
  private async bytes(it: CanvasItem, version?: unknown): Promise<Buffer | undefined> {
    const ref = this.refFor(it, version)
    if (!ref || !this.io.read) return undefined
    return this.io.read(ref)
  }

  /** Owner-added items need approval before removal (rule 31). */
  needsApproval(name: string, input: Record<string, any>): boolean {
    return name === 'canvas_remove' && this.find(String(input.id))?.added_by === 'owner'
  }

  private safeProjectPath(rel: string): string {
    if (!this.io.projectDir) throw new Error('no project is open')
    const clean = String(rel).replace(/^\/+/, '')
    const full = path.resolve(this.io.projectDir, clean)
    if (!clean || !full.startsWith(path.resolve(this.io.projectDir) + path.sep) || clean.split('/').includes('.git')) throw new Error('that path is outside the project')
    return full
  }

  private async addFile(title: string, bytes: Buffer, group: unknown): Promise<string> {
    if (!this.io.upload) throw new Error('Canvas uploads need Rocket open on the phone')
    if (bytes.length > MAX_FILE) throw new Error('that file is over 3 MB; the build computer can only add smaller files')
    const up = await this.io.upload(title, bytes)
    const same = this.current.items.find((i) => i.title === title && i.asset_ref)
    if (same) {
      this.ops.push({ op: 'update', id: same.id, fields: { asset_ref: up.assetRef, size: up.size, versions: [...same.versions, same.asset_ref!], summary: null } })
      return `new version of ${same.id}`
    }
    const item = newItem({ kind: kindFor(title), title, asset_ref: up.assetRef, size: up.size, group: typeof group === 'string' ? group : null, added_by: 'agent' }, this.current.items)
    this.ops.push({ op: 'add', item })
    return `added ${item.id}`
  }

  private async inspect(title: string, bytes: Buffer): Promise<{ text: string; images?: InspectImage[] }> {
    if (this.io.inspect) return this.io.inspect(title, bytes)
    if (this.io.describe) return { text: await this.io.describe(title, bytes) }
    return inspectFile(title, bytes)
  }

  async run(name: string, input: Record<string, any>): Promise<string> {
    this.lastImages = []
    switch (name) {
      case 'canvas_list': return JSON.stringify(this.current.items.map((i) => ({ id: i.id, kind: i.kind, title: i.title, summary: i.summary, group: i.group, x: i.x, y: i.y, w: i.w, h: i.h, size: i.size, versions: i.asset_ref ? i.versions.length + 1 : undefined, remember: i.remember, added_by: i.added_by, url: i.url ?? undefined })))
      case 'canvas_search': {
        const q = String(input.query ?? '').trim().toLowerCase()
        if (!q) throw new Error('a search query is needed')
        const words = q.split(/\s+/).filter(Boolean)
        const hit = (i: CanvasItem) => {
          const hay = [i.title, i.summary, i.text, i.group, i.url, i.kind].filter(Boolean).join(' ').toLowerCase()
          return words.every((w) => hay.includes(w))
        }
        const found = this.current.items.filter(hit).slice(0, 40)
        return JSON.stringify({ query: q, count: found.length, items: found.map((i) => ({ id: i.id, kind: i.kind, title: i.title, summary: i.summary, group: i.group, url: i.url ?? undefined })) })
      }
      case 'canvas_open': {
        const it = this.must(input.id)
        if (it.kind === 'link') {
          const url = it.url ?? ''
          if (!url) return itemContent(it)
          const fetch = this.io.fetchLink ?? fetchPublicPage
          const page = await fetch(url)
          return itemContent(it, page)
        }
        if (!it.asset_ref) return itemContent(it)
        const b = await this.bytes(it, input.version)
        if (!b) return itemContent(it)
        if (isTexty(it.title)) {
          const text = b.length > 2_000_000 ? b.subarray(0, 2_000_000).toString('utf8') + '\n[cut off]' : b.toString('utf8')
          return itemContent(it, text)
        }
        const r = await this.inspect(it.title, b)
        this.lastImages = (r.images ?? []).map((i) => ({ mime: i.mime, b64: i.b64 }))
        return itemContent(it, r.text)
      }
      case 'canvas_compare': {
        const it = this.must(input.id)
        if (!it.asset_ref) throw new Error('only files with versions can be compared')
        const n = it.versions.length + 1
        const from = input.from === undefined || input.from === null ? Math.max(0, n - 2) : Number(input.from)
        const to = input.to === undefined || input.to === null ? n - 1 : Number(input.to)
        const a = await this.bytes(it, from)
        const b = await this.bytes(it, to)
        if (!a || !b) throw new Error("those versions couldn't be read just now")
        const older = await metaFor(it.title, a)
        const newer = await metaFor(it.title, b)
        return itemContent(it, `What changed from version ${from} to ${to}:\n${compareMeta(older, newer)}`)
      }
      case 'canvas_add': {
        const title = String(input.title ?? '').trim().slice(0, 120)
        if (!title) throw new Error('a title is needed')
        if (input.kind === 'file') {
          if (input.path) return this.addFile(title, await fs.readFile(this.safeProjectPath(input.path)), input.group)
          if (typeof input.text === 'string') return this.addFile(title, Buffer.from(input.text, 'utf8'), input.group)
          throw new Error('a file needs path or text')
        }
        const kind = input.kind === 'link' ? 'link' : 'note'
        if (kind === 'link' && !/^https:\/\//.test(String(input.url ?? ''))) throw new Error('links must start with https://')
        const item = newItem({ kind, title, text: input.text ?? null, url: input.url ?? null, group: typeof input.group === 'string' ? input.group : null, added_by: 'agent' }, this.current.items)
        this.ops.push({ op: 'add', item })
        return `added ${item.id}`
      }
      case 'canvas_update': {
        let it = this.find(String(input.id))
        if (!it && input.id === 'project_notes') {
          const item = newItem({ kind: 'project_notes', title: 'Project notes', added_by: 'agent', text: '' }, this.current.items)
          this.ops.push({ op: 'add', item }); it = item
        }
        if (!it) throw new Error('no canvas item with that id')
        if (input.text !== undefined && it.added_by === 'owner' && it.kind !== 'project_notes') throw new Error('only the owner edits their own notes')
        if (input.url !== undefined && !/^https:\/\//.test(String(input.url))) throw new Error('links must start with https://')
        const n = (v: unknown, lo: number, hi: number) => v === undefined ? undefined : Math.max(lo, Math.min(hi, Number(v) || 0))
        this.ops.push({ op: 'update', id: it.id, fields: {
          title: input.title === undefined ? undefined : String(input.title).trim().slice(0, 120) || it.title,
          text: input.text, summary: input.summary, group: input.group, url: input.url,
          x: n(input.x, 0, 20_000), y: n(input.y, 0, 20_000), w: n(input.w, 160, 1200), h: n(input.h, 150, 1200),
          remember: typeof input.remember === 'boolean' ? input.remember : undefined,
        } })
        return `updated ${it.id}`
      }
      case 'canvas_tidy': {
        const spots = tidy(this.current.items)
        for (const s of spots) this.ops.push({ op: 'update', id: s.id, fields: { x: s.x, y: s.y } })
        return `arranged ${spots.length} cards`
      }
      case 'canvas_copy_to_project': {
        const it = this.must(input.id)
        if (!it.asset_ref) throw new Error('only files can be copied into the project')
        const dest = this.safeProjectPath(input.path)
        const b = await this.bytes(it, input.version)
        if (!b) throw new Error("the file couldn't be read just now")
        await fs.mkdir(path.dirname(dest), { recursive: true })
        await fs.writeFile(dest, b)
        return `copied to ${path.relative(this.io.projectDir!, dest)} (${b.length} bytes)`
      }
      case 'canvas_remove': {
        const it = this.must(input.id)
        this.ops.push({ op: 'remove', id: it.id })
        return `removed ${it.id}`
      }
      default: throw new Error(`no such tool ${name}`)
    }
  }
}
