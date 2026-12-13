---
name: github-pages
description: Getting an app ready to publish on GitHub Pages with hash routing and relative paths. Use before publishing or when links break after publishing.
license: MIT
---
# Publishing to GitHub Pages

- Keep `base: './'` in `vite.config.ts` and use hash routes (`#/settings`), never history routes.
- Reference assets with relative paths or imports, never `/absolute` paths.
- `npm run build` must pass and `dist/` must open from a sub-folder.
- Publishing replaces the whole site each time; Rocket shows the owner what goes public first.
