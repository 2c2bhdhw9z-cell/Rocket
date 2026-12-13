import fs from 'node:fs/promises'
import path from 'node:path'
import type { ToolSpec } from '../ai/tools.js'

/**
 * Apps that remember things (rules 17-20, 47). The AI writes database changes only as new SQL
 * files in supabase/migrations/. The Supabase token stays on the phone, which applies them to _test.
 */
export const MIGRATION_TOOL: ToolSpec = {
  name: 'write_migration', write: true,
  description: 'Create a new SQL migration in supabase/migrations/ (the only way to change the database). Use the schema name given in the prompt; never touch other schemas.',
  input: { type: 'object', properties: { name: { type: 'string' }, sql: { type: 'string' } }, required: ['name', 'sql'], additionalProperties: false },
}

/** Destructive SQL always needs the owner's approval, even in Auto-Run (rule 19). */
export function isDestructive(sql: string): boolean {
  const s = sql.replace(/--[^\n]*/g, '').replace(/\/\*[\s\S]*?\*\//g, '')
  return /\bdrop\s+(table|schema|column|view|function|policy|type|index|role)\b/i.test(s) ||
    /\btruncate\b/i.test(s) ||
    /\balter\s+table\b[^;]*\bdrop\b/i.test(s) ||
    /\bdelete\s+from\b(?![^;]*\bwhere\b)/i.test(s) ||
    /\bupdate\b\s+\S+\s+set\b(?![^;]*\bwhere\b)/i.test(s)
}

/** Only the app's own schema: no other app_* schema, no auth/storage/public/pg_ writes. */
export function checkSchemaScope(sql: string, schema: string): string | null {
  const s = sql.toLowerCase()
  for (const m of s.matchAll(/\b(app_[a-z0-9_]+|auth|storage|public|pg_catalog|information_schema|extensions|private)\s*\./g)) {
    const name = m[1]
    if (name === schema.toLowerCase()) continue
    if (name === 'auth' && /auth\.uid\(\)|auth\.jwt\(\)|references\s+auth\.users/.test(s)) continue
    if (name === 'private' && /private\.is_member/.test(s)) continue
    return `uses the schema "${name}", but this app may only change ${schema}`
  }
  if (/\b(create|alter|drop)\s+(role|user|database|extension)\b/i.test(s)) return 'creates roles, databases or extensions, which only Rocket does'
  if (/\bsecurity\s+definer\b/i.test(s)) return 'uses SECURITY DEFINER, which could get around the member check'
  return null
}

export async function writeMigration(projectDir: string, name: string, sql: string, schema: string, now = new Date()): Promise<string> {
  const scope = checkSchemaScope(sql, schema)
  if (scope) throw new Error(`This migration ${scope}.`)
  const slug = name.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '').slice(0, 50) || 'change'
  const ts = now.toISOString().replace(/[-:T]/g, '').slice(0, 14)
  const dir = path.join(projectDir, 'supabase', 'migrations')
  await fs.mkdir(dir, { recursive: true })
  const file = path.join(dir, `${ts}_${slug}.sql`)
  try { await fs.access(file); throw new Error('a migration with that name already exists') } catch (e: any) { if (e?.code !== 'ENOENT') throw e }
  await fs.writeFile(file, sql.trim() + '\n', { flag: 'wx' })
  return `wrote supabase/migrations/${path.basename(file)}${isDestructive(sql) ? ' (destructive: the owner approves before it is applied)' : ''}`
}

/** Plain-English data layout for the Plan tab, read from the CREATE TABLE statements. */
export function dataLayout(sqlFiles: string[]): { table: string; columns: string[] }[] {
  const tables = new Map<string, string[]>()
  for (const sql of sqlFiles) {
    for (const m of sql.matchAll(/create\s+table\s+(?:if\s+not\s+exists\s+)?(?:[a-z0-9_]+\.)?"?([a-z0-9_]+)"?\s*\(([\s\S]*?)\);/gi)) {
      const cols = m[2].split(/,(?![^(]*\))/).map((c) => c.trim().split(/\s+/)[0]?.replace(/"/g, '')).filter((c) => c && !/^(primary|foreign|unique|constraint|check)$/i.test(c))
      tables.set(m[1], cols)
    }
    for (const m of sql.matchAll(/alter\s+table\s+(?:[a-z0-9_]+\.)?"?([a-z0-9_]+)"?\s+add\s+column\s+(?:if\s+not\s+exists\s+)?"?([a-z0-9_]+)/gi)) {
      tables.set(m[1], [...(tables.get(m[1]) ?? []), m[2]])
    }
    for (const m of sql.matchAll(/drop\s+table\s+(?:if\s+exists\s+)?(?:[a-z0-9_]+\.)?"?([a-z0-9_]+)"?/gi)) tables.delete(m[1])
  }
  return [...tables].map(([table, columns]) => ({ table, columns }))
}

export function migrationPrompt(schema: string | null): string | null {
  if (!schema) return null
  return `This app keeps data in Supabase, schema ${schema} (test copy). Change the database only with write_migration. Every table gets row level security with private.is_member(); the app gets only the project URL, publishable key and schema name.`
}
