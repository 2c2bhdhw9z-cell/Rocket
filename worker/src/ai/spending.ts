/** Rule 55: per-million prices, reservations before calls, and a run's own spending limit. */
export interface Price { input: number; output: number; cacheWrite?: number; cacheRead?: number }
export interface Usage { input: number; output: number; cacheWrite: number; cacheRead: number }

export function cost(u: Usage, p: Price): number {
  const m = 1_000_000
  return (u.input * p.input + u.output * p.output + u.cacheWrite * (p.cacheWrite ?? p.input) + u.cacheRead * (p.cacheRead ?? p.input)) / m
}

export function reservation(promptTokens: number, maxTokens: number, p: Price): number {
  const rate = Math.max(p.cacheWrite ?? p.input, p.input)
  return (promptTokens * rate + maxTokens * p.output) / 1_000_000
}

export const isApproximate = (p: Price) => p.cacheWrite === undefined || p.cacheRead === undefined

export type CapState = { kind: 'not_set' } | { kind: 'ok'; fraction: number } | { kind: 'warning'; fraction: number } | { kind: 'stopped' }

export function capState(spent: number, cap: number | null | undefined): CapState {
  if (!cap || cap <= 0) return { kind: 'not_set' }
  const f = spent / cap
  if (f >= 1) return { kind: 'stopped' }
  if (f >= 0.8) return { kind: 'warning', fraction: f }
  return { kind: 'ok', fraction: f }
}

export class Budget {
  reserved = 0
  constructor(public spent: number, public cap: number | null, public jobLimit = Infinity, public jobSpent = 0) {}

  /** Returns false when the next call doesn't fit a cap (an old app's monthly cap, or a run's own limit): the job then pauses. */
  reserve(amount: number): boolean {
    if (this.cap && this.spent + this.reserved + amount > this.cap) return false
    if (this.jobSpent + amount > this.jobLimit) return false
    this.reserved += amount
    return true
  }

  settle(reserved: number, actual: number) {
    this.reserved = Math.max(0, this.reserved - reserved)
    this.spent += actual
    this.jobSpent += actual
  }
}

export function monthKey(d: Date, timeZone: string): string {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit' }).formatToParts(d)
  const y = parts.find((p) => p.type === 'year')?.value
  const m = parts.find((p) => p.type === 'month')?.value
  return `${y}-${m}`
}
