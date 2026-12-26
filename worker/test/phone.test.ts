import { describe, it, expect } from 'vitest'
import { startApp, scripted, money, show } from './helpers.js'
import { checkPhoneInput, phoneToolsFor, photoFolder } from '../src/features/phone.js'

const waitEvent = async (events: any[], type: string) => {
  for (let k = 0; k < 400; k++) {
    const e = events.find((x) => x.type === type)
    if (e) return e
    await new Promise((r) => setTimeout(r, 15))
  }
  throw new Error(`no ${type}`)
}

describe('On this iPhone', () => {
  it('only switched-on groups are offered, and inputs are checked before the phone sees them', () => {
    expect(phoneToolsFor(['calendar']).map((t) => t.name)).toEqual(['phone_calendar_events', 'phone_calendar_add'])
    expect(phoneToolsFor(['nope'])).toEqual([])
    expect(phoneToolsFor(['contacts', 'location']).map((t) => t.name)).toEqual(['phone_contacts_pick', 'phone_location_now'])
    expect(checkPhoneInput('phone_contacts_pick', { reason: 'invite', fields: ['notes'] })).toMatch(/fields/)
    expect(checkPhoneInput('phone_location_now', { reason: '' })).toMatch(/why/)
    expect(checkPhoneInput('phone_calendar_events', { from: '2026-12-01', to: '2027-03-01' })).toMatch(/31 days/)
    expect(checkPhoneInput('phone_calendar_events', { from: '2026-12-01', to: '2026-12-07' })).toBeNull()
    expect(photoFolder('../../etc/.ssh')).toBe('etc')
    expect(photoFolder(undefined)).toBe('public/photos')
  })

  it('a calendar read goes to the phone and its answer comes back as outside data', async () => {
    let seenResult = ''
    const t = await startApp({ model: () => scripted([
      (i) => ({ calls: [{ name: 'phone_calendar_events', input: { from: '2026-12-01', to: '2026-12-07' } }] }),
      (i) => { seenResult = JSON.stringify(i.messages.at(-1)); return { text: 'You have practice on Tuesday.' } },
    ]) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', message: "what's on this week?", phoneTools: ['calendar'], ...money })
    const req = await waitEvent(t.events, 'phone_request')
    expect(req.tool).toBe('phone_calendar_events')
    expect((await t.call('POST', `/phone/${req.requestId}`, { ok: true, result: 'Tue 2 Dec 18:00-19:30 Practice (Club)' })).status).toBe(200)
    const done = await t.waitFor(q.body.jobId)
    expect(done.type).toBe('done')
    expect(seenResult).toMatch(/<data source=/)
    expect(seenResult).toMatch(/Practice/)
    expect((await t.call('POST', `/phone/${req.requestId}`, { ok: true })).status).toBe(409)
    t.close()
  })

  it('picked photos are saved into the project without the phone tool being offered when switched off', async () => {
    let offered: string[] = []
    const t = await startApp({ model: () => scripted([
      // The saved change's name is asked for without tools.
      (i) => { if (i.tools.length) offered = i.tools.map((x) => x.name); return { calls: [{ name: 'phone_photos_pick', input: { reason: 'a hero photo' } }] } },
      () => ({ text: 'Saved it.' }),
    ]) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', message: 'use one of my photos as the hero', phoneTools: ['photos'], ...money })
    const req = await waitEvent(t.events, 'phone_request')
    await t.call('POST', `/phone/${req.requestId}`, { ok: true, files: [{ name: 'IMG_0001.HEIC', b64: Buffer.from('jpegbytes').toString('base64') }] })
    await t.waitFor(q.body.jobId)
    expect(offered).toContain('phone_photos_pick')
    expect(offered).not.toContain('phone_calendar_events')
    expect(show(t.projBare, 'main:public/photos/img-0001.jpg')).toBe('jpegbytes')
    t.close()
  })
  it('picked files from the Files app are saved into the project with their names', async () => {
    const t = await startApp({ model: () => scripted([
      () => ({ calls: [{ name: 'phone_files_pick', input: { reason: 'the fixtures sheet' } }] }),
      () => ({ text: 'Saved it.' }),
    ]) })
    const q = await t.call('POST', '/quick-build', { slug: 'demo', message: 'use my fixtures file', phoneTools: ['files'], ...money })
    const req = await waitEvent(t.events, 'phone_request')
    expect(req.tool).toBe('phone_files_pick')
    await t.call('POST', `/phone/${req.requestId}`, { ok: true, files: [{ name: 'Fixtures 2027.CSV', b64: Buffer.from('a,b\n').toString('base64') }] })
    await t.waitFor(q.body.jobId)
    expect(show(t.projBare, 'main:files/fixtures-2027.csv')).toBe('a,b\n')
    t.close()
  })
})

describe('Rules', () => {
  it('saves Rules into the project and the next request sends them', async () => {
    const seen: string[] = []
    const t = await startApp({ model: () => scripted([() => ({ text: 'ok' })], seen) })
    expect((await t.call('GET', '/projects/demo/rules')).body.text).toBe('')
    const r = await t.call('PUT', '/projects/demo/rules', { text: 'Big readable buttons.' })
    expect(r.body.sha).toBeTruthy()
    expect(show(t.projBare, 'main:.rocket/rules.md')).toBe('Big readable buttons.\n')
    const q = await t.call('POST', '/quick-build', { slug: 'demo', message: 'hi', ...money })
    await t.waitFor(q.body.jobId)
    expect(seen.join('\n')).toContain('Big readable buttons.')
    t.close()
  })
})

describe('re-testing finished milestones', () => {
  it('runs each green card\'s checks again and flags the ones a later change broke', async () => {
    const fsm = await import('node:fs')
    const ran: string[] = []
    const previews = {
      ensure: async () => ({ url: 'https://p.example', created: false }), sync: async () => {}, pause: async () => {}, url: () => 'https://p.example',
      run: async (_s: string, cmd: string) => { ran.push(cmd); return cmd === 'npm test' ? 'FAIL src/login.test.ts\nexit 1' : 'ok\nexit 0' },
      exportSite: async () => ({ built: false, files: [] }),
    }
    const t = await startApp({ model: () => scripted([]), previews })
    const base = { position: 0, description: '', glyph_words: '', icon_name: '', done_by: 'system', thread_id: null, mockup_brief: null, mockup_paths: [], mockup_stale: false, commit_shas: ['a'], branch: 'main', updated_at: '2026-11-30T10:00:00Z' }
    const rm = { milestones: [
      { ...base, id: 'm1', title: 'Log in', status: 'done', spec_slug: 'log-in' },
      { ...base, id: 'm2', title: 'Scores', status: 'done', spec_slug: 'scores' },
      { ...base, id: 'm3', title: 'By hand', status: 'done', spec_slug: null },
    ] }
    fsm.mkdirSync(`${t.root}/bc/rocket-data/projects/demo`, { recursive: true })
    fsm.writeFileSync(`${t.root}/bc/rocket-data/projects/demo/roadmap.json`, JSON.stringify(rm))
    for (const [slug, check] of [['log-in', 'npm test'], ['scores', 'npm run build']]) {
      fsm.mkdirSync(`${t.root}/bc/projects/demo/.rocket/specs/${slug}`, { recursive: true })
      fsm.writeFileSync(`${t.root}/bc/projects/demo/.rocket/specs/${slug}/tasks.md`, `- [x] 1. Do it\n  - Check: ${check}\n`)
    }
    const r = await t.call('POST', '/milestones/retest', { slug: 'demo' })
    const done = await t.waitFor(r.body.jobId)
    expect(done.text).toMatch(/broke “Log in”/)
    expect(ran.sort()).toEqual(['npm run build', 'npm test'])
    const saved = JSON.parse(show(t.dataBare, 'HEAD:projects/demo/roadmap.json'))
    expect(saved.milestones.find((m: any) => m.id === 'm1').retest_failed).toMatch(/npm test failed/)
    expect(saved.milestones.find((m: any) => m.id === 'm2').retest_failed ?? null).toBeNull()
    t.close()
  })
})

describe('context breakdown', () => {
  it('reports what rides along with each message', async () => {
    const t = await startApp({ model: () => scripted([() => ({ text: 'ok' })], []) })
    await t.call('PUT', '/projects/demo/rules', { text: 'Big readable buttons. '.repeat(40) })
    const r = await t.call('GET', '/projects/demo/context')
    expect(r.status).toBe(200)
    const parts = Object.fromEntries(r.body.parts.map((p: any) => [p.id, p.tokens]))
    expect(parts.instructions).toBeGreaterThan(20)
    expect(parts.rules).toBeGreaterThan(200)
    expect(parts.canvas).toBe(0)
    expect(parts.tools).toBeGreaterThan(100)
  })
})
