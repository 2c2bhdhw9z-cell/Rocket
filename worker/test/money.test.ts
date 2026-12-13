import { describe, it, expect } from 'vitest'
import { compactionPoint, canBuild, splitForCompaction } from '../src/ai/compaction.js'
import { cost, reservation, capState, Budget, monthKey } from '../src/ai/spending.js'
import { viteIsSafe, shouldPause } from '../src/previews.js'
import { classifyProviderError } from '../src/ai/providers.js'
import { WriteQueue } from '../src/store/writeQueue.js'

describe('compaction point (rule 46) matches the phone', () => {
  it('same numbers as RocketCore', () => {
    expect(compactionPoint(200_000, 16_000)).toBe(160_000)
    expect(compactionPoint(undefined, 8_000)).toBe(102_400)
    expect(compactionPoint(32_000, 4_000)).toBe(25_200)
    expect(canBuild(32_000)).toBe(false)
  })
  it('never splits a tool call from its result', () => {
    const turns = [
      ...Array.from({ length: 5 }, () => ({ role: 'owner' as const, text: 'x' })),
      { role: 'assistant' as const, text: 'call' },
      ...Array.from({ length: 10 }, () => ({ role: 'tool' as const, text: 'r' })),
    ]
    const { older, recent } = splitForCompaction(turns, 10)
    expect(recent[0].role).not.toBe('tool')
    expect(older.length + recent.length).toBe(turns.length)
  })
})

describe('spending (rule 7, 55)', () => {
  const p = { input: 3, output: 15, cacheWrite: 3.75, cacheRead: 0.3 }
  it('costs and reservations', () => {
    expect(cost({ input: 1e6, output: 1e5, cacheWrite: 0, cacheRead: 1e6 }, p)).toBeCloseTo(4.8)
    expect(reservation(1e6, 0, p)).toBeCloseTo(3.75)
  })
  it('cap states', () => {
    expect(capState(1, null).kind).toBe('not_set')
    expect(capState(40, 50).kind).toBe('warning')
    expect(capState(50, 50).kind).toBe('stopped')
  })
  it('no cap means no limit except a run\'s own', () => {
    expect(new Budget(0, null).reserve(0.01)).toBe(true)
    expect(new Budget(0, null, 1).reserve(2)).toBe(false)
  })
  it('stops before going over', () => {
    const b = new Budget(49, 50)
    expect(b.reserve(0.5)).toBe(true)
    expect(b.reserve(0.6)).toBe(false)
    b.settle(0.5, 0.2)
    expect(b.spent).toBeCloseTo(49.2)
    expect(b.reserved).toBe(0)
  })
  it('per Build All limit', () => {
    const b = new Budget(0, 100, 15)
    expect(b.reserve(10)).toBe(true)
    b.settle(10, 10)
    expect(b.reserve(6)).toBe(false)
  })
  it('month in the owner time zone', () => {
    expect(monthKey(new Date('2026-12-01T03:00:00Z'), 'America/New_York')).toBe('2026-11')
  })
})

describe('previews (rule 3)', () => {
  it('refuses vulnerable Vite', () => {
    expect(viteIsSafe('8.3.7')).toBe(true)
    expect(viteIsSafe('8.3.6')).toBe(false)
    expect(viteIsSafe('^8.4.0')).toBe(true)
    expect(viteIsSafe('7.3.7')).toBe(false)
    expect(viteIsSafe('7.3.8')).toBe(true)
    expect(viteIsSafe('6.4.6')).toBe(true)
    expect(viteIsSafe('6.3.9')).toBe(false)
    expect(viteIsSafe('5.4.0')).toBe(false)
    expect(viteIsSafe('9.0.0')).toBe(true)
  })
  it('pauses idle previews after 10 minutes', () => {
    const base = { projectSlug: 'a', sandboxId: 's', lastActivity: 0, activeJob: false, appForeground: false }
    expect(shouldPause(base, 9 * 60_000)).toBe(false)
    expect(shouldPause(base, 10 * 60_000)).toBe(true)
    expect(shouldPause({ ...base, activeJob: true }, 60 * 60_000)).toBe(false)
  })
})

describe('OneProvider errors (rule 56)', () => {
  it('tells the two 429s apart', () => {
    expect(classifyProviderError(429, { error: { type: 'insufficient_balance' } })).toBe('balance_empty')
    expect(classifyProviderError(429, { error: { type: 'rate_limit_error' } })).toBe('rate_limited')
    expect(classifyProviderError(429, {}, { 'X-Should-Retry': 'false' })).toBe('balance_empty')
    expect(classifyProviderError(403, { error: { message: 'API key expired' } })).toBe('key_expired')
  })
})

describe('write queue (rule 43)', () => {
  it('runs one at a time and waits when the hour is full', async () => {
    let t = 0
    const slept: number[] = []
    const q = new WriteQueue(2, () => t, async (ms) => { slept.push(ms); t += ms })
    const order: number[] = []
    await Promise.all([1, 2, 3].map((n) => q.run(async () => { order.push(n) })))
    expect(order).toEqual([1, 2, 3])
    expect(slept.length).toBe(1)
  })
  it('backs off on 429', async () => {
    let calls = 0
    const q = new WriteQueue(100, () => 0, async () => {})
    await q.run(async () => { calls++; if (calls < 2) throw Object.assign(new Error('x'), { status: 429 }) })
    expect(calls).toBe(2)
  })
})
