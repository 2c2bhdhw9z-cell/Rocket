import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { startApp, scripted, money, show, env } from './helpers.js'
import { newItem } from '../src/features/canvas.js'

describe('canvas summaries', () => {
  it('the cheap helper sums up an added item and the summary is saved on the card', async () => {
    let n = 0
    const seen: string[] = []
    const t = await startApp({
      model: () => n++ === 0
        ? scripted([() => ({ calls: [{ name: 'canvas_add', input: { kind: 'note', title: 'Night games', text: 'Players want a dark scoreboard for evening matches.' } }] }), () => ({ text: 'Added.' })])
        : scripted([(input: any) => { seen.push(JSON.stringify(input)); return { text: 'A request for a dark scoreboard for evening matches.' } }]),
    })
    const r = await t.call('POST', '/quick-build', { slug: 'demo', threadId: 'demo', message: 'note this', ...money })
    expect((await t.waitFor(r.body.jobId)).type).toBe('done')
    const item = JSON.parse(show(t.dataBare, 'HEAD:projects/demo/canvas.json')).items.find((i: any) => i.title === 'Night games')
    const s = await t.call('POST', '/canvas/summarize', { slug: 'demo', id: item.id, ...money })
    expect(s.status).toBe(200)
    expect(s.body.summary).toBe('A request for a dark scoreboard for evening matches.')
    expect(seen.join('\n')).toContain('canvas-note:Night games')
    const after = JSON.parse(show(t.dataBare, 'HEAD:projects/demo/canvas.json')).items.find((i: any) => i.id === item.id)
    expect(after.summary).toBe('A request for a dark scoreboard for evening matches.')
    expect((await t.call('POST', '/canvas/summarize', { slug: 'demo', id: 'nope-id', ...money })).status).toBe(404)
    t.close()
  })

  const png = Buffer.alloc(40); png.writeUInt32BE(0x89504e47, 0); png.writeUInt32BE(640, 16); png.writeUInt32BE(480, 20)
  /** An owner's picture that is already on the Canvas, and a model that answers `turns` (one model per request). */
  const withPicture = async (turns: ((input: any) => { text?: string })[], kind = 'picture') => {
    let n = 0
    const t = await startApp({ model: () => { const turn = turns[n++]; return scripted([(input: any) => turn(input)]) } })
    const id = '11111111-2222-4333-8444-555555555555'
    const file = path.join(t.root, 'seed-canvas')
    execFileSync('git', ['clone', '-q', t.dataBare, file], { env })
    fs.mkdirSync(path.join(file, 'projects/demo'), { recursive: true })
    fs.writeFileSync(path.join(file, 'projects/demo/canvas.json'), JSON.stringify({ about: 'A club app.', items: [newItem({ id, kind: kind as any, title: 'Badge.heic', url: 'https://example.com/', added_by: 'owner' })] }))
    execFileSync('git', ['add', '-A'], { cwd: file, env }); execFileSync('git', ['commit', '-qm', 'canvas'], { cwd: file, env }); execFileSync('git', ['push', '-q'], { cwd: file, env })
    const saved = () => { const c = JSON.parse(show(t.dataBare, 'HEAD:projects/demo/canvas.json')); expect(c.about).toBe('A club app.'); return c.items[0] }
    return { t, id, saved }
  }

  it('looks at the picture itself, says what it sees and which part it belongs in', async () => {
    let sent: any
    const { t, id, saved } = await withPicture([(input) => { sent = input.messages[0]; return { text: 'SECTION: look\nRocket sees a green and gold badge with a lion.' } }])
    const s = await t.call('POST', '/canvas/summarize', { slug: 'demo', id, b64: png.toString('base64'), ...money })
    expect(s.body).toMatchObject({ summary: 'Rocket sees a green and gold badge with a lion.', section: 'look' })
    // Really looked at, and named for what it is (the phone's title says .heic).
    expect(sent.images).toEqual([{ mime: 'image/png', b64: png.toString('base64') }])
    expect(saved()).toMatchObject({ summary: 'Rocket sees a green and gold badge with a lion.', group: 'How it should look' })
    t.close()
  })

  it("says nothing about a picture the model can't look at", async () => {
    const { t, id, saved } = await withPicture([() => { throw new Error('this model has no vision') }])
    const s = await t.call('POST', '/canvas/summarize', { slug: 'demo', id, b64: png.toString('base64'), ...money })
    expect([s.status, s.body.summary]).toEqual([200, null])
    expect(saved().summary).toBeNull()
    t.close()
  })

  it('reads the page behind a link', async () => {
    let text = ''
    const { t, id, saved } = await withPicture([(input) => { text = JSON.stringify(input.messages); return { text: 'SECTION: work\nRocket sees a table with points and goal difference.' } }], 'link')
    await t.call('POST', '/canvas/summarize', { slug: 'demo', id, text: '<!doctype html><title>Town Five-a-side</title><script>nope()</script><p>Points and goal difference</p>', ...money })
    expect(text).toContain('Town Five-a-side')
    expect(text).toContain('Points and goal difference')
    expect(text).not.toContain('nope()')
    expect(saved()).toMatchObject({ summary: 'Rocket sees a table with points and goal difference.', group: 'How it should work' })
    t.close()
  })
})
