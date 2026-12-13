import fs from 'node:fs'
import tls from 'node:tls'

/**
 * E2B's egress proxy signs HTTPS with a CA it installs into the system bundle when the sandbox
 * starts or resumes, and the CA can change between resumes. This process started inside the
 * template snapshot, so NODE_EXTRA_CA_CERTS alone would keep the build-time bundle forever.
 * Re-read the system bundle whenever it changes and make it Node's default trust store.
 */
const BUNDLE = '/etc/ssl/certs/ca-certificates.crt'
let lastMtime = 0

export function refreshTrust(file = BUNDLE): boolean {
  const set = (tls as any).setDefaultCACertificates as undefined | ((c: string[]) => void)
  if (!set) return false
  try {
    const st = fs.statSync(file)
    if (st.mtimeMs === lastMtime) return false
    const pem = fs.readFileSync(file, 'utf8')
    const certs = pem.match(/-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----/g) ?? []
    if (!certs.length) return false
    const bundled = ((tls as any).getCACertificates?.('bundled') as string[] | undefined) ?? []
    set([...bundled, ...certs])
    lastMtime = st.mtimeMs
    return true
  } catch { return false }
}

export function keepTrustFresh(everyMs = 15_000) {
  refreshTrust()
  const t = setInterval(() => refreshTrust(), everyMs)
  t.unref()
}
