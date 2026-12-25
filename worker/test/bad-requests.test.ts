import { describe, it, expect, beforeEach, afterEach } from 'vitest'
import fs from 'node:fs'
import net from 'node:net'
import os from 'node:os'
import path from 'node:path'
import { SpritePreviewHost } from '../src/spritePreview.js'
import { createServer } from '../src/server.js'

const SECRET = 's'.repeat(40)
const UPGRADE = 'Connection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n'

/** An error nobody catches in a request stops the whole computer, and every running job with it. */
describe('a malformed request only fails itself', () => {
  let srv: ReturnType<typeof createServer>
  let port: number
  let cookie: string
  let uncaught: unknown[]
  let runnerListeners: { event: 'uncaughtException' | 'unhandledRejection'; fns: any[] }[]
  const note = (e: unknown) => { uncaught.push(e) }

  beforeEach(async () => {
    // What would have stopped the real process is collected here instead of by the test runner.
    uncaught = []
    runnerListeners = (['uncaughtException', 'unhandledRejection'] as const).map((event) => ({ event, fns: process.listeners(event as any) }))
    for (const { event } of runnerListeners) { process.removeAllListeners(event); process.on(event, note) }
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'bad-'))
    fs.mkdirSync(path.join(root, 'demo'))
    fs.writeFileSync(path.join(root, 'demo', 'index.html'), 'hello')
    const host = new SpritePreviewHost({ projectDir: (s) => path.join(root, s), logDir: path.join(root, 'logs') })
    srv = createServer(SECRET, { route: async () => ({ status: 200, body: {} }), file: async (p) => p === '/folder' ? { path: root, name: 'x' } : undefined }, { preview: host })
    await new Promise<void>((r) => srv.server.listen(0, '127.0.0.1', r))
    port = (srv.server.address() as net.AddressInfo).port
    cookie = `rocket_preview=demo.${(await host.ensure('demo')).url.split('/')[3]}`
  })
  afterEach(() => {
    for (const { event, fns } of runnerListeners) { process.removeAllListeners(event); for (const f of fns) process.on(event, f) }
    srv.server.closeAllConnections()
    srv.server.close()
  })

  /** Sends the bytes as they are (http.get would refuse or tidy them) and gives back the answer's first line. */
  const raw = (text: string, then?: (s: net.Socket) => void) => new Promise<string>((resolve) => {
    let got = ''
    const s = net.connect(port, '127.0.0.1', () => { s.write(text); then?.(s) })
    const done = () => { clearTimeout(timer); s.destroy(); resolve(got.split('\r\n')[0]) }
    const timer = setTimeout(done, 1000)
    s.on('data', (d) => { got += d }).on('error', () => {}).on('close', done)
  })
  const get = (target: string, headers = '') => raw(`GET ${target} HTTP/1.1\r\nHost: x\r\nConnection: close\r\n${headers}\r\n`)
  const stillUp = async () => {
    expect(await get('/health')).toBe('HTTP/1.1 200 OK')
    expect(uncaught).toEqual([])
  }

  it('a broken preview cookie counts as no cookie', async () => {
    expect(await get('/', 'Cookie: rocket_preview=%\r\n')).toMatch(/ 401 /)
    await stillUp()
  })

  it('a broken preview cookie on a live connection is refused', async () => {
    expect(await raw(`GET / HTTP/1.1\r\nHost: x\r\n${UPGRADE}Cookie: rocket_preview=%\r\n\r\n`)).toMatch(/ 401 /)
    await stillUp()
  })

  it('an address that is not one is a bad request', async () => {
    expect(await get('//')).toMatch(/ 400 /)
    await stillUp()
  })

  it('a broken path inside a preview is a bad request, and the preview keeps working', async () => {
    expect(await get('/%', `Cookie: ${cookie}\r\n`)).toMatch(/ 400 /)
    expect(await get('/', `Cookie: ${cookie}\r\n`)).toBe('HTTP/1.1 200 OK')
    await stillUp()
  })

  it('a phone that leaves halfway through sending', async () => {
    await raw(`POST /x HTTP/1.1\r\nHost: x\r\nX-Rocket-Secret: ${SECRET}\r\nContent-Length: 100\r\n\r\nabc`, (s) => setTimeout(() => s.destroy(), 50))
    await stillUp()
  })

  it('a file that cannot be read', async () => {
    await get('/folder', `X-Rocket-Secret: ${SECRET}\r\n`)
    await stillUp()
  })

  it('garbage on a live connection closes only that connection', async () => {
    await raw(`GET / HTTP/1.1\r\nHost: x\r\n${UPGRADE}X-Rocket-Secret: ${SECRET}\r\n\r\n`, (s) => setTimeout(() => s.write(Buffer.from([0xff, 0xff, 1, 2, 3])), 100))
    expect(srv.clients).toBe(0)
    await stillUp()
  })
})
