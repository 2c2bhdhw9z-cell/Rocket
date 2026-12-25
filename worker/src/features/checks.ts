import fs from 'node:fs/promises'
import path from 'node:path'
import { ALLOWED_COMMANDS } from '../ai/tools.js'
import type { Task } from './guided.js'

/**
 * Which check fits a checklist item. An item names its own check; Rocket runs it only when it is a known check
 * command for the kind of project it is in, and otherwise runs that kind's usual check. The project's computer is
 * Linux, so an iPhone app can't be built there: its items are kept and marked as not checked, never as failed.
 */
export type ProjectKind = 'web' | 'rust' | 'swift' | 'iphone'
export interface ProjectPart { kind: ProjectKind; /** '' for the project folder itself, or one folder inside it (a copied-in repository). */ folder: string }
export type Check = { cmd: string } | { unavailable: string }

export const NEEDS_MAC = 'building an iPhone app needs a Mac with Xcode, and the project\'s computer runs Linux'
const NEEDS_SWIFT = 'Swift isn\'t installed on the project\'s computer'

const CARGO = /^cargo (?:fmt --check|(?:test|build|check|clippy)(?: (?:(?:-p|--package) [A-Za-z0-9_-]+|--workspace|--all-targets|--all-features|--release|--lib|--bins|--tests|--locked))*(?: -- -D warnings)?)$/
const KINDS: Record<ProjectKind, { fits: (cmd: string) => boolean; usual: string | null; choices: string }> = {
  web: { fits: (c) => ALLOWED_COMMANDS.some((re) => re.test(c)), usual: 'npm run build', choices: 'npm run build | npm test | npx tsc --noEmit' },
  rust: { fits: (c) => CARGO.test(c), usual: 'cargo test', choices: 'cargo test | cargo build | cargo clippy' },
  swift: { fits: (c) => /^swift (build|test)$/.test(c), usual: 'swift build', choices: 'swift build | swift test' },
  iphone: { fits: () => false, usual: null, choices: 'xcodebuild build' },
}

async function kindsIn(dir: string): Promise<ProjectKind[]> {
  const names = await fs.readdir(dir).catch(() => [] as string[])
  const kinds: ProjectKind[] = []
  if (names.includes('package.json')) kinds.push('web')
  if (names.includes('Cargo.toml')) kinds.push('rust')
  if (names.some((n) => /\.(xcodeproj|xcworkspace)$/.test(n)) || await isXcodeGen(dir, names)) kinds.push('iphone')
  else if (names.includes('Package.swift')) kinds.push('swift')
  return kinds
}

/** XcodeGen keeps the project as project.yml and makes the .xcodeproj from it. */
async function isXcodeGen(dir: string, names: string[]): Promise<boolean> {
  return names.includes('project.yml') && /^targets:/m.test(await fs.readFile(path.join(dir, 'project.yml'), 'utf8').catch(() => ''))
}

/** What the project is made of: the project folder first, then the folders directly inside it. */
export async function projectParts(projectDir: string): Promise<ProjectPart[]> {
  const parts: ProjectPart[] = (await kindsIn(projectDir)).map((kind) => ({ kind, folder: '' }))
  const inside = await fs.readdir(projectDir, { withFileTypes: true }).catch(() => [])
  for (const e of inside.sort((a, b) => a.name.localeCompare(b.name))) {
    // The folder goes into a shell command, so only plain names count.
    if (!e.isDirectory() || !/^[A-Za-z0-9_][A-Za-z0-9 ._-]*$/.test(e.name) || ['node_modules', 'target', 'dist', 'build'].includes(e.name)) continue
    for (const kind of await kindsIn(path.join(projectDir, e.name))) parts.push({ kind, folder: e.name })
  }
  return parts
}

export async function checkFor(projectDir: string, t: Task): Promise<Check> {
  const found = await projectParts(projectDir)
  // Nothing there yet: the item's own check says what it is about to become, and a web project is the usual case.
  const parts: ProjectPart[] = found.length ? found : (['web', 'rust', 'swift', 'iphone'] as const).map((kind) => ({ kind, folder: '' }))
  const asked = t.check.replace(/^`|`$/g, '').trim()
  const cd = asked.match(/^cd (['"]?)([^'"&;|]+?)\1\/? && (.+)$/)
  const folder = cd?.[2].replace(/^\.\//, '').replace(/\/$/, '')
  const cmd = cd ? cd[3].trim() : asked
  const here = folder === undefined ? parts : parts.filter((p) => p.folder === folder)
  const at = (p: ProjectPart, c: string) => ({ cmd: p.folder ? `cd '${p.folder}' && ${c}` : c })
  if (/^(xcodebuild|xcrun)\b/.test(cmd) && here.some((p) => p.kind === 'iphone')) return { unavailable: NEEDS_MAC }
  const fit = here.find((p) => KINDS[p.kind].fits(cmd))
  if (fit) return at(fit, cmd)
  const main = here[0] ?? parts[0]
  const usual = KINDS[main.kind].usual
  return usual ? at(main, usual) : { unavailable: NEEDS_MAC }
}

/** For the prompts: the checks an item may name in this project. */
export async function checkChoices(projectDir: string): Promise<string> {
  const parts = await projectParts(projectDir)
  if (!parts.length) return `${KINDS.web.choices} (or, for a Rust project, ${KINDS.rust.choices}; for a Swift package, ${KINDS.swift.choices}; for an iPhone app, ${KINDS.iphone.choices})`
  return parts.slice(0, 6).map((p) => KINDS[p.kind].choices.split(' | ').map((c) => (p.folder ? `cd '${p.folder}' && ${c}` : c)).join(' | ')).join(' | ')
}

/** A check's output passed: no non-zero exit, npm error, TypeScript error or failing test. */
export const checkPassed = (o: string) => !/^exit [1-9]/m.test(o) && !/ERR!|error TS|FAIL/.test(o)

export type CheckResult = { ok: true; notChecked?: string } | { ok: false; output: string }

/** Runs an item's check. The kind of project is looked up now, because the item may have just created it. */
export async function runCheck(projectDir: string, t: Task, run: (cmd: string) => Promise<string>): Promise<CheckResult> {
  const check = await checkFor(projectDir, t)
  if ('unavailable' in check) return { ok: true, notChecked: check.unavailable }
  const output = await run(check.cmd).catch((e) => `exit 1\n${String((e as Error)?.message ?? e)}`)
  const tool = check.cmd.replace(/^cd '[^']+' && /, '').split(' ')[0]
  if (tool === 'swift' && /^exit 127$/m.test(output)) return { ok: true, notChecked: NEEDS_SWIFT }
  // cargo and swift report failure in the exit code; their output may quote names like STATUS_FAILED.
  const ok = tool === 'cargo' || tool === 'swift' ? !/^exit [1-9]/m.test(output) : checkPassed(output)
  return ok ? { ok } : { ok, output }
}

/** How the check is described to the AI before it starts an item. */
export async function checkBrief(projectDir: string, t: Task): Promise<string> {
  const check = await checkFor(projectDir, t)
  return 'cmd' in check ? `It will be checked with: ${check.cmd}.` : `It can't be checked automatically (${check.unavailable}), so read your changes over carefully.`
}
