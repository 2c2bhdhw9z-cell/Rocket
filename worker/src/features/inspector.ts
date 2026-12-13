/**
 * The sealed inspector computer (rule 35, 3b): no keys, no internet, no DNS.
 * Canvas files are streamed in and read here, never on the build computer.
 */
import { Sandbox } from 'e2b'

export interface Inspector {
  inspect(title: string, bytes: Buffer): Promise<{ text: string; images?: { mime: string; b64: string }[] }>
}

export interface InspectorCalls {
  create: (body: unknown) => Promise<{ sandboxID: string; domain?: string; envdAccessToken?: string }>
  upload: (sandboxId: string, domain: string, token: string | undefined, path: string, bytes: Buffer) => Promise<void>
  run: (sandboxId: string, domain: string, token: string | undefined, command: string) => Promise<{ stdout: string; stderr: string }>
}

export type InspectorBox = {
  files: {
    write: (path: string, data: string | Uint8Array) => Promise<unknown>
    read: (path: string, opts?: { format?: 'bytes' | 'text' }) => Promise<unknown>
  }
  commands: { run: (command: string, opts?: { timeoutMs?: number }) => Promise<{ stdout: string; stderr: string; exitCode?: number }> }
}

const DENY_ALL = { allowPublicTraffic: false, allowOut: [] as string[], denyOut: ['0.0.0.0/0', '::/0'], dnsServers: [] as string[] }
const PROXY_KEY = 'injected-by-e2b-egress-proxy'

/** Builds the E2B sandbox create body for the sealed inspector template. */
export function inspectorCreateBody() {
  return {
    templateID: 'rocket-inspector',
    timeout: 900,
    autoPause: true,
    metadata: { app: 'rocket', kind: 'inspector' },
    network: DENY_ALL,
  }
}

export const INSPECT_SCRIPT = `# -*- coding: utf-8 -*-
import base64, json, os, subprocess, sys
path, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
title = os.path.basename(path)
ext = os.path.splitext(title)[1].lower()
text, images = [], []

def run(args, timeout=90):
    try:
        r = subprocess.run(args, capture_output=True, timeout=timeout)
        return r.returncode, r.stdout, r.stderr
    except Exception as e:
        return 1, b"", str(e).encode()

def add_img(src, name, mime):
    try:
        if not os.path.isfile(src) or os.path.getsize(src) > 2 * 1024 * 1024:
            return
        dest = os.path.join(out, name)
        with open(src, "rb") as f, open(dest, "wb") as g:
            g.write(f.read())
        images.append({"file": name, "mime": mime})
    except Exception:
        pass

size = os.path.getsize(path)
text.append("%s (%d bytes)" % (title, size))

if ext in (".png", ".jpg", ".jpeg", ".gif", ".webp"):
    mime = {".png": "image/png", ".gif": "image/gif", ".webp": "image/webp"}.get(ext, "image/jpeg")
    add_img(path, "picture" + ext, mime)
elif ext == ".pdf":
    code, outb, err = run(["pdftotext", "-layout", path, "-"])
    page = (outb or err).decode("utf-8", "replace").strip()
    if page:
        text.append(page)
    run(["pdftoppm", "-jpeg", "-f", "1", "-l", "8", path, os.path.join(out, "page")])
    pages = sorted(n for n in os.listdir(out) if n.startswith("page") and n.endswith(".jpg"))
    for n in pages:
        add_img(os.path.join(out, n), n, "image/jpeg")
    # warn if the PDF has more pages than we rendered
    code, outb, _ = run(["pdfinfo", path])
    info = outb.decode("utf-8", "replace")
    for line in info.splitlines():
        if line.lower().startswith("pages:"):
            try:
                n = int(line.split(":")[1].strip())
                if n > 8:
                    text.append("(showing the first 8 of %d pages)" % n)
            except Exception:
                pass
            break
elif ext in (".mp4", ".mov", ".m4v", ".webm", ".mkv", ".avi"):
    code, outb, _ = run(["ffprobe", "-v", "error", "-show_entries", "format=duration:stream=codec_type,width,height", "-of", "json", path])
    try:
        text.append(outb.decode("utf-8", "replace")[:4000])
    except Exception:
        pass
    still = os.path.join(out, "still.jpg")
    run(["ffmpeg", "-y", "-i", path, "-ss", "1", "-frames:v", "1", "-q:v", "3", still])
    if not os.path.isfile(still):
        run(["ffmpeg", "-y", "-i", path, "-frames:v", "1", "-q:v", "3", still])
    add_img(still, "still.jpg", "image/jpeg")
elif ext in (".zip", ".ipa", ".apk"):
    code, outb, err = run(["unzip", "-Z1", path])
    names = (outb or b"").decode("utf-8", "replace").splitlines()
    text.append("%d entries" % len(names))
    text.append("\\n".join(names[:80]))
    if ext == ".ipa":
        plist = next((n for n in names if n.endswith(".app/Info.plist") and n.startswith("Payload/")), None)
        if plist:
            run(["unzip", "-o", "-d", os.path.join(out, "ipa"), path, plist])
            extracted = os.path.join(out, "ipa", plist)
            code, outb, _ = run(["python3", "-c",
                "import plistlib,sys,json; p=plistlib.load(open(sys.argv[1],'rb'));\\n"
                "print(json.dumps({k:p.get(k) for k in ('CFBundleDisplayName','CFBundleName','CFBundleShortVersionString','CFBundleVersion','CFBundleIdentifier') if k in p}))",
                extracted])
            if outb.strip():
                text.append(outb.decode("utf-8", "replace"))
            code, outb, _ = run(["python3", "-c",
                "import plistlib,sys; p=plistlib.load(open(sys.argv[1],'rb'));\\n"
                "keys=[k for k in p if 'UsageDescription' in k or k.startswith('NS')];\\n"
                "print('\\\\n'.join('%s: %s'%(k,p[k]) for k in keys))",
                extracted])
            if outb.strip():
                text.append("permissions:\\n" + outb.decode("utf-8", "replace"))
    if ext == ".apk":
        code, outb, err = run(["aapt", "dump", "badging", path])
        blob = (outb or err).decode("utf-8", "replace")
        text.append(blob[:8000])
        code, outb, err = run(["aapt", "dump", "permissions", path])
        if outb.strip():
            text.append(outb.decode("utf-8", "replace")[:4000])
else:
    # Try as text
    try:
        with open(path, "rb") as f:
            raw = f.read(80_000)
        if b"\\x00" not in raw:
            text.append(raw.decode("utf-8", "replace"))
    except Exception:
        pass

result = {"text": "\\n".join(t for t in text if t).strip() or title, "images": images}
open(os.path.join(out, "result.json"), "w", encoding="utf-8").write(json.dumps(result))
print("ok")
`

async function defaultCall(method: string, p: string, body?: unknown) {
  const r = await fetch('https://api.e2b.app' + p, {
    method,
    headers: { 'content-type': 'application/json', 'x-api-key': PROXY_KEY },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(60_000),
  })
  const j: any = await r.json().catch(() => ({}))
  if (r.status === 401 || r.status === 403) {
    throw new Error('Your E2B sandboxes key is missing on the build computer. Add it in Settings → Keys.')
  }
  if (!r.ok) throw new Error(`The inspector computer could not start (${r.status}).`)
  return j
}

/**
 * Starts a sealed inspector (no outbound network or DNS) and connects through envd
 * so files can be streamed in and read there.
 */
export async function startSealedInspector(
  call: (method: string, path: string, body?: unknown) => Promise<any> = defaultCall,
  connect: (id: string, opts: { apiKey: string }) => Promise<InspectorBox> = (id, opts) =>
    Sandbox.connect(id, opts) as unknown as Promise<InspectorBox>,
): Promise<InspectorBox> {
  const s = await call('POST', '/sandboxes', inspectorCreateBody())
  if (!s?.sandboxID) throw new Error('The inspector computer did not start.')
  return connect(s.sandboxID, { apiKey: PROXY_KEY })
}

async function runInspect(box: InspectorBox, title: string, bytes: Buffer) {
  const safe = (title.replace(/[^a-zA-Z0-9._-]/g, '_') || 'file').slice(0, 80)
  const dir = '/tmp/inspect-in'
  const out = '/tmp/inspect-out'
  const path = `${dir}/${safe}`
  await box.files.write('/tmp/rocket-inspect.py', INSPECT_SCRIPT)
  await box.files.write(path, bytes)
  const r = await box.commands.run(`python3 /tmp/rocket-inspect.py ${shell(path)} ${shell(out)}`, { timeoutMs: 120_000 })
  const raw = await readText(box, `${out}/result.json`)
  if (!raw) {
    return { text: (r.stdout || r.stderr || 'The inspector had nothing to say.').slice(0, 20_000) }
  }
  const parsed = JSON.parse(raw) as { text?: string; images?: { file: string; mime: string }[] }
  const images: { mime: string; b64: string }[] = []
  for (const img of parsed.images ?? []) {
    const data = await readBytes(box, `${out}/${img.file}`)
    if (data && data.length && data.length <= 2 * 1024 * 1024) {
      images.push({ mime: img.mime, b64: Buffer.from(data).toString('base64') })
    }
  }
  return { text: parsed.text || title, images: images.length ? images : undefined }
}

function shell(s: string) {
  return `'${s.replace(/'/g, `'\\''`)}'`
}

async function readText(box: InspectorBox, path: string) {
  try {
    const v = await box.files.read(path)
    if (typeof v === 'string') return v
    if (v instanceof Uint8Array) return Buffer.from(v).toString('utf8')
    return null
  } catch {
    return null
  }
}

async function readBytes(box: InspectorBox, path: string) {
  try {
    const v = await box.files.read(path, { format: 'bytes' })
    if (v instanceof Uint8Array) return v
    if (typeof v === 'string') return Buffer.from(v)
    return null
  } catch {
    return null
  }
}

/**
 * An inspector that talks to E2B through caller-supplied hooks, so tests never need a live sandbox.
 */
export class HookInspector implements Inspector {
  private id: string | undefined
  private domain = 'e2b.app'
  private token: string | undefined
  constructor(private calls: InspectorCalls, private readLocal?: Inspector['inspect']) {}

  async inspect(title: string, bytes: Buffer) {
    if (!this.id) {
      const s = await this.calls.create(inspectorCreateBody())
      this.id = s.sandboxID
      this.domain = s.domain ?? 'e2b.app'
      this.token = s.envdAccessToken
    }
    const ext = title.includes('.') ? title.slice(title.lastIndexOf('.')) : '.bin'
    const path = `/tmp/inspect${ext.replace(/[^.a-zA-Z0-9]/g, '')}`
    await this.calls.upload(this.id, this.domain, this.token, path, bytes)
    if (this.readLocal) return this.readLocal(title, bytes)
    const r = await this.calls.run(this.id, this.domain, this.token, `python3 /tmp/rocket-inspect.py ${path} /tmp/inspect-out`)
    return { text: r.stdout || r.stderr }
  }
}

/** Production inspector: starts the sealed template and opens files only there. */
export class E2BInspector implements Inspector {
  private box: InspectorBox | undefined
  constructor(
    private start: () => Promise<InspectorBox> = () => startSealedInspector(),
  ) {}

  async inspect(title: string, bytes: Buffer) {
    if (!this.box) this.box = await this.start()
    return runInspect(this.box, title, bytes)
  }
}
