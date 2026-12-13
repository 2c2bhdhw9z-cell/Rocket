import fs from 'node:fs/promises'
import path from 'node:path'
import type { DataRepo } from '../store/dataRepo.js'

/** Root 404.html for GitHub Pages (rule 48): only this file catches unknown paths, and it sends them to hash routes. */
export function root404(): string {
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title></title>
<script>
(function(){
  var parts = location.pathname.split('/').filter(Boolean);
  if (!parts.length) { location.replace('./'); return; }
  location.replace('./' + parts[0] + '/#/' + parts.slice(1).join('/'));
})();
</script>
</head><body></body></html>
`
}

/** Use relative asset URLs so the app works under a folder or a hash (rule 48). */
export const PUBLISH_BASE = './'

/** In a built bundle, history routing becomes hash routing so a refresh still works on GitHub Pages. */
export function applyHashRouting(source: string): string {
  return source
    .replace(/\bcreateBrowserRouter\b/g, 'createHashRouter')
    .replace(/\bBrowserRouter\b/g, 'HashRouter')
}

export function hashRouteFiles(files: { path: string; b64: string }[]): { path: string; b64: string }[] {
  return files.map((f) => {
    if (!/\.(js|mjs|cjs|jsx|tsx|ts|html)$/i.test(f.path)) return f
    const text = Buffer.from(f.b64, 'base64').toString('utf8')
    const next = applyHashRouting(text)
    return next === text ? f : { path: f.path, b64: Buffer.from(next, 'utf8').toString('base64') }
  })
}

export interface PublishedApp { slug: string; url?: string | null }

/** Every project that currently has a public address. */
export async function listedPublished(data: DataRepo | undefined, projects: string[]): Promise<string[]> {
  if (!data) return projects
  const out: string[] = []
  for (const slug of projects) {
    const pub = await data.readJson<PublishedApp>(`projects/${slug}/published.json`, { slug })
    if (pub.url) out.push(slug)
  }
  return out
}

/** Empty a GitHub Pages clone, keeping git metadata and a README if one was already there. */
export async function clearSite(dir: string): Promise<void> {
  for (const name of await fs.readdir(dir)) {
    if (name === '.git' || name === 'README.md' || name === 'CNAME') continue
    await fs.rm(path.join(dir, name), { recursive: true, force: true })
  }
}

export async function writeAppFolder(dir: string, slug: string, files: { path: string; b64: string }[]): Promise<void> {
  const target = path.join(dir, slug)
  await fs.mkdir(target, { recursive: true })
  for (const f of hashRouteFiles(files)) {
    const full = path.resolve(target, String(f.path))
    if (!full.startsWith(target + path.sep)) continue
    await fs.mkdir(path.dirname(full), { recursive: true })
    await fs.writeFile(full, Buffer.from(String(f.b64), 'base64'))
  }
}

export async function writeSiteShell(dir: string): Promise<void> {
  await fs.writeFile(path.join(dir, '.nojekyll'), '')
  await fs.writeFile(path.join(dir, '404.html'), root404())
}
