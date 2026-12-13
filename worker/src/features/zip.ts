import fs from 'node:fs/promises'
import path from 'node:path'
import os from 'node:os'
import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { git } from '../git.js'

const run = promisify(execFile)

/**
 * Own it (step 8): ZIP of the current branch including .rocket/roadmap.json and the canvas layout;
 * import from a ZIP or a public GitHub URL with a size limit, skipping node_modules and build
 * folders. Imported text is untrusted data.
 */
export const MAX_ZIP_BYTES = 100 * 1024 * 1024
export const MAX_UNPACKED_BYTES = 300 * 1024 * 1024
export const MAX_FILES = 20_000
export const SKIP_IMPORT = /(^|\/)(node_modules|dist|build|\.next|\.git|\.DS_Store|__MACOSX|coverage|target)(\/|$)/

export async function exportZip(projectDir: string, extras: Record<string, unknown>, opts: { allowFileProtocol?: boolean } = {}): Promise<{ file: string; bytes: number }> {
  const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'rocket-export-'))
  const tree = path.join(tmp, 'project')
  await fs.mkdir(tree)
  const tar = path.join(tmp, 'tree.tar')
  await git(projectDir, ['archive', '--format=tar', '-o', tar, 'HEAD'], opts)
  await run('tar', ['-xf', tar, '-C', tree])
  await fs.rm(tar)
  for (const [rel, value] of Object.entries(extras)) {
    const full = path.join(tree, rel)
    await fs.mkdir(path.dirname(full), { recursive: true })
    await fs.writeFile(full, JSON.stringify(value, null, 2) + '\n')
  }
  const file = path.join(tmp, `${path.basename(projectDir)}.zip`)
  await run('zip', ['-q', '-r', '-X', file, '.'], { cwd: tree })
  const st = await fs.stat(file)
  return { file, bytes: st.size }
}

export interface Unpacked { dir: string; files: number; skipped: number; roadmap?: unknown; canvas?: unknown }

/** List first, check every name and size, then extract (zip-slip, symlinks and bombs refused). */
export async function unpackZip(zipFile: string): Promise<Unpacked> {
  const st = await fs.stat(zipFile)
  if (st.size > MAX_ZIP_BYTES) throw new Error('That ZIP is bigger than 100 MB.')
  const { stdout } = await run('unzip', ['-Z', '-l', zipFile], { maxBuffer: 64 * 1024 * 1024 }).catch(() => { throw new Error('That file isn\'t a ZIP Rocket can read.') })
  const entries: { name: string; size: number; link: boolean }[] = []
  for (const line of stdout.split('\n')) {
    // perms  version os  size  type  csize  method  date  time  name
    const m = line.match(/^([-dlrwxstSTa-]{7,10})\s+\S+\s+\S+\s+(\d+)\s+\S+\s+\d+\s+\S+\s+\S+\s+\S+\s+(.+)$/)
    if (m) entries.push({ name: m[3], size: Number(m[2]), link: m[1].startsWith('l') })
  }
  if (!entries.length) throw new Error('That ZIP is empty.')
  if (entries.length > MAX_FILES) throw new Error('That ZIP has too many files.')
  if (entries.reduce((a, e) => a + e.size, 0) > MAX_UNPACKED_BYTES) throw new Error('That ZIP unpacks to more than 300 MB.')
  for (const e of entries) {
    if (e.link) throw new Error('That ZIP contains links, which Rocket doesn\'t import.')
    if (e.name.startsWith('/') || e.name.split('/').includes('..') || e.name.includes('\\')) throw new Error('That ZIP has unsafe file names.')
  }
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'rocket-import-'))
  const keep = entries.filter((e) => !e.name.endsWith('/') && !SKIP_IMPORT.test(e.name)).map((e) => e.name)
  // One shared top folder (GitHub-style zips) is stripped.
  const tops = new Set(keep.map((n) => n.split('/')[0]))
  const strip = tops.size === 1 && keep.every((n) => n.includes('/')) ? [...tops][0] + '/' : ''
  for (let i = 0; i < keep.length; i += 500) await run('unzip', ['-q', '-o', zipFile, ...keep.slice(i, i + 500), '-d', dir])
  if (strip) {
    const inner = path.join(dir, strip)
    const out = await fs.mkdtemp(path.join(os.tmpdir(), 'rocket-import-'))
    for (const e of await fs.readdir(inner)) await fs.rename(path.join(inner, e), path.join(out, e))
    await fs.rm(dir, { recursive: true })
    return finish(out, keep.length, entries.length - keep.length)
  }
  return finish(dir, keep.length, entries.length - keep.length)
}

async function finish(dir: string, files: number, skipped: number): Promise<Unpacked> {
  const read = async (rel: string) => { try { return JSON.parse(await fs.readFile(path.join(dir, rel), 'utf8')) } catch { return undefined } }
  return { dir, files, skipped, roadmap: await read('.rocket/roadmap.json'), canvas: await read('.rocket/canvas.json') }
}

/** Only public github.com repositories, cloned shallow without submodules or hooks. */
export function parseGitHubUrl(raw: string): { owner: string; repo: string; ref?: string } | null {
  const m = raw.trim().match(/^https:\/\/github\.com\/([A-Za-z0-9-]{1,39})\/([A-Za-z0-9._-]{1,100}?)(?:\.git)?(?:\/tree\/([A-Za-z0-9._\/-]{1,200}))?\/?$/)
  return m ? { owner: m[1], repo: m[2], ref: m[3] } : null
}

export async function cloneForImport(url: string, opts: { allowFileProtocol?: boolean; remote?: string } = {}): Promise<Unpacked> {
  const p = parseGitHubUrl(url)
  if (!p && !opts.remote) throw new Error('Use a github.com repository address.')
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'rocket-import-'))
  const args = ['clone', '-q', '--depth=1', ...(p?.ref ? ['--branch', p.ref] : []), opts.remote ?? `https://github.com/${p!.owner}/${p!.repo}.git`, dir]
  await git(os.tmpdir(), args, opts)
  await fs.rm(path.join(dir, '.git'), { recursive: true, force: true })
  let files = 0, skipped = 0
  const walk = async (d: string) => {
    for (const e of await fs.readdir(d, { withFileTypes: true })) {
      const full = path.join(d, e.name)
      const rel = path.relative(dir, full)
      if (SKIP_IMPORT.test(rel) || e.isSymbolicLink()) { await fs.rm(full, { recursive: true, force: true }); skipped++; continue }
      if (e.isDirectory()) await walk(full)
      else files++
    }
  }
  await walk(dir)
  return finish(dir, files, skipped)
}

/** Copy an unpacked tree into a project's working copy and commit it as the first checkpoint. */
export async function commitImport(projectDir: string, u: Unpacked, label: string, opts: { allowFileProtocol?: boolean } = {}): Promise<string> {
  await neutralise(u.dir)
  await fs.cp(u.dir, projectDir, { recursive: true, force: true, filter: (src) => { const rel = path.relative(u.dir, src); return rel !== '.git' && !rel.startsWith('.git/') } })
  const g = (a: string[]) => git(projectDir, a, opts)
  await g(['add', '-A'])
  await g(['commit', '-q', '--allow-empty', '-m', `Import from ${label}`])
  return g(['rev-parse', 'HEAD'])
}

/**
 * Imported text is untrusted: imported Rules become plain data, imported skills and helpers are
 * dropped, and imported GitHub workflows are switched off so nothing runs in the owner's account.
 */
export async function neutralise(dir: string) {
  const mv = async (from: string, to: string) => { try { await fs.rename(path.join(dir, from), path.join(dir, to)) } catch { /* absent */ } }
  await mv('.rocket/rules.md', '.rocket/imported-rules.md')
  await fs.rm(path.join(dir, '.rocket', 'skills'), { recursive: true, force: true })
  await fs.rm(path.join(dir, '.rocket', 'hooks.json'), { force: true })
  await fs.rm(path.join(dir, '.rocket', 'roadmap.json'), { force: true })
  await fs.rm(path.join(dir, '.rocket', 'canvas.json'), { force: true })
  // Specs come along, but never their approvals.
  for (const spec of await fs.readdir(path.join(dir, '.rocket', 'specs')).catch(() => [] as string[])) await fs.rm(path.join(dir, '.rocket', 'specs', spec, 'status.json'), { force: true })
  await mv('.github/workflows', '.github/imported-workflows-switched-off')
}
