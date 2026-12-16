// Writes ios/RocketCore/Sources/RocketCore/ThinkingTable.swift from @ai-sdk/openai's per-model reasoning table.
// Run from worker/: node scripts/thinking-table.mjs [path to @ai-sdk/openai's folder, default node_modules/@ai-sdk/openai]
import { readFileSync, writeFileSync } from 'node:fs'
const pkg = process.argv[2] ?? 'node_modules/@ai-sdk/openai'
const src = readFileSync(`${pkg}/dist/index.js`, 'utf8')
// Each model is a block `\t"<id>": {` … `\n\t}` with `endpoints: [...]` and, for reasoning models, `reasoningEfforts: [...]`.
const list = (block, key) => {
  const m = block.match(new RegExp(`\\b${key}: \\[([^\\]]*)\\]`))
  return m ? [...m[1].matchAll(/"([^"]+)"/g)].map((x) => x[1]) : undefined
}
const lines = []
const seen = new Set()
for (const m of src.matchAll(/^\t"([a-z0-9][a-z0-9.\-]*)": \{$/gm)) {
  const id = m[1]
  const end = src.indexOf('\n\t}', m.index)
  const block = src.slice(m.index, end)
  const efforts = list(block, 'reasoningEfforts'), endpoints = list(block, 'endpoints')
  if (!efforts || !(endpoints ?? []).includes('chat') || seen.has(id)) continue
  const e = efforts.filter((x) => ['low', 'medium', 'high', 'xhigh', 'max'].includes(x))
  if (e.length >= 2) { seen.add(id); lines.push(`        "${id}": [${e.map((x) => `"${x}"`).join(', ')}],`) }
}
if (lines.length < 10) throw new Error(`only ${lines.length} models found: the SDK's layout changed`)
const v = JSON.parse(readFileSync(`${pkg}/package.json`, 'utf8')).version
writeFileSync('../ios/RocketCore/Sources/RocketCore/ThinkingTable.swift', `// Generated from @ai-sdk/openai ${v} (its per-model reasoning table).
// Regenerate with worker/scripts/thinking-table.mjs when the SDK is updated.
extension Thinking {
    /// OpenAI models that take a reasoning effort, and the levels each accepts.
    static let openAIEfforts: [String: [String]] = [
${lines.join('\n')}
    ]
}
`)
console.log(lines.length)
