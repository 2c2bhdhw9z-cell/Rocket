import { describe, it, expect } from 'vitest'
import { startApp, scripted, money, show } from './helpers.js'
import { oneProviderDrawer } from '../src/features/pictures.js'

const PNG = Buffer.from('89504e470d0a1a0a0000000d49484452', 'hex')

describe('roadmap card pictures', () => {
  it('draws pictures for screen cards after planning, stores them in rocket-data and links them on the card', async () => {
    const prompts: string[] = []
    const t = await startApp({
      model: () => scripted([
        () => ({ calls: [{ name: 'milestone_add', input: { title: 'Scoreboard', description: 'A list of matches.', mockup_brief: 'Purpose: scores. Regions: title, list.' } },
                         { name: 'milestone_add', input: { title: 'Logins', description: 'Email codes.' } }] }),
        () => ({ text: 'Two milestones.' }),
      ]),
      drawPicture: async (p) => { prompts.push(p); return { bytes: PNG, ext: 'png', usd: 0.01, approximate: false, model: 'gpt-image-2' } },
    })
    const r = await t.call('POST', '/plan', { slug: 'demo', message: 'A score app', ...money })
    const done = await t.waitFor(r.body.jobId)
    expect(done.type).toBe('done')
    expect(prompts.length).toBe(1)
    expect(prompts[0]).toMatch(/Scoreboard/)
    const roadmap = JSON.parse(show(t.dataBare, 'HEAD:projects/demo/roadmap.json'))
    const card = roadmap.milestones.find((m: any) => m.title === 'Scoreboard')
    expect(card.mockup_paths[0]).toMatch(/^projects\/demo\/pictures\/.+\.png$/)
    expect(show(t.dataBare, `HEAD:${card.mockup_paths[0]}`).length).toBeGreaterThan(0)
    expect(roadmap.milestones.find((m: any) => m.title === 'Logins').mockup_paths).toEqual([])
    expect(t.events.some((e) => e.event?.text?.includes('Drawing pictures for 1 card'))).toBe(true)
    // Redraw on request
    const again = await t.call('POST', '/milestones/redraw', { slug: 'demo', id: card.id, ...money })
    expect(again.status).toBe(200)
    expect(prompts.length).toBe(2)
    t.close()
  })

  it('the OneProvider drawer reads b64 pictures and prices them from usage', async () => {
    const fake = (async () => new Response(JSON.stringify({ data: [{ b64_json: PNG.toString('base64') }], usage: { input_tokens: 100, output_tokens: 1000 } }), { status: 200 })) as unknown as typeof fetch
    const r = await oneProviderDrawer(fake)('x')
    expect(r.ext).toBe('png')
    expect(r.usd).toBeCloseTo(100 * 5 / 1e6 + 1000 * 30 / 1e6)
    const bad = (async () => new Response(JSON.stringify({ error: { message: 'nope' } }), { status: 400 })) as unknown as typeof fetch
    await expect(oneProviderDrawer(bad)('x')).rejects.toThrow(/400/)
  })
})
