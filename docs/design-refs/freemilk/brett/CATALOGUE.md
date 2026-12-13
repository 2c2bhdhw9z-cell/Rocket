# Brett's FreeMilk screen recording (primary source)

Source: Brett's own 82 s iPhone recording, 1320x2868 (iPhone Pro Max, 440 pt @3x), 120 fps.
The 104 MB file stays on the box at `/workspace/fm-brett.mp4` and is not committed.

- `frames/f-NNN.jpg`: 2 fps, 600 px wide (frame N is at (N-1)/2 seconds)
- `scenes/s-NNN.jpg`: scene-change frames (ffmpeg `select='gt(scene,0.08)'`)
- `key/*.jpg`: full-resolution grabs of each screen, downscaled to 660 px
- `home.png`, `theme-picker.png`, `account-sheet.png`: Brett's full-res screenshots (true colour; the video is HDR-shifted)

| Time | Screen | Key frame |
|---|---|---|
| 0.0 s | iOS Control Centre (start of recording) | f-001 |
| 0.5-1.5 s | **Home**: black page, streak/gift/... pills, matcha cup gauge "64%", "Hello, Brett", project RetroEmu with "+ New Thread" and a thread row, Threads/Integrations capsule, lime **New** | key/home.jpg |
| 2-4 s | **Chat** (RetroEmu): header back, project icon, chat/folder segmented glass pill, globe, play; markdown reply; "Worked for 0:12"; sponsored card; "+2,304 −448 lines changed" bar; **Roadmap finished + More Ideas** bar | key/chat.jpg |
| 4-10 s | **Roadmap board**: dark glass sheet over the chat, grabber, zig-zag cards (picture with paperclip or line icon, title, grey description, lime "Read more", pencil/bin circles, green tick), dotted green connector, round + at the end | key/roadmap-top.jpg, roadmap-mid.jpg, roadmap-end.jpg |
| 10-12 s | **New Milestone** sheet: lime X, title, grey check; fields Title ("What to build"), Icon ("e.g. stopwatch" + help text), Description | key/new-milestone.jpg |
| 14.5-15.5 s | **Milestone** editor: same fields filled, plus a Status row ("Done") | key/milestone-edit.jpg |
| 15.5-37 s | Roadmap board, long-press drag to reorder (lifted card with shadow) | key/roadmap-drag.jpg |
| 37.5-39.5 s | Chat again | key/chat-bottom.jpg |
| 39.5-42 s | **File browser**: monospaced folder list with lime folder icons and hairline dividers; bottom: lime "main" branch pill, + circle, "Search files" pill | key/files.jpg |
| 42.5-46.5 s | **In-app browser**: "Start Browsing" glass panel with site tiles; ... menu (Hide Browser, Close Browser, Landscape, Desktop); "Reference on page" bar | key/browser.jpg, key/browser-menu.jpg |
| 47-52 s | Chat | |
| 52.5-54.5 s | **Project Details** sheet: PROJECT (Repo Type, Roadmap toggle, Integrations, Skills, API Keys, Artifacts), WORKSPACE (+ Add Folder…), PERMISSIONS (Use Without Asking, Bypass Permissions this project / this thread) | key/project-details.jpg, key/project-details-2.jpg |
| 55.5-56.5 s | Home | |
| 57-82 s | **New Chat**: X, "New Chat", globe; rotating capability glyphs (GitHub, HTML, JS, Python, C++, Markdown, image, Swift) with a caption; composer "Type here…", + circle, model name with chevron, small bottle gauge, lime send | key/new-chat.jpg |
| 59.5-60 s | **Model menu** popover: "Free Models", STANDARD / THIRSTY sections, tick on the selected one | key/model-menu.jpg |
| 61-62 s | **Allowance popover** (from the bottle in the composer): Plan Mode toggle, "All Models overall allowance 64% left" bar, "Thirsty Models allowance 0% left", "Resets to 100% tomorrow at 7:00 PM" | key/allowance-popover.jpg |

Not in the recording: an Integrations tab, a context meter, or a colour picker. Brett's screenshots add the
theme picker (shelves of drinks) and the account/settings sheet opened from "...".
The **Roadmap board is in this recording** (4-37 s); it's the only Roadmap reference that exists.
