import type { HMessage } from '../ai/harness.js'

/** One chat of a project (projects/<slug>/chats.json in rocket-data). The first chat's id is the project slug. */
export interface ChatEntry {
  id: string
  project_slug: string
  title: string
  milestone_id?: string | null
  continued_from?: string | null
  continued_in?: string | null
  forked_from?: string | null
  /** 'main' for the app itself; a fork works on its own git branch. */
  branch: string
  summary?: string | null
  /** Compact: the older part of this chat, summed up in place (the phone shows it as one row and sends it instead). */
  compact_summary?: string | null
  /** The last message id that compact_summary covers. */
  compacted_through?: string | null
  /** Messages taken back by Edit or Regenerate: kept in the log, left out of the chat. */
  hidden?: string[]
  created_at: string
}
export interface ChatsFile { chats: ChatEntry[] }

/** The chats list always includes the project's first chat. */
export function withMain(f: ChatsFile, slug: string, at: string): ChatsFile {
  if (f.chats.some((c) => c.id === slug)) return f
  return { chats: [{ id: slug, project_slug: slug, title: 'First chat', branch: 'main', created_at: at }, ...f.chats] }
}

export function titleFor(f: ChatsFile, base: string, kind: 'continued' | 'fork'): string {
  const n = f.chats.filter((c) => (kind === 'fork' ? c.forked_from : c.continued_from)).length + 1
  return kind === 'fork' ? `Fork ${n} of ${base}` : `${base} (part ${n + 1})`
}

/** Owner/assistant turns sent by the phone, cleaned to plain history. */
export function cleanHistory(raw: unknown, max = 200): HMessage[] {
  if (!Array.isArray(raw)) return []
  const out: HMessage[] = []
  for (const r of raw.slice(-max)) {
    const role = (r as any)?.role
    const text = String((r as any)?.content ?? (r as any)?.text ?? '').slice(0, 40_000)
    if (!text) continue
    if (role === 'user') out.push({ role: 'user', provenance: 'owner', text })
    else if (role === 'assistant') out.push({ role: 'assistant', text } as HMessage)
  }
  return out
}

export const forkBranch = (id: string) => `rocket-fork-${id.slice(0, 12)}`
export const FORK_BRANCH = /^rocket-fork-[a-z0-9-]{1,12}$/
