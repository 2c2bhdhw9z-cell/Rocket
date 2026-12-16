/**
 * E2B templates for Rocket (build step 2), built from a pinned commit of this repo.
 *   rocket-worker:  the build computer (1 vCPU / 1 GiB), runs worker/ only.
 *   rocket-preview: preview computers (2 vCPU / 4 GiB), Node LTS + the starter app preinstalled.
 *   rocket-inspector: the sealed inspector (no keys, no internet at runtime) for Canvas files.
 * Run by .github/workflows/e2b-templates.yml (cd worker && npx tsx scripts/templates.ts) with E2B_API_KEY.
 */
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { Template, waitForPort, defaultBuildLogger } from 'e2b'

// Paths below are relative to the repository root.
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
const ctx = { fileContextPath: root, fileIgnorePatterns: ['**/node_modules', '**/dist', '.git', 'ios', 'docs'] }

const which = process.argv[2] ?? 'all'

export const worker = Template(ctx)
  .fromNodeImage('24')
  .aptInstall(['git', 'ca-certificates', 'zip', 'unzip'])
  .copy('worker', '/opt/rocket/worker')
  .copy('skills', '/opt/rocket/skills')
  .setWorkdir('/opt/rocket/worker')
  .runCmd('npm ci --ignore-scripts && npm run build && npm prune --omit=dev')
  .setEnvs({ NODE_EXTRA_CA_CERTS: '/etc/ssl/certs/ca-certificates.crt', PORT: '8080', NODE_ENV: 'production' })
  .setStartCmd('node /opt/rocket/worker/dist/main.js', waitForPort(8080))

export const preview = Template(ctx)
  .fromNodeImage('24')
  .aptInstall(['git', 'postgresql-client', 'sudo', 'build-essential', 'cmake', 'pkg-config', 'libssl-dev', 'python3', 'python3-pip', 'python3-venv'])
  .runCmd("echo 'user ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/rocket-user && chmod 0440 /etc/sudoers.d/rocket-user", { user: 'root' })
  .setEnvs({ RUSTUP_HOME: '/usr/local/rustup', CARGO_HOME: '/usr/local/cargo' })
  .runCmd('curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path -c rustfmt -c clippy && chmod -R a+rwX /usr/local/rustup /usr/local/cargo', { user: 'root' })
  .setEnvs({ PATH: '/usr/local/cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin', __VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS: '.e2b.app' })
  .copy('worker', '/opt/rocket/worker')
  .runCmd('cd /opt/rocket/worker && npm ci --ignore-scripts && npm run build && npm prune --omit=dev')
  .copy('templates/preview-starter', '/home/user/app')
  .setWorkdir('/home/user/app')
  .runCmd('npm ci --ignore-scripts && (npx -y playwright@1 install --with-deps chromium || true)')
  // The preview agent (file sync + the AI's shell commands, port 8081) runs next to Vite (5173).
  .setStartCmd('(node /opt/rocket/worker/dist/previewAgent.js &) && npm run dev', waitForPort(5173))

export const inspector = Template(ctx)
  .fromImage('ubuntu:24.04')
  .aptInstall(['unzip', 'python3', 'poppler-utils', 'ffmpeg', 'aapt'])

async function main() {
  const opts = { onBuildLogs: defaultBuildLogger() }
  if (which === 'all' || which === 'worker') await Template.build(worker, 'rocket-worker', { cpuCount: 1, memoryMB: 1024, ...opts })
  if (which === 'all' || which === 'preview') await Template.build(preview, 'rocket-preview', { cpuCount: 2, memoryMB: 4096, ...opts })
  if (which === 'all' || which === 'inspector') await Template.build(inspector, 'rocket-inspector', { cpuCount: 1, memoryMB: 1024, ...opts })
}

main().catch((e) => { console.error(e); process.exit(1) })
