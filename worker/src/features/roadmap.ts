import { randomUUID } from 'node:crypto'

/**
 * The Roadmap (rules 21-28). Stored per project in rocket-data at projects/<slug>/roadmap.json,
 * in the same snake_case shape the iPhone app reads. The agent reaches it only through milestone
 * tools; it marks progress with milestone_status (done needs proof of the check), and the owner can set any
 * status by hand (on the phone).
 */
export type Status = 'pending' | 'in_progress' | 'done'
export interface Milestone {
  id: string
  position: number
  title: string
  description: string
  glyph_words: string
  icon_name: string
  status: Status
  done_by: 'system' | 'owner' | null
  thread_id: string | null
  spec_slug: string | null
  mockup_brief: string | null
  mockup_paths: string[]
  mockup_stale: boolean
  commit_shas: string[]
  branch: string
  updated_at: string
  /** Set when a later change broke this finished milestone's checks: which check and its last lines. */
  retest_failed?: string | null
  retest_at?: string | null
}
export interface Roadmap { milestones: Milestone[] }

/** Swift's .iso8601 decoder rejects fractional seconds. */
export const isoNow = (now = Date.now()) => new Date(now).toISOString().replace(/\.\d{3}Z$/, 'Z')

/** Rule 27: the agent picks an SF Symbol name; a synonym table is the fallback; a dashed circle the default. */
export const ICON_SYNONYMS: [RegExp, string][] = [
  [/log ?in|sign ?in|account|password/i, 'person.badge.key'],
  [/score|match|league|trophy|win/i, 'trophy'],
  [/stat|chart|graph|report|analytics/i, 'chart.bar'],
  [/list|table|index/i, 'list.bullet'],
  [/search|find|filter/i, 'magnifyingglass'],
  [/setting|preference|option/i, 'gearshape'],
  [/map|location|place/i, 'map'],
  [/photo|image|picture|gallery/i, 'photo'],
  [/camera|scan/i, 'camera'],
  [/chat|message|comment/i, 'bubble.left.and.bubble.right'],
  [/calendar|schedule|date|event/i, 'calendar'],
  [/profile|user|player|member/i, 'person.crop.circle'],
  [/home|dashboard|start/i, 'house'],
  [/pay|checkout|price|money/i, 'creditcard'],
  [/cart|shop|store|order/i, 'cart'],
  [/game|play|level/i, 'gamecontroller'],
  [/music|sound|audio/i, 'music.note'],
  [/note|text|write|journal/i, 'note.text'],
  [/add|new|create|form/i, 'plus.circle'],
  [/notif|alert|remind/i, 'bell'],
  [/share|export/i, 'square.and.arrow.up'],
  [/data|save|store|database|sync/i, 'cylinder'],
  [/test|check|verify/i, 'checkmark.seal'],
  [/publish|deploy|web|site/i, 'globe'],
  [/design|theme|colou?r|style/i, 'paintbrush'],
  [/timer|clock|time/i, 'timer'],
]

export function pickIcon(given: string | undefined, title: string, description: string): string {
  if (given && /^[a-z0-9]+(\.[a-z0-9]+)*$/.test(given) && given.length <= 60) return given
  const text = `${title} ${description}`
  for (const [re, icon] of ICON_SYNONYMS) if (re.test(text)) return icon
  return 'circle.dashed'
}

export function glyphWords(title: string): string {
  return title.split(/\s+/).filter((w) => w.length > 2).slice(0, 3).join(' ').toLowerCase()
}

/** Milestone changes recorded as operations so they merge with the owner's own edits (rule 61). */
export type RoadmapOp =
  | { op: 'add'; milestone: Milestone }
  | { op: 'update'; id: string; fields: Partial<Pick<Milestone, 'title' | 'description' | 'icon_name' | 'mockup_brief'>> }
  | { op: 'delete'; id: string }
  | { op: 'reorder'; ids: string[] }
  | { op: 'status'; id: string; status: Status; done_by: 'system' | 'owner' | null }
  | { op: 'thread'; id: string; thread_id: string }
  | { op: 'spec'; id: string; spec_slug: string }
  | { op: 'commit'; id: string; sha: string }
  | { op: 'replace_shas'; id: string; shas: string[] }
  | { op: 'mockup'; id: string; paths: string[] }
  | { op: 'retest'; id: string; failed: string | null }

export function applyRoadmapOps(r: Roadmap, ops: RoadmapOp[], now = Date.now()): Roadmap {
  const ms = r.milestones.map((m) => ({ ...m }))
  const stamp = (m: Milestone) => { m.updated_at = isoNow(now) }
  const find = (id: string) => ms.find((m) => m.id === id)
  for (const o of ops) {
    switch (o.op) {
      case 'add':
        if (!find(o.milestone.id)) ms.push({ ...o.milestone, position: ms.length ? Math.max(...ms.map((m) => m.position)) + 1 : 0 })
        break
      case 'update': {
        const m = find(o.id)
        if (!m) break
        if (o.fields.description !== undefined && o.fields.description !== m.description && m.mockup_paths.length) m.mockup_stale = true
        Object.assign(m, Object.fromEntries(Object.entries(o.fields).filter(([, v]) => v !== undefined)))
        stamp(m)
        break
      }
      case 'retest': {
        const m = find(o.id)
        if (m) { m.retest_failed = o.failed; m.retest_at = isoNow(now) }
        break
      }
      case 'mockup': {
        const m = find(o.id)
        if (m) { m.mockup_paths = o.paths; m.mockup_stale = false; stamp(m) }
        break
      }
      case 'delete': {
        const i = ms.findIndex((m) => m.id === o.id)
        if (i >= 0) ms.splice(i, 1)
        break
      }
      case 'reorder': {
        const order = new Map(o.ids.map((id, i) => [id, i]))
        ms.sort((a, b) => (order.get(a.id) ?? 1e6 + a.position) - (order.get(b.id) ?? 1e6 + b.position))
        ms.forEach((m, i) => { m.position = i })
        break
      }
      case 'status': { const m = find(o.id); if (m) { m.status = o.status; m.done_by = o.done_by; stamp(m) } break }
      case 'thread': { const m = find(o.id); if (m && !m.thread_id) { m.thread_id = o.thread_id; stamp(m) } break }
      case 'spec': { const m = find(o.id); if (m) { m.spec_slug = o.spec_slug; stamp(m) } break }
      case 'commit': { const m = find(o.id); if (m && !m.commit_shas.includes(o.sha)) { m.commit_shas.push(o.sha); stamp(m) } break }
      case 'replace_shas': { const m = find(o.id); if (m) { m.commit_shas = o.shas; stamp(m) } break }
    }
  }
  return { milestones: ms }
}

export function newMilestone(input: { title: string; description: string; icon_name?: string; glyph_words?: string; mockup_brief?: string }, now = Date.now()): Milestone {
  return {
    id: randomUUID(), position: 0, title: input.title.slice(0, 120), description: input.description.slice(0, 4000),
    glyph_words: input.glyph_words ?? glyphWords(input.title), icon_name: pickIcon(input.icon_name, input.title, input.description),
    status: 'pending', done_by: null, thread_id: null, spec_slug: null, mockup_brief: input.mockup_brief ?? null,
    mockup_paths: [], mockup_stale: false, commit_shas: [], branch: 'main', updated_at: isoNow(now),
  }
}

/** Rule 25: done (by the system) only when every checklist task passed and there is at least one commit. */
export function canMarkDone(m: Milestone, allTasksPassed: boolean): boolean {
  return allTasksPassed && m.commit_shas.length > 0
}

export interface RoadmapCounts { added: number; updated: number; deleted: number }

/**
 * The milestone a tool call means. The AI may give the id, its first 8 characters, the card's number ("2", "02",
 * "#2", "position:1"), or its title (19 Dec: it tried "02 · First playable…", "02" and "position:1" and every one was
 * refused, so a finished milestone stayed open).
 */
export function findMilestone(ms: Milestone[], ref: unknown): Milestone | undefined {
  const r = String(ref ?? '').trim()
  if (!r) return undefined
  const sorted = [...ms].sort((a, b) => a.position - b.position)
  const exact = sorted.find((m) => m.id === r)
  if (exact) return exact
  const short = r.replace(/^\[|\]$/g, '').toLowerCase()
  if (/^[0-9a-f-]{6,}$/.test(short)) { const hits = sorted.filter((m) => m.id.startsWith(short)); if (hits.length === 1) return hits[0] }
  const pos = /^position\s*[:=]?\s*(\d+)$/i.exec(r)
  if (pos) return sorted.find((m) => m.position === Number(pos[1]))
  const num = /^(?:#|no\.?\s*|milestone\s*)?(\d{1,3})$/i.exec(r)
  if (num) return sorted[Number(num[1]) - 1]
  // Titles compared without case, punctuation or a leading card number ("02 · First playable" = "First playable").
  const norm = (t: string) => t.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim().replace(/^\d{1,3} /, '')
  const t = norm(r)
  const byTitle = sorted.filter((m) => norm(m.title) === t)
  if (byTitle.length === 1) return byTitle[0]
  const starts = sorted.filter((m) => t.length >= 4 && (norm(m.title).startsWith(t) || t.startsWith(norm(m.title))))
  if (starts.length === 1) return starts[0]
  // "02 · First playable version" where the card's own title starts with its number.
  const lead = /^(\d{1,3})\b/.exec(r)
  if (lead) { const hits = sorted.filter((m) => new RegExp(`^0*${Number(lead[1])}\\b`).test(m.title)); if (hits.length === 1) return hits[0] }
  return undefined
}

/** The error when a reference matches no card: what to use instead. */
function noSuch(ms: Milestone[], ref: unknown): Error {
  const list = [...ms].sort((a, b) => a.position - b.position).slice(0, 30).map((m, i) => `${i + 1} = ${m.id.slice(0, 8)} (${m.title.slice(0, 50)})`).join('; ')
  return new Error(`no milestone matches "${String(ref ?? '').slice(0, 60)}". Give its number, its id or the first 8 characters of the id: ${list}`)
}

/**
 * Milestone tools for one planning turn. Collects operations; the caller saves them.
 * Results are short plain text; card text the agent wrote comes back as data.
 */
export class MilestoneToolbox {
  ops: RoadmapOp[] = []
  counts: RoadmapCounts = { added: 0, updated: 0, deleted: 0 }
  constructor(private base: Roadmap, private now = Date.now) {}

  get current(): Roadmap { return applyRoadmapOps(this.base, this.ops, this.now()) }

  run(name: string, input: Record<string, any>): string {
    switch (name) {
      case 'milestone_list': {
        // Numbered, with the short id first: any of these works as id in the other milestone tools.
        const ms = this.current.milestones.sort((a, b) => a.position - b.position)
        return `${ms.length} milestones. Use the number (1 to ${ms.length}) or the id in the other milestone tools.\n\n` +
          ms.map((m, i) => `${i + 1}. [${m.id.slice(0, 8)}] ${m.status}: ${m.title}\n   ${m.description.replace(/\s+/g, ' ').slice(0, 1200)}`).join('\n')
      }
      case 'milestone_add': {
        const m = newMilestone({ title: input.title, description: input.description, icon_name: input.icon_name, glyph_words: input.glyph_words, mockup_brief: input.mockup_brief }, this.now())
        this.ops.push({ op: 'add', milestone: m })
        this.counts.added++
        return `added ${m.id}`
      }
      case 'milestone_update': {
        const found = findMilestone(this.current.milestones, input.id)
        if (!found) throw noSuch(this.current.milestones, input.id)
        if ('status' in input) throw new Error('use milestone_status to change status')
        this.ops.push({ op: 'update', id: found.id, fields: { title: input.title, description: input.description, icon_name: input.icon_name ? pickIcon(input.icon_name, '', '') : undefined, mockup_brief: input.mockup_brief } })
        this.counts.updated++
        return `updated ${found.id}`
      }
      case 'milestone_status': {
        const m = findMilestone(this.current.milestones, input.id)
        if (!m) throw noSuch(this.current.milestones, input.id)
        const status = String(input.status)
        if (!['pending', 'in_progress', 'done'].includes(status)) throw new Error('status is pending, in_progress or done')
        const proof = String(input.proof ?? '').trim()
        if (status === 'done' && proof.length < 12) throw new Error('say what you checked and what it showed (proof) before marking it done')
        this.ops.push({ op: 'status', id: m.id, status: status as Status, done_by: status === 'done' ? 'system' : null })
        this.counts.updated++
        return status === 'done' ? `marked "${m.title}" done (${proof.slice(0, 200)})` : `marked "${m.title}" ${status}`
      }
      case 'milestone_delete': {
        const m = findMilestone(this.current.milestones, input.id)
        if (!m) throw noSuch(this.current.milestones, input.id)
        if (m.status !== 'pending') throw new Error('that milestone has started; ask the owner to remove it on the board')
        this.ops.push({ op: 'delete', id: m.id })
        this.counts.deleted++
        return `deleted "${m.title}"`
      }
      case 'milestone_reorder': {
        const ids = (input.ids as unknown[]).map((x) => findMilestone(this.current.milestones, x)?.id).filter((x): x is string => !!x)
        this.ops.push({ op: 'reorder', ids })
        this.counts.updated++
        return 'reordered'
      }
      default: throw new Error(`no such tool ${name}`)
    }
  }
}

export const PLAN_SYSTEM = `You are planning the owner's app as a Roadmap of milestones. Use the milestone tools; never write code here.
Each milestone is one thing the owner can see working, small enough for one build session.
Write 3 to 8 milestones for a new app. Each description says what it does in plain words and ends with a "Done when ..." sentence that can be checked.
Pick an SF Symbol name for icon_name (for example "list.bullet", "trophy", "person.crop.circle").
For a milestone about how a screen looks, add mockup_brief in four parts: purpose; regions top to bottom; exact words; palette and type.
Reply in one or two plain sentences when finished.`

export const MORE_IDEAS = 'Look at what this project now does, then propose the next milestones.'
