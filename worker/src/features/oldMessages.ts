import type { ToolSpec } from '../ai/tools.js'
import { asData } from '../ai/harness.js'

const obj = (properties: Record<string, unknown>, required: string[] = []) => ({ type: 'object', properties, required, additionalProperties: false })

/** Look up exact wording in saved messages, including ones already summed up (rule 37 / Part 3 Step 4). */
export const SEARCH_MESSAGES_TOOL: ToolSpec = {
  name: 'search_old_messages',
  description: 'Search the full saved messages of this chat (including parts that were summed up) for a word or phrase, and return the matching lines. Nothing is deleted; this only reads.',
  write: false,
  input: obj({ query: { type: 'string' }, limit: { type: 'number' } }, ['query']),
}

export interface SavedMessage {
  id?: string
  role?: string
  text?: string
  content?: string
  created_at?: string
}

export function searchMessages(messages: SavedMessage[], query: string, limit = 20): string {
  const q = query.trim().toLowerCase()
  if (!q) throw new Error('a search query is needed')
  const words = q.split(/\s+/).filter(Boolean)
  const hits: { at?: string; role: string; text: string }[] = []
  for (const m of messages) {
    const text = String(m.text ?? m.content ?? '')
    if (!text) continue
    const hay = text.toLowerCase()
    if (!words.every((w) => hay.includes(w))) continue
    hits.push({ at: m.created_at, role: String(m.role ?? 'message'), text })
    if (hits.length >= Math.max(1, Math.min(50, limit))) break
  }
  return asData('old-messages', JSON.stringify({ query, count: hits.length, matches: hits.map((h) => ({ role: h.role, at: h.at, text: h.text.slice(0, 2000) })) }))
}
