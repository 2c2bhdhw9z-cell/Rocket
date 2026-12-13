import fs from 'node:fs'
import path from 'node:path'
import { createServer, VERSION, type SecretStore } from './server.js'
import { createApp } from './app.js'
import { E2BPreviewHost } from './previewHost.js'
import { E2BInspector } from './features/inspector.js'
import { keepTrustFresh } from './trust.js'
import { oneProviderDrawer } from './features/pictures.js'

keepTrustFresh()

/**
 * Entry point inside the E2B build computer. Restarted after every resume so the egress proxy's
 * CA is trusted (NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt, rule 2).
 * No keys live here: E2B's egress proxy adds them to requests for the allowed hosts.
 */
// The template snapshot starts this process before any phone exists, so the connection secret
// arrives later: the phone claims it once (POST /claim) and it is kept in a 0600 file.
const home = process.env.ROCKET_HOME ?? '/home/user/rocket'
const secretFile = path.join(path.dirname(home), '.rocket-secret')
let secret: string | null = process.env.ROCKET_WORKER_SECRET ?? null
try { secret ??= fs.readFileSync(secretFile, 'utf8').trim() || null } catch { /* not claimed yet */ }
const secrets: SecretStore = {
  get: () => secret,
  claim: (s) => { fs.mkdirSync(path.dirname(secretFile), { recursive: true }); fs.writeFileSync(secretFile, s, { mode: 0o600 }); secret = s },
}
const port = Number(process.env.PORT ?? 8080)
let broadcast: (e: unknown) => void = () => {}
const app = createApp({
  root: home,
  previews: new E2BPreviewHost(path.join(path.dirname(home), '.rocket-previews.json')),
  inspector: new E2BInspector(),
  builtinSkillsDir: '/opt/rocket/skills',
  drawPicture: oneProviderDrawer(),
  broadcast: (e) => broadcast(e),
  fetchModels: async () => {
    const r = await fetch('https://api.oneprovider.dev/v1/models', { headers: { authorization: 'Bearer injected-by-e2b-egress-proxy' }, signal: AbortSignal.timeout(30_000) })
    if (r.status === 401) return { error: 'Your OneProvider key is missing on the build computer. Open Rocket so it can set it again.' }
    return r.json()
  },
})
const srv = createServer(secrets, {
  async route(method, path, body) {
    if (method === 'GET' && path === '/status') return { status: 200, body: { version: VERSION, sandbox: process.env.E2B_SANDBOX_ID ?? null } }
    return app.route(method, path, body)
  },
})
broadcast = srv.broadcast
srv.server.listen(port, () => console.log(`Rocket build computer ${VERSION} on ${port}`))
