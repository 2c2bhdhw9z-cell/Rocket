import path from 'node:path'
import fs from 'node:fs'

/** Rule 51: paths the AI's file tools may never write. */
export const PROTECTED = [
  /^\.git(\/|$)/,
  /^\.github(\/|$)/,
  /^\.rocket\/rules\.md$/,
  /^\.rocket\/hooks\.json$/,
  /^\.rocket\/skills(\/|$)/,
  /^supabase\/migrations(\/|$)/,
  /^\.rocket\/specs\/[^/]+\/status\.json$/,
  /^\.rocket\/roadmap\.json$/,
]

export class PathError extends Error {}

/** Resolve a path the agent gave us inside the project root. Rejects .., absolute paths and symlinks. */
export function safeProjectPath(root: string, rel: string, opts: { forWrite: boolean }): string {
  if (typeof rel !== 'string' || rel.length === 0 || rel.length > 400) throw new PathError('path missing or too long')
  if (rel.includes('\0')) throw new PathError('bad path')
  if (path.isAbsolute(rel) || rel.startsWith('~')) throw new PathError('absolute paths are not allowed')
  const norm = path.posix.normalize(rel.replace(/\\/g, '/'))
  if (norm === '..' || norm.startsWith('../') || norm.split('/').includes('..')) throw new PathError('paths may not leave the project')
  const clean = norm.replace(/^\.\//, '')
  if (opts.forWrite && PROTECTED.some((re) => re.test(clean))) {
    throw new PathError(`${clean} is protected and can't be changed by the AI`)
  }
  const full = path.join(root, clean)
  // Walk each existing parent and refuse symlinks anywhere on the way.
  let cur = root
  for (const part of clean.split('/')) {
    cur = path.join(cur, part)
    try {
      if (fs.lstatSync(cur).isSymbolicLink()) throw new PathError('paths through symlinks are not allowed')
    } catch (e) {
      if (e instanceof PathError) throw e
      break // doesn't exist yet: fine for writes
    }
  }
  return full
}
