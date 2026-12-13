import { describe, it, expect } from 'vitest'
import { inspectorCreateBody, HookInspector, E2BInspector, startSealedInspector, INSPECT_SCRIPT } from '../src/features/inspector.js'

describe('sealed inspector (rule 35)', () => {
  it('creates a sandbox with no outbound network or DNS, and inspects through that computer', async () => {
    const body = inspectorCreateBody()
    expect(body.templateID).toBe('rocket-inspector')
    expect(body.network.allowPublicTraffic).toBe(false)
    expect(body.network.allowOut).toEqual([])
    expect(body.network.dnsServers).toEqual([])
    let created = 0
    const hook = new HookInspector({
      create: async (b: any) => { created++; expect(b.network.denyOut).toContain('0.0.0.0/0'); return { sandboxID: 'sbx' } },
      upload: async () => {},
      run: async () => ({ stdout: '', stderr: '' }),
    }, async (title, bytes) => ({ text: `from-inspector ${title} ${bytes.length}` }))
    const r = await hook.inspect('logo.png', Buffer.from('abc'))
    expect(created).toBe(1)
    expect(r.text).toBe('from-inspector logo.png 3')
    await hook.inspect('a.pdf', Buffer.from('x'))
    expect(created).toBe(1)
  })

  it('starts the sealed template, streams the file in, and reads the result there', async () => {
    let created: any
    const files = new Map<string, Uint8Array | string>()
    const box = await startSealedInspector(
      async (_m, p, body) => {
        expect(p).toBe('/sandboxes')
        created = body
        return { sandboxID: 'insp1' }
      },
      async (id, opts) => {
        expect(id).toBe('insp1')
        expect(opts.apiKey).toBe('injected-by-e2b-egress-proxy')
        return {
          files: {
            write: async (path, data) => { files.set(path, typeof data === 'string' ? data : data) },
            read: async (path) => {
              if (path.endsWith('result.json')) {
                return JSON.stringify({ text: 'logo.png from inspector', images: [{ file: 'picture.png', mime: 'image/png' }] })
              }
              if (path.endsWith('picture.png')) return new Uint8Array([1, 2, 3])
              return files.get(path)
            },
          },
          commands: {
            run: async (command) => {
              expect(command).toContain('python3 /tmp/rocket-inspect.py')
              expect(INSPECT_SCRIPT).toContain('pdftoppm')
              return { stdout: 'ok', stderr: '', exitCode: 0 }
            },
          },
        }
      },
    )
    expect(created.network.allowPublicTraffic).toBe(false)
    expect(created.network.dnsServers).toEqual([])
    const inspector = new E2BInspector(async () => box)
    const r = await inspector.inspect('logo.png', Buffer.from('abc'))
    expect(r.text).toBe('logo.png from inspector')
    expect(r.images?.[0].mime).toBe('image/png')
    expect(r.images?.[0].b64).toBe(Buffer.from([1, 2, 3]).toString('base64'))
    expect([...files.keys()].some(k => k.endsWith('logo.png'))).toBe(true)
  })
})
