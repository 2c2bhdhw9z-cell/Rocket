# Rocket design spec (quality bar: FreeMilk)

FreeMilk is the **quality bar**, not a template. Rocket matches its level of craft (dark, glassy, calm,
generous spacing, one bright accent, pill buttons, glass sheets) but keeps its own layout details, its own
fuel gauge (never a milk bottle or cup), its own theme selector (never shelves of drinks), and never shows the
names FreeMilk, Kiro or Rocket.

Primary reference is Brett's recording (`brett/`, see `brett/CATALOGUE.md`), then his screenshots
(`brett/home.png`, `theme-picker.png`, `account-sheet.png`), then the website and App Store images.
Measurements are taken from the 1320x2868 frames (440 pt wide, 3 px per pt). Colours come from Brett's
PNG screenshots where possible, because the video is HDR-shifted (about 8% darker and more saturated).

## 1. Measured from the references

| Thing | FreeMilk (measured) |
|---|---|
| Page (dark) | `#000000` |
| Row / composer surface | `#1D1D1D` (video 29-33 grey), hairline `#2A2A2A` |
| Raised card on a sheet | `#2F2F2F` (account rows), `#333234` (Project Details rows) |
| Sheet background | `#232323` (account), `#1A191B` (Project Details), `#242325` translucent (Roadmap) |
| Roadmap card | `#373737`-`#3A3A3A`, translucent, white 6% top highlight |
| Accent (lime/matcha) | `#B8D282` (screenshot; video `#A6CB6B`), text on accent black |
| Primary text | `#EDEDED`; greeting `#D9D9D9` |
| Secondary text | `#8A8A8A`-`#999999`; tertiary `#5B5B5E` (percent label, timestamps `#6B6B6B`) |
| Done green (Roadmap tick) | bright system green, about `#4CD964` |
| Lines changed | `+` `#4CD964`, `−` `#E5484D` |
| Side margins | 18-20 pt |
| Top glass buttons | 44 pt circles / 44 pt tall pills, 8 pt apart, top at 65 pt |
| Home gauge | 75 x 58 pt at x 18, y 205; percent label 12 pt medium, tertiary, beside its bottom-right |
| Greeting | "Hello, Brett", 32 pt semibold, x 31, about 300 pt from top (a third of the way down) |
| Project header | 36 pt icon (radius 9), name 15 pt semibold, chevron.down 11 pt tertiary |
| Thread rows | 40 pt tall, radius 16, 6 pt gaps, text 15 pt regular, time 12 pt tertiary right; "+ New Thread" in accent |
| Bottom bar | segmented glass capsule 200 x 62 pt (two 96 pt segments, selected = dark inner pill + accent icon), New pill 92 x 60 pt in accent, black icon + "New" 16 pt semibold |
| Chat header | back circle 44, project icon 36, 2-segment glass pill (chat / files) 124 x 44, globe circle 44 (accent glyph), play circle 44 |
| Chat text | 16 pt regular, line spacing 4, code spans monospaced on `#1D1D1D` |
| Lines-changed bar | capsule 44 pt, surface, chevron right |
| Roadmap-finished bar | capsule 62 pt, check + "Roadmap finished" 15 pt + accent "More Ideas" capsule 46 pt; a 56 pt chat circle beside it |
| Composer | radius 26, surface `#1D1D1D`, "Type here…" 16 pt tertiary; bottom row: + circle 32, model 14 pt secondary + chevron, small gauge, send circle 44 (accent, 25% when disabled) |
| Allowance popover | radius 24 glass, toggle row, 4 pt progress bars, 12 pt captions |
| Roadmap sheet | glass sheet, top radius 40, inset 9 pt, grabber 36 x 5; cards 336 pt wide, zig-zag offset 54 pt, radius 24, padding 16; picture or 44 pt ultra-light line icon on the left, title 15 semibold, description 14 secondary 4 lines + accent "Read more", pencil/bin circles 34 pt, tick/play circle 34 pt bottom right; dotted 3 pt connector, green under done cards; + circle 58 pt |
| Milestone editor | sheet, accent X circle left, check circle right, 15 pt semibold grey field labels, fields radius 22 on `#2C2C2E`, help text 12 pt |
| Account sheet | inset 10 pt, radius 40, `#232323` glass; Sign Out glass pill (accent text) + X circle; name 28 pt bold, email 14 secondary; rows radius 22 on `#2F2F2F`, 56-64 pt tall, 8 pt gaps; footnotes 13 pt secondary below rows; segmented System/Light/Dark |
| Project Details | small caps section headers 13 pt secondary, rows radius 18 on `#333234`, toggles in accent |
| File browser | monospaced 15 pt names, accent folder icons, hairline `#161616` dividers, 52 pt rows; bottom: branch pill (accent), + circle, "Search files" glass pill |

## 2. Rocket's own design (what the app implements)

### Tokens (`Design/Theme.swift`, `TK`)
- Page: black in Dark, white in Light, tinted in Soft Matcha / Warm Paper. Dark is the reference look.
- `surface` `#1C1C1E` dark / `#F4F4F6` light; `raised` `#2C2C2E` / `#FFFFFF`; `hairline` white 7% / black 6%.
- Text: primary `#EDEDED` / `#111111`; secondary 55%; tertiary 35%.
- Accent: any colour (Settings). New default **Lime `#B8D282`**; presets keep Pink, Coral, Amber, Teal, Sky, Violet, Graphite. Text on the accent is black or white by contrast (existing rule).
- Radii: rows 16, cards 24, sheets 40, composer 26, pills full capsule.
- Type: system font. Greeting 32 semibold; sheet titles 17 semibold; rows 15-16; captions 12-13.
- Glass: iOS 26 `glassEffect` for circles, pills, the bottom bar and the composer; sheets use `.ultraThinMaterial` over black with a white 6% hairline.
- Haptics: `.selection` on segment, theme and colour changes; light impact on primary buttons.

### Home
- Top right: three glass controls: a **fuel pill** (fuel icon + "$37" left this month), **Import** (tray.and.arrow.down), **…** (opens the Settings sheet).
- **Fuel gauge** (Rocket's own, flat): a 56 pt open 270° arc, 5 pt stroke, accent on a 12% track, the percent left inside (13 pt semibold), with "Fuel" and "$X of $Y left" beside it. Orange from 80% used, red at 100%. Brett's rule: no glass, jar, bottle, cup or other skeuomorphic vessel anywhere in the app. The composer uses a 22 pt version without the label.
- "Hello, Brett" 32 pt semibold, a third of the way down.
- Projects (pinned first): header row (badge, name, chevron.down menu: Pin, Rename, Delete), then "+ New chat" in the accent, then the project's latest message row with its time.
- Bottom: glass capsule with **Projects** and **Integrations**, and an accent **New** pill.
- Empty state: a quiet line under the greeting: "Tap New and describe an app. Rocket plans it and builds it."

### New chat (full-screen sheet)
- X circle (accent glyph), "New chat" title, Import circle.
- Centre: a slowly rotating set of capability glyphs (globe, gamecontroller, iphone, server.rack, chart.bar) with a caption.
- Composer: "What do you want to make?", then + (attach/import), the Quick/Guided switch, the mini fuel gauge, and the accent Send circle.

### Workspace / chat
- Custom header (no nav bar): back circle, project badge, glass segmented pill **Chat / Files / Plan / Canvas** (icons), Preview circle (globe, accent glyph), **Roadmap** circle (map).
- Owner messages: right-aligned surface bubbles, radius 20. AI replies: plain 16 pt text, no bubble.
- Tool lines monospaced 12 pt tertiary; "Worked for 0:12" footer.
- Event rows: outlined capsule ("5 milestones added to roadmap").
- Milestone banner: surface card with "ROADMAP MILESTONE" caps + title + chevron.
- Composer: glass, radius 26: + circle, field, **context meter** (a 22 pt ring showing memory used up to the 120k summing-up point; tap → popover with the breakdown, "Sum up now" and "Continue in a new chat"), mini fuel gauge, Send.
- Roadmap finished: capsule bar with tick, text and accent "More Ideas".

### Roadmap (always dark)
- Sheet over the chat, chat dimmed behind; grabber; cards per the measurements above; Rocket tints the open milestone's card with the accent at 18%; play circle in the accent until done, then a green tick.

### Files
- Monospaced list from GitHub (Contents API on the project branch), accent folder icons, hairline dividers; file view is monospaced text; bottom: branch pill, "Search files" field.

### Integrations (tab)
- Large title "Integrations", sections: BUILT IN (GitHub with login, Supabase), MCP SERVERS (+ Add MCP server), WEB APIS (+ Add web API), SKILLS (+ Add skill, Built-in skills with count, footnote), ON THIS IPHONE (Calendar, Photos, Reminders, Contacts with switches).

### Settings (sheet from "…")
- Glass sheet inset 10 pt, radius 40: Sign out pill + X circle; name 28 bold + "@login · GitHub".
- Rows radius 22: GitHub account (logo, status, accent pill), Keys (OneProvider, E2B), Monthly cap (value), Build computer (status), Models, **Appearance** (System/Light/Dark segmented + "Look" → theme selector), Supabase, Signing, Privacy (accent link), Version.

### Theme selector (Rocket's own: "Look")
- Glass sheet, title "Look" 28 bold, caption "THEME AND COLOUR".
- Horizontal carousel of large glass swatch cards (180 x 300, radius 28): each card is a live mini-preview of Home (page colour, flat fuel arc, "Hello", two rows, New pill) in the current accent; the selected card has a 3 pt accent ring and a tick; snapping, `.selection` haptic.
- Colour: one row of circles (presets + Custom with Apple's picker), selected ring, live update everywhere.

## 3. Comparisons
`docs/design-refs/compare/*.jpg` put a reference on the left and Rocket on the right. They are a quality
bar check (spacing, hierarchy, contrast, materials), not a pixel match.
