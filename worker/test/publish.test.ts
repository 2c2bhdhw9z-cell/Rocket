import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { startApp, scripted, bareRepo, show } from './helpers.js'
import { exportSite } from '../src/previewAgent.js'
import { applyHashRouting, PUBLISH_BASE } from '../src/features/publishSite.js'

describe('publishing to GitHub Pages', () => {
  it('builds through the preview computer and pushes the site into <owner>.github.io/<slug>/', async () => {
    const bases: string[] = []
    const previews = {
      ensure: async () => ({ url: 'https://p.example', created: false }), sync: async () => {}, run: async () => '', pause: async () => {}, url: () => 'https://p.example',
      exportSite: async (_slug: string, base: string) => { bases.push(base); return { built: true, files: [{ path: 'index.html', b64: Buffer.from('<h1>Live</h1>').toString('base64') }, { path: 'assets/app.js', b64: Buffer.from('1').toString('base64') }] } },
    }
    const t = await startApp({ model: () => scripted([]), previews })
    const pages = bareRepo(t.root, 'me', 'me.github.io', { 'README.md': 'site\n' })
    const r = await t.call('POST', '/projects/demo/publish', {})
    expect(r.status).toBe(202)
    const done = await t.waitFor(r.body.jobId)
    expect(done.type).toBe('done')
    expect(done.url).toBe('https://me.github.io/demo/')
    expect(bases).toEqual(['./'])
    expect(show(pages, 'HEAD:demo/index.html')).toContain('Live')
    expect(show(pages, 'HEAD:demo/assets/app.js')).toBe('1')
    expect(show(pages, 'HEAD:404.html')).toContain('#/')
    expect(show(pages, 'HEAD:.nojekyll')).toBe('')
    expect(JSON.parse(show(t.dataBare, 'HEAD:projects/demo/published.json')).url).toBe('https://me.github.io/demo/')
    // Unpublish takes the folder off the site and clears the address.
    const u = await t.call('POST', '/projects/demo/unpublish', {})
    expect((await t.waitFor(u.body.jobId)).type).toBe('done')
    expect(() => show(pages, 'HEAD:demo/index.html')).toThrow()
    expect(show(pages, 'HEAD:README.md')).toBe('site\n')
    expect(JSON.parse(show(t.dataBare, 'HEAD:projects/demo/published.json')).url).toBeNull()
    t.close()
  })

  it('a static app is published as its files, without package files or secrets', async () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'site-'))
    fs.writeFileSync(path.join(dir, 'index.html'), '<h1>x</h1>')
    fs.writeFileSync(path.join(dir, '.env'), 'SECRET=1')
    fs.mkdirSync(path.join(dir, '.rocket'))
    fs.writeFileSync(path.join(dir, '.rocket', 'rules.md'), 'r')
    const r = await exportSite(dir, '/x/')
    expect(r.built).toBe(false)
    expect(r.files.map((f) => f.path).sort()).toEqual(['index.html'])
  })
})

describe('hash routing (rule 48)', () => {
  it('turns history routers into hash routers and uses a relative base', () => {
    expect(PUBLISH_BASE).toBe('./')
    expect(applyHashRouting("import { BrowserRouter, createBrowserRouter } from 'react-router-dom'")).toContain('HashRouter')
    expect(applyHashRouting("import { BrowserRouter, createBrowserRouter } from 'react-router-dom'")).toContain('createHashRouter')
    expect(applyHashRouting("import { BrowserRouter, createBrowserRouter } from 'react-router-dom'")).not.toContain('BrowserRouter')
  })
})
