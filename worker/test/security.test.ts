import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { safeProjectPath, PathError } from '../src/security/paths.js'
import { scrub, containsSecret, isSecretFile } from '../src/security/scrub.js'
import { checkPublicHttps } from '../src/security/urls.js'
import { secretMatches, checkApproval, actionHash } from '../src/auth.js'
import { CANARY_SECRET, CANARY_ENV, canaryIsReadable, keysSecretLeaked, egressBlocked, pushProtectionOk, EGRESS_TARGETS } from '../src/security/probes.js'

describe('protected paths (rule 51)', () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'tk-'))
  it('allows normal files', () => {
    expect(safeProjectPath(root, 'src/App.tsx', { forWrite: true })).toBe(path.join(root, 'src/App.tsx'))
  })
  it.each(['../x', '/etc/passwd', 'a/../../b', '.git/config', '.github/workflows/x.yml', '.rocket/rules.md', '.rocket/hooks.json', 'supabase/migrations/1.sql'])(
    'refuses %s for writes', (p) => { expect(() => safeProjectPath(root, p, { forWrite: true })).toThrow(PathError) })
  it('lets the AI read rules.md but not write it', () => {
    expect(() => safeProjectPath(root, '.rocket/rules.md', { forWrite: false })).not.toThrow()
  })
  it('refuses paths through symlinks', () => {
    fs.symlinkSync('/etc', path.join(root, 'link'))
    expect(() => safeProjectPath(root, 'link/passwd', { forWrite: false })).toThrow(/symlink/)
  })
})

describe('secret scrubbing (rule 1, 16)', () => {
  it('removes keys', () => {
    const s = scrub('key sk-abcdefghijklmnopqrstuvwx and ghp_abcdefghijklmnopqrstuvwxyz12 and e2b_abcdefghijklmnopqrstuvwxyz')
    expect(s).not.toMatch(/sk-abc|ghp_|e2b_/)
    expect(containsSecret('please make the buttons bigger')).toBe(false)
    expect(scrub('password: hunter2hunter2hunter2')).toBe('password: [secret removed]')
  })
  it('never sends .env files', () => {
    expect(isSecretFile('.env')).toBe(true)
    expect(isSecretFile('app/.env.local')).toBe(true)
    expect(isSecretFile('src/env.ts')).toBe(false)
  })
})

describe('urls (rule 11)', () => {
  it('https and public only', () => {
    expect(checkPublicHttps('https://api.oneprovider.dev/v1')).toBeNull()
    expect(checkPublicHttps('http://api.oneprovider.dev')).not.toBeNull()
    expect(checkPublicHttps('https://10.0.0.1')).not.toBeNull()
    expect(checkPublicHttps('https://[::1]/')).not.toBeNull()
    expect(checkPublicHttps('https://169.254.169.254/')).not.toBeNull()
  })
})

describe('auth and approvals (rule 2, 54)', () => {
  it('constant-time secret check', () => {
    expect(secretMatches('abc', 'abc')).toBe(true)
    expect(secretMatches('abd', 'abc')).toBe(false)
    expect(secretMatches(undefined, 'abc')).toBe(false)
    expect(secretMatches('abc', undefined)).toBe(false)
  })
  it('rejects stale, changed and lock-screen deletes', () => {
    const action = { tool: 'delete_file', path: 'a' }
    const req = { requestId: 'r1', expiresAt: 1000, actionHash: actionHash(action), deletesData: true }
    expect(checkApproval(req, { requestId: 'r1', actionHash: actionHash(action), fromLockScreen: false }, 500)).toEqual({ ok: true })
    expect(checkApproval(req, { requestId: 'r1', actionHash: actionHash(action), fromLockScreen: true }, 500).ok).toBe(false)
    expect(checkApproval(req, { requestId: 'r1', actionHash: actionHash(action), fromLockScreen: false }, 2000).ok).toBe(false)
    expect(checkApproval(req, { requestId: 'r1', actionHash: actionHash({ other: 1 }), fromLockScreen: false }, 500).ok).toBe(false)
  })
})


describe('canary secret (rule 57)', () => {
  it('is not readable from a sandbox environment', () => {
    expect(CANARY_SECRET.startsWith('rocket-canary-')).toBe(true)
    expect(canaryIsReadable({ })).toBe(false)
    expect(canaryIsReadable({ [CANARY_ENV]: CANARY_SECRET })).toBe(true)
    expect(canaryIsReadable(process.env)).toBe(false)
  })
})

describe('sandboxes key cannot read keys-project secrets (rule 1)', () => {
  it('treats a keys-project secret in the environment as a leak', () => {
    expect(keysSecretLeaked({ PATH: '/usr/bin', HOME: '/home/user' })).toBe(false)
    expect(keysSecretLeaked({ OPENAI_API_KEY: 'sk-abcdefgh' })).toBe(true)
    expect(keysSecretLeaked({ E2B_KEYS_API_KEY: 'e2b_abcdefgh' })).toBe(true)
  })
})

describe('egress probes (rule 57)', () => {
  it('marks a refused destination as blocked, and a 200 as open', async () => {
    const refused = await egressBlocked(EGRESS_TARGETS.privateIp, async () => { throw new Error('blocked') })
    expect(refused.blocked).toBe(true)
    const open = await egressBlocked('https://example.com', async () => ({ ok: true, status: 200 }))
    expect(open.blocked).toBe(false)
  })
})

describe('push protection on public repos (rule 57)', () => {
  it('requires secret scanning and push protection when the repository is public', () => {
    expect(pushProtectionOk({ public: false, secretScanning: false, pushProtection: false })).toBeNull()
    expect(pushProtectionOk({ public: true, secretScanning: true, pushProtection: true })).toBeNull()
    expect(pushProtectionOk({ public: true, secretScanning: false, pushProtection: true })).toMatch(/secret scanning/)
    expect(pushProtectionOk({ public: true, secretScanning: true, pushProtection: false })).toMatch(/push protection/)
  })
})
