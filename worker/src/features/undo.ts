import { git } from '../git.js'

/**
 * "Undo this milestone" (rule 25): revert its commits newest first on a temporary branch,
 * explain what changes, apply only after the owner approves, then run the checks.
 */
export interface UndoPreview { branch: string; files: string[]; reverted: string[]; conflict?: string }

export async function prepareUndo(dir: string, milestoneId: string, shas: string[], opts: { allowFileProtocol?: boolean } = {}): Promise<UndoPreview> {
  const g = (a: string[]) => git(dir, a, opts)
  const base = await g(['rev-parse', '--abbrev-ref', 'HEAD'])
  const branch = `rocket-undo-${milestoneId.slice(0, 8)}`
  await g(['branch', '-f', branch, 'HEAD'])
  await g(['checkout', '-q', branch])
  const known = new Set((await g(['rev-list', 'HEAD'])).split('\n'))
  const order = (await g(['rev-list', 'HEAD'])).split('\n').filter((s) => shas.some((x) => s.startsWith(x)))
  const reverted: string[] = []
  try {
    for (const sha of order) {
      if (!known.has(sha)) continue
      await g(['revert', '--no-edit', sha])
      reverted.push(sha)
    }
  } catch (e) {
    await g(['revert', '--abort']).catch(() => undefined)
    await g(['checkout', '-q', base])
    await g(['branch', '-D', branch]).catch(() => undefined)
    return { branch, files: [], reverted, conflict: 'Later changes depend on this milestone, so it can\'t be undone automatically. Ask in chat to remove it instead.' }
  }
  const files = reverted.length ? (await g(['diff', '--name-only', `${base}..${branch}`])).split('\n').filter(Boolean) : []
  await g(['checkout', '-q', base])
  return { branch, files, reverted }
}

/** After the owner approves: fast-forward the main branch to the undo branch. */
export async function applyUndo(dir: string, branch: string, opts: { allowFileProtocol?: boolean } = {}): Promise<string> {
  const g = (a: string[]) => git(dir, a, opts)
  await g(['merge', '-q', '--ff-only', branch])
  await g(['branch', '-D', branch])
  return g(['rev-parse', 'HEAD'])
}

export async function cancelUndo(dir: string, branch: string, opts: { allowFileProtocol?: boolean } = {}) {
  await git(dir, ['branch', '-D', branch], opts).catch(() => undefined)
}
