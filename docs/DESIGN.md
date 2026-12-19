# Rocket's look

The owner's bare-minimum standard is the iPhone apps of Claude, Gemini, Grok, Freebuff and FreeMilk (screenshots sent on 14 Dec 2026). Rocket follows their patterns but keeps its own logo and words. None of those names appear inside the app.

## Layout

- **Tab bar** (native iOS 26 Liquid Glass `TabView`): Home and Apps. A project opens on top of its tab and hides the tab bar. Connectors has no tab (the owner removed it, 18 Dec): it opens from the + menu in every message box (Photos, Files, Camera, then Connectors) as a sheet, and from Settings as a page.
- **Home**: your picture top left (opens Settings), the fuel pill top right. In the middle: the Rocket logo (hovering gently), "What are we building?" and one pill (Continue the last app, or Bring in a project). At the bottom: the chat box. No ready-made idea buttons (the owner turned them down on 14 Dec).
- **Apps**: large title, a glass pill with Search and New. A two-column grid of app previews, pinned first. Hold a card for Pin, Rename and Delete. Empty: a row of tiles, "Make your first app", New app.
- **Connectors** (sheet from the + menu, or Settings › Connectors): only services, laid out like Claude's and Grok's connector directories. A search field, category chips (All, then Fly.io's categories), Connected (logo, name, "Connected as …"; tap for a sheet with Manage or remove in Fly.io), then every connector with its logo (`ConnectorLogo`, pictures in Assets › ConnectorLogos from Fly.io's catalog; colour logos on white, one-colour marks in the text colour, a letter when there's no picture), a one-line description and a Connect pill. The list is Fly.io's connector catalog read by Rocket's computer (`GET /connectors`). Connect opens Fly.io's page for that service (`setup_url`, already pointed at the `rocket` Sprite); coming back reloads the list.
- **Settings** (sheet): close on the left, centred title. Your account card, the fuel card, then groups of rows that each open their own page: Appearance, Notifications | AI providers, Connectors, Skills, On this iPhone | GitHub, Build computer (and Supabase only when a token was saved before; Supabase is a connector now) | Allowed for 24 hours (only when something is), Backup. Then Sign out and Delete all my data. Every one of these is its own page (owner, 19 Dec: "everything separate").
- **AI providers** (Settings): the fuel card, OneProvider (built in; tap to change the key), Connected through Fly.io (each provider's model count), Add a provider (Fly.io's AI providers with logos and Connect), More providers (OpenRouter, DeepSeek, xAI, Groq, Qwen, NVIDIA, SambaNova, Chutes, Requesty, Hyperbolic, Vercel AI Gateway, and Other provider: Rocket copies the address and opens Fly.io's custom connection page, where the key is pasted), Refresh models. Any custom connection that answers with a model list counts as an AI provider by itself. Their models join the model menu as `fly/<connection>/<model>` and say "via Anthropic" (or "Anthropic direct").
- **Skills** (Settings): Add a skill, Yours, Built in (name and description). **On this iPhone** (Settings): every phone switch and Notifications. **Build computer** (Settings): status card, then Where (Fly.io), Size, Room, System and which Rocket it runs, and Reconnect. No E2B credit, Pause or Refresh models on the Fly.io computer.
- **First launch**: Welcome (three fanned app screens, the promise, Continue with GitHub pinned at the bottom, Use a token instead in a sheet), then Your keys and Hard limits. Each step has a pinned title and a pinned main button.
- **Project**: back, the app's name and status, Roadmap and the menu; under them a glass strip with Chat, Preview, Plan, Canvas and Files.

## Pieces (`ios/Rocket/Design`)

- `RocketKit.swift`: `RocketMark` (the logo, drawn in code; picture in `docs/rocket-logo.png`), `AvatarButton`, `TabTopBar` + `.tabHeader`, `RKGroup` / `RKRow` / `RKDivider` / `RKFootnote`, `TileRow` / `RKEmptyState`, `CompactCapsuleStyle`, `FuelPill`, `FuelCard`.
- `EffortBar.swift`: the effort bar. Real space, no purple or pink: a near-black sky, stars in three depths that streak faster with more effort, Earth's edge with a thin blue atmosphere line at the bottom, and the drawn rocket at the chosen level with its exhaust trail running down. Off parks the rocket on Earth's edge with the stars still. `EffortMeter` (the pill's small gauge) uses the flame's orange-to-yellow. The model pill is only the model's picture. Purple/pink gradients are out (the owner calls them AI slop, 18 Dec).
- `Theme.swift`: `AccentButtonStyle` (solid capsule: white on dark, black on light), `SecondaryButtonStyle` (soft grey capsule), `PillButtonStyle` (small).
- `PageHeader.swift`: `.pageHeader(title, leading:, trailing:, inline:)`. Large for pushed pages, inline for the Settings sheet.
- `Kit.swift`: colours (`TK`): black page, `surface` grey cards on the page, `raised` cards on sheets, 0.5 pt hairlines.

## Rules

- Black page in dark mode. Cards are grey with a hairline, radius 24. Rows are at least 54 pt tall.
- Plain outline SF Symbols for icons, in the text colour. No coloured tiles, except the lit tile in empty states and the logo.
- The logo is the pink rocket with the dotted flight path. The first cartoon rocket (tilted clip-art with an orange flame) was turned down on 14 Dec: don't go back to that style.
- One solid button per screen at most. Everything else is grey or plain text.
- Status words go on the right of a row in grey. Orange means it needs you, green means saved.
- Text sizes go through `tkFont` so they follow the iPhone's text size.
