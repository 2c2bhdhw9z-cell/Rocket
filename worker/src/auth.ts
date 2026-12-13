import { timingSafeEqual, createHash } from 'node:crypto'

/** The phone sends the connection secret in a header; compared in constant time (rule 2). */
export function secretMatches(given: string | undefined | string[], expected: string | undefined): boolean {
  if (!expected || typeof given !== 'string') return false
  const a = createHash('sha256').update(given).digest()
  const b = createHash('sha256').update(expected).digest()
  return timingSafeEqual(a, b)
}

/** Approvals carry request id, expiry and a hash of the exact action (rule 54). */
export interface ApprovalRequest { requestId: string; expiresAt: number; actionHash: string; deletesData: boolean }

export function actionHash(action: unknown): string {
  return createHash('sha256').update(JSON.stringify(action)).digest('hex')
}

export function checkApproval(req: ApprovalRequest | undefined, reply: { requestId: string; actionHash: string; fromLockScreen: boolean }, now: number):
  { ok: true } | { ok: false; reason: string } {
  if (!req || req.requestId !== reply.requestId) return { ok: false, reason: 'unknown request' }
  if (now > req.expiresAt) return { ok: false, reason: 'expired' }
  if (req.actionHash !== reply.actionHash) return { ok: false, reason: 'the action changed since you were asked' }
  if (req.deletesData && reply.fromLockScreen) return { ok: false, reason: 'deleting data can only be approved inside the app' }
  return { ok: true }
}
