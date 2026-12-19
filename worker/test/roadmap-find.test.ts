import { describe, it, expect } from 'vitest'
import { MilestoneToolbox, findMilestone, newMilestone } from '../src/features/roadmap.js'

const ms = ['01 · Compare the old apps', '02 · First playable version', '03 · Thumb reach'].map((title, i) => ({ ...newMilestone({ title, description: `Done when ${i}` }), position: i }))

describe('milestones by number, short id or title (19 Dec: "02" and the title were refused)', () => {
  it('finds a card however the AI names it', () => {
    const two = ms[1]
    for (const ref of [two.id, two.id.slice(0, 8), `[${two.id.slice(0, 8)}]`, '2', '02', '#2', 'position:1', '02 · First playable version', 'First playable version', '02 · First playable version — live preview + IPA'])
      expect(findMilestone(ms, ref)?.id, ref).toBe(two.id)
    expect(findMilestone(ms, '9')).toBeUndefined()
    expect(findMilestone(ms, '00000000-0000-0000-0000-000000000000')).toBeUndefined()
  })

  it('marks it done with proof, lists numbers and short ids, and says what to use when nothing matches', () => {
    const box = new MilestoneToolbox({ milestones: ms })
    const list = box.run('milestone_list', {})
    expect(list).toMatch(/^3 milestones/)
    expect(list).toContain(`2. [${ms[1].id.slice(0, 8)}] pending: 02 · First playable version`)
    expect(box.run('milestone_status', { id: '02', status: 'done', proof: 'build passed and the owner installed it' })).toMatch(/marked "02 · First playable version" done/)
    expect(box.current.milestones.find((m) => m.id === ms[1].id)?.status).toBe('done')
    expect(() => box.run('milestone_status', { id: 'nope', status: 'done', proof: 'x'.repeat(20) })).toThrow(/Give its number.*1 = /)
  })
})
