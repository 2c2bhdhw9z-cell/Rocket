import { describe, it, expect } from 'vitest'
import { startApp, scripted, money, show } from './helpers.js'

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
})
