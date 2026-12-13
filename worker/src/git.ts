import { execFile } from 'node:child_process'
import { promisify } from 'node:util'

const run = promisify(execFile)

/** Rule 51: git always runs with hooks, fsmonitor, file protocol and submodules switched off. */
export const SAFE_FLAGS = ['-c', 'core.hooksPath=/dev/null', '-c', 'core.fsmonitor=false', '-c', 'protocol.file.allow=never']

export async function git(cwd: string, args: string[], opts: { allowFileProtocol?: boolean } = {}): Promise<string> {
  // Tests use local bare repos, which need the file protocol; production never does.
  const finalFlags = opts.allowFileProtocol
    ? ['-c', 'core.hooksPath=/dev/null', '-c', 'core.fsmonitor=false', '-c', 'protocol.file.allow=always']
    : SAFE_FLAGS
  const noSub = ['clone', 'fetch', 'pull'].includes(args[0]) ? ['--no-recurse-submodules'] : []
  // A stuck connection (under 1 KB/s for a minute) fails instead of holding the job forever; nothing runs past 20 minutes.
  const stall = ['-c', 'http.lowSpeedLimit=1000', '-c', 'http.lowSpeedTime=60']
  const { stdout } = await run('git', [...finalFlags, ...stall, ...args.slice(0, 1), ...noSub, ...args.slice(1)], {
    timeout: 20 * 60_000,
    cwd,
    env: { ...process.env, GIT_TERMINAL_PROMPT: '0', GIT_AUTHOR_NAME: 'rocket', GIT_AUTHOR_EMAIL: 'rocket@users.noreply.github.com', GIT_COMMITTER_NAME: 'rocket', GIT_COMMITTER_EMAIL: 'rocket@users.noreply.github.com' },
    maxBuffer: 32 * 1024 * 1024,
  })
  return stdout.trim()
}

/**
 * The remote URL never carries a token (rule 42). On E2B the egress proxy adds the
 * pre-encoded "Authorization: Basic x-access-token:<token>" header for github.com.
 */
export function githubRemote(owner: string, repo: string): string {
  return `https://github.com/${owner}/${repo}.git`
}

/** A git problem the phone can explain in plain words; the real stderr rides along as detail. */
export class GitReachError extends Error {
  constructor(public friendly: string, public httpStatus: number, public stderr: string) { super(stderr || friendly) }
}

export function explainGitFailure(stderr: string, what: string): GitReachError {
  const s = stderr.toLowerCase()
  if (/could not resolve host|temporary failure in name resolution|couldn't connect|connection timed out|failed to connect|network is unreachable/.test(s))
    return new GitReachError('Rocket couldn\'t reach GitHub. Try again in a moment.', 502, stderr)
  if (/certificate|ssl/.test(s)) return new GitReachError('Rocket couldn\'t make a secure connection to GitHub. Try again.', 502, stderr)
  if (/not found|does not appear to be a git repository|authentication failed|could not read username|403|401|permission/.test(s))
    return new GitReachError(`GitHub didn't let Rocket open ${what}: Rocket's GitHub App can't reach it.`, 404, stderr)
  return new GitReachError(`Rocket couldn't get ${what} from GitHub.`, 502, stderr)
}

const transient = (s: string) => /could not resolve host|temporary failure|timed out|couldn't connect|failed to connect|connection reset|early eof|rpc failed|502|503|504/i.test(s)

/** `git clone` with up to three tries for network blips; failures become GitReachError. */
export async function cloneWithRetry(cwd: string, args: string[], what: string, opts: { allowFileProtocol?: boolean; waitMs?: number[] } = {}) {
  const waits = opts.waitMs ?? [1000, 3000]
  for (let i = 0; ; i++) {
    try { return await git(cwd, ['clone', ...args], opts) }
    catch (e) {
      const stderr = String((e as any)?.stderr ?? (e as Error).message ?? e)
      if (i < waits.length && transient(stderr)) { await new Promise((r) => setTimeout(r, waits[i])); continue }
      throw explainGitFailure(stderr, what)
    }
  }
}
