import type { DataRepo } from '../store/dataRepo.js'

export type ProblemEntry = { at: string; job?: string; kind?: string; message: string; slug?: string }

/** The error list in rocket-data (errors/*.jsonl), newest first, optionally for one project. */
export async function readProblems(data: DataRepo, slug?: string, limit = 100): Promise<ProblemEntry[]> {
  const rows = await data.readLines('errors')
  const out: ProblemEntry[] = []
  for (const r of rows) {
    if (!r || typeof r !== 'object') continue
    const message = String((r as any).message ?? '')
    if (!message) continue
    const s = typeof (r as any).slug === 'string' ? (r as any).slug : undefined
    if (slug && s && s !== slug) continue
    if (slug && !s) continue
    out.push({ at: String((r as any).at ?? ''), job: (r as any).job, kind: (r as any).kind, message, slug: s })
  }
  return out.slice(-limit).reverse()
}
