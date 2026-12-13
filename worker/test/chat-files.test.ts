import { describe, it, expect } from 'vitest'
import fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { cleanFiles, saveChatFiles } from '../src/app.js'

describe('chat files', () => {
  it('accepts any type, makes names safe, and caps the total', () => {
    const f = cleanFiles([{ name: '../../evil/App.ipa', b64: Buffer.from('PK').toString('base64') }, { name: 'notes.txt', b64: 'aGk=' }])!
    expect(f.map((x) => x.name)).toEqual(['App.ipa', 'notes.txt'])
    expect(cleanFiles([{ name: 'a', b64: 'not base64!' }])).toBeNull()
    expect(cleanFiles(new Array(11).fill({ name: 'a', b64: 'aGk=' }))).toBeNull()
  })

  it('saves them in .rocket/files, which git never commits', async () => {
    const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'cf-'))
    execFileSync('git', ['init', '-q', dir])
    const note = await saveChatFiles(dir, [{ name: 'App.ipa', bytes: Buffer.from('PK') }, { name: 'App.ipa', bytes: Buffer.from('PK2') }])
    expect(note).toContain('.rocket/files/App.ipa')
    expect(note).toContain('.rocket/files/1-App.ipa')
    const status = execFileSync('git', ['-C', dir, 'status', '--porcelain', '--untracked-files=all']).toString()
    expect(status).not.toContain('.rocket/files')
  })
})
