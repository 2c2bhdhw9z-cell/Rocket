import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

// Rocket preview settings (rule 3): only answer for E2B addresses, strict file serving,
// fixed port, relative base so published builds work from a sub-folder.
export default defineConfig({
  plugins: [react(), tailwindcss()],
  base: './',
  server: {
    host: true,
    port: 5173,
    strictPort: true,
    allowedHosts: ['.e2b.app'],
    fs: { strict: true },
    hmr: { clientPort: 443 },
    headers: { 'Referrer-Policy': 'no-referrer' },
  },
})
