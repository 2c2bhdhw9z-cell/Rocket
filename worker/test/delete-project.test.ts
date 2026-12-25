import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { startApp, scripted, money, env } from './helpers.js'

/** A project on its own branch of rocket-data, as the phone makes them. */
function branchProject(root: string, dataBare: string, slug: string) {
  const seed = path.join(root, `phone-${slug}`)
  const g = (...args: string[]) => execFileSync('git', args, { cwd: seed, env, stdio: 'pipe' }).toString()
  execFileSync('git', ['clone', '-q', dataBare, seed], { env })
  g('checkout', '-q', '--orphan', `project/${slug}`)
  g('rm', '-r', '-q', '-f', '--ignore-unmatch', '.')
  fs.writeFileSync(path.join(seed, 'README.md'), '# App\n')
  g('add', '-A'); g('commit', '-qm', 'rocket: start'); g('push', '-q', 'origin', `project/${slug}`)
  g('checkout', '-q', 'main')
  return {
    /** What the phone does on GitHub: the tombstone, then the branch. */
    deleteOnGitHub() {
      g('pull', '-q', 'origin', 'main')
      fs.writeFileSync(path.join(seed, 'deleted.json'), JSON.stringify({ projects: [slug], chats: [slug] }))
      g('add', '-A'); g('commit', '-qm', 'rocket: deleted'); g('push', '-q', 'origin', 'main')
      g('push', '-q', 'origin', '--delete', `project/${slug}`)
    },
  }
}
const branches = (bare: string) => execFileSync('git', ['--git-dir', bare, 'branch', '--format=%(refname:short)'], { env }).toString().trim().split('\n')
const open = (slug: string) => ({ owner: 'me', repo: 'rocket-data', slug, branch: `project/${slug}` })
const write = (p: string, text = 'x') => { fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, text) }

describe('delete project', () => {
  it("removes this computer's copies of that project and nothing of another's", async () => {
    const t = await startApp({ model: () => scripted([]) })
    try {
      const phone = branchProject(t.root, t.dataBare, 'side')
      expect((await t.call('POST', '/projects/open', open('side'))).status).toBe(200)
      const bc = path.join(t.root, 'bc')
      for (const f of ['work/side.json', 'work/side-2.json', 'work/demo.json', 'canvas-files/side/a/pic.png', 'canvas-files/demo/a/pic.png', 'files/f1/app.zip', 'files/f2/app.zip']) write(path.join(bc, f))
      write(path.join(bc, 'files/f1.project'), 'side'); write(path.join(bc, 'files/f2.project'), 'demo')
      phone.deleteOnGitHub()

      expect((await t.call('POST', '/projects/delete', { slug: 'side', chatIds: ['side', 'side-2'] })).status).toBe(200)
      for (const f of ['projects/side', 'work/side.json', 'work/side-2.json', 'canvas-files/side', 'files/f1', 'files/f1.project']) expect(fs.existsSync(path.join(bc, f)), f).toBe(false)
      for (const f of ['projects/demo', 'work/demo.json', 'canvas-files/demo', 'files/f2/app.zip']) expect(fs.existsSync(path.join(bc, f)), f).toBe(true)
      expect(fs.readFileSync(path.join(bc, 'owners.json'), 'utf8')).not.toContain('side')
      expect((await t.call('POST', '/projects/open', open('side'))).status).toBe(410)
      // Asking again (the phone retries) is fine.
      expect((await t.call('POST', '/projects/delete', { slug: 'side' })).status).toBe(200)
    } finally { t.close() }
  })

  it('a build that finishes after the delete never puts the branch back', async () => {
    let phone: ReturnType<typeof branchProject>
    const t = await startApp({ model: () => scripted([
      () => ({ calls: [{ name: 'write_file', input: { path: 'app.txt', content: 'late' } }] }),
      // The phone couldn't reach this computer: it only deleted on GitHub, in the middle of the build.
      () => { phone.deleteOnGitHub(); return { text: 'Done.' } },
    ]) })
    try {
      phone = branchProject(t.root, t.dataBare, 'side')
      await t.call('POST', '/projects/open', open('side'))
      const r = await t.call('POST', '/quick-build', { slug: 'side', message: 'make it', ...money })
      await t.waitFor(r.body.jobId)
      expect(fs.readFileSync(path.join(t.root, 'bc/projects/side/app.txt'), 'utf8')).toBe('late') // it did build
      expect(branches(t.dataBare)).toEqual(['main'])
    } finally { t.close() }
  })

  it('waits for a running build, keeps everything if it will not stop yet, then finishes on the next try', async () => {
    let release = () => {}
    const held = new Promise<void>((r) => { release = r })
    const t = await startApp({ eraseWaitMs: 50, model: () => ({ ...scripted([]), step: async () => { await held; return { text: 'Done.', toolCalls: [], usage: { input: 1, output: 1, cacheRead: 0, cacheWrite: 0 }, finish: 'stop' as const } } }) })
    try {
      branchProject(t.root, t.dataBare, 'side')
      await t.call('POST', '/projects/open', open('side'))
      const r = await t.call('POST', '/quick-build', { slug: 'side', message: 'make it', ...money })
      await new Promise((s) => setTimeout(s, 100))
      const first = await t.call('POST', '/projects/delete', { slug: 'side' })
      expect(first.status).toBe(409)
      expect(fs.existsSync(path.join(t.root, 'bc/projects/side'))).toBe(true)
      release()
      await t.waitFor(r.body.jobId)
      expect((await t.call('POST', '/projects/delete', { slug: 'side' })).status).toBe(200)
      expect(fs.existsSync(path.join(t.root, 'bc/projects/side'))).toBe(false)
    } finally { release(); t.close() }
  })

  it('refuses names that could reach outside the project folders', async () => {
    const t = await startApp({ model: () => scripted([]) })
    try {
      for (const body of [{}, { slug: '..' }, { slug: '../demo' }, { slug: 'demo/..' }, { slug: '' }, { slug: 'demo', chatIds: ['../x'] }])
        expect((await t.call('POST', '/projects/delete', body)).status).toBe(400)
      expect(fs.existsSync(path.join(t.root, 'bc/projects/demo'))).toBe(true)
    } finally { t.close() }
  })
})
