# Rocket audit against docs/PLAN.md (29 Nov 2026, branch grok-build)

Checked against the code, not notes. Statuses:
**Works end-to-end** = proven on Brett's phone with real GitHub/OneProvider/E2B.
**Built, untested on real services** = code path exists on phone and build computer and passes local tests with fakes, but nobody has run it for real.
**Demo data only** = the screen exists but nothing real feeds it.
**Broken** = known to fail.
**Not built** = no code.

Honest headline: only sign-in, key entry and the spending cap screen are proven on a real phone. Brett's first real build-computer call returned HTTP 500 (DNS rule, fixed in 133ff70 but not yet re-tested by him). So **every build-computer feature below is at best "untested on real services"**.

| Item (PLAN.md) | Status | Evidence |
|---|---|---|
| Sign in with GitHub (device flow) | Works end-to-end | `Onboarding/SignInView.swift`; Brett reached Home |
| OneProvider + E2B keys in Keychain | Works end-to-end | `Onboarding/KeysViews.swift`, `Services/Keychain.swift` |
| Monthly spending cap required before any AI | Built, untested on real services | `KeysViews.swift` cap step; worker `app.ts` cap check on every job |
| Hard limits at source (tap-by-tap steps) | Works end-to-end (instructions only) | `KeysViews.swift` `limitCard` |
| "Welcome back" after re-install, never re-creates rocket-data | Built, untested on real services | `RocketCore/RocketData.swift`, `KeysViews.swift` |
| OneProvider key 90-day expiry warning | Built, untested on real services | `KeyBalance` (Core `OneProvider.swift`, `GET /v1/dashboard/balance` `expires_at`), Home warning line + Settings key row; tests `KeyBalanceTests` |
| Home: one prompt bar, attach, import ZIP/GitHub | Built, untested on real services | `HomeView.swift`, `NewChat/NewChatView.swift`, `ImportSheet`, worker `/import` |
| Quick/Guided switch in the bar | Removed on purpose (Brett found it confusing); now "How Rocket works" in the project menu | `WorkspaceView.swift` |
| Fuel gauge (money) | Built, untested on real services | `Design/Kit.swift FuelArc`; reads worker `/usage` from 3b47909 on; before that it reset to $0 every launch (**was broken**) |
| Fuel gauge mini next to Send | Not built (replaced by a memory chip shown at 50%+) | `NewChat/Composer.swift` |
| Composer: + Photos (multi, removable)/Files/Camera, model pill, send | Built, untested on real services | `NewChat/Composer.swift`; worker `cleanImages`, `providers.toModelMessages` image parts; test `clone.test.ts` photos |
| Model picker from OneProvider list | Built, untested on real services | `ModelPickerSheet` in `Composer.swift`, `BuildComputer.loadModels` → worker `/models` |
| Plain-English errors with Try again + Details | Built, untested on real services | `ChatTab.swift BuildComputerCard`, `BuildComputer.failureDetail`, worker `server.ts` `{error, detail}` |
| Build computer start/resume (E2B) | Broken on Brett's phone (HTTP 500); fix pushed, untested | `RocketCore/E2BAPI.swift dnsServers`, `BuildComputer.swift`, worker `trust.ts` |
| AI clones Brett's repos | Built, untested on real services | worker `app.ts CLONE_REPO_TOOL`, test `clone.test.ts` |
| Roadmap board (dark sheet, zig-zag, dotted path, play/tick, tint) | Built, untested on real services | `Roadmap/RoadmapBoard.swift`; data in rocket-data via `RocketData` |
| Roadmap: pencil → Title/Icon/Description/Status editor | Built, untested on real services | `MilestoneEditor` in `RoadmapBoard.swift` |
| Roadmap: bin with 5-second Undo | Built, untested on real services | `UndoToast`, `RoadmapBoard.swift` |
| Roadmap: hold and drag to reorder | Built, untested (first compile in CI run for cdf94a8) | `draggable`/`dropDestination` in `RoadmapBoard.swift` |
| Roadmap written by AI in Guided planning (read-only tools) | Built, untested on real services | worker `/plan`, `features/roadmap.ts`, milestone_* tools |
| "5 milestones added to roadmap" chat line | Built, untested on real services | worker `roadmap.ts` notices, `ChatTab.swift` |
| Card turns green only after real checks | Built, untested on real services | worker `roadmap.ts`/`guided.ts` (AI tool can't set done) |
| Re-test older green cards, flag failures | Built, untested on real services | worker `retestDone` + `POST /milestones/retest` (runs each done card's own checks, no AI; also after a card newly turns green), roadmap op `retest`; card label "A later change broke this"; cards marked done by hand without a checklist have nothing to re-run; test `phone.test.ts` |
| Undo this milestone (side branch, approve) | Built, untested on real services | worker `features/undo.ts`, `/milestones/undo(/apply)` |
| More Ideas when all green | Built, untested on real services | `RoadmapBoard.swift`, `AppModel.moreIdeas` → `/plan` |
| One milestone builds at a time per project | Built, untested on real services | worker `jobs.ts` |
| Card pictures drawn by an image model | Built, untested on real services | worker `features/pictures.ts` (gpt-image-2 via OneProvider, inside the cap, saved in rocket-data), `/milestones/redraw`, `MockupImage` in `RoadmapBoard.swift`; test `pictures.test.ts` |
| Guided Build 3-part spec, approve each part | Built, untested on real services | worker `features/guided.ts`, `/specs/approve`; `PlanTab.swift` |
| Run Next Step / Build All with live ticks | Built, untested on real services | `PlanTab.swift`, worker `guided.ts` |
| Workspace tabs Preview/Chat/Plan/Canvas (+Files) | Built, untested on real services | `WorkspaceView.swift` |
| Live preview + Open in Safari | Built, untested on real services | `PreviewTab.swift`, worker `previews.ts`, `previewHost.ts` |
| Point & Change in the preview | Built, untested on real services | `PreviewTab.swift` (`WebHandle` probe + outlined snapshot → `PointChangeSheet` → chat); screenshot markup `NewChat/Markup.swift` (PencilKit) |
| Auto-Run / Ask First | Built, untested on real services | `askFirst` in `AppModel`, worker `runner.ts`; approval card in `ChatTab.swift` |
| Rules (saved, used every request) | Built, untested on real services | `RulesSheet` (Workspace menu › Rules), worker `GET/PUT /projects/:slug/rules` commits `.rocket/rules.md`; test `phone.test.ts` |
| Helpers (v2) | Built, untested on real services | Workspace menu › Helpers (`HelpersSheet.swift`, `AppModel+Helpers.swift`): pick a check (builds, tests pass, no type mistakes, lint) and when (after each build, when a screen changes, once a day, only when I tap Run); saved to `.rocket/hooks.json` (AI can't write it); worker `features/helpers.ts`, `GET/PUT /projects/:slug/helpers`, `POST /projects/:slug/helpers/run`, runs after each committed build/step on the preview computer and reports in the chat; daily ones run when the project opens if 20 h have passed (no server timer); check-and-report only; AI-written checks not built; test `helpers-intel.test.ts` |
| Restore points and forks; fork any reply | Built, untested on real services | message menu: Fork from here (`/chats/fork`, git branch `rocket-fork-…`), Go back to this point (`/projects/:slug/restore`); test `chats.test.ts` |
| Code view one tap away | Built, untested on real services | `FilesTab.swift` via GitHub Contents API |
| Long chats summed up automatically | Built, untested on real services | worker `ai/compaction.ts`, `harness.ts compact()` |
| "Earlier messages summed up" line, tap to read | Built, untested on real services | `ChatTab.swift` |
| Sum up now | Built, untested on real services | `ContextPopover` in `ChatTab.swift` |
| Context meter with breakdown | Built, untested on real services | `Composer.swift` memory chip, `ContextPopover` (share of each part: this chat, Rocket's instructions, Rules, Canvas list, Project notes, Remembered items, Skills list, Database layout, tools), worker `GET /projects/:slug/context` (estimates at ~4 characters a token; MCP tools not counted); test `phone.test.ts` |
| Continue in a new chat | Built, untested on real services | `/chats/continue` (cheap-model summary carried over), chat switcher in `ChatTab.swift`; test `chats.test.ts` |
| Background builds: Dynamic Island / Live Activity | Built, untested on real services (compiles in CI) | `RocketWidgets` extension, `LiveBuilds.swift`; updates only while the app gets build-computer events (no push server), so a locked phone's card can lag |
| Notification when done | Built, untested on real services | `Services/BackgroundWork.swift` |
| Supabase rocket-apps (Test/Live) | Built, untested on real services | `RocketCore/Supabase.swift`, `AppModel.createSupabaseProject`, worker `migrations.ts` |
| Supabase 6-hour keep-alive + Wake button | Built, untested on real services | `KeepAlive` (Core `Supabase.swift`) workflow written to rocket-data, status + 2-failure warning + Wake in Settings; needs the GitHub App's Workflows permission |
| Supabase usage meter (70%/90%) | Built, untested on real services | `SupabaseMeter` (Settings and Plan tab): database /500 MB and files /1 GB; new database changes wait at 90%. Egress isn't readable through SQL, so it isn't shown |
| Publish to GitHub Pages | Built, untested on real services | worker `/projects/:slug/publish` (preview computer builds with `--base /slug/`), Core `createPublicRepo`/`enablePages`, Workspace menu; test `publish.test.ts`; needs the GitHub App to be allowed to create the public `<login>.github.io` repo |
| Each project in its own private repo | Built, untested on real services | `RocketCore/RocketData.swift createProject` |
| ZIP download via share sheet | Built, untested on real services | worker `features/zip.ts`, `AppModel.exportZip` |
| Intelligence: watch links (v2) | Built, untested on real services (the daily script and the note writing are tested locally) | Workspace menu › Watch sites (`WatchSitesSheet.swift`); Core `Intelligence.swift` (daily workflow `rocket-intelligence.yml` at 06:41 UTC in rocket-data, plain Node, public pages only, robots.txt respected, writes only `intelligence/pages`, `changes.jsonl`, `status.json`; no AI key); worker `features/intelligence.ts`, `GET /intelligence`, `PUT /intelligence/watch`, `POST /intelligence/notes` (cheap model, page text as data, inside the cap, first project open per launch), `POST /intelligence/plan` (Plan a Better Version adds a Roadmap card); needs the GitHub App's Workflows permission, like the keep-alive; test `helpers-intel.test.ts`, `IntelligenceTests` |
| Canvas board (drag, zoom) | Built, untested on real services | `CanvasBoard.swift`: pan, pinch-zoom (25%–250%), Fit, drag a card to move it (saved as x/y in canvas.json); cards keep their own size (they used to stretch to the screen height); a new card takes the first free spot, so it never lands on another after one is removed; + menu › Show as board / Show as list (list stays the default); `CanvasTab.swift`, `RocketCore/Canvas.swift` |
| Canvas + from Files/Photos | Built, untested on real services | `CanvasTab.swift` fileImporter/PhotosPicker |
| Canvas from camera/clipboard; Copy to Rocket | Built, untested on real services. "Copy to Rocket" works as a document type (any file), not a share extension, per PLAN rule 45 (sideload-safe; an extension would also need App Group entitlements the unsigned build can't carry) | `CanvasTab.swift` + menu; `CFBundleDocumentTypes` in `project.yml`, `AppModel.receive(file:)` (reads then deletes the Documents/Inbox copy), `CopyToRocketSheet.swift` (pick the project → Canvas) |
| Canvas: AI reads PDFs/images/ipa/zip on sealed inspector | Built, untested on real services | worker `features/canvas.ts`, inspector template in `E2BTemplates.swift` |
| Canvas: open a file (picture shown inline; any file opens in Quick Look) | Built, untested on real services (release-asset download not run against a real repo from the phone) | `CanvasItemSheet` in `CanvasTab.swift`, `AppModel.canvasFileURL` → `GitHubAPI.downloadAsset` |
| Canvas versions, search, Remember, Project notes | Built, untested on real services | `Canvas.swift`, `CanvasTab.swift`, worker `canvas.ts` |
| Canvas: Ask about this, Tidy up | Built, untested on real services | `CanvasTab.swift` context menu / + menu → a chat turn using the Canvas tools |
| Skills: built-in list, AI opens when relevant | Built, untested on real services | worker `features/skills.ts`, `skill_open`; `IntegrationsView.swift` |
| Skills: add from Files/GitHub/skills.sh, review before install | Built, untested on real services (skills.sh search checked against the live API from the build box) | skills.sh search: its own full screen `SkillSearchView.swift` (every result skills.sh returns — it answers at most 200 and has no next page — one row each: name, repo, "194.3K installs", chevron; searches as you type); Core `SkillsDirectory.swift` (search, then the skill's folder found from the repo's file list on its default branch; test `SkillsDirectoryTests`); `AddSkillSheet` → `/skills/review` → `/skills/install` (exact reviewed version) |
| Integrations screen layout | Built; GitHub/Supabase rows real, MCP and web API sections empty | `IntegrationsView.swift` |
| Add MCP server / web API | Built, untested on real services | `AddServiceSheet`/`IntegrationDetailSheet`, `AppModel+Integrations.swift`; keys stored as E2B Secrets for that host only; build computer's internet opened only to services in use; test `IntegrationNetworkTests` |
| On this iPhone (Calendar, Reminders, Photos, Contacts, Location) | Built, untested on real services | worker `features/phone.ts` + `/phone/:id`, phone `PhoneTools.swift` (EventKit; Contacts via Apple's contact picker, only the fields asked for, up to 5; Location once per approval, rounded to ~1 km unless precise), `PhoneRequestSheet` (each read approved); Files (Apple's file picker, saved into the project) built 30 Nov; test `phone.test.ts` |
| Theme System/Light/Dark + Matcha/Paper, colour picker with Custom | Built (device only, no service needed) | `Design/Theme.swift`, `Settings/LookSheet.swift` |
| Gentle haptics, big tap targets, Dynamic Type | Built (device only) | `sensoryFeedback` in places; text uses `tkFont` (`Design/ScaledFont.swift`, `@ScaledMetric` relative to body, capped at 2× the design size); icons inside fixed-size circles/tiles, the big sign-in code and money amounts, and the Live Activity keep fixed sizes so they don't overflow |
| Android app | Not built | no Android code |

## Pass on 30 Nov 2026 (audit of the code, not this file)

- Skills search moved to its own screen with all results (was 20, minus duplicates, inside the Add a skill form).
- Add a skill: says why Add is off until a skill has been read; shows "Reading the skill…" while it reads.
- Form sheets get a solid background (`tkOpaqueSheet`), so the screen underneath no longer shows through a part-height sheet.
- Accent: app tint is the readable accent (the lime, darkened just enough in Light to read on white); the window tint follows it, so the Files picker, alerts and menus no longer fall back to system blue; an `AccentColor` asset covers launch.
- Slash skill picker lists every skill (was the first 8).
- Chat history sent to the build computer is the whole chat up to 2.5 MB (was the last 30 messages); the build computer still sums up older turns near the model's window.
- Model picker: a failed model list now says why with Try again (it used to say "Loading models…" forever).
- GitHub file paths are percent-encoded for every read and write (a file named with # or ? used to break the Files tab).
- Known gaps: E2B secrets list reads the first 100 only (E2B documents no paging); Canvas file download not tried on a phone against a private repo.
