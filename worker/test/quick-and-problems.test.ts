import { describe, it, expect } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'
import { parseTasks } from '../src/features/guided.js'
import { startApp, scripted, money } from './helpers.js'

describe('Quick Build checklist', () => {
  it('parses 1–3 items each with a test', () => {
    const tasks = parseTasks('- [ ] 1. List matches\n  - Changes: src/App.tsx\n  - Check: npm test\n- [ ] 2. Keep them\n  - Changes: src/matches.ts\n  - Check: npm test\n')
    expect(tasks).toHaveLength(2)
    expect(tasks.every((x) => x.check === 'npm test')).toBe(true)
    expect(parseTasks('- [ ] 1. Only one\n  - Check: npm run build\n')).toHaveLength(1)
  })
})

describe('Problems list', () => {
  it('GET /problems returns recorded failures, newest first, and can filter by project', async () => {
    const t = await startApp({ model: () => scripted([() => ({ text: 'hi' })]) })
    const dataDir = path.join(t.root, 'bc', 'rocket-data')
    const { execFileSync } = await import('node:child_process')
    fs.mkdirSync(path.join(dataDir, 'errors'), { recursive: true })
    fs.writeFileSync(path.join(dataDir, 'errors', '1.jsonl'), [
      JSON.stringify({ at: '2026-12-01T12:00:00Z', job: 'a', kind: 'quick', message: 'First fail', slug: 'garden' }),
      JSON.stringify({ at: '2026-12-07T12:00:00Z', job: 'b', kind: 'publish', message: 'Publish failed', slug: 'shop' }),
    ].join('\n') + '\n')
    execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', 'add', '-A'], { cwd: dataDir })
    execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'errors'], { cwd: dataDir })
    execFileSync('git', ['push', '-q', 'origin', 'HEAD'], { cwd: dataDir })
    const all = await t.call('GET', '/problems')
    expect(all.status).toBe(200)
    expect(all.body.problems[0].message).toBe('Publish failed')
    expect(all.body.problems).toHaveLength(2)
    const one = await t.call('GET', '/problems/garden')
    expect(one.body.problems.map((p: any) => p.slug)).toEqual(['garden'])
    t.close()
  })
})
