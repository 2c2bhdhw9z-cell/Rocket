import { ALLOWED_COMMANDS } from '../ai/tools.js'
import { checkPassed } from './checks.js'
import { scrub } from '../security/scrub.js'

/**
 * Helpers (version 2): small checks the owner sets up, kept in .rocket/hooks.json (a protected
 * path the AI can't write). They run after each build, after a screen file changes, when the owner
 * taps Run, or once a day. They only run a check command on the preview computer and report;
 * they never change, delete or publish anything.
 */
export type HelperWhen = 'after_task' | 'after_screen_change' | 'manual' | 'daily'
export const HELPER_WHEN: HelperWhen[] = ['after_task', 'after_screen_change', 'manual', 'daily']
export type Helper = { id: string; name: string; when: HelperWhen; check: string }
export type HelperRun = { id: string; name: string; when: HelperWhen; at: string; ok: boolean; output: string }

export const HELPER_LIMIT = 12
const ID = /^[a-z0-9-]{1,40}$/

/** Only the allow-listed check commands, never npm install. */
export const isCheckCommand = (cmd: string) => !cmd.startsWith('npm install') && ALLOWED_COMMANDS.some((re) => re.test(cmd))

export function parseHelpers(value: unknown): { helpers: Helper[] } | { error: string } {
  const list = (value as any)?.helpers
  if (!Array.isArray(list)) return { error: 'helpers must be a list.' }
  if (list.length > HELPER_LIMIT) return { error: `Up to ${HELPER_LIMIT} helpers.` }
  const out: Helper[] = []
  for (const h of list) {
    const name = String(h?.name ?? '').trim().slice(0, 60)
    const check = String(h?.check ?? '').trim()
    if (!ID.test(String(h?.id ?? ''))) return { error: 'Each helper needs an id.' }
    if (!name) return { error: 'Each helper needs a name.' }
    if (!HELPER_WHEN.includes(h.when)) return { error: `"${name}": when must be one of ${HELPER_WHEN.join(', ')}.` }
    if (!isCheckCommand(check)) return { error: `"${name}": the check can be npm run build, npm test, npm run test, npm run lint or npx tsc --noEmit.` }
    if (out.some((x) => x.id === h.id)) return { error: 'Two helpers have the same id.' }
    out.push({ id: h.id, name, when: h.when, check })
  }
  return { helpers: out }
}

export function readHelpers(text: string): Helper[] {
  try { const r = parseHelpers(JSON.parse(text)); return 'helpers' in r ? r.helpers : [] } catch { return [] }
}

/** Files that change what's on screen: pages, components and styles. */
export const touchesScreens = (files: string[]) =>
  files.some((f) => /\.(tsx|jsx|vue|svelte|html|css|scss)$/i.test(f) && !/(^|\/)(test|tests|__tests__)\//.test(f) && !/\.test\./.test(f))

/** Which helpers fire for this moment. A build always counts as a task; screen ones need screen files. */
export function helpersFor(all: Helper[], moment: 'build' | 'manual' | 'daily', changed: string[] = [], id?: string): Helper[] {
  if (moment === 'manual') return all.filter((h) => (id ? h.id === id : true))
  if (moment === 'daily') return all.filter((h) => h.when === 'daily')
  return all.filter((h) => h.when === 'after_task' || (h.when === 'after_screen_change' && touchesScreens(changed)))
}

export async function runHelpers(list: Helper[], when: (h: Helper) => HelperWhen, run: (cmd: string) => Promise<string>, now: () => string): Promise<HelperRun[]> {
  const out: HelperRun[] = []
  for (const h of list) {
    const o = await run(h.check).catch((e) => `exit 1\n${String(e?.message ?? e)}`)
    out.push({ id: h.id, name: h.name, when: when(h), at: now(), ok: checkPassed(o), output: scrub(o).slice(-1200) })
  }
  return out
}

export function helperLine(runs: HelperRun[]): string {
  if (!runs.length) return ''
  const bad = runs.filter((r) => !r.ok)
  if (!bad.length) return runs.length === 1 ? `Helper “${runs[0].name}” passed.` : `All ${runs.length} helpers passed.`
  return `Helper${bad.length > 1 ? 's' : ''} ${bad.map((r) => `“${r.name}”`).join(', ')} found a problem. Nothing was changed; open Helpers to see what it said.`
}
