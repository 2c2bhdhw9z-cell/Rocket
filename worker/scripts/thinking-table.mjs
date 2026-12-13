// Writes ios/RocketCore/Sources/RocketCore/ThinkingTable.swift from @ai-sdk/openai's per-model reasoning table.
// Run from worker/: node scripts/thinking-table.mjs
import { readFileSync, writeFileSync } from 'node:fs'
const src = readFileSync('node_modules/@ai-sdk/openai/dist/index.js', 'utf8')
const marker = 'const openaiLanguageModelRows = Object.entries('
const a = src.indexOf(marker) + marker.length
let depth = 0, i = a
for (; i < src.length; i++) { if (src[i] === '{') depth++; else if (src[i] === '}' && --depth === 0) break }
const body = src.slice(a, i + 1)
const names = [...new Set([...body.matchAll(/\b(at[A-Za-z]+|except[A-Za-z]+|logprobs[A-Za-z]+)\b/g)].map((m) => m[1]))]
const rows = new Function(...names, 'return ' + body)(...names.map(() => ({})))
const lines = []
for (const [id, r] of Object.entries(rows)) {
  if (!r.reasoningEfforts || !(r.endpoints ?? []).includes('chat')) continue
  const e = r.reasoningEfforts.filter((x) => ['low', 'medium', 'high', 'xhigh'].includes(x))
  if (e.length >= 2) lines.push(`        "${id}": [${e.map((x) => `"${x}"`).join(', ')}],`)
}
const v = JSON.parse(readFileSync('node_modules/@ai-sdk/openai/package.json', 'utf8')).version
writeFileSync('../ios/RocketCore/Sources/RocketCore/ThinkingTable.swift', `// Generated from @ai-sdk/openai ${v} (its per-model reasoning table, Chat Completions only).
// Regenerate with worker/scripts/thinking-table.mjs when the SDK is updated.
extension Thinking {
    /// OpenAI models that take \`reasoning_effort\` on /v1/chat/completions, and the levels each accepts.
    static let openAIEfforts: [String: [String]] = [
${lines.join('\n')}
    ]
}
`)
console.log(lines.length)
