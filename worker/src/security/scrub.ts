/** Rule 1 and 16: remove anything that looks like a secret before saving or sending text. */
const PATTERNS: RegExp[] = [
  /sk-ant-[A-Za-z0-9_-]{16,}/g,
  /sk-[A-Za-z0-9_-]{16,}/g,
  /gh[pousr]_[A-Za-z0-9]{20,}/g,
  /github_pat_[A-Za-z0-9_]{20,}/g,
  /e2b_[A-Za-z0-9]{20,}/g,
  /AIza[0-9A-Za-z_-]{30,}/g,
  /sbp_[A-Za-z0-9]{20,}/g,
  /eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/g,
  /-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----/g,
  /(api[_-]?key|secret|password|token)(\s*[:=]\s*['"]?)[A-Za-z0-9_.-]{12,}/gi,
]

export function scrub(text: string): string {
  let out = text
  for (const re of PATTERNS) {
    out = out.replace(re, (m, k, sep) => (typeof k === 'string' && typeof sep === 'string' ? `${k}${sep}[secret removed]` : '[secret removed]'))
  }
  return out
}

export const containsSecret = (t: string) => scrub(t) !== t

/** Files never sent to the model (rule 16). */
export function isSecretFile(rel: string): boolean {
  const base = rel.split('/').pop() ?? ''
  return /^\.env(\..*)?$/.test(base) || /\.(pem|p8|p12|key|keystore|jks|mobileprovision)$/.test(base)
}
