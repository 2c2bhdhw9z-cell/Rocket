# Plan gaps (recheck of the 22 Missing and 17 Partial items)

Checked against the code itself (iOS SwiftUI app and the worker), not the AUDIT docs.

- Audited: `origin/grok-build` at `0da8ff9` (most recently updated branch as of 7 Dec 2026, America/New_York).
- `main` is still `72de190` (29 Nov). `origin/build-step-1` is `4e14e5a` (29 Nov). Neither is newer than grok-build.
- Original audit was 30 Nov. This file only rechecks those 39 items.

Of the 22 that were Missing, 22 are now Built and 0 are still Missing. Of the 17 that were Partial, 16 are now Built and 1 is still Partial (lost-phone Settings, left out on purpose). 1 item still open, 38 now done.

Closed in the 7 Dec batch (0a0497f / grok-build-70): Problems list; Quick Build 1–3 item checklist; code editor with checkpoint on save; History sheet; MCP ready-made short list; Settings list to revoke tool allowances.

Closed in the following 7 Dec batch (Point & Change, model test, weekly backup, Live database, Canvas inspect/search/compare, sealed inspector, old-message search, MCP sign-in, whole-site publish, security tests). Green at f40d687 (Build iOS run 47976878038), published as grok-build-71.

## Still Missing

(none)

## Still Partial

- Lost-phone steps and the honest-limits note (banner timing, don't swipe Rocket away) are still absent from Settings. They were removed earlier at request (t64u). (Part 5B; Part 4.1)

## Now Built (were Missing)

- Auto-Run / Ask First switch (RunBars, saved in settings). (Part 1; Part 3 Step 4)
- Notifications: done (preview picture and Open preview), failed (Go back to last working), 80% spending alert, grouped by project. (Part 4.1)
- Lock Screen Approve / Not now, with Face ID (`authenticationRequired`) and the "Approved, building again" / "Couldn't reach…" follow-up. (Part 4.1)
- Background check-ins: the iOS refresh task now reads running jobs and posts done / failed / needs-you. (Part 4.1)
- "Live progress stopped. Your build is still running." with Stop build and Keep going. (Part 4.1)
- "Raise cap and carry on" after "Paused: monthly cap reached". (Part 5C)
- E2B credit-left gauge and the warning below $20 (an estimate; E2B has no balance API). (Part 5C; Part 6)
- Once-a-day check of Rocket's spending record against the OneProvider balance. (Part 5C)
- More than one AI connection (OpenRouter, Anthropic, OpenAI, Google, Custom). (Part 5E)
- Backup connection used when the main one is down. (Part 5E)
- Planning model and picture model choices. (Part 5E)
- Delete all my data. (Part 5B)
- Unpublish. (VERSION 2)
- Canvas: the cheap AI summarises a note or file when it is added (links still skip this). (Part 3 Step 8)
- Canvas: Paste from the clipboard. (Part 3 Step 8)
- Picture cost estimate before a Roadmap is written. (Part 3 Step 2)
- Quick Build 1–3 item checklist with a test on each item, shown before Start building. (Part 3 Step 2)
- Problems list in rocket-data (`errors/*.jsonl`, GET /problems), shown in the project menu. (Part 5G)
- Point & Change: tap or circle an element in the preview and say what to change. (Part 3 Step 4; Step 7 prompt)
- Model test when a key is added: chat, tools, pictures, and how much it can read. A model that fails the tool test is remembered and may plan but not build. (Part 5E item 6)
- Weekly encrypted backup of rocket-data, projects and the Canvas list to Files (On My iPhone > Rocket) or iCloud Drive. (Part 5B)
- Live database: `_live` is created at first Publish, a dump is encrypted and stored as a time-limited release asset, then pending migrations are applied. `schema(..., live:)` is used; the test `is_member` helper is not overwritten. (Part 3 Step 5; Part 5H; VERSION 2)

## Now Built (were Partial)

- "Roadmap finished" in chat, with More Ideas. (Part 3 Step 2)
- "Make a skill from this chat" (menu + `/skills/draft`). (Part 3 Step 9)
- Fuel gauge at the top of Home. (Part 3 Step 1)
- Certificate expiry warnings at 30, 7 and 1 days (banner on Home). (Part 4.1)
- Code editor: Save writes one file as a checkpoint (including projects that live on a rocket-data branch). (Part 3 Step 4; Step 7 prompt)
- History sheet: lists checkpoints from the worker's /history, with "Go back to this point". (Part 3 Step 4)
- MCP ready-made short list on Connect a tool. (Part 3 Step 9)
- Settings list of allowed tools with a Revoke button. (Part 5L)
- Canvas, what the AI can open: pictures are shown; PDFs include page pictures; videos include a still; public links are fetched (https only); .ipa and .apk include name, version and permissions. (Part 3 Step 8)
- Canvas sealed inspector: files are streamed into the rocket-inspector computer (no keys, no internet, no DNS) and opened there. Link fetch stays on the build computer. (Part 3 Step 8; Part 5J)
- Canvas search: the AI has a `canvas_search` tool. (Part 3 Step 8)
- Canvas versions: `canvas_compare` shows what changed. (Part 3 Step 8)
- Searching old messages: the AI has `search_old_messages` over saved chats, including summaries. (Part 3 Step 4; Part 5K)
- MCP sign-in: OAuth with Protected Resource Metadata, the resource parameter, PKCE and the iss check (MCP 2026-07-28). Tokens go to the Keychain and an E2B Secret. Redirect is `rocket://mcp-oauth`. (Part 3 Step 9; Part 5L)
- Publish: each deploy rebuilds the whole site with every published app, base `'./'`, hash routing and a root 404.html. (Part 3 Step 6; VERSION 2)
- Security test suite: canary secret, egress-probe and push-protection checks. (Part 5B; Part 5F)
