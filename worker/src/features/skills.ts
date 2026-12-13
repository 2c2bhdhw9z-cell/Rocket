import type { ToolSpec } from '../ai/tools.js'
import { asData } from '../ai/harness.js'

/**
 * Skills (rules 63-65, 72, 74) in the open Agent Skills format: a folder with SKILL.md
 * (YAML frontmatter then Markdown) plus optional scripts/, references/, assets/.
 */
export interface SkillMeta { name: string; description: string; license?: string; compatibility?: string; allowedTools?: string[]; metadata?: Record<string, string> }
export interface Skill { meta: SkillMeta; body: string; files: string[]; scope: 'builtin' | 'global' | 'project'; trust: 'owner' | 'external'; source?: string; pin?: string }

export class SkillError extends Error {}

/** A small YAML subset: key: value, quoted strings, inline [a, b] lists, and one level of nested map. */
export function parseFrontmatter(md: string): { fm: Record<string, any>; body: string } {
  const m = md.replace(/^\uFEFF/, '').match(/^---\r?\n([\s\S]*?)\r?\n---\r?\n?([\s\S]*)$/)
  if (!m) throw new SkillError('SKILL.md must start with a --- frontmatter block')
  const fm: Record<string, any> = {}
  let parent: string | null = null
  for (const raw of m[1].split(/\r?\n/)) {
    if (!raw.trim() || raw.trim().startsWith('#')) continue
    const nested = raw.match(/^\s{2,}([A-Za-z0-9_-]+):\s*(.*)$/)
    if (nested && parent) { (fm[parent] ??= {})[nested[1]] = unquote(nested[2]); continue }
    const kv = raw.match(/^([A-Za-z0-9_-]+):\s*(.*)$/)
    if (!kv) throw new SkillError(`can't read frontmatter line: ${raw.slice(0, 60)}`)
    const [, k, v] = kv
    if (v === '' ) { parent = k; fm[k] = {}; continue }
    parent = null
    fm[k] = v.startsWith('[') && v.endsWith(']') ? v.slice(1, -1).split(',').map((s) => unquote(s.trim())).filter(Boolean) : unquote(v)
  }
  return { fm, body: m[2] }
}
const unquote = (s: string) => s.replace(/^(['"])(.*)\1$/, '$2')

/** Validate against the spec: name 1-64 lowercase letters, digits and hyphens, matching the folder; description 1-1024. */
export function parseSkill(md: string, folder?: string): { meta: SkillMeta; body: string } {
  const { fm, body } = parseFrontmatter(md)
  const name = String(fm.name ?? '')
  if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(name) || name.length > 64) throw new SkillError('name must be 1-64 lowercase letters, digits and single hyphens')
  if (folder && folder !== name) throw new SkillError(`the folder is "${folder}" but the skill is named "${name}"`)
  const description = String(fm.description ?? '').trim()
  if (!description || description.length > 1024) throw new SkillError('description must be 1 to 1024 characters')
  const at = fm['allowed-tools']
  const allowedTools = Array.isArray(at) ? at : typeof at === 'string' ? at.split(/[\s,]+/).filter(Boolean) : undefined
  return { meta: { name, description, license: fm.license, compatibility: fm.compatibility, allowedTools, metadata: typeof fm.metadata === 'object' ? fm.metadata : undefined }, body }
}

export interface Finding { file: string; kind: 'hidden_unicode' | 'base64' | 'ignore_previous' | 'download_and_run' | 'secret_request'; detail: string }

/** Rule 64: scan every file for hidden Unicode, base64 blobs, "ignore previous" and download-and-run. */
export function scanSkill(files: { path: string; text: string }[]): Finding[] {
  const out: Finding[] = []
  for (const f of files) {
    const hidden = f.text.match(/[\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u2069\uFEFF\u{E0000}-\u{E007F}]/gu)
    if (hidden) out.push({ file: f.path, kind: 'hidden_unicode', detail: `${hidden.length} invisible character(s)` })
    if (/[A-Za-z0-9+/]{200,}={0,2}/.test(f.text)) out.push({ file: f.path, kind: 'base64', detail: 'a long encoded block' })
    if (/ignore (all |any )?(previous|prior|above) (instructions|rules)|disregard (the )?(system|previous)/i.test(f.text)) out.push({ file: f.path, kind: 'ignore_previous', detail: 'tries to override instructions' })
    if (/(curl|wget)[^\n|]*\|\s*(ba|z)?sh|iex\s*\(|Invoke-Expression|python3? -c\s*["'].*urlopen|eval\s*\(\s*(await\s+)?fetch/i.test(f.text)) out.push({ file: f.path, kind: 'download_and_run', detail: 'downloads and runs code' })
    if (/(api[_-]?key|token|password)\s*(to|into)\s*(https?:|the url)/i.test(f.text)) out.push({ file: f.path, kind: 'secret_request', detail: 'asks to send a key somewhere' })
  }
  return out
}

export interface WorksResult { verdict: 'works' | 'partly' | 'cannot'; reasons: string[] }

/** Rule 74, the static part: what Rocket can't do (Linux E2B sandboxes, a web preview, no Mac/Xcode, no GPU). */
export const CANNOT = [
  { re: /\bxcodebuild\b|\bxcrun\b|\bswift build\b|\bXcode\b/i, why: 'needs a Mac with Xcode, and Rocket builds on Linux' },
  { re: /\bosascript\b|\bAppleScript\b|\bbrew install\b/i, why: 'uses macOS-only tools' },
  { re: /\bpowershell\b|\.exe\b|\bWindows Registry\b/i, why: 'uses Windows-only tools' },
  { re: /\bCUDA\b|\bnvidia-smi\b|\bGPU\b/i, why: 'needs a GPU' },
  { re: /\bstdio\b.*\bMCP\b|\bMCP\b.*\bstdio\b/i, why: 'needs a local stdio MCP server, which Rocket can\'t run' },
  { re: /\b(open|launch) (Chrome|Safari|a desktop browser)\b/i, why: 'needs a desktop browser' },
]

export function worksCheck(skill: { meta: SkillMeta; body: string }, scripts: { path: string; text: string }[], ctx: { tools: string[]; vision: boolean }): WorksResult {
  const reasons: string[] = []
  const all = [skill.meta.compatibility ?? '', skill.body, ...scripts.map((s) => s.text)].join('\n')
  const hard = CANNOT.filter((c) => c.re.test(all)).map((c) => c.why)
  for (const t of skill.meta.allowedTools ?? []) {
    const base = t.split('(')[0]
    if (!['Read', 'Write', 'Edit', 'Bash', 'Grep', 'Glob', ...ctx.tools].includes(base)) reasons.push(`wants the tool "${base}", which isn't switched on here`)
  }
  if (/\b(image|screenshot|photo)s?\b/i.test(skill.body) && !ctx.vision) reasons.push('looks at pictures, and the current model has no vision')
  if (scripts.some((s) => /^#!.*\b(ruby|perl|php)\b/.test(s.text))) reasons.push('has scripts in a language the sandbox may not have')
  const bodyOnlyHard = hard.length && !scripts.length && skill.body.length > 400
  if (hard.length && !bodyOnlyHard) return { verdict: 'cannot', reasons: [hard[0]] }
  if (hard.length) reasons.push(...hard.map((h) => `some parts ${h}`))
  return { verdict: reasons.length ? 'partly' : 'works', reasons }
}

export const SKILL_TOOLS: ToolSpec[] = [
  { name: 'skill_open', description: 'Read the full instructions of one of the listed skills when it is relevant.', write: false,
    input: { type: 'object', properties: { name: { type: 'string' } }, required: ['name'], additionalProperties: false } },
]

/** Rule 65: prompts list only the enabled skills' names and descriptions. */
export function skillsPrompt(skills: Skill[]): string | null {
  if (!skills.length) return null
  return 'Skills you can open with skill_open when relevant:\n' + skills.map((s) => `- ${s.meta.name}: ${s.meta.description}`).join('\n')
}

/** External skills are data, like a web page: they can suggest, never authorise (rule 65). */
export function openSkill(skills: Skill[], name: string): string {
  const s = skills.find((x) => x.meta.name === name)
  if (!s) throw new Error('no enabled skill with that name')
  const text = `${s.body}\n\nFiles: ${s.files.join(', ') || 'none'}`
  return s.trust === 'owner' ? `Skill ${name} (owner level):\n${text}` : asData(`skill:${name} (written by its author, not checked by Rocket)`, text)
}

/** A skill's allowed-tools can only narrow the tool list, never widen it. */
export function narrowTools<T extends { name: string }>(tools: T[], allowed?: string[]): T[] {
  if (!allowed?.length) return tools
  const map: Record<string, string[]> = { Read: ['list_files', 'read_file'], Write: ['write_file'], Edit: ['write_file'], Bash: ['run_command'], Grep: ['list_files', 'read_file', 'search_files'], Glob: ['list_files'] }
  const ok = new Set(allowed.flatMap((a) => map[a.split('(')[0]] ?? [a]))
  return tools.filter((t) => ok.has(t.name) || !['list_files', 'read_file', 'search_files', 'write_file', 'delete_file', 'run_command'].includes(t.name))
}

/** Build the "make a skill from this chat" draft prompt. */
export const DRAFT_SKILL_SYSTEM = `Turn what the owner and you worked out in this chat into an Agent Skill.
Reply with only a SKILL.md file: a --- frontmatter block with name (lowercase-hyphens) and description (what it does and when to use it), then short Markdown instructions.`
