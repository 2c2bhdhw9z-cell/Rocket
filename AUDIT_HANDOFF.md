# HANDOFF — read this first in a new chat

**Status: audit COMPLETE including rocket-data (report-only, nothing fixed). RD1–RD6 addended to the report and code-verified — see `docs/AUDIT_FULL_2026-12-19.md`.**

## What exists
- **Full report:** `docs/AUDIT_FULL_2026-12-19.md` — 5 High, 16 Medium, 10 Low, 7 CI/workflow findings, provenance + top-5 fix order.
- **Branch:** `arena/43ff5d01-rocket` (from `23d74d8` of `main`), clean — the only change is this handoff + the report file (uncommitted).
- **Baseline health (verified 2026-12-19):** `npm run typecheck` ✅ · `npx vitest run` ✅ 166/166 · worker `npm audit --omit=dev`: 2 high (`tar` via `e2b@2.66`), 1 low · `templates/preview-starter`: 0 vulns.

## rocket-data access (resolved for audit purposes; still per-chat)
- `2c2bhdhw9z-cell/rocket-data` returns **403 "Resource not accessible by integration"** from chats whose selected repo is Rocket — Arena injects a per-chat token; no local credential bypasses it (a device login was tried and is overridden on the wire). NEVER request/paste GitHub credentials in chat.
- The audit was completed by a second chat with rocket-data selected; its findings were relayed here and code-verified. If future work needs the data from this side, re-check `git ls-remote https://github.com/2c2bhdhw9z-cell/rocket-data.git` first — selection rules may have changed.

## rocket-data review — DONE (RD1–RD6 in the report)
Reviewed at `e3edbd3` in a second Arena chat; every claim re-verified against source here. Headlines: RD1 deletion is a tombstone (orphan branches + git history keep everything, 245 MB across 9 "deleted" projects), RD2 dual thread-ID writers orphan milestone threads, RD3 `milestone_status` toolbox bypasses `canMarkDone` (only checks a 12-char proof), RD4 strict `.iso8601` readers silently drop `.000Z` records, RD5 error tool results enter history unscrubbed (`harness.ts:355`) and reach `work.json.gz`, RD6 unbounded rolling logs with all-or-nothing readers. Two corrections to the original addendum are recorded inline (usage pre-scrubbed at source; RD4 writer is pre-fix/unknown, HEAD's `isoNow` strips ms).

## Constraints (standing)
- **Report only — do NOT fix anything** unless the user explicitly says otherwise.
- No GitHub credentials in chat, ever.
- Key finding IDs (H1–H5, M1–M16, L1–L10, W1–W7, RD1–RD6) are stable — reference them, don't re-derive.
