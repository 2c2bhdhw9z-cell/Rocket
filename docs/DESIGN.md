# Rocket's look

Redone from scratch on 25 December 2026 (the owner approved it that evening). The bar is Claude Duet and Murmur: dark and calm, floating glass controls, thin line icons, one accent, almost nothing on screen that isn't yours. A slight space theme, never more than that.

## Rules

- **One quiet line.** A warning sits where it matters, as one line (`DockNote`, `QuietNote`, `PageNote`). No banners, dashboards or cards that shout.
- **"Needs you" only when a question is really open.** Never "Idle" or "Needs input". Finished says Done, stopped says Stopped.
- **One solid button per screen at most.** The rest is glass, a soft capsule or plain text.
- **The rocket is a rocket ship.** Only the real artwork (`Ship`, `Earth`, `RocketBadge`, the launch). Never drawn in code, never a firework, and Earth is never black.
- **Names say what a thing is.** See `Naming` in RocketCore: never the start of the prompt.
- Text goes through `tkFont`, so it follows the iPhone's text size. Taps are at least 44 points.
- Everything works in light and dark, with Reduce Motion and with VoiceOver.

## Layout

- **One screen** (`App/Shell.swift`): the app you're working on, or a new one. The menu button (top left) slides in your apps; the app's name is in the middle and opens everything about it (`AppSheet`); fuel and settings are on the right.
- **Your app** (`Features/Workspace/ProjectScreen.swift`): Chat, Plan and Canvas in a glass bar at the bottom, with a round Preview button beside it. The roadmap lives in Plan. The code is behind the app's name (`CodeSheet`), because the owner doesn't read it.
- **Canvas** (`CanvasTab.swift`, `CanvasThing.swift`): show Rocket instead of explaining. One page: what the app is, its own screens in a row, then a wall under "How it should look" and "How it should work". It lays itself out (`CanvasWall` in RocketCore, tested on its own); nothing is ever dragged or tidied, and there's no board to get lost on. A thing grows out of its place, a finger draws on it, and the drawing goes to the chat with the words. One line under it says what Rocket took from it, and nothing claims to be there or to be used when it isn't. In the chat, what Rocket put on the Canvas shows as its picture.
- **A new app** (`App/NewAppScreen.swift`): the ship above the Earth, one question, the message box.
- **Settings, connectors, fuel, the model** are sheets. Settings' own pages push inside the sheet and keep the swipe back.

## Pieces (`ios/Rocket/Design`)

- `Theme.swift`: colours (`ground`, `card`, `raised`, `ink`, `soft`, `faint`, `need`, `good`), the accent (Flare by default, Ember and Orbit) and light/dark.
- `RocketKit.swift`: groups and rows (`RKSection`, `RKRow`, `RKChoices`, `RKFacts`), glass circles and pills, notes, full pages.
- `PageHeader.swift`: the header of every sheet and page.
- `ShortSheet.swift`: sheets as tall as what's in them, flush with the bottom and both sides. Open them with `shortSheet(item:)` or `shortSheet(isPresented:)` and end what's in them with `fitSheet()`. Never `sheet` with `presentationDetents`: iOS floats those above the bottom edge and what's behind shows underneath.
- `ConnectorLogo.swift`: a service's own logo on a white tile, the same tile for all, in light and dark. Never a letter, never a drawn stand-in. The logos live in `ios/tools/logos`; put one there and run `ios/tools/logos.mjs`. With `--check` it lists the services Fly.io has added since that still need one.
- `Icons.swift`: Rocket's own icons, `Image(ic: "send").icon(24)`. They are symbols in Assets › Icons, all from one list in `ios/tools/icons.py` (24-point grid, one 1.6-point line, round ends). Change them there and run it.

## The launch (`ios/Rocket/Launch`)

6.5 seconds, drawn live with Metal, once each time Rocket opens fresh. One camera climbs from the launch site and its height decides everything: the sky goes from blue to navy to black, the clouds drop away with the Earth, the Earth rounds off. The engine eases off and stops as the ship leaves the air (3.75 to 4.5 s); after that only its nozzles glow. No smoke in space. The scene melts into the app from 5.55 s while the bars slide in.

- `LaunchShot.swift`: the numbers for every moment. `Launch.metal`: the shaders. `LaunchScene.swift`: the drawing order. `LaunchView.swift`: when it plays, the tap to skip, and how the app comes in (`launchBar`, `launchBody`).
- iOS's own launch screen shows the launch's first picture (`LaunchFirst`), so the start has no seam.
- Tap anywhere to skip. It doesn't play with Reduce Motion, sideways, or when Rocket was opened by a link.
- It times itself on the phone and draws the clouds coarser if it has to.
- The scenery in `Resources/Launch` is packed by `ios/tools/launch-pack.mjs`.
- To look at one moment: `-demo -launch -launch-at 3.2`.

## Pictures of every screen

`Build iOS` › Run workflow on a branch, with `pictures` set to `all` or to names from `ios/RocketUITests/ScreenshotTests.swift`. They land in the job's log as a tar in base64 (lines starting with `PIC`).
