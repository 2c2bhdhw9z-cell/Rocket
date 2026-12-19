---
name: web-react-vite-tailwind
description: How Rocket builds web apps with React, Vite, TypeScript and Tailwind in the starter project. Use for any screen, component or styling work.
license: MIT
---
# Web apps with React, Vite and Tailwind

- The app lives at the project root: `index.html`, `src/main.tsx`, `src/App.tsx`, `src/index.css` (Tailwind 4 via `@import "tailwindcss"`).
- Keep `base: './'` in `vite.config.ts` and a `dev` script in `package.json`. Rocket's Preview tab starts `npm run dev` itself on a port it picks and shows it on the owner's phone, so don't change the port or host settings for it and don't leave your own dev server running.
- To check your work yourself: `npm run build`, and for how it looks, a screenshot with a headless browser (Playwright) saved under /tmp, opened with view_image. Put the final screenshot on the Canvas for the owner.
- One component per file in `src/components/`. Function components and hooks only.
- Phone first: big tap targets (at least 44 px), readable text (16 px+), no hover-only controls.
- Save small app data in `localStorage` unless the app needs logins; then use the Supabase skill.
- Check every change with `npm run build`. Add tests with Vitest when logic is non-trivial.
- Use hash routing (`#/page`) so the app works from GitHub Pages.
