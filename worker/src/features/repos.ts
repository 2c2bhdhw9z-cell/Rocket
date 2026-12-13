/** Finding the owner's repository from what they called it ("Vellum", "my vellum app", "vellum-ios"). */

const norm = (s: string) => s.toLowerCase().replace(/[^a-z0-9]/g, '')

function distance(a: string, b: string): number {
  const d = Array.from({ length: a.length + 1 }, (_, i) => [i, ...Array(b.length).fill(0)])
  for (let j = 1; j <= b.length; j++) d[0][j] = j
  for (let i = 1; i <= a.length; i++)
    for (let j = 1; j <= b.length; j++)
      d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1))
  return d[a.length][b.length]
}

/**
 * Repositories ("owner/name") that match what the owner said, best first.
 * An exact name (any case, any owner) wins alone; otherwise names that contain it, it contains, or are a typo away.
 */
export function matchRepos(query: string, fullNames: string[]): string[] {
  const raw = query.trim().replace(/^https:\/\/github\.com\//i, '').replace(/\.git$/i, '')
  const wantOwner = raw.includes('/') ? raw.split('/')[0].toLowerCase() : undefined
  const q = norm(raw.includes('/') ? raw.split('/')[1] : raw)
  if (!q) return []
  const names = [...new Set(fullNames.filter((f) => /^[^/]+\/[^/]+$/.test(f)))]
    .filter((f) => !wantOwner || f.split('/')[0].toLowerCase() === wantOwner)
  const exact = names.filter((f) => norm(f.split('/')[1]) === q)
  if (exact.length) return exact
  const scored: [string, number][] = []
  for (const f of names) {
    const n = norm(f.split('/')[1])
    if (n.includes(q)) scored.push([f, 1 + (n.length - q.length) / 100])
    else if (q.includes(n) && n.length >= 3) scored.push([f, 2])
    else {
      // A typo away from the whole name, or from its start ("velum" ~ "vellum-app").
      const tol = Math.max(1, Math.floor(q.length / 4))
      const dd = Math.min(distance(n, q), distance(n.slice(0, q.length), q), distance(n.slice(0, q.length + 1), q))
      if (dd <= tol) scored.push([f, 3 + dd])
    }
  }
  return scored.sort((a, b) => a[1] - b[1] || a[0].localeCompare(b[0])).map(([f]) => f)
}

/** The phone's answer to github_repos: a JSON list of "owner/name" (it holds the GitHub sign-in, the build computer doesn't). */
export function parseRepoList(result: unknown): string[] {
  try {
    const v = JSON.parse(String(result ?? '[]'))
    return Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string' && /^[A-Za-z0-9-]{1,39}\/[A-Za-z0-9._-]{1,100}$/.test(x)) : []
  } catch { return [] }
}
