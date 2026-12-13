import { describe, it, expect } from 'vitest'
import http from 'node:http'
import { createServer } from '../src/server.js'

describe('request bodies', () => {
  it('keeps a letter whole when the network splits it across two chunks', async () => {
    let got: any
    const srv = createServer('s3cret', { async route(_m, _p, body) { got = body; return { status: 200, body: { ok: true } } } })
    await new Promise<void>((r) => srv.server.listen(0, r))
    const port = (srv.server.address() as any).port
    const bytes = Buffer.from(JSON.stringify({ message: 'Make it 🙂 你好' }), 'utf8')
    const cut = bytes.indexOf(Buffer.from('🙂')) + 2
    await new Promise<void>((resolve, reject) => {
      const req = http.request({ port, method: 'POST', path: '/x', headers: { 'x-rocket-secret': 's3cret', 'content-type': 'application/json', 'content-length': bytes.length } }, (res) => { res.resume(); res.on('end', resolve) })
      req.on('error', reject)
      req.write(bytes.subarray(0, cut))
      setTimeout(() => req.end(bytes.subarray(cut)), 30)
    })
    srv.server.close()
    expect(got.message).toBe('Make it 🙂 你好')
  })
})
