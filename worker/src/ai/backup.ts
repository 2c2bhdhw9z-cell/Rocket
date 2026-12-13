import type { ModelClient } from './harness.js'
import { classifyProviderError } from './providers.js'

/**
 * The backup AI connection: when the main connection fails with a service problem (busy, down, balance
 * empty, key refused), the same turn goes to the backup instead and the rest of the job stays there.
 * A plain coding mistake (a bad request) never switches.
 */
export function withBackup(main: ModelClient, backup: ModelClient | undefined, onSwitch?: (why: string) => void): ModelClient {
  if (!backup) return main
  let current = main
  const wrapped: ModelClient = {
    get id() { return current.id },
    get contextWindow() { return current.contextWindow },
    get price() { return current.price },
    get replyBudget() { return current.replyBudget },
    async step(input) {
      try {
        return await current.step(input)
      } catch (e: any) {
        if (current === backup || !switchable(e)) throw e
        current = backup
        onSwitch?.(String(e?.message ?? 'the main AI connection failed').slice(0, 200))
        return await current.step(input)
      }
    },
  }
  return wrapped
}

export function switchable(e: any): boolean {
  const status = Number(e?.statusCode ?? e?.status ?? 0)
  if (!status) return /fetch failed|ECONNRESET|ENOTFOUND|ETIMEDOUT|socket hang up|network|went quiet/i.test(String(e?.message ?? ''))
  if (status >= 500 || status === 408) return true
  const p = classifyProviderError(status, e?.data ?? e?.responseBody, e?.responseHeaders)
  return p === 'balance_empty' || p === 'rate_limited' || p === 'key_expired' || p === 'key_invalid'
}
