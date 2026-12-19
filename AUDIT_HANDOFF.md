# HANDOFF — read this first in a new chat

**Status: audit COMPLETE (report-only, nothing fixed). rocket-data review still pending.**

## What exists
- **Full report:** `docs/AUDIT_FULL_2026-12-19.md` — 5 High, 16 Medium, 10 Low, 7 CI/workflow findings, provenance + top-5 fix order.
- **Branch:** `arena/43ff5d01-rocket` (from `23d74d8` of `main`), clean — the only change is this handoff + the report file (uncommitted).
- **Baseline health (verified 2026-12-19):** `npm run typecheck` ✅ · `npx vitest run` ✅ 166/166 · worker `npm audit --omit=dev`: 2 high (`tar` via `e2b@2.66`), 1 low · `templates/preview-starter`: 0 vulns.

## The one blocked item: rocket-data
- `2c2bhdhw9z-cell/rocket-data` EXISTS but returns **403 "Resource not accessible by integration"** — Arena's transparent GitHub token injection covers everything else (`/user`, `Rocket`, 404s for fake slugs all behave normally) and excludes this repo.
- A local `gh` device login (as `2c2bhdhw9z-cell`, token in `~/.config/gh/hosts.yml`, use `env -u GH_TOKEN -u GITHUB_TOKEN gh …`) **cannot bypass it** — the proxy re-auths on the wire. Don't retry local-token approaches.
- **Sanctioned fix:** Arena → connected apps → GitHub → **Add repositories…** → tick `rocket-data` → **open a new chat** (repo selection is per-chat; can't be added mid-chat) → in that chat: clone to `/home/user/rocket-data`, then review chats/LOGS and fold findings into `docs/AUDIT_FULL_2026-12-19.md`.
- NEVER accept/paste GitHub credentials in chat (user was told; they offered a token once — declined).

## Next steps for the rocket-data chat
1. Clone `2c2bhdhw9z-cell/rocket-data` → `/home/user/rocket-data`.
2. Review: message/thread jsonl integrity vs worker append paths (`store/dataRepo.ts` — rolling 512KB logs, dedup rules), `usage`/`error_log` growth, `milestone.commit_shas` completeness vs M2 finding, orphaned work files, secrets in history (scrub gaps: M13).
3. Append a "rocket-data" section to the report; keep report-only (no fixes) unless the user lifts the restriction.

## Constraints (standing)
- **Report only — do NOT fix anything** unless the user explicitly says otherwise.
- No GitHub credentials in chat, ever.
- Key finding IDs (H1–H5, M1–M16, L1–L10, W1–W7) are stable — reference them, don't re-derive.
