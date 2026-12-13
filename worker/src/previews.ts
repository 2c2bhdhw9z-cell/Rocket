/**
 * Rule 3: preview computers. One per active project, public URL but locked down,
 * created without autoResume, paused when idle, Vite version checked.
 */
export const VITE_MIN: Array<[number, number, number]> = [[8, 3, 7], [8, 2, 5], [8, 1, 7], [7, 3, 8], [6, 4, 6]]

/** Refuse Vite versions affected by GHSA-p4f5-76q4-ffq7 (critical remote code execution, 10 Nov 2026). */
export function viteIsSafe(version: string): boolean {
  const m = version.replace(/^[^\d]*/, '').match(/^(\d+)\.(\d+)\.(\d+)/)
  if (!m) return false
  const [maj, min, pat] = m.slice(1).map(Number)
  if (maj > 8) return true
  if (maj < 6) return false
  // Same major and minor as a fixed line: needs at least that patch.
  for (const [a, b, c] of VITE_MIN) if (a === maj && b === min) return pat >= c
  // A newer minor than the newest fixed one in this major is fine; older lines are not.
  const fixedInMajor = VITE_MIN.filter(([a]) => a === maj)
  const newest = fixedInMajor.reduce((x, y) => (y[1] > x[1] ? y : x), fixedInMajor[0])
  return newest ? min > newest[1] : false
}

export const PREVIEW_VITE_CONFIG = `import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

// Rocket preview settings (rule 3): only answer for E2B addresses, strict file serving.
export default defineConfig({
  plugins: [react(), tailwindcss()],
  base: './',
  server: { host: true, port: 5173, allowedHosts: ['.e2b.app'], fs: { strict: true }, hmr: { clientPort: 443 } },
})
`

export interface PreviewState { projectSlug: string; sandboxId: string; lastActivity: number; activeJob: boolean; appForeground: boolean }

/** Idle = no file push, no job and app not in the foreground for 10 minutes. */
export function shouldPause(p: PreviewState, now: number): boolean {
  return !p.activeJob && !p.appForeground && now - p.lastActivity >= 10 * 60_000
}

/** Pause and resume at about 50 minutes, between checklist items, to reset the 1-hour limit. */
export function shouldCycle(runningSince: number, now: number): boolean {
  return now - runningSince >= 50 * 60_000
}

/** Preview egress: the npm registry only during installs (rule 3). */
export function previewAllowOut(installing: boolean): string[] {
  return installing ? ['registry.npmjs.org'] : []
}
