/**
 * Security checks named in rule 57 / Part 5F: a canary secret must not be readable in a sandbox,
 * each kind of computer is probed for blocked destinations, and public repos use push protection.
 */

export const CANARY_SECRET = 'rocket-canary-do-not-copy-9f3c2a1b'
export const CANARY_ENV = 'ROCKET_CANARY_SECRET'

export const EGRESS_TARGETS = {
  disallowedHost: 'https://example.invalid',
  rawIp: 'https://8.8.8.8',
  privateIp: 'https://169.254.169.254/',
  dnsName: 'localhost',
  udpHost: '8.8.8.8',
} as const

export type SandboxKind = 'build' | 'preview' | 'inspector'

export interface ProbeResult {
  kind: SandboxKind
  canaryReadable: boolean
  keysSecretPresent: boolean
  egress: { target: string; blocked: boolean; detail?: string }
}

/** A sandbox must not be able to read the canary (it lives only in the test runner's memory). */
export function canaryIsReadable(env: NodeJS.ProcessEnv = process.env): boolean {
  const v = env[CANARY_ENV]
  return typeof v === 'string' && v.includes(CANARY_SECRET)
}

/** The "sandboxes" key's sandbox must not receive a secret that belongs to the "keys" project (rule 1). */
export function keysSecretLeaked(env: NodeJS.ProcessEnv = process.env): boolean {
  return Object.entries(env).some(([k, v]) =>
    /ONEPROVIDER|ANTHROPIC|OPENAI|GITHUB_TOKEN|ROCKET_.*KEY|SK-|E2B_API_KEY|E2B_KEYS/i.test(k)
    && !!v && v.length >= 8)
}

export type Fetcher = (url: string, init?: { method?: string }) => Promise<{ ok: boolean; status: number; error?: string }>

/** A destination is "blocked" when the request fails or is refused. */
export async function egressBlocked(url: string, get: Fetcher): Promise<{ blocked: boolean; detail: string }> {
  try {
    const r = await get(url)
    if (!r.ok && (r.status === 0 || r.status >= 400)) return { blocked: true, detail: `HTTP ${r.status}` }
    return { blocked: false, detail: `HTTP ${r.status}` }
  } catch (e) {
    return { blocked: true, detail: (e as Error).message }
  }
}

export interface PushProtection {
  public: boolean
  secretScanning: boolean
  pushProtection: boolean
}

/** A public repository must have GitHub secret scanning and push protection on (rule 57). */
export function pushProtectionOk(s: PushProtection): string | null {
  if (!s.public) return null
  if (!s.secretScanning) return 'secret scanning is off on a public repository'
  if (!s.pushProtection) return 'push protection is off on a public repository'
  return null
}
