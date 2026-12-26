import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'
import { startApp, scripted, bareRepo, show, money } from './helpers.js'

/** The storage was moved to an organization while this computer had copies from the old address (25 Dec). */
describe('storage that moved to another account', () => {
  const move = (root: string, name: string) => { fs.mkdirSync(path.join(root, 'club'), { recursive: true }); fs.renameSync(path.join(root, 'me', `${name}.git`), path.join(root, 'club', `${name}.git`)) }

  it('saves the chat and the code where the storage is now', async () => {
    const t = await startApp({ model: () => scripted([() => ({ calls: [{ name: 'write_file', input: { path: 'index.html', content: '<h1>New</h1>' } }] }), () => ({ text: 'Changed it.' })]) })
    move(t.root, 'rocket-data'); move(t.root, 'rocket-p-demo')
    const opened = await t.call('POST', '/data/open', { owner: 'club', login: 'me' })
    expect(opened).toEqual({ status: 200, body: { ok: true } })
    await t.call('POST', '/projects/open', { owner: 'club', repo: 'rocket-p-demo', slug: 'demo' })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'change it', ...money })
    expect((await t.waitFor(q.body.jobId)).type).toBe('done')
    expect(show(path.join(t.root, 'club', 'rocket-p-demo.git'), 'HEAD:index.html')).toContain('New')
    expect(show(path.join(t.root, 'club', 'rocket-data.git'), 'HEAD:threads/demo/1.jsonl')).toContain('Changed it.')
    t.close()
  })

  it('says when GitHub will not let it into the new place, and keeps the copy it has', async () => {
    const t = await startApp({ model: () => scripted([]) })
    const opened = await t.call('POST', '/data/open', { owner: 'club', login: 'me' })
    expect(opened.status).toBe(200)
    expect(opened.body.problem).toContain('rocket-data')
    expect(opened.body.denied).toBe(true)
    expect(fs.existsSync(path.join(t.root, 'bc', 'rocket-data', 'settings.json'))).toBe(true)
    t.close()
  })

  it('still publishes to the signed-in account\'s address', async () => {
    const previews = {
      ensure: async () => ({ url: 'https://p.example', created: false }), sync: async () => {}, run: async () => '', pause: async () => {}, url: () => 'https://p.example',
      exportSite: async () => ({ built: true, files: [{ path: 'index.html', b64: Buffer.from('<h1>Live</h1>').toString('base64') }] }),
    }
    const t = await startApp({ model: () => scripted([]), previews })
    move(t.root, 'rocket-data')
    bareRepo(t.root, 'me', 'me.github.io', { 'README.md': 'site\n' })
    await t.call('POST', '/data/open', { owner: 'club', login: 'me' })
    const r = await t.call('POST', '/projects/demo/publish', {})
    expect((await t.waitFor(r.body.jobId)).url).toBe('https://me.github.io/demo/')
    t.close()
  })

  it('never publishes to the site of the account that was signed in before', async () => {
    const previews = {
      ensure: async () => ({ url: 'https://p.example', created: false }), sync: async () => {}, run: async () => '', pause: async () => {}, url: () => 'https://p.example',
      exportSite: async () => ({ built: true, files: [{ path: 'index.html', b64: Buffer.from('<h1>Live</h1>').toString('base64') }] }),
    }
    const t = await startApp({ model: () => scripted([]), previews })
    const before = bareRepo(t.root, 'me', 'me.github.io', { 'README.md': 'mine\n' })
    const now = bareRepo(t.root, 'you', 'you.github.io', { 'README.md': 'yours\n' })
    const publish = async () => t.waitFor((await t.call('POST', '/projects/demo/publish', {})).body.jobId)
    await publish()
    const sha = show(before, 'HEAD')
    await t.call('POST', '/data/open', { owner: 'me', login: 'you' })
    expect((await publish()).url).toBe('https://you.github.io/demo/')
    expect(show(now, 'HEAD:demo/index.html')).toContain('Live')
    expect(show(before, 'HEAD')).toBe(sha)
    t.close()
  })

  it('refuses a login that is not a GitHub name', async () => {
    const t = await startApp({ model: () => scripted([]) })
    expect((await t.call('POST', '/data/open', { owner: 'me', login: '../x' })).status).toBe(400)
    t.close()
  })
})
