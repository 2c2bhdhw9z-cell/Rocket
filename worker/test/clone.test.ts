import { describe, it, expect } from 'vitest'
import { startApp, scripted, bareRepo, money, show } from './helpers.js'
import { explainGitFailure, cloneWithRetry } from '../src/git.js'
import os from 'node:os'
import { matchRepos, parseRepoList } from '../src/features/repos.js'

describe('getting repos from GitHub', () => {
  it('opening a missing project says why instead of a bare 500, with the real error as detail', async () => {
    const t = await startApp({ model: () => scripted([]) })
    const r = await t.call('POST', '/projects/open', { owner: 'me', repo: 'rocket-p-nope', slug: 'nope' })
    expect(r.status).toBe(404)
    expect(r.body.error).toMatch(/GitHub didn't let Rocket open rocket-p-nope/)
    expect(String(r.body.detail)).toMatch(/does not exist|not found|not appear to be a git repository/i)
    t.close()
  })

  it('explains DNS failures as GitHub being unreachable', () => {
    const e = explainGitFailure("fatal: unable to access 'https://github.com/me/rocket-data.git/': Could not resolve host: github.com", 'x')
    expect(e.httpStatus).toBe(502)
    expect(e.friendly).toMatch(/couldn't reach GitHub/)
  })

  it('retries a transient clone failure, then gives up with a plain message', async () => {
    let err: any
    try { await cloneWithRetry(os.tmpdir(), ['-q', 'https://nonexistent.invalid/a/b.git', os.tmpdir() + '/never-' + Date.now()], 'b', { waitMs: [1, 1] }) } catch (e) { err = e }
    expect(err?.friendly).toBeTruthy()
  })

  it("the AI can copy one of the owner's repos into the project with clone_repo", async () => {
    const t = await startApp({ repoListWaitMs: 50, model: () => scripted([
      () => ({ calls: [{ name: 'clone_repo', input: { repo: 'vellum' } }] }),
      () => ({ text: 'Copied vellum in.' }),
    ]) })
    bareRepo(t.root, 'me', 'vellum', { 'README.md': '# Vellum\n', '.github/workflows/ci.yml': 'on: push\n' })
    const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'Clone my vellum repo', ...money })
    const done = await t.waitFor(r.body.jobId)
    expect(done.type).toBe('done')
    const tool = t.events.find((e) => e.type === 'progress' && e.event?.type === 'tool' && e.event.name === 'clone_repo')
    expect(tool.event.ok).toBe(true)
    expect(show(t.projBare, 'HEAD:vellum/README.md')).toContain('# Vellum')
    expect(() => show(t.projBare, 'HEAD:vellum/.github/workflows/ci.yml')).toThrow()
    t.close()
  })
})

describe('photos in a message', () => {
  it('passes attached photos to the model and saves them in the project', async () => {
    const seen: any[] = []
    const model = scripted([(input) => { seen.push(input.messages); return { text: 'Nice logo.' } }])
    const t = await startApp({ model: () => model })
    const png = Buffer.from('89504e470d0a1a0a', 'hex').toString('base64')
    const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'Use this logo', images: [{ mime: 'image/png', b64: png }], ...money })
    const done = await t.waitFor(r.body.jobId)
    expect(done.type).toBe('done')
    const last = seen[0].find((m: any) => m.role === 'user')
    expect(last.images?.length ?? last.content?.length).toBeTruthy()
    expect(JSON.stringify(last)).toContain('.rocket/attachments/')
    const bad = await t.call('POST', '/quick-build', { slug: 'demo', message: 'x', images: [{ mime: 'text/html', b64: 'aGk=' }], ...money })
    expect(bad.status).toBe(400)
    t.close()
  })
})

describe('finding the repo the owner means', () => {
  it('matches any case and close names, exact name first', () => {
    const all = ['me/vellum', 'me/vellum-app', 'me/rocket-data', 'acme/Vellum-Docs', 'me/velum2']
    expect(matchRepos('Vellum', all)).toEqual(['me/vellum'])
    expect(matchRepos('vellum app', all)).toEqual(['me/vellum-app'])
    expect(matchRepos('velum', ['me/vellum-app', 'me/rocket-data'])).toEqual(['me/vellum-app'])
    expect(matchRepos('Vellum', ['me/vellum-app', 'acme/Vellum-Docs'])).toEqual(['me/vellum-app', 'acme/Vellum-Docs'])
    expect(matchRepos('acme/vellum docs', all)).toEqual(['acme/Vellum-Docs'])
    expect(matchRepos('https://github.com/me/VELLUM.git', all)).toEqual(['me/vellum'])
    expect(matchRepos('zzz', all)).toEqual([])
    expect(parseRepoList('["me/a","bad name","x/y/z",3]')).toEqual(['me/a'])
    expect(parseRepoList(undefined)).toEqual([])
  })

  it('"Clone my Vellum repo" clones me/vellum even though the owner typed it with a capital', async () => {
    const t = await startApp({ listRepos: async () => ['me/vellum', 'me/rocket-data'], model: () => scripted([
      () => ({ calls: [{ name: 'clone_repo', input: { repo: 'Vellum' } }] }),
      () => ({ text: 'Copied it.' }),
    ]) })
    bareRepo(t.root, 'me', 'vellum', { 'README.md': '# Vellum\n' })
    const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'Clone my Vellum repo', ...money })
    expect((await t.waitFor(r.body.jobId)).type).toBe('done')
    expect(show(t.projBare, 'HEAD:vellum/README.md')).toContain('# Vellum')
    t.close()
  })

  it('several matches: the AI is told to ask which one, nothing is cloned', async () => {
    let told = ''
    const t = await startApp({ listRepos: async () => ['me/vellum-app', 'me/vellum-site'], model: () => scripted([
      () => ({ calls: [{ name: 'clone_repo', input: { repo: 'vellum' } }] }),
      (i) => { told = JSON.stringify(i.messages.at(-1)); return { text: 'Which one?' } },
    ]) })
    const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'Clone vellum', ...money })
    await t.waitFor(r.body.jobId)
    expect(told).toMatch(/me\/vellum-app, me\/vellum-site/)
    expect(told).toMatch(/Ask the owner which one/)
    t.close()
  })

  it('a follow-up turn with the phone\'s chat history ({role, content}) works, and "look for it" can list repos', async () => {
    let listed = ''
    const t = await startApp({ listRepos: async () => ['me/vellum', 'me/rocket-data'], model: () => scripted([
      () => ({ calls: [{ name: 'list_repos', input: { query: 'vellum' } }] }),
      (i) => { listed = JSON.stringify(i.messages.at(-1)); return { text: 'Found me/vellum.' } },
    ]) })
    const history = [{ role: 'user', content: 'Clone my Vellum Repo.' }, { role: 'assistant', content: "I couldn't clone Vellum." }]
    const r = await t.call('POST', '/quick-build', { slug: 'demo', message: 'Then LOOK FOR IT', history, ...money })
    const done = await t.waitFor(r.body.jobId)
    expect(done.type).toBe('done')
    expect(listed).toMatch(/me\/vellum/)
    t.close()
  })
})
