import net from 'node:net'

/** Rule 11 / 66 / 67: https only, never private, loopback or link-local addresses. */
export function checkPublicHttps(raw: string): string | null {
  let u: URL
  try { u = new URL(raw) } catch { return 'not a web address' }
  if (u.protocol !== 'https:') return 'only https addresses are allowed'
  if (isPrivateHost(u.hostname)) return 'private or internal addresses are not allowed'
  return null
}

export function isPrivateHost(hostRaw: string): boolean {
  const host = hostRaw.replace(/^\[|\]$/g, '').toLowerCase()
  if (host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.local') || host.endsWith('.internal')) return true
  if (net.isIPv4(host)) {
    const [a, b] = host.split('.').map(Number)
    return a === 10 || a === 127 || a === 0 || (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31) ||
      (a === 192 && b === 168) || (a === 100 && b >= 64 && b <= 127)
  }
  if (net.isIPv6(host)) {
    if (host === '::1' || host === '::') return true
    if (/^fe[89ab]/.test(host) || /^f[cd]/.test(host)) return true
    if (host.startsWith('::ffff:')) return isPrivateHost(host.slice(7))
  }
  return false
}
