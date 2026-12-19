# Rocket — Full Audit Report (2026-12-19, read-only; nothing fixed)

**Scope:** `worker/` (TS backend), `ios/` (Swift app + RocketCore), `.github/workflows/`, skills/templates, security modules, dependency audits.
**Baseline health:** `tsc` clean · **166/166 vitest pass** · `npm audit` in worker: **2 high, 1 low** · starter template: clean.
**Not reviewed:** `rocket-data` (chats/logs) — Arena's GitHub connection denies it (403 "Resource not accessible by integration"). The sandbox transparently re-authenticates all github.com traffic with Arena's token, so no local credential (including an approved `gh` device login) can bypass it. Fix: Arena → Settings → GitHub → **Add repositories…** → include `rocket-data` → **open a new chat** (repo selection is per-chat and can't be changed mid-chat) → clone `2c2bhdhw9z-cell/rocket-data` to `/home/user/rocket-data` and continue this audit there.

---

## 🔴 HIGH — Real bugs that hit production

**H1. Unauthenticated remote crash of the whole worker (public DoS)**
`worker/src/spritePreview.ts` — `fromCookie()` calls `decodeURIComponent()` on the **attacker-controlled** `rocket_preview` cookie, and `serveStatic()` decodes the URL path. A malformed value (`Cookie: rocket_preview=%E0%A4%A`) throws `URIError` inside `server.ts`'s async request handler → **unhandled rejection → Node ≥15 exits**. No auth needed, the Sprite URL is public, and every running AI job dies instantly. (Verified: `decodeURIComponent('%E0%A4%A')` throws; no try/catch anywhere on that path.)

**H2. Guided Build & retests are npm-only → broken for your actual projects**
`worker/src/features/guided.ts` — `checkCommand()` allow-lists only `npm …`/`npx tsc` and **silently substitutes `npm run build`** for anything else (e.g. `cargo test`). Your main projects are Rust/iOS emulators (per steering): every Guided task either runs the wrong check or fails with *Missing script: build*, then burns a retry, then rolls back. The spec prompt (`PART_PROMPTS`) even forces npm-only checks, so compliant specs still fail on non-Node repos. Downstream: `retestDone` reports false *“A later change broke X”* on such projects.

**H3. Checklist tick can no-op → unbounded AI-spend loop**
`guided.ts tickTask()` replaces `[ ]` **at a line index parsed before `quickBuild` ran**. If the model edited `tasks.md` meanwhile (it's writable — see M1), the tick hits the wrong/no line → the task never ticks → `runQuickChecklist`'s `for(;;)` re-runs `quickBuild` + check forever. With no monthly cap by default (`budgetFor` → `cap: null`, `jobLimit: Infinity`), only the owner's **Stop** ends the spending.

**H4. Worker restart mid-job → chat stuck on “Building…” forever**
`jobs.ts` (epoch/lease/step-persist — rules 4 & 41, *“a restarted computer resumes from the last saved step”*) is **dead code**: only `test/data.test.ts` imports it. Jobs live only in `app.ts`'s in-memory Map. If the Sprite process restarts mid-run: `catchUp` → `GET /jobs/:id` → 404 → swallowed → `runningJob` never cleared → no done event ever arrives → the chat shows Building indefinitely (app relaunch silently loses the reply).

**H5. “Protected files” are only protected from file tools — bash rewrites them all**
`security/paths.ts` `PROTECTED` guards `safeProjectPath` only. `bash`/`run_command` (default on the Sprite) can freely write `.rocket/rules.md`, `.rocket/hooks.json` (steering explicitly claims *“AI can't write it”*), `.rocket/specs/*/status.json` (**spec approvals!**) and `.github/workflows/*`. The documented protection model doesn't survive contact with the bash-first toolset.

---

## 🟠 MEDIUM — Correctness, data-integrity, races

**M1. `tasks.md` is writable by the AI, yet trusted for “done”**
Only `status.json` is in `PROTECTED`. The AI can edit its own checklist (including ticking `[x]`), and `allTasksPassed()` + `canMarkDone()` trust that file to turn Roadmap cards green — weakening the *“done needs proof”* rule.

**M2. Quick-checklist failure drops earlier passes of the same run**
`runQuickChecklist` failure+autoRun does `shas.length = 0`, wiping shas of **already-passed items** in that job → `app.ts` then skips both `pushProject` and `saveRoadmap` (guarded by `commitShas.length`) → those commits stay **local-only** and never enter `milestone.commit_shas` (Undo will miss them).

**M3. Carried work-history silently dies after any attachment**
`saveWork` stores `original` (clean message); the next comparison reads the phone's history text `shown`, which appends `📎 N photos / file names` (`AppModel.swift deliver/addLocalMessage`) → `was ≠ now` → `carriedHistory` returns undefined → the AI's tool-call memory for that chat is dropped permanently. Same brittleness class for steering messages (`/steer` records `Steering: …` as an owner message the saved-owners list never contained).

**M4. `DataRepo` writes race its own save/refresh**
`apply()` runs `applyToDisk` **outside** the `WriteQueue` while `save()`/`refresh()` do `git add/commit/reset` inside it → window for committing a truncated JSON, and `pending = []` after a successful push **discards ops applied mid-save** (they're on disk, uncommitted, and untracked → next `refresh()` reset wipes them). `usage`/`error_log` appends aren't idempotent under re-apply (over-counts spend — the safe direction).

**M5. `/milestones/undo/apply` skips the running-build guard**
`/milestones/undo` (prepare) checks `queues.has(slug)`; `undo/apply` does **not** — a build can start between prepare and apply, and the undo then `reset`/pushes over a live job.

**M6. MCP servers reconnected on every single message**
`turnContext` constructs a fresh `McpClient` per server per turn and does `initialize` + `tools/list` **sequentially** — per-message latency grows linearly with connected integrations, no pooling/caching.

**M7. Vilao model list = N sequential HTTP calls**
`sprite.ts vilaoModels()` awaits `listing()` per model inside a loop (15 s timeout each): the first `/connectors/models` for a key with dozens of models can take **minutes**; should be one marketplace query or parallel.

**M8. Publish rebuilds every published app, every time** — by design (Rule 48), but it's O(all projects) builds per publish; a broken *other* project's failure is silently swallowed (`catch` only rethrows for the target).

**M9. `search_files` reads the entire project, sequentially**
`FileTools.search` walks up to 5,000 files × 1 MB, `toString().split()` each, per call (stops only after 40 line-hits); `locate()` re-walks the tree for any missing-file read. Big cloned repos (Continuum) make every search slow.

**M10. After-job refresh is an N+1 API storm**
`AppModel+Steps.afterJob` sequentially loads roadmap + spec + checklist **per milestone** + canvas after *every* job → dozens of GitHub API calls per reply; rate-limit pressure and slow UI settle.

**M11. ZIP import: leading-dash entry names reach `unzip` args**
`zip.ts unpackZip` validates `..`/absolute/backslash but not names starting with `-` → unzip option injection (e.g. an entry named `-d` rewrites the extraction target). Hardening gap; extraction misfires rather than escapes.

**M12. `restoreTo` can leave the project wiped with staged deletions**
`runner.ts` runs `git rm --cached` + deletes every file **before** `git checkout <sha>`; a format-valid-but-missing sha throws mid-way → empty worktree + staged deletions → the **next** `quickBuild`'s `git add -A` commits total project deletion. No existence check on the sha.

**M13. Secret scrubbing misses common shapes**
`security/scrub.ts` has no Stripe `sk_live_…`, AWS `AKIA…`, Slack `xox…`, SendGrid `SG.…` patterns (defense-in-depth only, but it's the last line before rocket-data).

**M14. URL checks are hostname-only (DNS-rebinding TOCTOU)**
`checkPublicHttps` never resolves the name; `web_fetch` runs on the **phone** → a public hostname resolving to `192.168.x.x` passes and fetches the owner's LAN.

**M15. `npm audit`: 2 high advisories in prod deps**
`tar` ≤8.0.1 (via `e2b@2.66.0`; fix `e2b@2.68.0`, no major bump) + `minimatch` low. CI only `::warning::`s (e2b-templates workflow) and `worker.yml` never audits.

**M16. Publish/export builds don't use `commandEnv()`**
`previewAgent.run()` (used by `exportSite` → `npx vite build` / `npm run build`) inherits raw `process.env` — and `sprite-update.sh` **does set `NODE_ENV=production`** for the service. That's the exact bug class fixed on 19 Dec for commands (*NODE_ENV=production made npm skip devDependencies*); the publish path kept the old env shape.

---

## 🟡 LOW / polish

- **L1** `jobs`, `endedJobs`, `detectCustomAI.seen`, `vilaoListings`, phone `download()`/canvas temp dirs, `events` per slug — various unbounded or never-cleaned collections/dirs (jobs Map is the significant one: ≤200 KB steps × every job, forever, on a persistent machine).
- **L2** `server.ts` 64 MB body cap vs 10×40 MB attachments + images → bare `413` with no JSON → generic phone error.
- **L3** `/health` leaks version + `claimed` unauthenticated.
- **L4** Preview idle-kill (30 min) doesn't count an open HMR websocket → dev server can die while the Preview tab sits open; `freePort()` has a check-then-bind race (`--strictPort` → hard failure, no retry).
- **L5** `checkPassed` heuristics (`FAIL`, `error TS`, `ERR!` anywhere in output) → false failures on logs that merely contain those strings; false passes if output lacks the `exit N` prefix.
- **L6** `withOwnerLanguage` rewrite cost is priced at the main model's rates (over-counts spend — safe direction).
- **L7** `cleanHistory` caps at 200 messages / 40 k chars each — the phone-side view silently truncates very long chats.
- **L8** `RocketApp.swift` `try! ModelContainer` crash vector at launch; `SWIFT_STRICT_CONCURRENCY: minimal` leaves data races to chance.
- **L9** Demo/LaunchOptions branches (`LaunchOptions.screen == "…"`) sprinkled through production `AppModel` — scaffolding mixed with real logic.
- **L10** `steer` records the owner message without `parentId`.

---

## ⚙️ Workflow / CI

**W1. IPA can ship with red tests.** `build-ios.yml` runs `core-tests` and `ipa` **in parallel** (no `needs:`), and `worker.yml` is an entirely separate workflow — a failing Swift test or failing worker test never blocks publishing `ipa-latest`.

**W2. `retry-no-mac.yml` only validates “no Mac” on attempt 1.** The `no_mac`/`still_newest` checks sit *before* the loop; after the first rerun, **any** failure (including real compile errors) is retried up to 5 times — contradicting its own comment *“Real failures are left alone.”*

**W3. E2B is retired but E2B is everywhere:** monthly `e2b-templates.yml` cron, `e2b` dependency (carrying the high CVE), `E2BPreviewHost/E2BAPI/E2BTemplates/E2BInspector`, full E2B setup path in `BuildComputer.swift`. Dead weight, audit noise, and a confusing fallback branch that production builds never use.

**W4. Release publish is delete-then-create** (`gh release delete --cleanup-tag` then `create`) — a failure between the two leaves **no** `ipa-latest` at all (documented in steering; still a fragile window), plus the documented “never touch workflows mid-build” footgun and `cancel-in-progress: true` interactions.

**W5. UI test target is dead config.** The scheme's `test` action runs *only* `RocketUITests`, CI never runs `xcodebuild test` (only `swift test` in RocketCore) — so `ScreenshotTests.swift` never executes (consistent with “no screenshot tests,” but the wiring is misleading).

**W6. Repo hygiene:** `.git` is **114 MB** — multi-MB `docs/design-refs` screenshots committed raw (2.4 MB PNGs), `STRESS_TEST_REPORT.md` (167 KB) + `PLAN.md` (140 KB) in-tree; no LFS, no size discipline. `worker/package.json` description still says *“runs on E2B.”*

**W7. `e2b-templates.yml` audits never fail** (`|| echo ::warning::`) and `worker.yml` doesn't run `npm audit` at all — see M15.

---

## ✅ What's genuinely solid (for balance)

Constant-time secret compare · `safeProjectPath` symlink/`..` handling · zip-slip/symlink/bomb refusals · approvals bound to action-hash + expiry + lock-screen rule · phone↔worker write conflict retry (`GitHubAPI.update` 4× re-read) · DataRepo push-rejected → reset → re-apply design · WS ping/catch-up after the 30-min freeze · `inCallOrder` tool-result ordering fix · per-project job queue · `neutralise()` on imports (workflows off, skills dropped) · clean typecheck, 166 passing tests, pinned action SHAs, `--ignore-scripts` in CI.

---

**Top 5 to fix first (recommended order):** H1 (crash), H3 (spend loop), H2 (Guided broken for Rust), H4 (stuck Building), H5 (protection claims vs bash).

**Provenance:** full reads of worker `src/` (~8,100 lines: app/runner/tools/git/store/security/features/ai), iOS Swift (~23,000 lines: AppModel+Steps, BuildComputer, GitHubAPI, RocketData, ChatContext, SettingsView, ChatTab), all 4 workflows, `project.yml`, tests (166 pass), `npm audit`. rocket-data intentionally absent — see header.
