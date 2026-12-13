import { describe, it, expect } from 'vitest'
import fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { CanvasToolbox, newItem, kindFor, tidy } from '../src/features/canvas.js'
import { describeFile, pictureSize } from '../src/features/canvasFiles.js'

function png(w: number, h: number) {
  const b = Buffer.alloc(33); b.writeUInt32BE(0x89504e47, 0); b.writeUInt32BE(0x0d0a1a0a, 4); b.writeUInt32BE(13, 8); b.write('IHDR', 12, 'latin1'); b.writeUInt32BE(w, 16); b.writeUInt32BE(h, 20); return b
}

describe('canvas tools: full control', () => {
  it('adds files from the project or from text, versions same-name files, copies back, renames, moves, tidies', async () => {
    const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'cv-'))
    await fs.mkdir(path.join(dir, 'docs'))
    await fs.writeFile(path.join(dir, 'docs', 'spec.md'), '# Spec')
    const store = new Map<string, Buffer>()
    let n = 0
    const box = new CanvasToolbox({ items: [] }, {
      projectDir: dir,
      upload: async (_name, bytes) => { const ref = String(++n); store.set(ref, bytes); return { assetRef: ref, size: bytes.length } },
      read: async (ref) => store.get(ref),
      describe: describeFile,
    })
    expect(await box.run('canvas_add', { kind: 'file', title: 'spec.md', path: 'docs/spec.md' })).toMatch(/^added /)
    expect(await box.run('canvas_add', { kind: 'file', title: 'spec.md', text: '# Spec v2' })).toMatch(/^new version of /)
    const spec = box.current.items[0]
    expect(spec.versions).toEqual(['1'])
    expect(spec.kind).toBe('file')
    expect(await box.run('canvas_open', { id: spec.id })).toContain('# Spec v2')
    expect(await box.run('canvas_open', { id: spec.id, version: 0 })).toContain('# Spec')
    await box.run('canvas_copy_to_project', { id: spec.id, path: 'public/spec.md', version: 0 })
    expect(await fs.readFile(path.join(dir, 'public', 'spec.md'), 'utf8')).toBe('# Spec')
    await expect(box.run('canvas_copy_to_project', { id: spec.id, path: '../outside.md' })).rejects.toThrow(/outside/)
    await expect(box.run('canvas_add', { kind: 'file', title: 'x', path: '.git/config' })).rejects.toThrow(/outside/)

    await box.run('canvas_add', { kind: 'note', title: 'Idea', text: 'Dark mode', group: 'ideas' })
    const note = box.current.items[1]
    await box.run('canvas_update', { id: note.id, title: 'Big idea', x: 900, y: 500, remember: true })
    const moved = box.current.items[1]
    expect([moved.title, moved.x, moved.y, moved.remember]).toEqual(['Big idea', 900, 500, true])
    await box.run('canvas_tidy', {})
    const spots = box.current.items.map((i) => [i.x, i.y])
    expect(new Set(spots.map(String)).size).toBe(spots.length)
    const list = JSON.parse(await box.run('canvas_list', {}))
    expect(list[0].versions).toBe(2)
  })

  it('reads pictures and archives without running them', async () => {
    expect(pictureSize(png(640, 480))).toEqual({ w: 640, h: 480 })
    expect(await describeFile('logo.png', png(64, 32))).toContain('64×32 px')
    expect(kindFor('App.ipa')).toBe('ipa')
    expect(kindFor('photo.HEIC')).toBe('picture')
    expect(kindFor('notes.bin')).toBe('file')
  })

  it('tidy puts every card on its own grid spot, grouped', () => {
    const items = ['b', 'a', 'c'].map((t, k) => ({ ...newItem({ kind: 'note', title: t, added_by: 'agent' }), group: k === 1 ? 'g' : null, x: 40, y: 40 }))
    const s = tidy(items)
    expect(s[0].id).toBe(items[1].id)
    expect(new Set(s.map((p) => `${p.x},${p.y}`)).size).toBe(3)
  })

  it('without the phone, adding a file says why', async () => {
    const box = new CanvasToolbox({ items: [] }, {})
    await expect(box.run('canvas_add', { kind: 'file', title: 'a.txt', text: 'hi' })).rejects.toThrow(/phone/)
  })
})

describe('canvas search, compare, inspect and links', () => {
  async function ipa(name: string, version: string, extra?: string) {
    const { execFileSync } = await import('node:child_process')
    const root = await fs.mkdtemp(path.join(os.tmpdir(), 'ipa-'))
    const app = path.join(root, 'Payload', 'Club.app')
    await fs.mkdir(app, { recursive: true })
    await fs.writeFile(path.join(app, 'Info.plist'), `<?xml version="1.0"?><plist version="1.0"><dict>
      <key>CFBundleDisplayName</key><string>${name}</string>
      <key>CFBundleShortVersionString</key><string>${version}</string>
      <key>CFBundleVersion</key><string>1</string>
      <key>CFBundleIdentifier</key><string>cell.club</string>
      <key>NSCameraUsageDescription</key><string>Take photos</string>
    </dict></plist>`)
    if (extra) await fs.writeFile(path.join(app, extra), 'x')
    const file = path.join(root, 'Club.ipa')
    execFileSync('zip', ['-qr', file, 'Payload'], { cwd: root })
    const b = await fs.readFile(file)
    await fs.rm(root, { recursive: true, force: true })
    return b
  }

  it('reads an .ipa name, version and permissions, and compares two versions', async () => {
    const v1 = await ipa('Club', '1.0')
    const v2 = await ipa('Club Scores', '1.1', 'Extra.bin')
    const older = await (await import('../src/features/canvasFiles.js')).metaFor('Club.ipa', v1)
    const newer = await (await import('../src/features/canvasFiles.js')).metaFor('Club.ipa', v2)
    expect(older.name).toBe('Club')
    expect(older.version).toBe('1.0')
    expect(older.id).toBe('cell.club')
    expect(older.permissions.some((p) => p.includes('NSCameraUsageDescription'))).toBe(true)
    const diff = (await import('../src/features/canvasFiles.js')).compareMeta(older, newer)
    expect(diff).toContain('Club Scores')
    expect(diff).toMatch(/1\.0.*1\.1/)
    expect(diff).toContain('Extra.bin')
  })

  it('searches the canvas and compares versions through the tools', async () => {
    const store = new Map<string, Buffer>()
    let n = 0
    const box = new CanvasToolbox({ items: [] }, {
      upload: async (_name, bytes) => { const ref = String(++n); store.set(ref, bytes); return { assetRef: ref, size: bytes.length } },
      read: async (ref) => store.get(ref),
    })
    await box.run('canvas_add', { kind: 'note', title: 'Prices', text: 'The PDF about prices', group: 'docs' })
    await box.run('canvas_add', { kind: 'link', title: 'Site', url: 'https://example.com/about' })
    const found = JSON.parse(await box.run('canvas_search', { query: 'prices' }))
    expect(found.count).toBe(1)
    expect(found.items[0].title).toBe('Prices')
    const project = await fs.mkdtemp(path.join(os.tmpdir(), 'proj-'))
    const v1 = await ipa('Club', '1.0')
    const v2 = await ipa('Club', '1.1', 'New.txt')
    await fs.writeFile(path.join(project, 'Club.ipa'), v1)
    const boxed = new CanvasToolbox({ items: [] }, {
      projectDir: project,
      upload: async (_name, bytes) => { const ref = String(++n); store.set(ref, bytes); return { assetRef: ref, size: bytes.length } },
      read: async (ref) => store.get(ref),
    })
    await boxed.run('canvas_add', { kind: 'file', title: 'Club.ipa', path: 'Club.ipa' })
    await fs.writeFile(path.join(project, 'Club.ipa'), v2)
    await boxed.run('canvas_add', { kind: 'file', title: 'Club.ipa', path: 'Club.ipa' })
    const id = boxed.current.items[0].id
    const cmp = await boxed.run('canvas_compare', { id })
    expect(cmp).toMatch(/1\.0.*1\.1/)
    expect(cmp).toContain('New.txt')
  })

  it('opens a link through fetchLink and uses the inspector hook, not a fallback, when one is set', async () => {
    let inspected = 0
    const store = new Map<string, Buffer>()
    const box = new CanvasToolbox({ items: [] }, {
      upload: async (_n, bytes) => { store.set('1', bytes); return { assetRef: '1', size: bytes.length } },
      read: async (ref) => store.get(ref),
      inspect: async (title, bytes) => { inspected++; return { text: `inspected ${title} ${bytes.length}` } },
      describe: async () => 'should not run',
      fetchLink: async (url) => `page of ${url}`,
    })
    await box.run('canvas_add', { kind: 'link', title: 'Docs', url: 'https://example.com/readme' })
    const link = box.current.items[0]
    expect(await box.run('canvas_open', { id: link.id })).toContain('page of https://example.com/readme')
    await box.run('canvas_add', { kind: 'file', title: 'logo.png', text: 'xxxx' })
    // png without a header still goes through inspect
    const pic = box.current.items[1]
    // give it a real png
    const b = png(8, 8)
    store.set('1', b)
    // The file just added used text, so asset is '1' only if we uploaded — canvas_add with text uploads.
    expect(await box.run('canvas_open', { id: pic.id })).toContain('inspected logo.png')
    expect(inspected).toBeGreaterThan(0)
  })

  it('refuses a private link', async () => {
    const { fetchPublicPage } = await import('../src/features/canvasFiles.js')
    await expect(fetchPublicPage('https://127.0.0.1/secret')).rejects.toThrow(/private|internal/)
    await expect(fetchPublicPage('http://example.com')).rejects.toThrow(/https/)
  })
})
