import fs from 'node:fs'
import path from 'node:path'
import { createServer, VERSION, type SecretStore } from './server.js'
import { createApp } from './app.js'
import { E2BPreviewHost } from './previewHost.js'
import { E2BInspector } from './features/inspector.js'
import { keepTrustFresh } from './trust.js'
import { oneProviderDrawer } from './features/pictures.js'
import { readSpriteConfig, routeThroughGateway, ownerCheck, keepAwake, runningCommit, startUpdate, gatewayCatalog, gatewayRoot, shapeCatalog, machineInfo, detectCustomAI } from './sprite.js'
import { SpritePreviewHost } from './spritePreview.js'

keepTrustFresh()

/**
 * Entry point inside the E2B build computer. Restarted after every resume so the egress proxy's
 * CA is trusted (NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt, rule 2).
 * No keys live here: E2B's egress proxy adds them to requests for the allowed hosts.
 */
// The template snapshot starts this process before any phone exists, so the connection secret
// arrives later: the phone claims it once (POST /claim) and it is kept in a 0600 file.
// On Rocket's Fly.io computer (a Sprite), config.json says so: AI and git go through Fly's Connectors there.
const sprite = readSpriteConfig()
const direct = sprite ? routeThroughGateway(sprite) : fetch
const home = process.env.ROCKET_HOME ?? (sprite ? path.join(sprite.appDir, 'home') : '/home/user/rocket')
const secretFile = path.join(path.dirname(home), '.rocket-secret')
let secret: string | null = process.env.ROCKET_WORKER_SECRET ?? null
try { secret ??= fs.readFileSync(secretFile, 'utf8').trim() || null } catch { /* not claimed yet */ }
const secrets: SecretStore = {
  get: () => secret,
  claim: (s) => { fs.mkdirSync(path.dirname(secretFile), { recursive: true }); fs.writeFileSync(secretFile, s, { mode: 0o600 }); secret = s },
}
const port = Number(process.env.PORT ?? 8080)
// Previews on the Sprite run right here, reached through this computer's own address (see spritePreview.ts).
const spritePreviews = sprite ? new SpritePreviewHost({ projectDir: (slug) => path.join(home, 'projects', slug), logDir: path.join(path.dirname(home), 'previews'), publicUrl: sprite.url }) : undefined
const catalog = sprite ? gatewayCatalog(sprite, direct) : undefined
const customAI = detectCustomAI()
let broadcast: (e: unknown) => void = () => {}
const app = createApp({
  root: home,
  previews: spritePreviews ?? new E2BPreviewHost(path.join(path.dirname(home), '.rocket-previews.json')),
  inspector: sprite ? undefined : new E2BInspector(),
  builtinSkillsDir: sprite ? path.join(sprite.appDir, 'current', 'skills') : '/opt/rocket/skills',
  ...(sprite ? {
    localCommands: true,
    onBusy: keepAwake(),
    remote: (owner: string, repo: string) => `${sprite.gitGateway.replace(/\/+$/, '')}/${owner}/${repo}.git`,
    connectors: async (fresh?: boolean) => {
      const c = shapeCatalog(await catalog!(fresh), sprite)
      await customAI(c.connected)
      return c
    },
    gatewayRoot: gatewayRoot(sprite),
  } : {}),
  drawPicture: oneProviderDrawer(),
  broadcast: (e) => broadcast(e),
  fetchModels: async () => {
    const r = await fetch('https://api.oneprovider.dev/v1/models', { headers: { authorization: 'Bearer injected-by-e2b-egress-proxy' }, signal: AbortSignal.timeout(30_000) })
    if (r.status === 401) return { error: 'Your OneProvider key is missing on the build computer. Open Rocket so it can set it again.' }
    return r.json()
  },
})
const srv = createServer(secrets, {
  file: (p) => app.file(p),
  async route(method, path, body) {
    if (method === 'GET' && path === '/status') return { status: 200, body: { version: VERSION, sandbox: process.env.E2B_SANDBOX_ID ?? null, machine: sprite ? 'sprite' : 'e2b', commit: sprite ? runningCommit(sprite) : null, ...(sprite ? { info: machineInfo(home) } : {}) } }
    // The phone asks for the commit its app was built from; never while a job is working.
    if (sprite && method === 'POST' && path === '/update') {
      if ([...app.jobs.values()].some((j) => j.status === 'running' || j.status === 'queued')) return { status: 409, body: { error: 'Rocket is working on something; it updates after.' } }
      const commit = String((body as any)?.commit ?? '')
      if (commit === runningCommit(sprite)) return { status: 200, body: { updating: false, commit } }
      return startUpdate(sprite, commit) ? { status: 202, body: { updating: true, commit } } : { status: 400, body: { error: 'bad commit' } }
    }
    return app.route(method, path, body)
  },
}, sprite ? { verifyOwner: ownerCheck(sprite.owner, direct), preview: spritePreviews } : {})
broadcast = srv.broadcast
srv.server.listen(port, () => console.log(`Rocket build computer ${VERSION} on ${port}`))
