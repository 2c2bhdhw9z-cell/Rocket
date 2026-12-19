# Working on Rocket (notes for the agent)

## The owner
- Not technical. Has only an iPhone 17 Pro Max, no computer. Tests by installing the app and using it.
- Plain, short answers. No code talk unless asked. Don't argue; fix it.
- Do every GitHub step yourself. Never hand the owner GitHub tasks.
- Always hand over the IPA itself, never a zip:
  https://github.com/2c2bhdhw9z-cell/Rocket/releases/download/ipa-latest/Rocket.ipa
  and put a copy in the session's `.kiro/artifacts/Rocket.ipa`. The owner signs it with their own Signer app (repo snes-tas-studio).
- No screenshot tests.
- Fix clear problems you find along the way, and say what you fixed.

## How to ship a change
- `main` is the only branch. Work on a short branch, run `build-ios.yml` (and `worker.yml` for worker changes) with workflow_dispatch, squash-merge into main, delete the branch. Leave no branches or open pull requests.
- A push to main builds the IPA and replaces the `ipa-latest` release. Check the IPA's Info.plist (build number, `RocketCommit`) before handing it over.
- The app runs its build computer from the exact commit it was built from (`RocketCommit`), so worker, skills or template changes need a new IPA. After an update the build computer sets itself up again in under a minute (the owner checked; never say minutes).
- Never merge a change to `.github/workflows/` while an IPA build is running: the build then publishes its tag on a commit whose workflow files differ from main's, GitHub refuses that (HTTP 403), and the old release is already deleted. If it happens, run `build-ios.yml` on main again. Kiro can't upload release files itself (uploads.github.com isn't reachable with auth).
- The no-Mac retry (`retry-no-mac.yml`) waits out up to 5 tries in one job; a re-run it starts can't start it again.
- Kiro's GitHub access can't rename, create or delete repositories. For that, ask the owner to approve a one-time device code (GitHub CLI's client id) and do it with that token in memory only.

## Rocket's computer (Fly.io Sprite), since 18 Dec
- One persistent Sprite `rocket` in the owner's Fly org `2c2bhdhw9z-privaterelay-appleid-com` (Sprites 1 backend), URL https://rocket-b2jse.sprites.app (public; Rocket's own secret protects it, and pairing needs the owner's GitHub sign-in, checked with GitHub). Baked into the app as `RocketMachineURL` (project.yml): the owner sets nothing up in the app.
- Keys live in Fly Connectors, never on the machine: `rocket-oneprovider` (CVjcvoXdi-8RxKvYdVQxdQ), `rocket-github-git` (N6Lirky4SQa6wZvVipz_8g, github.com, Basic x-access-token), `rocket-github-api` (IHUwQJ347u9xmxvT5PqN-Q). Gateway: https://api.sprites.dev/v1/gateway/custom_api/<id>/... The worker rewrites api.oneprovider.dev to it (worker/src/sprite.ts) and git remotes use the git gateway.
- Layout on the Sprite: /home/sprite/rocket/{config.json, releases/<commit>, current → running release, home/ (projects, work), run.sh}; service `rocket` on port 8080. The phone sends its RocketCommit; the worker updates itself with worker/scripts/sprite-update.sh (the RUNNING release's copy runs, so the script must stay correct).
- The AI gets bash + write_file + edit_file there (commands run in the project folder on the same machine). The Sprite pauses after ~30 s without connections; the worker holds a Tasks-API lease while jobs run.
- The AI can hand a side job to a sub-agent (always call it "sub-agent", never "helper"; `agent` tool: same model and tools, fresh memory, returns a report; one at a time). Tool steps carry the whole command and the end of its output; tapping a step in the chat opens it.
- On the Fly.io computer the app shows no E2B keys and never asks for them; Settings shows a one-row fuel card and hides "Allowed for 24 hours" until something is allowed.
- Previews on the Sprite (19 Dec, `worker/src/spritePreview.ts`): the project's `npm run dev` runs on the Sprite on a free local port (or a plain index.html is served), and the phone opens `https://rocket-b2jse.sprites.app/__preview/<slug>/<token>/`, which sets a cookie and passes that preview's requests (and WebSockets for live reload) to it. Requests with Rocket's secret are always Rocket's API. config.json has `url` for the link.
- Connectors are Fly.io's catalog (`GET /connectors` on the worker reads the gateway's `/list`). Connect opens Fly's `setup_url` (sign in / paste the key there once; it stays with Fly). Connected services are listed for the AI in its instructions with their gateway address; it calls them with curl from bash and asks before outside changes. AI providers connected there (Anthropic, OpenAI, Gemini, Mistral…) list their models through `POST /connectors/models` (routes in `AI_ROUTES`, sprite.ts) and run chats through the gateway; the worker strips placeholder key headers for every gateway URL.
- The old E2B build computer is no longer used. The app shows no E2B anywhere on the Fly.io computer (credit, Pause, keys, limits, wipe text); Delete all my data clears the Sprite's copies (`POST /data/wipe`).
- Owner managing Fly: never ask them to set things up in the app; do it ahead of time with a sign-in link they tap.

## The app
- Look and layout: `docs/DESIGN.md`. Tab bar Home / Apps; Settings opens from the avatar. Settings has separate pages for AI providers, Connectors, Skills, On this iPhone, GitHub, Build computer and Supabase (owner, 19 Dec: everything separate). Connectors also opens from the + menu.
- Home has no ready-made idea buttons (owner turned them down).
- Logo: the owner rejected both drawn rockets (the cartoon one and the current `RocketMark`). Wait for a reference picture before redrawing, and show a picture before putting it in the app.
- AI models go through OneProvider (`api.oneprovider.dev`). Non-OpenAI models must get Rocket's instructions as a plain `system` message, not `developer`. The identity block and the `<rocket-reminder>` are in `worker/src/ai/providers.ts`.
- Replies are kept in the owner's language (`worker/src/ai/language.ts`).
- Web search and page reading run on the iPhone (`web_fetch` phone request), because the build computer is kept off the open internet.
- The owner uses the newest models (Opus 5.5, Fable 5.2, GPT 6.2/6.3 Astra, DeepSeek V4.1 Pro/Flash…). Design and test for those first; don't spend the owner's attention on older models.
- Effort levels: each model shows only the settings that behave differently, from its maker's docs (`Thinking.swift` `makers`, checked 16 Dec): DeepSeek V4/V4.1 Off/Low/High/Max (Medium and X-High run as High), Kimi K3 Low/High/Max, GLM 5.3-5.4 Low/High/Max, MiniMax M4 Low…Max, Grok 4.6/4.7 Low…X-High, Gemini 4 Neon/Hydrogen Low…X-High, Qwen 3.8 Max Off/Low/Medium/High, MiMo Off/On; GPT from the AI SDK table (GPT-6 Low…Max); Claude from Anthropic's Effort page; then OneProvider's `reasoning_efforts`. The screenshots the owner sends from other apps are NOT Continuum; don't call them that. Effort is an upright bar (`ios/Rocket/Design/EffortBar.swift`): space with stars streaking down, filled up to a drawn rocket at the chosen level, bigger flame and faster stars with more effort, Off parks it with no flame; drag or tap. Never use emoji for UI art (the owner rejected it, 16 Dec); draw it. No purple/pink gradients either (18 Dec): space is black with stars. Check a drawing by rendering the same shapes with `.scratch/preview.py` (Pillow) before shipping. The model pill is only the model's picture.
- The AI must be able to do real work on any project (the owner's main ones are Rust/iOS emulators like Continuum): run_command takes any shell command on the project's own computer (preview computer, no keys), internet open while it runs, Rust/Python/gcc/sudo installed, up to 20 minutes. Never put an allow-list back or have the AI send the owner to another tool.
- File writes never ask (write_file, edit_file are noAsk; every change is an undoable version). New settings default to Auto-Run, and an old Ask First setting was switched to Auto-Run once (19 Dec: the owner had to tap Approve for every file). An approval nobody answers in 30 minutes is "later", not "no": the AI leaves that one action out and says it's waiting.
- Before building something new and open-ended, the AI asks 2-4 short questions with suggested answers (19 Dec: "particle simulator" became a falling-sand game without asking). Plan Mode is the switch in the meter beside Send, also on Home for a new app.
- The Canvas is shared by the AI and the owner: the AI may use it as a workspace, but every Canvas step names the card (Added to the Canvas: x.png / Removed from the Canvas: x.png), the step summary counts adds and removes, and the reply says what it added and removed. view_image lets the AI look at its own screenshots without the Canvas.
- The AI's commands don't get Rocket's NODE_ENV=production (it made npm skip devDependencies) or PORT/ROCKET_* (`commandEnv`).
- Chat can write the Roadmap (milestone tools in every chat, also in Plan Mode). Files a command changes on the project's computer are copied back into the project and committed with the reply (not target/, node_modules/ and other build output). Commands run in plain bash with cargo on PATH; the project's computer is woken before every command.
- Each chat keeps its work between messages: the build computer saves the full history (tool calls and results) in `work/<thread>.json` and in rocket-data `threads/<thread>/work.json.gz` (so app updates, which bring a new build computer, keep it) and uses it when the latest 20 owner messages match; Edit, Regenerate or Compact fall back to the chat text. The Context Window shows the last reply's real count split into instructions, rules and notes, chat, work and tool list.
- The context meter shows what the next message carries. The owner expects it never to drop except on Compact/Edit: don't let any change throw away a chat's work.
- I can't run real models or real E2B computers from here: say so, and test with the same shapes in vitest before shipping.
- No limit on a reply's steps or time (owner's choice, 18 Dec); only Stop, the spending limit or 3 broken tool calls in a row end it. A single command still stops after 20 minutes. If a caller sets a limit, the AI says what's done and what's left at it. The AI marks milestones in_progress/done with milestone_status (done needs proof).
- The owner wants a persistent machine. Fly.io Sprites fit: persistent VMs with no duration cap, free when idle, Connectors inject keys so they never land on the machine. Not started: waiting for the owner's go-ahead and a Fly.io token.
- The owner uses the same OneProvider key in other apps, so the daily balance-drop warning can be real.
- One model does everything: no hidden "helper"/cheap model (removed 16 Dec; the owner said no other app has one). The worker falls back to the main model when no `cheap` is sent.
- Steps and thinking: every run shows "Working for Xs" with the AI's thinking streaming in word by word (italic, like Kiro's own chat), tool steps and notes, in a box that keeps the newest line in view; the owner wants to watch it think live, not after; the reply keeps "Worked for …" (`steps`, `worked_ms` saved with the message). Thinking comes from: Claude `thinking: adaptive, display: summarized`; GPT via `/v1/responses` with a reasoning summary (falls back to chat completions if refused); other models' `reasoning_content` read from a copy of the stream. Some models send no thinking at all.
- File picking uses `asCopy: true` from UIKit (`ios/Rocket/Design/DocumentPicker.swift`), the way the owner's Continuum- app does it. Open-in-place doesn't work for a re-signed sideloaded app.

## Open items (as of 16 Dec 2026)
- Build with live thinking: owner to check it on the newest models.
- Build 149: every model (Claude, GPT, Gemini, DeepSeek, GLM, Qwen, Kimi, Grok, MiniMax, MiMo) gets the identity block and the reminder on chat, Plan Mode and Roadmap planning (checked 16 Dec by capturing the requests). Real replies not seen yet: no OneProvider key here. Never frame a fix as for one model.
- Cost: this agent's chat costs more per message as it grows and can't be compacted by hand in Kiro Web. Keep tool calls lean; offer a fresh chat (these notes carry over).
- Owner to check on build 148: adding files to the chat and the Canvas works.
- Offered, not answered yet: rewrite the AI's instructions as a proper senior app engineer (understand before changing, build fully, test, report plainly), keeping the safety rules.
- Waiting on a reference picture for the logo.
