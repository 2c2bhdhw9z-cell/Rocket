import fs from 'node:fs'
import fsp from 'node:fs/promises'
import path from 'node:path'
import { spawn, execFile } from 'node:child_process'
import { createServer, type SecretStore } from './server.js'
import { safeProjectPath } from './security/paths.js'
import { checkCommand } from './ai/tools.js'
import { applyHashRouting, PUBLISH_BASE } from './features/publishSite.js'

/**
 * Runs inside each preview computer (rule 3) next to the Vite dev server. It only accepts file
 * syncs and allow-listed commands from the build computer that claimed it. No keys live here.
 */
export const SKIP = /^(node_modules|\.git|dist|build)(\/|$)/

export function createPreviewAgent(appDir: string, secrets: SecretStore) {
  return createServer(secrets, {
    async route(method, p, body) {
      if (method === 'POST' && p === '/sync') {
        const files = Array.isArray(body?.files) ? body.files : []
        const deletes: string[] = Array.isArray(body?.deletes) ? body.deletes : []
        if (body?.full) {
          const keep = new Set(files.map((f: any) => String(f.path)))
          for (const rel of await listFiles(appDir)) if (!keep.has(rel)) await fsp.rm(path.join(appDir, rel), { force: true })
        }
        for (const f of files) {
          const rel = String(f.path)
          if (SKIP.test(rel)) continue
          const full = safeProjectPath(appDir, rel, { forWrite: false })
          await fsp.mkdir(path.dirname(full), { recursive: true })
          await fsp.writeFile(full, Buffer.from(String(f.b64 ?? ''), 'base64'))
        }
        for (const rel of deletes) if (!SKIP.test(rel)) await fsp.rm(safeProjectPath(appDir, rel, { forWrite: false }), { force: true })
        return { status: 200, body: { ok: true, written: files.length, deleted: deletes.length } }
      }
      if (method === 'POST' && p === '/run') {
        // Any shell command, in the app's folder (this computer holds no keys). Output is kept to the last part.
        let cmd: string
        try { cmd = checkCommand(body?.command) } catch (e) { return { status: 400, body: { error: (e as Error).message } } }
        if (!body?.collect) return { status: 200, body: await shell(cmd, appDir) }
        // The files the command changed come back, so edits made with commands (sed, cargo fmt…) are saved to the project.
        const before = await snapshot(appDir)
        const r = await shell(cmd, appDir)
        return { status: 200, body: { ...r, ...(await changesSince(appDir, before)) } }
      }
      if (method === 'POST' && p === '/export-site') {
        // Publishing: build the app for its web address (base like /myapp/) and hand back the files.
        const base = String(body?.base ?? '/')
        if (!/^\/[a-z0-9-]{0,61}\/?$/.test(base)) return { status: 400, body: { error: 'bad base path' } }
        return { status: 200, body: await exportSite(appDir, base) }
      }
      return { status: 404, body: { error: 'no such endpoint' } }
    },
  })
}

/** Build output and tool caches: never sent back to the project. */
const NOT_PROJECT = /(^|\/)(node_modules|\.git|target|dist|build|__pycache__|\.venv|venv|\.cache|\.next|\.gradle|\.pytest_cache|\.mypy_cache|DerivedData)(\/|$)/

/** Every file in the app folder (outside build output) with its size and change time. */
export async function snapshot(root: string, limit = 50_000): Promise<Map<string, string>> {
  const out = new Map<string, string>()
  const walk = async (d: string) => {
    let entries: fs.Dirent[]
    try { entries = await fsp.readdir(d, { withFileTypes: true }) } catch { return }
    for (const e of entries) {
      if (out.size >= limit) return
      const full = path.join(d, e.name)
      const rel = path.relative(root, full)
      if (NOT_PROJECT.test(rel)) continue
      if (e.isDirectory()) await walk(full)
      else if (e.isFile()) { try { const s = await fsp.stat(full); out.set(rel, `${s.size}:${s.mtimeMs}`) } catch { /* gone */ } }
    }
  }
  await walk(root)
  return out
}

/** What changed since the snapshot: new and edited files (up to 1 MB each, 8 MB and 400 files in all), and deleted ones. */
export async function changesSince(root: string, before: Map<string, string>) {
  const after = await snapshot(root)
  const files: { path: string; b64: string }[] = []
  const skipped: string[] = []
  let bytes = 0
  for (const [rel, sig] of after) {
    if (before.get(rel) === sig) continue
    const size = Number(sig.split(':')[0])
    if (size > 1_000_000 || bytes + size > 8_000_000 || files.length >= 400) { skipped.push(rel); continue }
    try { const buf = await fsp.readFile(path.join(root, rel)); files.push({ path: rel, b64: buf.toString('base64') }); bytes += buf.length } catch { /* gone */ }
  }
  const deletes = [...before.keys()].filter((rel) => !after.has(rel))
  return { files, deletes, skipped }
}

/**
 * The environment the AI's commands get: Rocket's own, without what is only Rocket's. NODE_ENV=production made
 * npm skip every devDependency (Vite, Vitest) in the owner's projects (19 Dec); PORT is Rocket's own port.
 */
export function commandEnv(env: NodeJS.ProcessEnv = process.env): NodeJS.ProcessEnv {
  const out: NodeJS.ProcessEnv = {}
  for (const [k, v] of Object.entries(env)) {
    if (k === 'NODE_ENV' || k === 'PORT' || k.startsWith('ROCKET_') || k.startsWith('npm_')) continue
    out[k] = v
  }
  return out
}

/** Runs a command with bash for up to 20 minutes; a stuck one is stopped. Output: the last 20,000 characters. */
export function shell(cmd: string, cwd: string, timeoutMs = 20 * 60_000): Promise<{ code: number; output: string }> {
  return new Promise((resolve) => {
    let out = ''
    const keep = (b: Buffer) => { out += b.toString(); if (out.length > 60_000) out = out.slice(-40_000) }
    // Plain bash: a login shell resets PATH on Debian, which hid cargo (16 Dec). The tool folders go first on PATH.
    const home = process.env.HOME ?? '/home/user'
    const PATH = [...new Set(['/usr/local/cargo/bin', `${home}/.cargo/bin`, `${home}/.local/bin`, ...(process.env.PATH ?? '').split(':'), '/usr/local/sbin', '/usr/local/bin', '/usr/sbin', '/usr/bin', '/sbin', '/bin'].filter(Boolean))].join(':')
    // Rust's folders only where Rocket installed it there (the preview computer); a Sprite brings its own setup.
    const rust = fs.existsSync('/usr/local/cargo/bin') ? { RUSTUP_HOME: process.env.RUSTUP_HOME ?? '/usr/local/rustup', CARGO_HOME: process.env.CARGO_HOME ?? '/usr/local/cargo' } : {}
    const child = spawn('bash', ['-c', cmd], { cwd, env: { ...commandEnv(), PATH, ...rust, CI: '1', CARGO_TERM_COLOR: 'never', DEBIAN_FRONTEND: 'noninteractive' }, stdio: ['ignore', 'pipe', 'pipe'], detached: true })
    child.stdout.on('data', keep); child.stderr.on('data', keep)
    const timer = setTimeout(() => { out += `\n[stopped after ${Math.round(timeoutMs / 60_000)} minutes]`; try { process.kill(-child.pid!, 'SIGKILL') } catch { child.kill('SIGKILL') } }, timeoutMs)
    child.on('error', (e) => { clearTimeout(timer); resolve({ code: 127, output: String(e.message) }) })
    child.on('close', (code) => { clearTimeout(timer); resolve({ code: code ?? 1, output: out.slice(-20_000) }) })
  })
}

const run = (bin: string, args: string[], cwd: string) => new Promise<{ code: number; output: string }>((resolve) => {
  execFile(bin, args, { cwd, timeout: 5 * 60_000, maxBuffer: 8 * 1024 * 1024, env: { ...process.env, CI: '1' } }, (err, stdout, stderr) => {
    resolve({ code: err ? (typeof (err as any).code === 'number' ? (err as any).code : 1) : 0, output: (stdout + stderr).slice(-8_000) })
  })
})

/** Builds the app (Vite gets the right base path) and returns its output, or the plain files of a static site. */
export async function exportSite(appDir: string, base: string): Promise<{ built: boolean; files: { path: string; b64: string }[]; log?: string }> {
  const pkg = await fsp.readFile(path.join(appDir, 'package.json'), 'utf8').then(JSON.parse).catch(() => null)
  const out: { path: string; b64: string }[] = []
  let bytes = 0
  const collect = async (root: string, skip: RegExp) => {
    const walk = async (d: string) => {
      for (const e of await fsp.readdir(d, { withFileTypes: true })) {
        const full = path.join(d, e.name)
        const rel = path.relative(root, full)
        if (skip.test(rel) || rel.startsWith('.rocket') || /(^|\/)\.env/.test(rel)) continue
        if (e.isDirectory()) await walk(full)
        else if (e.isFile()) {
          const buf = await fsp.readFile(full)
          bytes += buf.length
          if (bytes > 80_000_000) throw new Error('The built app is over 80 MB, too big to publish.')
          out.push({ path: rel, b64: buf.toString('base64') })
        }
      }
    }
    await walk(root)
  }
  const hash = () => {
    for (const f of out) {
      if (!/\.(js|mjs|cjs|jsx|tsx|ts|html)$/i.test(f.path)) continue
      const text = Buffer.from(f.b64, 'base64').toString('utf8')
      const next = applyHashRouting(text)
      if (next !== text) f.b64 = Buffer.from(next, 'utf8').toString('base64')
    }
  }
  if (pkg?.scripts?.build) {
    const usesVite = !!(pkg.dependencies?.vite ?? pkg.devDependencies?.vite)
    const viteBase = !base || base === PUBLISH_BASE || base === './' ? './' : (base.endsWith('/') ? base : base + '/')
    const r = usesVite ? await run('npx', ['vite', 'build', '--base', viteBase], appDir) : await run('npm', ['run', 'build'], appDir)
    if (r.code !== 0) throw new Error(`The app didn't build:\n${r.output}`)
    for (const dir of ['dist', 'build', 'out']) {
      try { await fsp.access(path.join(appDir, dir, 'index.html')); await collect(path.join(appDir, dir), /^$/); hash(); return { built: true, files: out, log: r.output } } catch { /* next */ }
    }
    throw new Error('The app built, but Rocket found no index.html in dist/, build/ or out/.')
  }
  try { await fsp.access(path.join(appDir, 'index.html')) } catch { throw new Error('This app has no index.html and no build script, so there is nothing to publish yet.') }
  await collect(appDir, /^(node_modules|\.git)(\/|$)|^package(-lock)?\.json$/)
  hash()
  return { built: false, files: out }
}

export async function listFiles(root: string): Promise<string[]> {
  const out: string[] = []
  const walk = async (d: string) => {
    for (const e of await fsp.readdir(d, { withFileTypes: true })) {
      const full = path.join(d, e.name)
      const rel = path.relative(root, full)
      if (SKIP.test(rel)) continue
      if (e.isDirectory()) await walk(full)
      else if (e.isFile()) out.push(rel)
    }
  }
  await walk(root)
  return out
}

// Entry point inside the preview template.
if (process.argv[1] && process.argv[1].endsWith('previewAgent.js')) {
  const appDir = process.env.ROCKET_APP_DIR ?? '/home/user/app'
  const secretFile = '/home/user/.rocket-preview-secret'
  let secret: string | null = null
  try { secret = fs.readFileSync(secretFile, 'utf8').trim() || null } catch { /* unclaimed */ }
  const srv = createPreviewAgent(appDir, {
    get: () => secret,
    claim: (s) => { fs.writeFileSync(secretFile, s, { mode: 0o600 }); secret = s },
  })
  srv.server.listen(Number(process.env.AGENT_PORT ?? 8081), () => console.log('Rocket preview agent on 8081'))
}
