/**
 * Rule 43: every GitHub write goes through one throttled queue, under about 400 an hour,
 * at most one push every 60 s while streaming, backing off on 403/429 with retry-after.
 */
export class WriteQueue {
  private chain: Promise<unknown> = Promise.resolve()
  private stamps: number[] = []

  constructor(
    private readonly perHour = 400,
    private readonly now: () => number = Date.now,
    private readonly sleep: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms)),
  ) {}

  run<T>(fn: () => Promise<T>): Promise<T> {
    const next = this.chain.then(async () => {
      await this.waitForSlot()
      this.stamps.push(this.now())
      for (let attempt = 0; ; attempt++) {
        try {
          return await fn()
        } catch (e: any) {
          const status = e?.status ?? e?.response?.status
          if ((status === 403 || status === 429) && attempt < 3) {
            const ra = Number(e?.response?.headers?.['retry-after'] ?? 60)
            await this.sleep(Math.min(ra, 300) * 1000)
            continue
          }
          throw e
        }
      }
    })
    this.chain = next.catch(() => undefined)
    return next as Promise<T>
  }

  private async waitForSlot() {
    const hour = 3600_000
    this.stamps = this.stamps.filter((t) => this.now() - t < hour)
    if (this.stamps.length >= this.perHour) {
      await this.sleep(hour - (this.now() - this.stamps[0]))
    }
  }

  get recentCount() { return this.stamps.length }
}
