import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { DataRepo, ROLL_BYTES } from '../src/store/dataRepo.js'
import { Jobs, EpochChanged } from '../src/jobs.js'

function bareRemote() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'td-'))
  const bare = path.join(root, 'remote.git')
  execFileSync('git', ['init', '-q', '--bare', '-b', 'main', bare])
  const seed = path.join(root, 'seed')
  execFileSync('git', ['clone', '-q', bare, seed])
  fs.writeFileSync(path.join(seed, 'settings.json'), '{}\n')
  execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', 'add', '-A'], { cwd: seed })
  execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'seed'], { cwd: seed })
  execFileSync('git', ['push', '-q', 'origin', 'main'], { cwd: seed })
  return { root, bare: 'file://' + bare }
}

describe('rocket-data (rule 43)', () => {
  it('appends, saves, and re-applies operations after someone else saved first', async () => {
    const { root, bare } = bareRemote()
    const a = await DataRepo.clone(bare, path.join(root, 'a'), { allowFileProtocol: true })
    const b = await DataRepo.clone(bare, path.join(root, 'b'), { allowFileProtocol: true })
    await a.apply({ kind: 'add_message', threadId: 't1', message: { text: 'from A sk-abcdefghijklmnopqrstuvwx' } })
    await b.apply({ kind: 'add_message', threadId: 't1', message: { text: 'from B' } })
    expect(await a.save('a', { force: true })).toBe(true)
    expect(await b.save('b', { force: true })).toBe(true) // rejected once, re-applied, pushed
    const c = await DataRepo.clone(bare, path.join(root, 'c'), { allowFileProtocol: true })
    const lines = await c.readLines('threads/t1')
    expect(lines.map((l) => l.text).sort()).toEqual(['from A [secret removed]', 'from B'])
  })

  it('a stale copy never brings back a project or chat the phone deleted (deleted.json wins)', async () => {
    const { root, bare } = bareRemote()
    const seed = path.join(root, 'phone')
    execFileSync('git', ['clone', '-q', bare.replace('file://', ''), seed])
    const put = (rel: string, body: string) => { fs.mkdirSync(path.dirname(path.join(seed, rel)), { recursive: true }); fs.writeFileSync(path.join(seed, rel), body) }
    const commit = (m: string) => {
      execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', 'add', '-A'], { cwd: seed })
      execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', m], { cwd: seed })
      execFileSync('git', ['push', '-q', 'origin', 'main'], { cwd: seed })
    }
    put('projects/garden/chats.json', JSON.stringify({ chats: [{ id: 'garden-2' }] }))
    put('projects/shop/chats.json', JSON.stringify({ chats: [{ id: 'shop-2' }, { id: 'shop-3' }] }))
    put('threads/garden-2/1.jsonl', '{}\n')
    commit('seed projects')
    const worker = await DataRepo.clone(bare, path.join(root, 'w'), { allowFileProtocol: true })

    // The phone deletes the garden project and the shop-3 chat.
    fs.rmSync(path.join(seed, 'projects/garden'), { recursive: true }); fs.rmSync(path.join(seed, 'threads/garden-2'), { recursive: true })
    put('projects/shop/chats.json', JSON.stringify({ chats: [{ id: 'shop-2' }] }))
    put('deleted.json', JSON.stringify({ projects: ['garden'], chats: ['garden', 'garden-2', 'shop-3'] }))
    commit('delete')

    // The build computer, still on its old copy, writes into both.
    await worker.apply({ kind: 'add_message', threadId: 'garden-2', message: { text: 'late reply' } })
    await worker.apply({ kind: 'write_json', file: 'projects/garden/chats.json', value: { chats: [{ id: 'garden-2' }] } })
    await worker.apply({ kind: 'roadmap', slug: 'garden', ops: [] })
    await worker.apply({ kind: 'write_json', file: 'projects/shop/chats.json', value: { chats: [{ id: 'shop-2', title: 'x' }, { id: 'shop-3' }] } })
    expect(await worker.save('stale', { force: true })).toBe(true)

    const fresh = await DataRepo.clone(bare, path.join(root, 'fresh'), { allowFileProtocol: true })
    expect(fs.existsSync(path.join(fresh.dir, 'projects/garden'))).toBe(false)
    expect(fs.existsSync(path.join(fresh.dir, 'threads/garden-2'))).toBe(false)
    expect(await fresh.readJson('projects/shop/chats.json', {})).toEqual({ chats: [{ id: 'shop-2', title: 'x' }] })
  })

  it('something that comes in while a save is on its way goes with the next one', async () => {
    const { root, bare } = bareRemote()
    const a = await DataRepo.clone(bare, path.join(root, 'a'), { allowFileProtocol: true })
    await a.apply({ kind: 'add_message', threadId: 't1', message: { text: 'first' } })
    const saving = a.save('first', { force: true })
    await new Promise((r) => setTimeout(r, 15))
    await a.apply({ kind: 'add_message', threadId: 't1', message: { text: 'second' } })
    await saving
    expect(await a.refresh()).toBeUndefined()   // starts from GitHub's copy: nothing lost, nothing twice
    await a.save('second', { force: true })
    const c = await DataRepo.clone(bare, path.join(root, 'c'), { allowFileProtocol: true })
    expect((await c.readLines('threads/t1')).map((l) => l.text)).toEqual(['first', 'second'])
  })

  it('rolls to a new file at 512 KB', async () => {
    const { root, bare } = bareRemote()
    const a = await DataRepo.clone(bare, path.join(root, 'a'), { allowFileProtocol: true })
    const chunk = 'x'.repeat(100_000)
    for (let i = 0; i < 7; i++) await a.apply({ kind: 'usage', month: '2026-11', entry: { chunk } })
    const files = fs.readdirSync(path.join(root, 'a', 'usage', '2026-11'))
    expect(files.sort()).toEqual(['1.jsonl', '2.jsonl'])
    expect(fs.statSync(path.join(root, 'a', 'usage', '2026-11', '1.jsonl')).size).toBeLessThanOrEqual(ROLL_BYTES)
  })

  it('throttles pushes while streaming (60 s)', async () => {
    const { root, bare } = bareRemote()
    let t = 1_000_000
    const a = new DataRepo((await DataRepo.clone(bare, path.join(root, 'a'), { allowFileProtocol: true })).dir, undefined, { allowFileProtocol: true, now: () => t })
    await a.apply({ kind: 'error_log', entry: { m: 1 } })
    expect(await a.save('x')).toBe(true)
    await a.apply({ kind: 'error_log', entry: { m: 2 } })
    expect(await a.save('x')).toBe(false)
    t += 61_000
    expect(await a.save('x')).toBe(true)
  })
})

describe('jobs, epochs and leases (rule 4, 41)', () => {
  it('saves steps, and a takeover stops the old computer writing', async () => {
    const { root, bare } = bareRemote()
    const dataA = await DataRepo.clone(bare, path.join(root, 'a'), { allowFileProtocol: true })
    const jobsA = new Jobs(dataA, 'sbx-A')
    jobsA.renewLease()
    let job = await jobsA.create({ projectSlug: 'p', threadId: 't', kind: 'build_all' })
    await dataA.save('create', { force: true })
    job = await jobsA.saveStep(job, { name: 'write files', status: 'done' })
    expect(job.steps.length).toBe(1)

    const dataB = await DataRepo.clone(bare, path.join(root, 'b'), { allowFileProtocol: true })
    const jobsB = new Jobs(dataB, 'sbx-B')
    const taken = await jobsB.takeOver(job.id)
    expect(taken.epoch).toBe(2)

    // A pulls the new state and must refuse to write.
    execFileSync('git', ['pull', '-q', '--rebase=false'], { cwd: path.join(root, 'a'), env: { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' } })
    await expect(jobsA.saveStep(job, { name: 'more', status: 'done' })).rejects.toBeInstanceOf(EpochChanged)
  })

  it('plans a pause before 55 minutes', () => {
    expect(Jobs.needsPlannedPause(0, 50 * 60_000)).toBe(false)
    expect(Jobs.needsPlannedPause(0, 54 * 60_000)).toBe(true)
  })
})
