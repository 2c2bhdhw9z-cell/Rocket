# Rocket's look

The owner's bare-minimum standard is the iPhone apps of Claude, Gemini, Grok, Freebuff and FreeMilk (screenshots sent on 14 Dec 2026). Rocket follows their patterns but keeps its own mark and words. None of those names appear inside the app.

## Layout

- **Tab bar** (native iOS 26 Liquid Glass `TabView`): Home, Apps, Connectors. A project opens on top of its tab and hides the tab bar.
- **Home**: your picture top left (opens Settings), the fuel pill top right. In the middle: the Rocket mark, "What are we building?" and one pill (Continue the last app, or Bring in a project). At the bottom: idea chips, then the chat box.
- **Apps**: large title, a glass pill with Search and New. A two-column grid of app previews, pinned first. Hold a card for Pin, Rename and Delete. Empty: a row of tiles, "Make your first app", New app.
- **Connectors**: large title. Groups: Built in (GitHub, AI models, Build computer, Supabase), Connectors, Web services, Skills, On this iPhone (two rows, the rest under More).
- **Settings** (sheet): close on the left, centred title. Your account card, the fuel card, then short groups of rows that each open a page (Appearance, Notifications | Keys, GitHub, Build computer | Allowed tools, Backup). Sign out and Delete all my data at the bottom.
- **First launch**: Welcome (three fanned app screens, the promise, Continue with GitHub pinned at the bottom, Use a token instead in a sheet), then Your keys and Hard limits. Each step has a pinned title and a pinned main button.
- **Project**: back, the app's name and status, Roadmap and the menu; under them a glass strip with Chat, Preview, Plan, Canvas and Files.

## Pieces (`ios/Rocket/Design`)

- `RocketKit.swift`: `RocketMark` (drawn in code, pink like the icon's play button), `AvatarButton`, `TabTopBar` + `.tabHeader`, `RKGroup` / `RKRow` / `RKDivider` / `RKFootnote`, `TileRow` / `RKEmptyState`, `CompactCapsuleStyle`, `FuelPill`, `FuelCard`.
- `Theme.swift`: `AccentButtonStyle` (solid capsule: white on dark, black on light), `SecondaryButtonStyle` (soft grey capsule), `PillButtonStyle` (small).
- `PageHeader.swift`: `.pageHeader(title, leading:, trailing:, inline:)`. Large for pushed pages, inline for the Settings sheet.
- `Kit.swift`: colours (`TK`): black page, `surface` grey cards on the page, `raised` cards on sheets, 0.5 pt hairlines.

## Rules

- Black page in dark mode. Cards are grey with a hairline, radius 24. Rows are at least 54 pt tall.
- Plain outline SF Symbols for icons, in the text colour. No coloured tiles, except the lit tile in empty states and the Rocket mark.
- One solid button per screen at most. Everything else is grey or plain text.
- Status words go on the right of a row in grey. Orange means it needs you, green means saved.
- Text sizes go through `tkFont` so they follow the iPhone's text size.
