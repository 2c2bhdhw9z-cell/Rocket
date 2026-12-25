# Audit pass 2 (30 Nov 2026): every feature checked in the code, not in AUDIT.md

Branch `grok-build`. "Fixed" means changed in code and CI "Build iOS" is green on that SHA; nothing here has been tried on a real phone.

## Skills search (Integrations › Add a skill)
- Showed 19 results: asked skills.sh for 20 and dropped duplicates. **Fixed 0e2a676**: asks for 200, the most skills.sh answers (checked live: limit 500/1000 still gives 200, offset/page are ignored, so there is no next page to load).
- Crammed into the Add a skill form as tinted link text. **Fixed 0e2a676**: its own full screen (`SkillSearchView`), searches as you type, one rounded row per skill: name, repo under it, "194.3K installs" on the right, chevron. Rocket colours.
- Add greyed out with no reason. **Fixed 0e2a676**: a line says Add turns on once a skill has been read; "Reading the skill…" shows while it reads.
- The screen underneath showed through the sheet ("No tools connected yet"). **Fixed 0e2a676**: every form sheet has a solid background.

## Canvas
- Board card stretched down the whole screen. **Fixed 0e2a676**: cards keep their own height.
- Demo cards all sat at one spot, so only one showed. **Fixed 0e2a676**.
- Real data: a new card's spot was based on the card count, so after a removal it landed on top of another. **Fixed 0e2a676** on the phone and the build computer (test added).
- A picture or PDF on the Canvas could not be opened or seen, only its name and size. **Fixed 0e2a676**: pictures show in the card sheet; any file opens in Quick Look. Not yet tried against a real private repo's release file.

## Accent / colours (all screens)
- No app-wide accent colour, so system-presented screens (Files picker, alerts, menus) used system blue. **Fixed 0e2a676**: AccentColor asset plus the window tint follows your accent.
- Light mode: lime text on white (Read it, Pick from Files, project rows, Don't share) was hard to read. **Fixed 0e2a676**: tint is the same lime darkened just enough to read on white; Dark is unchanged.
- Slash skill picker: your own skills had a purple tile. **Fixed 0e2a676**: accent tile.

## Chat
- Slash skill picker showed only the first 8 skills. **Fixed 0e2a676**.
- Only the last 30 messages were sent to the build computer. **Fixed 0e2a676**: the whole chat up to 2.5 MB; the build computer still sums up older turns itself.

## Model picker
- If the model list failed, it said "Loading models…" forever. **Fixed 23cff4f**: shows why, with Try again. (Live model list not checked from the box: no OneProvider key here.)

## Files tab
- File paths weren't encoded, so a name with # or ? broke reading or saving it. **Fixed 23cff4f**.

## Keys / build computer setup
- Locked keys list read only the first 100 from E2B. **Fixed d146818**: follows E2B's next-page token (checked against E2B's published API spec; test added).

## Watch sites
- The empty link field's example address showed as a blue link (SwiftUI turned it into one), so it looked filled in. **Fixed 7fb182d**: shown as plain grey example text.

## Home
- **Still wrong:** each project's "+ New chat" row only opens the project's current chat; it does not start a blank chat. The plan has no blank new chat (only Continue in a new chat, Fork, and milestone chats), so making it start one, or renaming it, is Brett's call, not mine.

## Not fixed / not checked
- Canvas file download uses GitHub's release-asset redirect; not tried against a real private repo from a phone.
- Live OneProvider model list not checked from the box (no key here); the parser takes `{data:[...]}` as documented.
- Nothing in this pass was run on a real phone against real accounts.

## Solid estimate
About 60% genuinely solid (unchanged by this pass's later fixes, which were small): the screens build, pass tests and look right in CI screenshots, but almost nothing has run against real GitHub/OneProvider/build-computer accounts from a phone.

## Screenshots
`docs/screenshots/{10-workspace-canvas,15-skill-picker,19-files,22-model-picker,28-add-skill,36-skill-search,37-canvas-board}-{light,dark}.png` (from CI run on 23cff4f).

# Pass 3 (30 Nov 2026, after Brett tried dc8943e on his phone)

## Chat: "Couldn't get ready to build" after a GitHub App sign-in
- Cause: the check refused any sign-in whose GitHub App installation has Administration: write, and then blamed a "pasted token". The App gained Administration (for turning on GitHub Pages from the phone), so Brett's real App sign-in was refused. **Fixed e9a5c15**: the App sign-in is accepted. Rule 50 is now enforced by what the build computer can reach: it gets git access only. No GitHub API key is added for api.github.com or uploads.github.com, so nothing on it can change settings, delete or publish a repository whatever the sign-in allows. A pasted token is still refused (it reaches every repo, not just the chosen ones), with an honest message. Test added.
- Canvas files (release assets) now go through the phone for the build computer: it asks the phone to fetch or upload, and the phone only does it for your own project repos' canvas release.
- "Purple" Try again / model pill: not hard-coded. Your saved accent in rocket-data was Violet (#8C6CFF, picked 29 Nov 9:15 PM EST) until 7:18 PM EST today, when it became Graphite. The buttons follow your accent. Settings › Look › Lime puts lime back.

## Canvas: what the AI can do
- Before: list, open (text files only; everything else said "the inspector isn't connected yet"), add a note or link, change text/summary/group, remove. No rename, move, resize, Remember, tidy, adding files, versions, or using a Canvas file in the app. **Fixed e9a5c15**: rename, move, resize, Remember, tidy (grid by group), add a file (from the project, or new text), same-name file becomes a new version, open any version, copy a Canvas file into the project; reading: text in full, PDF text (pdftotext added to the build computer), zip/ipa/apk file lists, picture size, other files' type and size. Tests added.

## Canvas: adding
- The Files picker let nothing be picked on the phone. **Fixed df4b0dd**: Rocket's own Files picker with every file type selectable, several at once, and folders (they go on as a .zip). Photos lets you pick up to 20 pictures or videos at once.

## Chat: + › Files
- Only pictures could be picked (PNGs on Brett's phone); everything else was greyed out. **Fixed df4b0dd**: every file type, several at once (folders as .zip). Pictures still go as photos the AI can see; other files (txt, zip, ipa…) go to the build computer as they are, up to 10 files and 40 MB a message, saved in the project's `.rocket/files` folder, which git never commits, and the AI is told where they are. Tests added.

## Canvas cards and the workspace top bar
- Coloured rounded-square icon tiles on every Canvas card (pink, orange, blue, red…) and a coloured letter tile for the project. **Fixed b1270b1**: pictures, PDFs and videos show the file itself (a real thumbnail, fetched once and cached); everything else has a small plain type label (Note, PDF, a link's site, the file extension) in secondary text. The project tile is a plain initial on a neutral circle (also on Home).
- Sweep: every other coloured tile in the app (keys screens, sign-in) is now drawn plain; tiles in your accent stay.

## Integrations
- Coloured icon tiles on every row, dashed empty boxes for Connected tools and Web services, a long list of On this iPhone switches. **Fixed 4a26556**: plain monochrome icons; Connected tools, Web services and Skills are grouped lists with their add row inside ("Connect a tool…", "Add a web service…", "Add a skill…"); a Skills row with the count (built in · yours) opens the full list; On this iPhone shows two rows, the rest behind More (with how many are on) / Less. Every switch, sheet and action is still there.

## Thinking effort
- There was no way to change how hard the AI thinks. **Fixed bd60d22**: a Thinking control at the top of the model picker, shown only for models that have one, remembered per project (New chat uses the last one picked). The model pill shows it ("GPT-6 Sol · High").
  - OpenAI models: Low / Medium / High, plus Max where the model takes it. Sent as OneProvider's `reasoning_effort` on /v1/chat/completions (Max = `xhigh`). Which model takes which level comes from the AI SDK's own per-model table (generated into the app by `worker/scripts/thinking-table.mjs`).
  - Claude: Low / Medium / High, plus Max where the model has it (e7ab65c; first version wrongly offered only Standard/Thinking). Sent as Anthropic's `output_config.effort` on /v1/messages, which OneProvider passes through unchanged (its Messages API is "the same request shape as api.anthropic.com"). Models (Anthropic's Effort page, 30 Nov 2026): Low–Max on Fable 5/5.1/5.2, Opus 5.5/5/4.8/4.7/4.6, Sonnet 5.5/5/4.6, Haiku 5.5; Low–High on Opus 4.5. Default when nothing is picked is the model's own (High; Medium on Opus 5.5 and Haiku 5.5). Older Claude without effort (Haiku 4.5) keeps Standard / Thinking via its `-thinking` model. High gets 16k and Max 32k room per reply, because thinking counts against it.
  - Other models (Gemini, DeepSeek, Grok…): OneProvider lists no switch, so no control.
  - The build computer only passes a known level, and only on an OpenAI connection. Tests (worker: the body sent has `reasoning_effort`, Claude never gets it; Core: levels, Max only where supported, remembering).
- Not checked live: no OneProvider key on the box, so the levels weren't sent to the real service.

## Sweep (whole app)
- File pickers: Home › Import a ZIP only let a .zip be picked; Add a skill only let folders, zips and text. **Fixed 33878ad**: both show every file. Import takes a ZIP or a folder (zipped for you) and explains anything else; a skill takes a folder, a zip or a single file (read as its SKILL.md).
- Coloured tiles: the / skill list in chat had accent-filled tiles on every row; now plain glyphs like Integrations. The remaining accent tiles are the big empty-state pictures (your accent, not a fixed colour).
- Purple: nothing in the app is a fixed purple. Buttons, pills and links follow your accent (yours was Violet until 7:18 PM EST today).

## Settings
- "Signing", "Notifications, honestly" and "If you lose your phone" sections: **removed 63e7e6a** (the version line stays).
- The orange "This sign-in can administer repositories, so Rocket never uses it for building." under "Sign-in: GitHub App": same misfire as the clone error (any App installation with Administration made it show). **Fixed 63e7e6a**: nothing shows for a GitHub App sign-in; the warning is only for a pasted token, which is the one still refused for building.
- Settings rows (Theme, Monthly cap, Spent this month, Supabase, the data tables in Plan) and the fuel gauge had coloured tiles (green, orange, teal). **Fixed 16da1c5**: plain monochrome glyphs.

## Chat: "Clone my Vellum repo" (tried on the phone, 30 Nov)
- Real cause of "GitHub refused access": the repo is `2c2bhdhw9z-cell/vellum` (private) and Rocket's GitHub App installation (187316625) is set to "Only select repositories"; vellum wasn't one of them, so the App sign-in (the build computer's git access) couldn't see it. **Done 30 Nov 9:20 PM EST**: vellum added to the installation (GitHub API, the same call the phone already makes for new projects). Switching the installation to "All repositories" has no API; it's on github.com › Settings › Applications › rocket-tterb › Configure.
- **Fixed 2c4bfa8**: clone_repo finds the repository itself. The phone lists every repo the sign-in reaches (own, collaborator, organisations, and every installation's repos, private included, all pages); the name is matched in any case and close spellings ("Vellum" → vellum, "velum" → vellum-app). Several matches: the AI asks which one. A refusal now names close matches instead of telling you to check names. New list_repos tool, so "look for it" works.
- "That didn't work: The "string" argument must be of type string…" on the follow-up: every chat turn after the first crashed. The phone sends the chat so far as {role, content}; the build computer read it as {role, text} and measured a missing text. **Fixed 2c4bfa8**: the chat is read in both shapes everywhere, and the measuring can't throw. Tests for all of this.

## Canvas: scrolling
- The Canvas opened as a scrolling two-column list (the board was behind a menu switch), and the board stopped cards at the top-left edge. **Fixed 5433e91**: the Canvas is always one endless board: no list, no scrolling, no bounce, no edges. One finger pans anywhere, pinch zooms, cards can be dragged anywhere (negative positions too), the dots move and scale with the board, Fit still shows everything.

## Deleting and renaming (Home, chats, Canvas)
- Home had a Delete in the project's name menu only, with no confirm, and deleting just hid the project; chats couldn't be deleted or renamed anywhere. **Fixed 5433e91**:
  - Projects: swipe left or long-press › Delete (with a confirm), Rename, Pin, Open. Delete really removes the project's data from rocket-data (its folder, every chat's messages, its index line) in one commit after the 5-second Undo; the app's own repo is archived, never deleted.
  - Chats: swipe left or long-press the chat row on Home › Delete, Rename; the chat menu in the workspace has Rename this chat / Delete this chat. Delete has Undo, then removes the messages from rocket-data. A renamed chat shows its name on Home.
  - Canvas items: Rename, Duplicate and Share added (Remember, Ask, Open link, Remove were there). Chat messages: Share added next to Copy. Roadmap cards already had Edit, Undo, Delete.

## Outside services checked against their current docs (30 Nov)
- OneProvider's model list gives ids only, so every model showed no price or context and the spending cap reserved $3/$15 per 1M for all of them (Claude Fable is $10/$50, Opus $5/$25). **Fixed dfa7393**: prices and context come from OneProvider's published catalog (94 models, regenerated by `worker/scripts/oneprovider-catalog.mjs`); a model with no known price is reserved at the dearest rate so the cap holds.
- Still current: OneProvider balance, errors, pictures endpoint; Anthropic effort; OpenAI reasoning_effort; skills.sh search; E2B pause/resume (paused sandboxes kept until killed), network rules and secret injection; Supabase free plan (500 MB, 1 GB files, paused after a week, 2 projects).

## Chat: context meter and the basics (30 Nov)
- The context meter was hidden until the chat was half full and measured against a fixed 128K. **Fixed 084a24e**: a small ring and percentage always sit next to the model pill, measured against the selected model's own window (OneProvider's catalog), using the API's real token count from each streamed reply and an estimate only for messages since. At 85% it turns orange and a line above the chat bar offers Compact. Tapping it opens a sheet: tokens used of total, what they're made of (System, Messages, Files, Tools), Compact (sums up all but the latest 6 messages in place, kept in rocket-data) and Continue in a new chat.
- Missing basics added: Edit a message and send it again, Regenerate the latest reply, Try again on a failed reply, Copy on every code block (code shows monospaced), a scroll-to-latest button, and tapping a file in the chat bar previews it before sending. Stop, Copy, Share, Fork and Go back were there.
- Model picker grouped each MiMo and MiniMax model under its own header (the company came from the id). **Fixed 084a24e**: every one of OneProvider's 94 models goes under its real company (Anthropic, OpenAI, Google, xAI, DeepSeek, Qwen, Moonshot (Kimi), Zhipu GLM, MiniMax, Xiaomi MiMo, Kling…), newest first, with OneProvider's own display names; tested that only Kling (one model) has a one-model section.
- Models had no logos. **Fixed 084a24e**: each company's monochrome mark (lobehub/lobe-icons, MIT) on every picker row, section header and the model pill, tinted with the text colour; a monogram only for a company with no mark.
- Context meter, second pass (Brett's FreeMilk reference, our own ring, not a bottle). **Fixed c6a595c**: the ring and percentage sit left of Send and fill with use. Tapping opens a panel: Plan Mode, the month's fuel (left of the cap, when it fills again) and a Context window row that opens the Context Window page (big ring, what it means, tokens used of the window, "Compacts on its own at" 80%, Compact Now, the breakdown, Continue in a new chat). The chat now compacts itself after a reply once it passes 80%.
- Plan Mode didn't exist. **Fixed c6a595c**: with it on, the AI only gets tools that look (no writing, deleting, commands, Canvas or roadmap changes), replies with a numbered plan, and nothing is committed; the plan gets an Implement button that builds it. The chat bar says "Plan a change…" while it's on. Tested on the build computer.
- Steering was in the plan's spirit (Cursor/FreeMilk) but missing: the chat bar was locked while Rocket worked. **Fixed 145e205**: the chat bar stays open; sending while it works offers Steer (goes into the running job after the step it's on, without stopping it, shown in the chat as "Steering"), Queue (sent when it finishes, shown above the chat bar with ×) and Stop & send. The build computer keeps an inbox per run that its loop reads between steps; a note that lands during the last step still gets an answer. Tested.
- Promised in the plan, never built: On this iPhone › Files (rule 73). **Fixed 145e205**: a Files switch; the AI can ask you to pick up to 5 files with Apple's file picker, and they're saved into the project with their names. Tested. (Still not built from the plan: AI-written Helper checks, and the Android app.)

## Delete really deletes (Fixed 50b63d7)
- Root cause: the delete only ran from an in-memory 5-second timer, so closing or suspending Rocket inside the Undo window lost it and the project/chat came back; the build computer's older copy of rocket-data could also write a deleted chat back into chats.json (or a late reply into its thread); and a missing GitHub connection returned silently.
- Now: the delete is saved on the phone until it succeeds (runs at next launch if needed), a tombstone goes to rocket-data/deleted.json first, then the folders and index line; the phone's reads and the build computer's saves both leave tombstoned projects/chats out; failures show an error and retry.
- Tests: DeleteSticksTests (delete → refresh → stale write → relaunch; pending delete survives relaunch; failure kept and reported), worker data.test "a stale copy never brings back…".
- Later: deleting a project also removes its code (the project/<slug> branch), its Canvas files (unless another app uses them), its live database backup, chats only the roadmap or another phone knew about, and the copies on Rocket's computer (POST /projects/delete). A late build can't push the branch back. Not removed: the published page, the app's tables in Supabase, usage and error lines, and older commits in rocket-data's history. An app with its own repository still has it archived. Settings › Old deleted apps erases what earlier deletes left (code branch and the computer's copy), only for apps in deleted.json.

## Large titles that collapse (Fixed 81c39e3)
- Home ("Hello, Brett"), Integrations, Settings and Skills use the standard iOS large title: it shrinks into a small centred title in the blurred top bar on scroll (soft scroll-edge effect). Home's fuel / bring in / settings buttons moved into that bar. The bottom bar stays visible; every list scrolls its last row fully above it (140 pt bottom content margin). The earlier hide-on-scroll change was reverted (a6b8303).

## Batch 1: running and alerts (Fixed 8fd375d)
- Home: the gap between the fuel ring and the first project is back to normal after the title move (list top padding 84 → 28). The fuel gauge is now the first thing on Home.
- Auto-Run / Ask First: a switch at the top of the Plan tab (saved in settings.json; every job already honoured it).
- Local notifications (Services/Notifier.swift): done with the preview's last picture and Open preview; didn't work with Go back to last working; the 80% fuel alert once a month; grouped per project (threadIdentifier = slug). Asked for the first time a build starts.
- Lock Screen Approve / Not now: Approve needs the phone unlocked (Face ID, UNNotificationAction .authenticationRequired); deleting data only offers Open Rocket; the answer retries once and always posts "Approved, building again" or "Couldn't reach your build computer: open Rocket to approve".
- Background check-in: the BGAppRefresh task (scheduled when Rocket leaves with a build running) reads GET /jobs/:id for each running job and posts done / didn't work / needs you; the build computer now records what a job waits on (`waiting`).
- Live progress stopped: when iOS ends or you swipe away the Lock Screen card while the build runs, the chat says "Live progress stopped. Your build is still running." with Stop build (confirmed) and Keep going.
- Raise cap and carry on: "Paused: monthly cap reached" in the chat with a button; a new cap is saved, then a guided run resumes from its saved step and a chat carries on.
- Roadmap finished: the chat that turns the last card green shows "Roadmap finished" with More Ideas (worker returns roadmapFinished from next-step / Build All).
- Certificate expiry: an inline Home banner 30, 7 and 1 day ahead, read from Rocket's own profile (no Signing section).
- Point & Change in preview was already built (hand button on the Preview tab, PreviewTab.swift).
- Tests: worker waiting.test.ts, features.test roadmapFinished; Core AlertsTests; screens 47-run-alerts, 48-home-certificate.

## Batch 2: money and AI connections (Fixed bbba560)
- Several AI connections: Settings › Backup AI adds OpenRouter, Anthropic or a Custom https service. The key is checked by listing the service's models straight from the phone (GET {base}/models), then kept in the Keychain and as an E2B Secret added only for that host (removed with DELETE /secrets/{name}). Local and numeric addresses are refused.
- Backup connection: when OneProvider fails with a service problem (5xx, 429, 401/403, network) the turn carries on with the backup model and the chat says so once; a bad request (400) is a real error and doesn't switch (worker src/ai/backup.ts).
- Planning model: plans, roadmaps and Guided documents use it (planner); builds keep the builder.
- Picture model: card pictures use the chosen model and its catalog prices (gpt-image-2 when not set); the redraw button too.
- Picture cost before the Roadmap: the Plan with AI card says what each card picture costs.
- E2B credit gauge: E2B has no balance API, so Settings shows an estimate (running computers from GET /v2/sandboxes × E2B's per-second CPU and memory prices, at most an hour per look) against the credit you started with; Home warns below $20.
- Daily spend check: once a day the OneProvider balance drop is compared with Rocket's own record; Home shows a gap over $1 and 10%.
- Tests: worker backup.test.ts (switching, planner, picture pick); Core ConnectionsTests, PictureCostTests; screens 49-home-credit-low, 50-backup-ai.

## Batch 3: skills, publishing, Canvas (Fixed 6e80fa3)
- Make a skill from this chat: in the project menu; the AI drafts a SKILL.md from the open chat (/skills/draft), you see it, and it goes through the same review and approval as any skill before it's added.
- Unpublish: in the project menu once published, with a confirmation; the app's folder comes off <you>.github.io and the address is cleared (worker POST /projects/:slug/unpublish).
- Canvas summaries: when you add a note or a file, the cheap helper writes a one-or-two-sentence summary on the card (worker POST /canvas/summarize; files go through the same reader as the AI's canvas tools). Saved as a Canvas change re-applied to the newest canvas.json, never a stale copy.
- Add from the clipboard was already built (Canvas › + › Paste: pictures, links or text).
- Tests: worker canvas-summary.test.ts, publish.test.ts (unpublish); screen 51-skill-from-chat.

## Delete all my data (Fixed f59ffce)
- Settings › Delete all my data lists exactly what goes (rocket-data, each project repo, the github.io site only if Rocket made it, the rocket-apps database, Rocket's locked keys and computers on E2B, then this iPhone), needs DELETE typed, and reports anything left with why and a link. Only Rocket's own things: other repos, sites and keys are never touched.
- APIs (checked live): GitHub DELETE /repos/{owner}/{repo} (needs admin on the repo; a 403 is reported, not hidden), Supabase DELETE /v1/projects/{ref}, E2B DELETE /secrets/{name} and DELETE /sandboxes/{id}.
- Tests: Core WipeTests; screen 52-delete-all.
