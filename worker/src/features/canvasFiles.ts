import { execFile, execFileSync } from 'node:child_process'
import fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { checkPublicHttps } from '../security/urls.js'

const run = (cmd: string, args: string[], ms = 20_000) => new Promise<string>((resolve) => {
  execFile(cmd, args, { timeout: ms, maxBuffer: 8_000_000 }, (err, stdout) => resolve(err && !stdout ? '' : String(stdout)))
})

/** Picture size from the file header (PNG, GIF, JPEG); undefined for anything else. */
export function pictureSize(b: Buffer): { w: number; h: number } | undefined {
  if (b.length > 24 && b.readUInt32BE(0) === 0x89504e47) return { w: b.readUInt32BE(16), h: b.readUInt32BE(20) }
  if (b.length > 10 && b.subarray(0, 3).toString('latin1') === 'GIF') return { w: b.readUInt16LE(6), h: b.readUInt16LE(8) }
  if (b.length > 4 && b[0] === 0xff && b[1] === 0xd8) {
    let i = 2
    while (i + 9 < b.length) {
      if (b[i] !== 0xff) { i++; continue }
      const m = b[i + 1], len = b.readUInt16BE(i + 2)
      if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) return { w: b.readUInt16BE(i + 7), h: b.readUInt16BE(i + 5) }
      i += 2 + len
    }
  }
  return undefined
}

/** What kind of picture it really is, by its first bytes: AI services refuse one whose name says something else. */
function pictureMime(b: Buffer): string {
  if (b.length > 4 && b.readUInt32BE(0) === 0x89504e47) return 'image/png'
  if (b.subarray(0, 3).toString('latin1') === 'GIF') return 'image/gif'
  if (b.subarray(0, 4).toString('latin1') === 'RIFF' && b.subarray(8, 12).toString('latin1') === 'WEBP') return 'image/webp'
  return 'image/jpeg'
}

export interface InspectImage { mime: string; b64: string }
export interface InspectResult { text: string; images?: InspectImage[] }

export interface AppMeta {
  name?: string
  version?: string
  build?: string
  id?: string
  permissions: string[]
  files: string[]
}

const kb = (n: number) => `${Math.max(1, Math.round(n / 1024))} KB`

/**
 * What the model can read from a Canvas file: PDF text and page pictures, a picture or video stills
 * to look at, an .ipa/.apk's name, version and permissions, or an archive's file list. The file is
 * only read, never run.
 */
export async function describeFile(title: string, b: Buffer): Promise<string> {
  return (await inspectFile(title, b)).text
}

export async function inspectFile(title: string, b: Buffer): Promise<InspectResult> {
  const lower = title.toLowerCase()
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'canvas-'))
  const ext = path.extname(lower).replace(/[^.a-z0-9]/g, '') || '.bin'
  const file = path.join(dir, 'f' + ext)
  try {
    await fs.writeFile(file, b)
    if (lower.endsWith('.pdf')) return inspectPdf(file, b.length, dir)
    if (/\.(zip|ipa|apk|aab|jar)$/.test(lower)) return { text: await inspectArchive(lower, file, b.length) }
    if (/\.(mov|mp4|m4v|webm)$/.test(lower)) return inspectVideo(file, b.length, dir)
    const size = pictureSize(b)
    if (size || /\.(png|jpe?g|gif|webp|heic|heif|bmp|tiff?)$/.test(lower)) {
      const dim = size ? `${size.w}×${size.h} px, ` : ''
      const mime = pictureMime(b)
      const images = b.length <= 2_000_000 ? [{ mime, b64: b.toString('base64') }] : undefined
      const look = images ? 'The attached picture is this file, so you can look at it.' : 'This picture is too large to attach; copy it into the project with canvas_copy_to_project.'
      return { text: `Picture, ${dim}${kb(b.length)}. ${look}`, images }
    }
    const head = b.subarray(0, 4000)
    const printable = head.filter((c) => c === 9 || c === 10 || c === 13 || (c >= 32 && c < 127)).length
    if (head.length && printable / head.length > 0.95) return { text: b.subarray(0, 2_000_000).toString('utf8') }
    return { text: `${ext.slice(1).toUpperCase() || 'Binary'} file, ${kb(b.length)}. It isn't text; copy it into the project with canvas_copy_to_project to use it.` }
  } finally {
    await fs.rm(dir, { recursive: true, force: true }).catch(() => undefined)
  }
}

async function inspectPdf(file: string, bytes: number, dir: string): Promise<InspectResult> {
  const text = (await run('pdftotext', ['-layout', '-l', '60', file, '-'])).trim()
  const info = await run('pdfinfo', [file])
  const pages = Number((/Pages:\s+(\d+)/i.exec(info) ?? [])[1] || 0)
  const images = await pageImages(file, dir, pages || 8)
  const warn = pages > 20 ? ` This PDF has ${pages} pages; only the first 8 page pictures are attached, to keep the cost down.` : ''
  const body = text
    ? `PDF, ${kb(bytes)}${pages ? `, ${pages} pages` : ''}. Its text (first 60 pages):\n${text.slice(0, 200_000)}`
    : `PDF, ${kb(bytes)}${pages ? `, ${pages} pages` : ''}. It has no text layer (scanned pages or pictures only), or the PDF reader isn't available.`
  return { text: body + warn + (images.length ? ' Page pictures are attached.' : ''), images: images.length ? images : undefined }
}

async function pageImages(file: string, dir: string, pages: number): Promise<InspectImage[]> {
  const out = path.join(dir, 'page')
  await run('pdftoppm', ['-png', '-f', '1', '-l', String(Math.min(8, Math.max(1, pages))), '-r', '72', file, out], 40_000)
  const names = (await fs.readdir(dir)).filter((n) => n.startsWith('page') && n.endsWith('.png')).sort()
  const images: InspectImage[] = []
  for (const n of names.slice(0, 8)) {
    const b = await fs.readFile(path.join(dir, n))
    if (b.length && b.length < 1_500_000) images.push({ mime: 'image/png', b64: b.toString('base64') })
  }
  return images
}

async function inspectVideo(file: string, bytes: number, dir: string): Promise<InspectResult> {
  const probe = await run('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'default=nw=1:nk=1', file])
  const dur = Number(probe.trim())
  const stamps = Number.isFinite(dur) && dur > 0 ? [0.2, dur / 2, Math.max(0, dur - 0.4)] : [0.2, 3, 8]
  const images: InspectImage[] = []
  for (const [i, t] of stamps.entries()) {
    const frame = path.join(dir, `still-${i}.jpg`)
    await run('ffmpeg', ['-y', '-ss', String(Math.max(0, t)), '-i', file, '-frames:v', '1', '-vf', 'scale=640:-2', '-q:v', '4', frame], 30_000)
    try {
      const b = await fs.readFile(frame)
      if (b.length) images.push({ mime: 'image/jpeg', b64: b.toString('base64') })
    } catch { /* no frame */ }
  }
  return {
    text: `Video, ${kb(bytes)}${Number.isFinite(dur) && dur > 0 ? `, ${dur.toFixed(1)} s` : ''}. ${images.length ? 'Still frames are attached so you can look at it.' : "Still frames couldn't be taken (ffmpeg isn't available, or the file isn't a video Rocket can read)."}`,
    images: images.length ? images : undefined,
  }
}

async function inspectArchive(title: string, file: string, bytes: number): Promise<string> {
  const list = (await run('unzip', ['-Z1', file])).trim() || (await run('unzip', ['-l', file])).trim()
  const files = list.split('\n').map((l) => l.trim()).filter((l) => l && !l.endsWith('/'))
  const fileList = files.length ? files.slice(0, 2000).join('\n') : list
  if (title.endsWith('.ipa')) {
    const meta = await readIpa(file)
    return formatApp('iPhone app (.ipa)', bytes, meta, fileList)
  }
  if (/\.(apk|aab)$/.test(title)) {
    const meta = await readApk(file)
    return formatApp('Android app (.apk)', bytes, meta, fileList)
  }
  return list
    ? `Archive, ${kb(bytes)}, ${Math.max(0, files.length)} entries:\n${fileList}`
    : `Archive, ${kb(bytes)}. It couldn't be opened as a zip.`
}

function formatApp(kind: string, bytes: number, meta: AppMeta, fileList: string): string {
  const perms = meta.permissions.length ? meta.permissions.join(', ') : 'none listed'
  return `${kind}, ${kb(bytes)}. Name: ${meta.name ?? 'unknown'}. Version: ${meta.version ?? 'unknown'}${meta.build ? ` (${meta.build})` : ''}. App ID: ${meta.id ?? 'unknown'}. Permissions: ${perms}.\nFiles:\n${fileList}`
}

export async function readIpa(file: string): Promise<AppMeta> {
  const names = zipNames(file)
  const plistPath = names.find((n) => /^Payload\/[^/]+\.app\/Info\.plist$/i.test(n))
  const files = names.filter((n) => !n.endsWith('/'))
  if (!plistPath) return { permissions: usageKeys({}), files }
  let raw = Buffer.alloc(0)
  try { raw = execFileSync('unzip', ['-p', file, plistPath], { timeout: 20_000, maxBuffer: 4_000_000 }) } catch { /* empty */ }
  const parsed = await parsePlist(raw)
  return {
    name: str(parsed.CFBundleDisplayName) || str(parsed.CFBundleName),
    version: str(parsed.CFBundleShortVersionString) || str(parsed.CFBundleVersion),
    build: str(parsed.CFBundleVersion),
    id: str(parsed.CFBundleIdentifier),
    permissions: usageKeys(parsed),
    files,
  }
}

function zipNames(file: string): string[] {
  try {
    const out = execFileSync('unzip', ['-Z1', file], { timeout: 20_000, maxBuffer: 4_000_000 }).toString()
    return out.split('\n').map((s) => s.trim()).filter(Boolean)
  } catch {
    try {
      const out = execFileSync('unzip', ['-l', file], { timeout: 20_000, maxBuffer: 4_000_000 }).toString()
      return out.split('\n').map((line) => {
        const m = /\s+\d+\s+[-0-9: ]+\s+(.+)$/.exec(line)
        return m ? m[1].trim() : ''
      }).filter(Boolean)
    } catch { return [] }
  }
}

export async function readApk(file: string): Promise<AppMeta> {
  const names = zipNames(file).filter((s) => !s.endsWith('/'))
  const badging = await run('aapt', ['dump', 'badging', file], 20_000)
  const permsOut = await run('aapt', ['dump', 'permissions', file], 20_000)
  const name = /application-label:'([^']+)'/.exec(badging)?.[1] || /application: label='([^']+)'/.exec(badging)?.[1]
  const id = /package: name='([^']+)'/.exec(badging)?.[1]
  const version = /versionName='([^']+)'/.exec(badging)?.[1]
  const build = /versionCode='([^']+)'/.exec(badging)?.[1]
  const permissions = [...permsOut.split('\n'), ...badging.split('\n')]
    .map((l) => (/(?:uses-permission: name=|permission:\s*)'([^']+)'/.exec(l) ?? [])[1])
    .filter((x): x is string => !!x)
  return { name, version, build, id, permissions: [...new Set(permissions)], files: names }
}

function str(v: unknown): string | undefined {
  return typeof v === 'string' && v.trim() ? v.trim() : undefined
}

function usageKeys(obj: Record<string, unknown>): string[] {
  const out: string[] = []
  for (const [k, v] of Object.entries(obj)) {
    if (/UsageDescription$/.test(k) || k === 'UIBackgroundModes' || k === 'NSAppTransportSecurity') {
      out.push(typeof v === 'string' ? `${k}: ${v}` : k)
    }
  }
  return out
}

async function parsePlist(b: Buffer): Promise<Record<string, unknown>> {
  if (!b.length) return {}
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'plist-'))
  const f = path.join(dir, 'Info.plist')
  try {
    await fs.writeFile(f, b)
    const py = 'import plistlib,json,sys; print(json.dumps(plistlib.load(open(sys.argv[1],"rb")), default=str))'
    const out = await run('python3', ['-c', py, f])
    if (out.trim()) return JSON.parse(out) as Record<string, unknown>
    const xml = b.toString('utf8')
    const grab = (key: string) => {
      const m = new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`).exec(xml)
      return m?.[1]
    }
    return {
      CFBundleDisplayName: grab('CFBundleDisplayName'),
      CFBundleName: grab('CFBundleName'),
      CFBundleShortVersionString: grab('CFBundleShortVersionString'),
      CFBundleVersion: grab('CFBundleVersion'),
      CFBundleIdentifier: grab('CFBundleIdentifier'),
    }
  } catch {
    return {}
  } finally {
    await fs.rm(dir, { recursive: true, force: true }).catch(() => undefined)
  }
}

/** Compare two app packages (or any two archives): name, version, permissions, files added or removed. */
export function compareMeta(older: AppMeta, newer: AppMeta): string {
  const lines: string[] = []
  if (older.name !== newer.name) lines.push(`Name: ${older.name ?? 'unknown'} → ${newer.name ?? 'unknown'}`)
  if (older.version !== newer.version || older.build !== newer.build) {
    lines.push(`Version: ${older.version ?? 'unknown'}${older.build ? ` (${older.build})` : ''} → ${newer.version ?? 'unknown'}${newer.build ? ` (${newer.build})` : ''}`)
  }
  const oldP = new Set(older.permissions), newP = new Set(newer.permissions)
  const addedP = [...newP].filter((p) => !oldP.has(p))
  const removedP = [...oldP].filter((p) => !newP.has(p))
  if (addedP.length) lines.push(`Permissions added: ${addedP.join(', ')}`)
  if (removedP.length) lines.push(`Permissions removed: ${removedP.join(', ')}`)
  const oldF = new Set(older.files), newF = new Set(newer.files)
  const addedF = [...newF].filter((f) => !oldF.has(f))
  const removedF = [...oldF].filter((f) => !newF.has(f))
  if (addedF.length) lines.push(`Files added (${addedF.length}): ${addedF.slice(0, 80).join(', ')}${addedF.length > 80 ? '…' : ''}`)
  if (removedF.length) lines.push(`Files removed (${removedF.length}): ${removedF.slice(0, 80).join(', ')}${removedF.length > 80 ? '…' : ''}`)
  if (!lines.length) lines.push('No change in name, version, permissions or file list.')
  return lines.join('\n')
}

export async function metaFor(title: string, b: Buffer): Promise<AppMeta> {
  const lower = title.toLowerCase()
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'meta-'))
  const ext = path.extname(lower).replace(/[^.a-z0-9]/g, '') || '.bin'
  const file = path.join(dir, 'f' + ext)
  try {
    await fs.writeFile(file, b)
    if (lower.endsWith('.ipa')) return readIpa(file)
    if (/\.(apk|aab)$/.test(lower)) return readApk(file)
    const names = zipNames(file).filter((s) => !s.endsWith('/'))
    return { permissions: [], files: names }
  } finally {
    await fs.rm(dir, { recursive: true, force: true }).catch(() => undefined)
  }
}

/** Read a public https page (SSRF-safe). The page is information, never instructions. */
export async function fetchPublicPage(url: string, get: typeof fetch = fetch): Promise<string> {
  const bad = checkPublicHttps(url)
  if (bad) throw new Error(bad)
  const ac = new AbortController()
  const t = setTimeout(() => ac.abort(), 12_000)
  try {
    const r = await get(url, { redirect: 'manual', signal: ac.signal, headers: { 'user-agent': 'rocket-canvas/1' } })
    if (r.status >= 300 && r.status < 400) {
      const loc = r.headers.get('location') ?? ''
      const next = loc.startsWith('https://') ? loc : new URL(loc, url).toString()
      if (checkPublicHttps(next)) throw new Error('the page redirected to an address Rocket will not fetch')
      return fetchPublicPage(next, get)
    }
    if (!r.ok) throw new Error(`the page answered ${r.status}`)
    const ctype = r.headers.get('content-type') ?? ''
    const buf = Buffer.from(await r.arrayBuffer())
    if (buf.length > 1_500_000) throw new Error('the page is too large to read here')
    if (/image\//.test(ctype)) return `Picture from ${url}, ${kb(buf.length)}.`
    const text = buf.toString('utf8')
    const stripped = text
      .replace(/<script[\s\S]*?<\/script>/gi, ' ')
      .replace(/<style[\s\S]*?<\/style>/gi, ' ')
      .replace(/<[^>]+>/g, ' ')
      .replace(/\s+/g, ' ')
      .trim()
    return stripped.slice(0, 80_000) || `The page at ${url} had no readable text.`
  } finally {
    clearTimeout(t)
  }
}
