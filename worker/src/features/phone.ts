import type { ToolSpec } from '../ai/tools.js'
import { asData } from '../ai/harness.js'

/**
 * On this iPhone (rule 73): tools the phone runs with Apple's frameworks. The build computer sends
 * the call to the app; the app asks the owner, runs it and answers. They only work while Rocket
 * is open on the phone; otherwise the step says why. Reads are blocked once the task has read
 * outside content (rule 52), and the fewest fields come back.
 */
export type PhoneGroup = 'calendar' | 'reminders' | 'photos' | 'contacts' | 'location' | 'files'
export const PHONE_GROUPS: PhoneGroup[] = ['calendar', 'reminders', 'photos', 'contacts', 'location', 'files']

export const PHONE_TOOLS: (ToolSpec & { group: PhoneGroup; reads: boolean; asks: boolean })[] = [
  {
    name: 'phone_calendar_events', group: 'calendar', reads: true, asks: false, write: false,
    description: "Read events from the owner's iPhone calendars between two dates (at most 31 days apart). The owner sees the dates and approves on the phone. Returns title, start, end, all-day and calendar name only.",
    input: { type: 'object', properties: { from: { type: 'string', description: 'ISO date or date-time' }, to: { type: 'string', description: 'ISO date or date-time' } }, required: ['from', 'to'], additionalProperties: false },
  },
  {
    name: 'phone_calendar_add', group: 'calendar', reads: false, asks: true, write: false,
    description: "Add an event to the owner's default iPhone calendar. Always asks the owner first.",
    input: { type: 'object', properties: { title: { type: 'string' }, start: { type: 'string' }, end: { type: 'string' }, all_day: { type: 'boolean' }, notes: { type: 'string' } }, required: ['title', 'start', 'end'], additionalProperties: false },
  },
  {
    name: 'phone_reminders_list', group: 'reminders', reads: true, asks: false, write: false,
    description: "List the owner's iPhone reminders that aren't done (or include done ones). The owner approves on the phone. Returns title, due date, done and list name only.",
    input: { type: 'object', properties: { include_done: { type: 'boolean' } }, additionalProperties: false },
  },
  {
    name: 'phone_reminders_add', group: 'reminders', reads: false, asks: true, write: false,
    description: "Add a reminder to the owner's default Reminders list. Always asks the owner first.",
    input: { type: 'object', properties: { title: { type: 'string' }, due: { type: 'string', description: 'optional ISO date-time' } }, required: ['title'], additionalProperties: false },
  },
  {
    name: 'phone_photos_pick', group: 'photos', reads: true, asks: false, write: true,
    description: "Ask the owner to pick up to 5 photos on their iPhone (Apple's photo picker: you only get what they pick). The photos are saved into this project under the folder you give (default public/photos) as JPEGs without location data. Returns the file paths and sizes.",
    input: { type: 'object', properties: { reason: { type: 'string', description: 'shown to the owner, e.g. "a photo for the home page"' }, folder: { type: 'string' }, limit: { type: 'number' } }, required: ['reason'], additionalProperties: false },
  },
]

export const CONTACT_FIELDS = ['phone', 'email', 'address', 'birthday'] as const
PHONE_TOOLS.push(
  {
    name: 'phone_contacts_pick', group: 'contacts', reads: true, asks: false, write: false,
    description: "Ask the owner to pick up to 5 contacts on their iPhone (Apple's contact picker: you only get the ones they pick). Returns each contact's name plus only the fields you ask for (phone, email, address, birthday).",
    input: { type: 'object', properties: { reason: { type: 'string', description: 'shown to the owner' }, fields: { type: 'array', items: { type: 'string', enum: [...CONTACT_FIELDS] } }, limit: { type: 'number' } }, required: ['reason'], additionalProperties: false },
  },
  {
    name: 'phone_location_now', group: 'location', reads: true, asks: false, write: false,
    description: "Ask the owner to share where their iPhone is right now, once. They see a \"Share my location now?\" sheet. Returns the town and country, plus coordinates rounded to about 1 km (or about 10 m if you set precise and say why).",
    input: { type: 'object', properties: { reason: { type: 'string', description: 'shown to the owner' }, precise: { type: 'boolean' } }, required: ['reason'], additionalProperties: false },
  },
  {
    name: 'phone_files_pick', group: 'files', reads: true, asks: false, write: true,
    description: "Ask the owner to pick up to 5 files from the Files app on their iPhone (Apple's file picker: you only get what they pick). The files are saved into this project under the folder you give (default files) with their own names. Returns the file paths and sizes.",
    input: { type: 'object', properties: { reason: { type: 'string', description: 'shown to the owner, e.g. "the fixtures spreadsheet"' }, folder: { type: 'string' }, limit: { type: 'number' } }, required: ['reason'], additionalProperties: false },
  },
)

/** A picked file's name kept readable and safe inside the project. */
export function pickedFileName(raw: unknown, n: number): string {
  const name = String(raw ?? '').split(/[\\/]/).pop() ?? ''
  const m = /^(.*?)(\.[A-Za-z0-9]{1,8})?$/.exec(name)!
  const base = (m[1] ?? '').toLowerCase().replace(/[^a-z0-9-]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 60) || `file-${n + 1}`
  return base + (m[2] ?? '').toLowerCase()
}

export function phoneToolsFor(on: unknown): typeof PHONE_TOOLS {
  const set = new Set(Array.isArray(on) ? on.filter((x): x is PhoneGroup => PHONE_GROUPS.includes(x)) : [])
  return PHONE_TOOLS.filter((t) => set.has(t.group))
}

export const PHONE_TIMEOUT_MS = 5 * 60_000

/** Checks the model's input before the phone ever sees it. */
export function checkPhoneInput(name: string, input: Record<string, any>): string | null {
  if (name === 'phone_calendar_events') {
    const a = Date.parse(String(input.from)), b = Date.parse(String(input.to))
    if (!Number.isFinite(a) || !Number.isFinite(b)) return 'Give from and to as ISO dates.'
    if (b < a) return '"to" is before "from".'
    if (b - a > 31 * 86_400_000) return 'Ask for at most 31 days at a time.'
  }
  if (name === 'phone_calendar_add') {
    if (!String(input.title ?? '').trim()) return 'The event needs a title.'
    if (!Number.isFinite(Date.parse(String(input.start))) || !Number.isFinite(Date.parse(String(input.end)))) return 'Give start and end as ISO date-times.'
  }
  if (name === 'phone_reminders_add' && !String(input.title ?? '').trim()) return 'The reminder needs a title.'
  if ((name === 'phone_contacts_pick' || name === 'phone_location_now' || name === 'phone_files_pick') && !String(input.reason ?? '').trim()) return 'Say why, in a few words the owner will see.'
  if (name === 'phone_contacts_pick' && input.fields !== undefined && (!Array.isArray(input.fields) || input.fields.some((f: unknown) => !CONTACT_FIELDS.includes(f as any)))) return `fields can only be ${CONTACT_FIELDS.join(', ')}.`
  if (name === 'phone_reminders_add' && input.due !== undefined && !Number.isFinite(Date.parse(String(input.due)))) return 'Give due as an ISO date-time.'
  return null
}

/** A safe folder inside the project for picked photos. */
export function photoFolder(raw: unknown): string {
  const f = String(raw ?? 'public/photos').replace(/\\/g, '/').split('/').filter((p) => p && p !== '.' && p !== '..' && !p.startsWith('.')).join('/')
  return f || 'public/photos'
}

export interface PhoneAnswer { ok: boolean; result?: string; error?: string; files?: { name: string; b64: string }[] }

export function phoneResult(name: string, a: PhoneAnswer): string {
  if (!a.ok) return a.error ?? 'The owner said no on the phone.'
  return asData(`phone:${name.replace(/^phone_/, '')}`, a.result ?? 'done')
}
