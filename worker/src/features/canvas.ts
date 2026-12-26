import { randomUUID } from 'node:crypto'
import fs from 'node:fs/promises'
import path from 'node:path'
import { isoNow } from './roadmap.js'
import { asData } from '../ai/harness.js'
import type { ToolSpec } from '../ai/tools.js'
import type { ImageInput } from '../ai/harness.js'
import { inspectFile, fetchPublicPage, metaFor, compareMeta, pictureSize, type InspectImage } from './canvasFiles.js'

/**
 * The Canvas (rules 30-35): one per project. It shows the app itself and what it should be like: a line saying what the
 * app is, the app's own screens, then the pictures, links and notes about how it should look and how it should work.
 * It lives in rocket-data (projects/<slug>/canvas.json); files are release assets on the project repo's "canvas" release.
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
/** `about`: one plain sentence saying what the app is, at the top of the Canvas. */
export interface Canvas { items: CanvasItem[]; about?: string | null }

/** The Canvas's three parts. A thing's part is kept in `group`, as the words the owner sees above it. */
export type Section = 'screen' | 'look' | 'work'
export const SECTIONS: Record<Section, string> = { screen: 'Your app', look: 'How it should look', work: 'How it should work' }

/** Which part a thing is in. Things from before the parts existed (or with a group of their own) go by what they are. */
export function sectionOf(i: Pick<CanvasItem, 'kind' | 'group' | 'added_by'>): Section {
  const g = i.group?.trim().toLowerCase()
  const named = (Object.keys(SECTIONS) as Section[]).find((s) => SECTIONS[s].toLowerCase() === g)
  if (named) return named
  if (i.kind !== 'picture' && i.kind !== 'video') return 'work'
  // The pictures the AI put there were its screenshots of the app.
  return i.kind === 'picture' && i.added_by === 'agent' ? 'screen' : 'look'
}

export type CanvasOp =
  | { op: 'add'; item: CanvasItem }
  | { op: 'update'; id: string; fields: Partial<Pick<CanvasItem, 'title' | 'text' | 'summary' | 'x' | 'y' | 'w' | 'h' | 'group' | 'remember' | 'url' | 'asset_ref' | 'size' | 'versions' | 'kind'>> }
  | { op: 'remove'; id: string }
  | { op: 'about'; text: string }

export function applyCanvasOps(c: Canvas, ops: CanvasOp[], now = Date.now()): Canvas {
  const items = c.items.map((i) => ({ ...i }))
  let about = c.about
  for (const o of ops) {
    if (o.op === 'about') about = o.text
    else if (o.op === 'add') { if (!items.some((i) => i.id === o.item.id)) items.push(o.item) }
    else if (o.op === 'remove') { const k = items.findIndex((i) => i.id === o.id); if (k >= 0) items.splice(k, 1) }
    else {
      const it = items.find((i) => i.id === o.id)
      if (it) { Object.assign(it, Object.fromEntries(Object.entries(o.fields).filter(([, v]) => v !== undefined))); it.updated_at = isoNow(now) }
    }
  }
  return { ...c, items, ...(about === undefined ? {} : { about }) }
}

export function newItem(p: Partial<CanvasItem> & { kind: Kind; title: string; added_by: 'owner' | 'agent' }, existing: CanvasItem[] = [], now = Date.now()): CanvasItem {
  // The Canvas lays itself out; these places only matter to versions of the app from before it did.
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
const section = { type: 'string', enum: ['screen', 'look', 'work'] }

export const CANVAS_TOOLS: ToolSpec[] = [
  { name: 'canvas_list', description: 'List everything on this project\'s Canvas: id, kind, title, section, summary, size, versions, who added it.', write: false, input: obj({}) },
  { name: 'canvas_open', description: 'Open one thing on the Canvas and look at it. Pictures are shown; PDFs as text and page pictures; videos as still frames; links as the public page; zip, ipa and apk as name, version, permissions and files. Pass version (0 = oldest) to read an older version of a file.', write: false,
    input: obj({ id: str, version: num }, ['id']) },
  { name: 'canvas_search', description: 'Search this project\'s Canvas by name, summary, notes or link. Use this when the index is not enough (only the newest things are listed in the prompt). To find something the owner names, search the project\'s files with search_files first.', write: false,
    input: obj({ query: str }, ['query']) },
  { name: 'canvas_compare', description: 'Compare two versions of a file on the Canvas and say what changed: version number, permissions, and files added or removed. Defaults to the previous version versus the current one.', write: false,
    input: obj({ id: str, from: num, to: num }, ['id']) },
  { name: 'canvas_add', description: 'Put something on the owner\'s Canvas. section says where it goes: "screen" = a real picture of one of the app\'s own screens (portrait, 402 × 874, titled with the screen\'s plain name, such as "League table"), "look" = how it should look, "work" = how it should work. kind "file" is a picture or any other file: path = the file, in the project folder or under /tmp (or text = the contents of a new text file named title); "note" is text; "link" is an https url. A screen or file with the same title as one already there takes its place (the older one stays as a version). summary = one short plain sentence for the owner, shown under it when they open it.', write: false,
    input: obj({ kind: { type: 'string', enum: ['file', 'note', 'link'] }, title: str, section, summary: str, text: str, url: str, path: str }, ['kind', 'title']) },
  { name: 'canvas_update', description: 'Change something on the Canvas: title (rename), section (screen, look or work), summary (one short plain sentence the owner reads when they open it: what you took from it), text (your own notes and Project notes; id "project_notes" makes them if missing), url, remember (keep it in every prompt).', write: false,
    input: obj({ id: str, title: str, section, summary: str, text: str, url: str, remember: bool }, ['id']) },
  { name: 'canvas_about', description: 'Set the line at the top of the owner\'s Canvas: one short plain sentence saying what this app is and for whom, such as "Scores and a league table for a five-a-side club." Set it once you know, and again when it is no longer true. Not a status: the app adds how far along it is by itself.', write: false,
    input: obj({ text: str }, ['text']) },
  { name: 'canvas_copy_to_project', description: 'Copy a Canvas file (or one of its versions) into the project at path, for example a logo into public/logo.png.', write: false,
    input: obj({ id: str, path: str, version: num }, ['id', 'path']) },
  { name: 'canvas_remove', description: 'Take something off the Canvas. Removing something the owner added needs their approval.', write: false,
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

/** A picture's name without its ending, for telling whether two are the same screen. */
const bare = (title: string) => title.replace(PICTURE, '').trim().toLowerCase()

export const isTexty = (title: string) => TEXTY.test(title)

/** Rule 32: canvas index, project notes and Remember items go into every prompt. */
export function canvasPrompt(c: Canvas): string[] {
  const about = c.about?.trim() ? [asData('canvas-about', c.about)] : []
  if (!c.items.length) return about
  const newest = [...c.items].sort((a, b) => b.updated_at.localeCompare(a.updated_at) || b.id.localeCompare(a.id))
  const shown = newest.slice(0, 50)
  const extra = c.items.length > 50 ? ` (${c.items.length - 50} older; use canvas_search)` : ''
  const index = `${c.items.length} items${extra}.\n` + shown.map((i) => `- [${i.id.slice(0, 8)}] ${sectionOf(i)}, ${i.kind}: ${i.title}${i.summary ? ` — ${i.summary.slice(0, 160)}` : ''}`).join('\n')
  const parts = [...about, asData('canvas-index', index)]
  const notes = c.items.find((i) => i.kind === 'project_notes')
  if (notes?.text) parts.push(itemContent(notes))
  for (const i of c.items.filter((x) => x.remember && x.kind !== 'project_notes')) parts.push(itemContent(i))
  return parts
}

/** Splits "SECTION: look" off what the model said about a thing the owner added. */
export function splitSection(text: string): { section: 'look' | 'work' | null; text: string } {
  const m = /^[\s*_>-]*SECTION[\s*_]*:[\s*_"“]*(look|work)\b.*$/im.exec(text)
  return { section: (m?.[1].toLowerCase() as 'look' | 'work' | undefined) ?? null, text: (m ? text.replace(m[0], '') : text).trim() }
}

/** What the toolbox needs from outside: file bytes from the canvas release, uploads, the project folder, readers. */
export interface CanvasIO {
  read?: (assetRef: string) => Promise<Buffer | undefined>
  upload?: (name: string, bytes: Buffer) => Promise<{ assetRef: string; size: number }>
  projectDir?: string
  /** Where a file to put on the Canvas may come from (the project folder or /tmp). Without it, only the project folder. */
  source?: (path: string) => string
  /** The biggest file that can be added (3 MB unless files stay on this computer). */
  maxFile?: number
  /** Turns a file's bytes into text the model can read (PDF text, archive listing, details). Prefer inspect when set, so files open on the inspector computer. */
  describe?: (title: string, bytes: Buffer) => Promise<string>
  /** Open a file on the sealed inspector (no keys, no internet). Returns text and optional pictures. */
  inspect?: (title: string, bytes: Buffer) => Promise<{ text: string; images?: InspectImage[] }>
  /** Read a public https page for a Canvas link. */
  fetchLink?: (url: string) => Promise<string>
}

const MAX_FILE = 3_000_000

/** One short line for the owner: a single paragraph, cut at a word when a model runs on. Undefined when there's nothing in it. */
function line(v: unknown, max = 240): string | undefined {
  if (typeof v !== 'string') return undefined
  const s = v.replace(/\s+/g, ' ').trim()
  return !s ? undefined : s.length <= max ? s : `${s.slice(0, max).replace(/\s+\S*$/, '')}…`
}

/** Upright and about as narrow as a phone's screen. */
function phoneShaped(b: Buffer): boolean {
  const s = pictureSize(b)
  return !!s && s.w / s.h > 0.4 && s.w / s.h < 0.62
}

/** By its first bytes, so an error page saved as screenshot.png never lands on the Canvas as one of the app's screens. */
const looksLikePicture = (b: Buffer) => !!pictureSize(b) || (b.subarray(0, 4).toString('latin1') === 'RIFF' && b.subarray(8, 12).toString('latin1') === 'WEBP')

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

  private async addFile(title: string, bytes: Buffer, input: Record<string, any>, from = title): Promise<string> {
    if (!this.io.upload) throw new Error('Canvas uploads need Rocket open on the phone')
    const max = this.io.maxFile ?? MAX_FILE
    if (bytes.length > max) throw new Error(`that file is over ${Math.round(max / 1_000_000)} MB, so it can't go on the Canvas; make it smaller`)
    // "Scoreboard" from /tmp/scoreboard.png is a picture, whatever its title says.
    const named = kindFor(title)
    const kind = named === 'file' ? kindFor(from) : named
    const section: Section = this.section(input.section) ?? (kind !== 'picture' ? 'work' : phoneShaped(bytes) ? 'screen' : 'look')
    if (section === 'screen' && !(kind === 'picture' && looksLikePicture(bytes))) throw new Error('a screen has to be a real picture file (png, jpg or webp) of the app; check the path and that the screenshot worked')
    const summary = line(input.summary)
    const same = this.current.items.find((i) => i.asset_ref && (kind === 'picture'
      ? i.kind === 'picture' && sectionOf(i) === section && bare(i.title) === bare(title)
      : i.title === title))
    const up = await this.io.upload(title, bytes)
    if (same) {
      this.ops.push({ op: 'update', id: same.id, fields: { asset_ref: up.assetRef, size: up.size, versions: [...same.versions, same.asset_ref!], summary: summary ?? null } })
      return `new version of ${same.id}`
    }
    const item = newItem({ kind, title, asset_ref: up.assetRef, size: up.size, group: SECTIONS[section], summary: summary ?? null, added_by: 'agent' }, this.current.items)
    this.ops.push({ op: 'add', item })
    return `added ${item.id}`
  }

  private section(v: unknown): Section | undefined {
    if (v === undefined || v === null) return undefined
    if (v !== 'screen' && v !== 'look' && v !== 'work') throw new Error('section must be screen, look or work')
    return v
  }

  private async inspect(title: string, bytes: Buffer): Promise<{ text: string; images?: InspectImage[] }> {
    if (this.io.inspect) return this.io.inspect(title, bytes)
    if (this.io.describe) return { text: await this.io.describe(title, bytes) }
    return inspectFile(title, bytes)
  }

  async run(name: string, input: Record<string, any>): Promise<string> {
    this.lastImages = []
    switch (name) {
      case 'canvas_list': return JSON.stringify(this.current.items.map((i) => ({ id: i.id, kind: i.kind, title: i.title, section: sectionOf(i), summary: i.summary, size: i.size, versions: i.asset_ref ? i.versions.length + 1 : undefined, remember: i.remember, added_by: i.added_by, url: i.url ?? undefined })))
      case 'canvas_search': {
        const q = String(input.query ?? '').trim().toLowerCase()
        if (!q) throw new Error('a search query is needed')
        const words = q.split(/\s+/).filter(Boolean)
        const hit = (i: CanvasItem) => {
          const hay = [i.title, i.summary, i.text, SECTIONS[sectionOf(i)], i.url, i.kind].filter(Boolean).join(' ').toLowerCase()
          return words.every((w) => hay.includes(w))
        }
        const found = this.current.items.filter(hit).slice(0, 40)
        return JSON.stringify({ query: q, count: found.length, items: found.map((i) => ({ id: i.id, kind: i.kind, title: i.title, section: sectionOf(i), summary: i.summary, url: i.url ?? undefined })) })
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
        // A picture may have a plain name ("Club badge"): say it's a picture.
        const r = await this.inspect(it.kind === 'picture' && !PICTURE.test(it.title) ? `${it.title}.jpg` : it.title, b)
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
          if (input.path) {
            const src = this.io.source ? this.io.source(String(input.path)) : this.safeProjectPath(input.path)
            return this.addFile(title, await fs.readFile(src), input, path.basename(src))
          }
          if (typeof input.text === 'string') return this.addFile(title, Buffer.from(input.text, 'utf8'), input)
          throw new Error('a file needs path or text')
        }
        const kind = input.kind === 'link' ? 'link' : 'note'
        if (kind === 'link' && !/^https:\/\//.test(String(input.url ?? ''))) throw new Error('links must start with https://')
        if (input.section === 'screen') throw new Error('a screen has to be a picture of the app; use kind "file" with its path')
        const item = newItem({ kind, title, text: input.text ?? null, url: input.url ?? null, group: SECTIONS[this.section(input.section) ?? 'work'], summary: line(input.summary) ?? null, added_by: 'agent' }, this.current.items)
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
        if (input.section === 'screen' && it.kind !== 'picture') throw new Error('only a picture of the app can be one of its screens')
        this.ops.push({ op: 'update', id: it.id, fields: {
          title: input.title === undefined ? undefined : String(input.title).trim().slice(0, 120) || it.title,
          text: input.text, summary: line(input.summary), group: input.section == null ? undefined : SECTIONS[this.section(input.section)!], url: input.url,
          remember: typeof input.remember === 'boolean' ? input.remember : undefined,
        } })
        return `updated ${it.id}`
      }
      case 'canvas_about': {
        const text = line(input.text)
        if (!text) throw new Error('say in one sentence what the app is')
        this.ops.push({ op: 'about', text })
        return 'saved'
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
