import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { startApp, scripted, show, env, money } from './helpers.js'
import { recordStep } from '../src/app.js'

const add = (title: string) => ({ name: 'milestone_add', input: { title, description: `${title} works. Done when it is on the screen.` } })
const plan = (bare: string) => JSON.parse(show(bare, 'main:projects/demo/roadmap.json')).milestones as { title: string; status: string }[]
const ask = (message: string, more: object = {}) => ({ slug: 'demo', threadId: 'demo', message, ...money, ...more })

/**
 * 26 Dec: "put the milestones on the plan" was answered with a Canvas note and "I don't have access to the controls".
 * Rocket's computer had gone cold overnight and started again, and only the phone's first connection opened the storage.
 */
describe('the Plan tab from the chat', () => {
  for (const planOnly of [false, true]) {
    it(`is filled after this computer slept and woke up${planOnly ? ', with Plan first on' : ''}`, async () => {
      const tools: string[] = []
      const t = await startApp({ localCommands: true, model: () => scripted([
        (i) => { tools.push(...i.tools.map((x) => x.name)); return { calls: [add('First playable'), add('Save games')] } },
        () => ({ calls: [{ name: 'milestone_status', input: { id: '1', status: 'in_progress' } }] }),
        () => ({ text: 'Both are on your Plan.' }),
      ]) })
      await t.coldWake()
      const q = await t.call('POST', '/quick-build', ask('put the milestones on the plan', { planOnly }))
      expect((await t.waitFor(q.body.jobId)).type).toBe('done')
      expect(tools).toEqual(expect.arrayContaining(['milestone_add', 'milestone_status', 'milestone_list']))
      expect(plan(t.dataBare).map((m) => [m.title, m.status])).toEqual([['First playable', 'in_progress'], ['Save games', 'pending']])
      // The chat is saved too, not only the plan.
      expect(show(t.dataBare, 'main:threads/demo/1.jsonl')).toContain('Both are on your Plan.')
      t.close()
    })
  }

  it('shows the AI the steps the owner added on the phone since the last message', async () => {
    const seen: string[] = []
    const t = await startApp({ model: () => scripted([
      () => ({ calls: [{ name: 'milestone_list', input: {} }] }),
      (i) => { seen.push(i.messages.at(-1).result); return { text: 'One step.' } },
    ]) })
    // The phone writes to GitHub itself.
    const phone = path.join(t.root, 'phone')
    execFileSync('git', ['clone', '-q', t.dataBare, phone], { env })
    fs.mkdirSync(path.join(phone, 'projects/demo'), { recursive: true })
    fs.writeFileSync(path.join(phone, 'projects/demo/roadmap.json'), JSON.stringify({ milestones: [{ id: 'by-hand-1', position: 0, title: 'Added by hand', description: 'x', status: 'pending', mockup_paths: [], commit_shas: [] }] }))
    execFileSync('git', ['add', '-A'], { cwd: phone, env })
    execFileSync('git', ['commit', '-qm', 'rocket: add milestone'], { cwd: phone, env })
    execFileSync('git', ['push', '-q', 'origin', 'main'], { cwd: phone, env })
    const q = await t.call('POST', '/quick-build', ask('what is on my plan?'))
    await t.waitFor(q.body.jobId)
    expect(seen[0]).toContain('Added by hand')
    t.close()
  })

  it('says so when GitHub does not take it, instead of claiming the Plan tab shows it', async () => {
    let model = scripted([
      () => { fs.renameSync(t.dataBare, `${t.dataBare}.away`); return { calls: [add('Save games')] } },
      () => ({ text: 'Added it.' }),
    ])
    const t = await startApp({ model: () => model })
    const q = await t.call('POST', '/quick-build', ask('add a step for saving'))
    expect((await t.waitFor(q.body.jobId)).text).toBe("Added it.\n\nRocket couldn't save this to GitHub just now, so your Plan tab doesn't show it yet.")
    // It goes with the next save that works.
    fs.renameSync(`${t.dataBare}.away`, t.dataBare)
    model = scripted([])
    await t.waitFor((await t.call('POST', '/quick-build', ask('thanks'))).body.jobId)
    expect(plan(t.dataBare).map((m) => m.title)).toEqual(['Save games'])
    t.close()
  })

  it('keeps a Canvas card added after a cold wake', async () => {
    const t = await startApp({ localCommands: true, model: () => scripted([
      () => ({ calls: [{ name: 'canvas_add', input: { kind: 'note', title: 'Retold Roadmap', text: 'Nine milestones' } }] }),
      () => ({ text: 'Added Retold Roadmap to the Canvas.' }),
    ]) })
    await t.coldWake()
    await t.waitFor((await t.call('POST', '/quick-build', ask('make a note of it'))).body.jobId)
    expect(show(t.dataBare, 'main:projects/demo/canvas.json')).toContain('Retold Roadmap')
    t.close()
  })

  it('asks the phone for the storage rather than work with nowhere to save', async () => {
    const t = await startApp({ model: () => scripted([() => ({ text: 'Hi.' })]) })
    await t.call('POST', '/data/wipe', { confirm: 'DELETE' })
    await t.coldWake()
    const refused = await t.call('POST', '/quick-build', ask('hello'))
    expect(refused).toMatchObject({ status: 409, body: { needsStorage: true } })
    await t.call('POST', '/data/open', { owner: 'me' })
    await t.call('POST', '/projects/open', { owner: 'me', repo: 'rocket-p-demo', slug: 'demo' })
    expect((await t.waitFor((await t.call('POST', '/quick-build', ask('hello'))).body.jobId)).text).toBe('Hi.')
    t.close()
  })
})

describe('what the reply says about itself', () => {
  const photo = { images: [{ mime: 'image/jpeg', b64: Buffer.from('photo').toString('base64') }] }

  it('an attached photo is not a new version of the app; a change is', async () => {
    const ran = (command: string) => scripted([() => ({ calls: [{ name: 'bash', input: { command } }] }), () => ({ text: 'There.' })])
    let model = ran('ls')
    const t = await startApp({ localCommands: true, model: () => model })
    const only = await t.waitFor((await t.call('POST', '/quick-build', ask("No you didn't.", photo))).body.jobId)
    expect(only.commitSha).toBeTruthy()
    expect(only.appChanged).toBe(false)
    model = ran('echo hi > new.txt')
    const changed = await t.waitFor((await t.call('POST', '/quick-build', ask('like this', photo))).body.jobId)
    expect(changed.commitSha).toBeTruthy()
    expect(changed.appChanged).toBeUndefined()
    t.close()
  })

  it('thinking with nothing in it is not a step', () => {
    const job = { id: 'j', slug: 'demo', kind: 'quick', status: 'running' } as Parameters<typeof recordStep>[0]
    for (const text of ['<!-- -->', '\u200b', ' \n ', '**\u2060**']) recordStep(job, { type: 'thinking', text })
    expect(job.steps).toEqual([])
    recordStep(job, { type: 'thinking', text: '**Checking the files**\n\n<!-- -->' })
    recordStep(job, { type: 'text', text: '👍' })
    expect(job.steps).toEqual([{ kind: 'thought', text: '**Checking the files**' }, { kind: 'note', text: '👍' }])
  })
})
