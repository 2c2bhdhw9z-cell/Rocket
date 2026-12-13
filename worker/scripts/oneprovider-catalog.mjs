// Writes ios/RocketCore/Sources/RocketCore/OneProviderCatalog.swift from OneProvider's published catalog
// (https://oneprovider.dev/docs/llms.txt §3). GET /v1/models lists ids only, so prices and context come from here.
// Run from worker/: node scripts/oneprovider-catalog.mjs
import { writeFileSync } from 'node:fs'
const text = await (await fetch('https://oneprovider.dev/docs/llms.txt')).text()
const size = (s) => { const m = /^([\d.,]+)\s*([KM])?$/.exec(s.replace(/,/g, '')); if (!m) return null; return Math.round(Number(m[1]) * (m[2] === 'M' ? 1_000_000 : m[2] === 'K' ? 1_000 : 1)) }
const money = (s) => { const m = /^\$([\d.]+)$/.exec(s); return m ? Number(m[1]) : null }
const rows = []
for (const line of text.split('\n')) {
  const c = line.split('|').map((x) => x.trim())
  if (c.length < 9 || !/^`[a-z0-9.\-]+`$/.test(c[1])) continue
  const id = c[1].slice(1, -1), name = c[2].replace(/"/g, ''), ctx = size(c[4]), input = money(c[6]), output = money(c[7])
  rows.push(`        "${id}": .init(name: "${name}", kind: "${c[3]}", context: ${ctx ?? 'nil'}, input: ${input ?? 'nil'}, output: ${output ?? 'nil'}),`)
}
if (rows.length < 50) throw new Error(`only ${rows.length} rows; the catalog format changed`)
writeFileSync('../ios/RocketCore/Sources/RocketCore/OneProviderCatalog.swift', `// Generated ${new Date().toISOString().slice(0, 10)} from https://oneprovider.dev/docs/llms.txt (the model catalog).
// GET /v1/models gives ids only, so names, prices (USD per 1M tokens) and context windows come from here.
// Regenerate with worker/scripts/oneprovider-catalog.mjs.
public enum OneProviderCatalog {
    public struct Entry: Sendable {
        public let name: String
        /// frontier, flagship, balanced, speed, efficient, image, video, audio
        public let kind: String
        public let context: Int?
        public let input: Double?
        public let output: Double?
    }
    public static let models: [String: Entry] = [
${rows.join('\n')}
    ]
}
`)
console.log(rows.length)
