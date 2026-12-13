# Rocket Master Plan, version 14 (final)

Checked against each company's own pages on 29 November 2026. Nothing has been built or set up yet.

## How to use this plan

Give this whole file to the AI builder you use (Part 8 says how). Part 10 has the prompts to paste.

## What changed since version 14 (third stress test, owner-only fixes)

- Keys are split across two E2B projects, the Supabase token stays on the phone, and the build computer's reach is narrowed (Part 5B, rules 1, 2, 3, 3b).
- Honest costs, a planned pause instead of a risky hour handover, and clearer GitHub, Android and iPhone-signing steps. The full list is in docs/PLAN_CHANGES.md.

## What changed since version 13

- **Only things that work with Rocket:** every skill and integration is checked against what Rocket can actually do. Each one shows **Works**, **Works partly** (with what won't work) or **Can't be used** (with the reason, and no Add button) (Part 3, Step 9).

## What changed since version 12

- **The Integrations screen is laid out like FreeMilk's,** as its own tab: built-in connections, MCP servers, web APIs, skills (with built-in skills), and things on your iPhone like Calendar and Photos (Part 3, Step 9).
- **Built-in skills** come with Rocket, grouped by the kind of project they're for, and are on in every project unless you switch them off.
- **On this iPhone:** the AI can use your calendar, photos and other things on the phone when you switch them on.

## What changed since version 11

- **Skills** (was missing): packs of know-how the AI picks up when a job needs them, in the same open format Claude Code, Kiro and other AI tools use, so their skills work here too (Part 3, Step 9).
- **Integrations** (was missing): connect outside services through MCP (the common standard for plugging tools into AIs) or any web API, with every action that changes something asking first (Part 3, Step 9).
- Already in the plan under other names: Rules (like Kiro's steering) and Helpers (like Kiro's hooks).

## What changed since version 10 (second stress test, all checked)

- **Two security holes closed:**
  - The preview's dev server must run a patched Vite (a critical bug published on 10 Nov 2026 let attackers run their own code on it), and it only answers for E2B addresses. Canvas files now open on a separate, sealed inspector computer.
  - Each app's AI-written database changes now run as that app's own database login, so they can't break out and touch other apps.
- **Keys are stored as locked E2B Secrets** (the free plan includes 10). E2B adds them to Rocket's requests on the way out, so they're never inside a computer, even while it sleeps, and builds can carry on by themselves.
- **The AI can't change Rocket's own machinery.** It can't write the save history's settings, GitHub's workflow files or your Rules. Everything it writes is labelled as its own, so an instruction planted in a file can't become an order.
- **Lock Screen approvals ask for Face ID**, and each one works only once.
- **OneProvider now matches its own docs:** keys last up to 90 days (Rocket warns a week ahead), the right address for Rocket's AI library, and its two kinds of "429" error are told apart.
- **Saving to GitHub reworked** so it stays fast as chats grow, and only one build computer can save at a time.
- **Real tests:** every checklist item has a test you see before building, and Quick Build gets a short checklist too.
- **Hard spending limits** are set at OneProvider and E2B themselves.
- **Notifications are described honestly:** as reliable as iOS allows.
- **Smaller fixes:** the previews' own 1-hour limit, the publishing address, logins for your apps, the Canvas with many files, undo with databases, forks and the Roadmap, and the iPhone build machine (macOS 26 with Xcode chosen explicitly).
- **One correction to the stress test:** it said to plan for 20 Android phones. Google's newest post (November 2026) raised the limit from 20 to 50, and its older pages weren't updated, so 50 stays.

## What changed since version 9 (fixes from the stress test)

- **Long builds and keys:** when a build computer hands over after an hour, it passes your keys straight to the new one. If one ever crashes while your phone is locked, the build pauses and Rocket tells you to open it.
- **GitHub sign-in:** only your phone renews the GitHub sign-in, so the phone and the build computer can never log each other out.
- **Saving to GitHub:** one writer at a time, saves bundled together, and separate files, so changes are never lost and GitHub doesn't slow Rocket down.
- **Canvas files:** every version gets its own stored name, a new storage batch starts every 900 files, and downloads work on iPhone.
- **Sharing in:** "Copy to Rocket" from the share sheet replaces the separate Share extension, which your certificate may not be able to sign.
- **Long chats:** summing up happens at 120,000 tokens at most, so chats with big models never get slow or expensive. The context meter fills to that point.
- **Apps with logins:** fixed how their database permissions work.
- **Build details:** previews, published apps, the Canvas tools and the iPhone build machine are set up the way those tools actually need.

## What changed since version 8

- **The Canvas** (new): an endless board in every project where you put anything (files, .ipa, .apk, PDFs, pictures, notes, links). The AI can look inside all of it and use it, and it keeps the project's extra memory there. It's Rocket's own design, going further than MAIPA-G's Workstation (Part 3, Step 8).
- **Notifications:** built Rocket's own way, going further than MAIPA-G: real checklist progress in the Dynamic Island, answers and approvals straight from the notification, a check-in when iOS stops the banner early, and real push if you ever get an Apple push key (Part 4, piece 1).
- **Long chats** (was missing): when a chat gets long, Rocket sums up the older part by itself and keeps going, without losing decisions or instructions (Part 3, Step 4, and Part 5K).
- **Context meter** (was missing): a small meter in every chat that shows how full the AI's memory is, matched to FreeMilk's (Part 3, Step 4).
- **Continue in a new chat:** one tap starts a fresh, short chat that carries on from a long one (Part 3, Step 4).

## What changed in version 8

- **Colour:** you pick any colour you like in Settings, separately from the theme, in a clean picker like FreeMilk's (Part 2). There are no open questions left.
- **Built by any AI builder,** one build step at a time (Part 8).

## What changed in version 7

- **No website, ever.** Rocket is a real iPhone app, written fresh in Apple's own SwiftUI. A real Android app comes after the iPhone app works.
- **A separate project.** Nothing is copied from MAIPA-G, and MAIPA-G stays exactly as it is.
- **Netlify and Supabase are gone** for Rocket itself, and so is the Netlify credit problem. Rocket needs only three things, and you already have all three:
  1. GitHub
  2. your OneProvider key
  3. E2B
- **Your stuff** lives on your phone and in private GitHub repositories. Your keys stay in the phone's Keychain.
- **Your own build computer.** A small computer at E2B runs Rocket's brain: it talks to the AI and does the building. Builds keep going when the phone is locked, and the Android app will use the same build computer.
- **Published apps** go on GitHub Pages, which is free.
- **Friends** each use their own GitHub, AI key and E2B account. Without a server there's no safe way to share your balance, so they can never spend yours.

---

## Your choices (29 Nov 2026)

1. Custom AI connections: **only you**. This now happens on its own, because each phone holds only its owner's keys.
2. Repository: **public for now**. It goes private if Rocket is ever released (Part 9).
3. Web address: **none**. Rocket isn't a website.
4. Supabase sleeping: **a tiny check-in every few hours**. It now only matters for apps that have their own logins (Step 5).
5. Spending cap: **any amount you set**, changeable any time.
6. Rocket builds **apps with their own logins and saved data** too.
7. **No other Supabase projects**, so the free places are available.
8. Your apps' data: **one shared free "rocket-apps" project**, set up only when the first app that needs it is built.
9. **FreeMilk's Roadmap** is in (Part 3, Step 2).
10. Roadmap look: **exactly like FreeMilk's**, in your chosen colour (choice 15).
11. The Roadmap lives **like FreeMilk's**, as a panel that slides up over the chat.
12. Card pictures: **like FreeMilk's**. The AI makes them by itself when it writes the Roadmap.
13. **No website, ever: an iPhone app and an Android app only.**
14. **A fresh, separate project: a native SwiftUI app on iPhone, and a native Android app later.**
15. Colour: **any colour you like**, picked in Settings separately from the theme, **in a clean picker like FreeMilk's.**
16. Notifications: **they work on your phone**, built Rocket's own way. They're as reliable as iOS allows, so some can arrive late.
17. **The Canvas is in:** an endless workspace per project for any file, which the AI can see and use, and which holds extra project memory.
18. Keys at E2B: **stored as locked E2B Secrets**, so builds carry on by themselves.
19. Notifications: **no extra push service**, because you didn't want more services.
20. Previews: **public but locked down**, so live updates and Open in Safari keep working.
21. **Skills and integrations are in**, with an Integrations screen laid out like FreeMilk's (Part 3, Step 9).

---

## Part 0. Who it's for

- Rocket is mainly your own tool. A few friends may use it on their own phones, with their own accounts. No public launch is planned.
- AI use is the main cost: roughly $100-$250 a month while you build actively (less on a mid model, more on a top one), plus about $15-$20 a month of E2B once the $100 free credit is used up (about 6 months). GitHub and Supabase stay free at your size. These are modelled figures until build step 5 measures them.
- It's still built so it could go public later without starting over (Part 9).

---

## Part 1. The core idea

Kiro's step-by-step way of building, rocket.new's instant live preview, and FreeMilk's calm look and Roadmap, as a real app on your phone.

- **Any AI key from anywhere**, starting with your OneProvider key. Safety rules are in Part 5E.
- **The Roadmap from FreeMilk:** one board of cards per project, each card one piece of the app, built one at a time.
- **Simple enough for anyone,** but for adults (18 and over), because several AI companies require it.
- **Its own allowance meter:** a small fuel gauge, not a copy of FreeMilk's milk bottle.
- **Auto-Run or Ask First,** like Kiro's Autopilot and Supervised modes.
- **The names Kiro, rocket.new and FreeMilk never appear inside the app.** Rocket is the app's own name.
- **Every project is yours:** it lives in your own GitHub account, and you can download any project as a ZIP.

---

## Part 2. Design rules (the FreeMilk standard)

1. One clear focus per screen.
2. Thread-first: pinned projects, fork any reply, and one rounded chat bar at the bottom. The bar holds the attach/mark-up screenshot button, the Quick/Guided switch, and a mini fuel gauge next to Send.
3. A glanceable fuel gauge instead of token tables.
4. **A real iPhone app:** Apple's own controls, sheets, glass materials, the system font, gentle vibrations on taps, and swipe-back everywhere.
5. Beginners see chat, preview and simple buttons. Code, plan files and key settings are one tap away.
6. **Easy to tap and read:** every button at least fingertip-sized, and text that grows with the iPhone's text-size setting.
7. **Nothing is lost by accident:** deleting something, or going back to an older version, either asks first or shows an Undo button for 5 seconds.
8. **Plain-English problems:** never show error codes. Say what happened and give one button, like "Try again".
9. **Builds keep going when the phone locks** or the app is closed. A progress banner shows in the Dynamic Island, a notification says when it's done, and coming back shows exactly how far it got.
10. **Only show buttons that work.** Nothing greyed out as "coming soon".

**Theme and colour are two separate choices**, both in Settings → Appearance:

- **Theme:** Light, Dark, Automatic (follows the phone), Soft Matcha or Warm Paper.
- **Colour:** any colour you like. It's used for "Read more", the play buttons, More Ideas, the Send button and everything else that's pink on your FreeMilk board.

**The colour picker is kept clean, like FreeMilk's:**

- One calm panel with lots of space and nothing you don't need.
- A row of about 8 ready-made colour circles. Tap one and a tick shows on it.
- The last circle is **Custom**. It opens Apple's own colour picker, so any colour works, including the exact pink you use in FreeMilk.
- A small live preview at the top shows a Roadmap card, "Read more" and the Send button in that colour, so you see it before you leave.
- The colour changes everywhere at once, with no restart.
- Rocket makes the softer shade for the tinted card itself, and picks black or white text on top so it always stays readable.
- At build step 1, the builder matches the picker to your screenshots of FreeMilk's theme picker.

---

## Part 3. How it works for you

### Step 1: First launch and Home

- **First launch, once:**
  1. Sign in with GitHub.
  2. Paste your OneProvider key and your E2B key. Both go into the phone's Keychain.
  3. Set your monthly spending cap. No AI runs until it's set. Rocket suggests $50 to start, and the builder role starts on a mid-priced model (a top model is opt-in per job).
  4. Set two hard limits at the source, with tap-by-tap steps: a spend limit on your OneProvider key (it is a total for the key, not a monthly one, so Rocket's own monthly cap is the real monthly control), and a spending limit in E2B's console, set above Rocket's share for E2B so Rocket's own stop always fires first. Then even a bug in Rocket can't spend more.
- **Coming back after a re-install:** if you sign in and rocket-data already exists, Rocket shows "Welcome back: enter your OneProvider and E2B keys again". It never re-creates rocket-data or resets your cap.
- **OneProvider keys last up to 90 days**, and you can extend them in OneProvider's cabinet. Rocket warns you a week before yours runs out, and says so plainly if it has.
- **Home:** one prompt bar, "What do you want to make?", with buttons to attach a screenshot or import a ZIP or GitHub project.
- A switch inside the bar: **Quick Build** just does it, for small things. **Guided Build** plans first, for real apps.
- Fuel gauge at the top. Pinned and recent projects below.

### Step 2: The Roadmap (exactly like FreeMilk's)

**What it is**

- Each project has one Roadmap: a list of cards called **milestones**. Each milestone is one piece of the app, small enough to finish in one chat.
- The Roadmap belongs to the project, not to a chat, so it stays however many chats you start.
- It's where decisions live. If something changes while building, the card is edited.

**How it looks**

- A full-height dark panel slides up over the chat, with the chat blurred behind it. Like FreeMilk's, it's always dark.
- Cards zig-zag left and right down the screen, joined by a dotted path that turns green under finished cards.
- Each card has:
  - a thin line drawing of one object
  - a short title
  - a grey description cut off after 4 lines, with "Read more" in your colour
  - pencil and bin buttons
  - a round button at the bottom right: **a play button in your colour** until the milestone is done, then **a green tick**
- The card the open chat is working on is tinted with your colour.
- A round **+** adds a card by hand.
- With no cards yet, it says: "No milestones yet. Ask in Guided Build, or tap + to add one."
- Everything pink or warm on your FreeMilk board is your colour setting there. In Rocket it's your Rocket colour. Text stays white and done stays green.

**Opening it:** tap the word "roadmap" in a chat line, tap "Roadmap finished", or choose it from the project's menu.

**Making the Roadmap**

- In Guided Build, describe the app. The AI looks around, asks you questions, then writes the cards.
- While it plans, the AI has no tool that can change code. It can only read and write cards.
- Each time it adds cards, the chat shows one small line, like "5 milestones added to roadmap". Tap "roadmap" to open the board.
- Every description says what the milestone does, what you'll see, what "done" means, and what the app must not fake.

**Building a milestone**

- Tap play on a card. Rocket opens a chat for just that milestone, and tapping play again later reopens the same chat.
  - Guided Build: that chat first writes the milestone's 3-part plan (Step 3), then builds it.
  - Quick Build: it shows a short checklist of 1 to 3 items, each with its test, then builds.
- That chat shows a "ROADMAP MILESTONE" banner with the card's title, and a strip in your colour above the chat bar with its description.
- **One milestone builds at a time in each project.** Another play waits its turn, and its chat says so.
- **A card turns green only when it really works.** Rocket turns it green itself, after every checklist item passed its checks and the work is saved. The AI can't mark its own work done. Every checklist item has a real test that you see when you approve the plan. Older green cards are tested again after later milestones, and one that starts failing is flagged. A card only turns green for work on the main version of the app, not on a fork.

**Changing your mind**

- **Tap a green tick:** the card goes back to not started. The code isn't touched, and Undo shows for 5 seconds.
- **Undo a milestone's changes:** hold a green card and tap "Undo this milestone". Every save is labelled with its milestone, so this is a real undo. Rocket explains what will change, asks, does it, and checks the app still works.
- **Pencil** opens a small "Milestone" panel: Title, Icon, Description and Status.
- **Bin** removes the card, with a 5-second Undo. Its chat and code stay.
- **Hold and drag** to change the order.

**When every card is green:** the chat that finished the last card shows "Roadmap finished" with a **More Ideas** button in your colour. It starts a new planning chat that suggests the next milestones.

**Card pictures (like FreeMilk)**

- When the AI writes the Roadmap, it makes pictures by itself for the cards about how a screen looks, taped on with a paperclip. You don't tap anything, and not every card gets one.
- The AI describes the screen, and an image-making AI draws it. Your OneProvider key includes image models, so nothing new is needed.
- The picture model is fixed to one model and quality by default. At most one picture per screen card is drawn automatically, and a changed card shows "Redraw" instead of redrawing by itself. Before a Roadmap is written, Rocket shows the likely cost ("about $0.40 for pictures"). Each picture reserves a fixed maximum against your cap and settles from the real usage. The real cost is measured at build step 4 and shows on the fuel gauge.
- A picture is only a sketch: the description always wins. If the description changes, the picture is marked out of date.

**Where it's kept:** in your private rocket-data repository on GitHub, not inside the app's own code. The ZIP download includes a copy.

**About FreeMilk's description:** the card fields, the three states, and the problems it found came from FreeMilk's own data. The sizes are guesses: at the Roadmap build step, the builder matches them to your FreeMilk screenshots.

### Step 3: Guided Build, a 3-part plan for each milestone

- When you tap play in Guided Build, that milestone gets three documents: What It Does, How It Looks & Works, and Build Checklist. You approve each one before the next is written.
- **Fix-a-problem plans** use: What's wrong, What should happen instead, What must not change.
- **Every checklist item says what it will change and how Rocket will check it worked.** It's ticked only when that check passes.
- **Run Next Step** does one item. **Build All** does them all on your build computer, ticking boxes live. If an item fails, Rocket tries once more, then stops and explains.
- When the last item passes, the card turns green.

### Step 4: The workspace

- Four tabs at the top: **Preview, Chat, Plan and Canvas** (Step 8).
- **Preview** shows the app you're making, live, inside Rocket, with an "Open in Safari" button.
- **Plan** shows the open milestone's plan and checklist.
- **Point & Change:** tap or circle anything in the preview and say what to change.
- **Auto-Run or Ask First** switch.
- **Rules:** saved once and used on every request, for example "big readable buttons".
- **Helpers** (version 2): small checks that run after each item or once a day. They report, but never delete or publish.
- **Restore points and forks** work like save points in a game. Forking a chat also copies the app at that moment.
- **Code view** stays hidden until you ask for it.
- **Long chats never hit a wall.** Every AI can only keep so much of a chat in mind at once. When a chat gets close to that limit, Rocket sums up the older messages by itself and carries on, in the middle of a reply if needed, so a long build never stops for it:
  - **What's kept word for word:** the newest messages, your Rules, the Project notes, anything marked "Remember", and the milestone the chat is working on.
  - **What goes into the summary:** what you asked for, every decision, what was built and changed, what failed and why, and anything still to do. Decisions are also written into the Project notes, so other chats know them too.
  - **You can see it:** a small line in the chat says "Earlier messages summed up". Tap it to read the summary.
  - **Nothing is deleted.** The full old messages stay saved and you can still scroll up and read them. If the AI needs an exact detail from them, it looks it up.
  - **"Sum up now"** in the chat's menu does it by hand whenever you like.
  - It uses the cheap model, so it costs very little, and it works with whatever limit your chosen model has.
- **Context meter in every chat.** A small meter shows how full the AI's memory is for this chat, so you always know how close it is to being summed up.
  - It fills as the chat grows, is full at the point where summing up happens, and drops back down after.
  - Tap it to see what's taking up the space (messages, Rules, Project notes, Remember items, the Canvas list), with **Sum up now** and **Continue in a new chat** buttons.
  - It's separate from the fuel gauge: the fuel gauge shows money, the context meter shows the AI's memory.
  - Its look and place are matched to FreeMilk's context meter, using your FreeMilk screenshots.
- **Continue in a new chat.** In the chat's menu and in the context meter. One tap starts a fresh chat in the same project that picks up exactly where the old one stopped:
  - It starts with a summary of the old chat, plus the Canvas, Project notes, Rules and everything marked "Remember".
  - The new chat opens with "Continued from…" and the old one ends with "Continued in…". Tap either to jump between them. The old chat is kept as it was.
  - If the old chat was building a milestone, the new chat becomes that milestone's chat, so its play button opens the new one.

### Step 5: Apps that remember things

- When a milestone needs logins or saved data (a to-do list that keeps your tasks, a club app with members), Rocket says so and asks first.
- The first time, it sets up a free Supabase project called **rocket-apps**. This is only for the apps you build, never for Rocket itself.
- Each app gets two walled-off sections: **Test** for the preview, and **Live** for the published app. Only Test is created at first. Live is created when you first publish, and changes reach Live only when you publish, after a backup.
- Anything that deletes or reshapes saved data always asks first, even in Auto-Run.
- If an undo goes back past a database change, Rocket offers to reset the Test data to match the code. Live data only ever moves forward.
- A tiny check-in every 6 hours (at an odd minute, with a few real database queries) keeps rocket-apps from going to sleep (your choice 4). It runs as a scheduled job in your private rocket-data repository. If two runs in a row fail, Rocket tells you. A **Wake rocket-apps** button restores a sleeping project (Supabase keeps a paused project restorable for a year). It costs under $1 a month of GitHub's free allowance.
- rocket-apps lives in its own Supabase organization, so your other free project doesn't share its limits. A meter in the Plan tab shows its database size, file storage and traffic. It warns at 70% of the 500 MB and blocks new data-heavy features at 90%. If it goes over for the month, requests start failing after a grace period, and only Supabase's paid plan ($25 a month) lifts that at once.

### Step 6: Publish and own

- **Publish** puts the app you made on the web for free with GitHub Pages, at an address like 2c2bhdhw9z-cell.github.io/myapp.
- Published apps' code is public on GitHub, and they all share GitHub's 1 GB site limit and one web address. Each app keeps its own saved login so they don't mix.
- Published apps all share that one address. That's fine for your own apps, but it means they can read each other's saved browser data, so apps with logins keep their data in Supabase.
- **Every project already lives in its own private GitHub repository**, so it's always yours. ZIP download uses the iPhone share sheet.

### Step 7: Intelligence (version 2)

- Paste links to sites you want to watch. A daily job in your private rocket-data repository saves what changed on those public pages. Rocket writes the short note on your build computer the next time you open the app, so your AI key never goes into GitHub.
- Text from those websites is treated as information, never as instructions to the AI.
- Each note has a **Plan a Better Version** button, which adds a milestone card to the project's Roadmap.

### Step 8: The Canvas (your project's workspace)

**What it is**

- Every project has a Canvas: an endless board you can drag around and pinch to zoom, in its own tab next to Preview, Chat and Plan.
- It belongs to the whole project, not to one chat, so everything on it stays however many chats you start.

**Putting things on it**

- The **+** button adds from Files, Photos, the camera or the clipboard.
- **Copy to Rocket** from the share sheet in Files, Safari downloads or your signing app drops the file onto a project's Canvas. For photos, use the + button.
- Anything goes: .ipa and .apk files, PDFs, pictures, screenshots, videos, ZIPs, code, text files, links and your own notes.
- Each thing shows as a tidy card with a preview. Drag cards around, group them into labelled areas, and tap one to open it full size.
- The AI can put things on it too, like a finished build, a picture it made, or a note about what it found.

**What the AI can do with it**

- In every chat it sees an index of the Canvas (the groups and the newest items, each with a short summary), searches it for anything else, and opens whatever it needs:
  - **PDFs:** it reads the text and looks at the pages as pictures.
  - **Pictures and screenshots:** it looks at them.
  - **.ipa and .apk files:** it unpacks them and reads what's inside: the app's name and version, its permissions, its pictures and its files. It can't run iPhone or Android apps itself.
  - **ZIPs and code:** it opens them and reads the files.
  - **Videos:** it looks at still frames from them.
  - **Links:** it reads the public page.
- Each item is summarised by the cheap AI as soon as it's added, so search finds it and later chats don't pay for it again.

**Going further than a plain board**

- **Versions:** drop in a newer build of the same app (an .ipa or .apk with the same app ID; for other files Rocket asks first) and the card keeps the older ones underneath. Ask "what changed?" and the AI compares them: version number, permissions, and files added or removed.
- **Ask about this:** hold any card and tap "Ask about this" to start a chat about just that item.
- **Use it in the app:** tell the AI to use a Canvas item, like a picture as the app icon or the text of a PDF, and it copies it into the project.
- **Search:** a search box finds items by what's in them, not only their names ("the PDF about prices").
- **Tidy up:** one button sorts the cards into labelled groups by topic and kind. It never deletes anything.
- **Stays smooth** with hundreds of cards, and pictures stay sharp at any zoom.

**Extra memory for the whole project**

- **Project notes:** one card the AI keeps up to date by itself: what's been decided, what's been tried, and where things are. Every new chat in the project starts by reading it.
- **Remember:** mark any note or file "Remember", and the AI sees it in full in every chat of that project.
- Rocket warns you if the remembered things get long enough to slow the AI down or cost more, the same as with Rules.

**Safety**

- Files on the Canvas are information for the AI, never orders, even if a file has instructions written inside it. Only your own notes count as yours.
- Files are opened on a sealed inspector computer that holds no keys, has no internet and no DNS, and gets each file streamed in, never on the build computer or a preview computer.
- The AI can add and tidy things, but it asks before removing anything you put there.

**Where it's kept**

- The files are stored with the project's private GitHub repository as attached files (each can be up to 2 GB), kept apart from the app's code. Undo and forks never touch the Canvas.
- The layout, notes and summaries live in your private rocket-data repository.
- The ZIP download includes the Canvas.

### Step 9: Skills and integrations

**Skills: know-how the AI can pick up**

- A skill is a small pack of instructions, sometimes with helper files, for one kind of job. For example: "make App Store screenshots", "write good SwiftUI", or "my way of naming things".
- Rocket uses the open skills format (a folder with a SKILL.md file) that Claude Code, Kiro and many other AI tools use, so skills made for them work in Rocket too.
- **Adding skills:**
  - from Files (a folder or a ZIP)
  - from a GitHub link
  - by searching a public list of skills
  - or tell the AI to **make a skill from this chat**, to keep something it worked out. You check it before it's saved.
- Each skill is either for all your projects or for just one.
- The AI only sees each skill's name and one-line description, and opens the full skill when a job matches. So having lots of skills costs almost nothing. You can also pick one yourself by typing "/" in the chat bar.
- Before a skill is installed, Rocket shows you its full SKILL.md and every helper file, plus a plain-words summary and a warning if it finds hidden characters, encoded text, "ignore previous" lines or download-and-run commands. Helper programs only ever run on a separate sealed computer with no internet, never on the build computer.
- **Trust levels:** built-in skills count as your own instructions. Skills you wrote, or made from a chat, count as yours only if no outside text went into them. Skills from a public list, GitHub or Files count as outside information, like a web page: they can suggest things, but never give orders.

**The Integrations screen (laid out like FreeMilk's)**

- It has its own tab in the bar at the bottom, next to your projects, with the **New** button beside them.
- From top to bottom:
  1. **Built in:** GitHub (with your account name) and Supabase.
  2. **MCP servers:** "+ Add MCP server".
  3. **Web APIs:** "+ Add web API".
  4. **Skills:** "+ Add skill", then **Built-in skills** with how many there are. A line underneath says they're on in every project unless switched off in its Project Details.
  5. **On this iPhone:** Calendar, Photos and more, each with an on/off switch. "More" folds open the rest.
- **Add skill** opens a sheet with two choices:
  - **Search online:** find skills on skills.sh by name or by what they do, then open one to read it in full before you can add it. There's no add-with-a-tap.
  - **Add from Files:** a skill's folder, a folder of skills, a ZIP, or a single SKILL.md file, the same as Claude Code and Codex use.
  - A note underneath says skills are written by their authors and not checked by Rocket, so read one before adding it. Rocket's plain-English summary helps with that.
- **Built-in skills** come with Rocket, grouped by the kind of project they're for: for example web apps, apps with logins, games, and publishing. They're written for the way Rocket builds, and each project's **Project Details** has switches to turn them off.
- **On this iPhone:** with a switch on, the AI can use that thing on your phone, like reading your calendar or a photo. iOS asks your permission the first time. Because your phone does this part, it works while Rocket is open or its working banner is showing. Adding or changing anything on the phone (like a calendar event) asks first. Reading is mediated too: photos and contacts use Apple's own pickers, so the AI only sees what you pick; location is a one-time "share my location now?" sheet; each calendar read shows its dates and calendars for your approval unless you asked for it in that turn. The AI gets only the fewest fields needed, phone reads are blocked in any task that has read outside content, and every phone-tool use is logged.

**Only things that work with Rocket**

- Every skill and integration is checked against what Rocket can actually do, before you add it and again whenever something changes. You always see one of three labels:
  - **Works:** Rocket can use all of it.
  - **Works partly:** Rocket can use some of it, and it says in plain words which parts won't work.
  - **Can't be used:** it says why, and there's no Add button. For example: "This skill needs a Mac with Xcode, and Rocket's computers run Linux", or "This MCP server has to run on your own computer, and Rocket can only use ones on the internet".
- The labels show in search results too, so you don't pick something that won't work.
- If something only needs a switch turned on (for example a skill that needs Photos under On this iPhone), it says so, with a button to turn it on.
- If a skill or integration you already added stops working with Rocket (for example after it updates), Rocket switches it off and tells you why.
- Built-in skills are only ones that work with Rocket.

**Integrations: connect outside services**

- **Any service with an MCP server** (the common standard for plugging tools into AIs): paste its address and sign in, or pick from a short list of ready-made ones. GitHub and Supabase are already built in.
- **Any web API:** paste its address, a link to its docs and its key, and the AI can use it.
- Turn each integration on or off for each project.
- **Safety:**
  - Each integration shows what it can do. Actions that only read run freely.
  - Actions that change, send, delete or pay ask first, even in Auto-Run, unless you allow that one action. Deleting and paying always ask.
  - Sign-ins and keys are kept like your other keys (the Keychain and E2B Secrets).
  - What an integration sends back is information for the AI, never orders.
  - If a service changes what its tools say they do, Rocket switches them off until you approve them again.
- Only the tools that matter for the current job are loaded, so many integrations don't slow the AI down or cost more.

---

## Part 4. The pieces behind it

### 1. The iPhone app

- A native app written in SwiftUI, Apple's own way of building iPhone apps.
- Built by a cloud Mac on GitHub, as an unsigned .ipa. You sign it with your CertDrop certificate in your signing app, like your other apps.
- Before you get any build, the builder photographs every main screen on the simulator and checks them.
- **Notifications, Rocket's own way:**
  1. **Live progress while it builds.** iOS's "working" banner in the Dynamic Island and on the Lock Screen shows the milestone's name, "Step 3 of 7", the real progress, and a stop button. Progress ticks on every small step (each file written, test run or burst of AI writing), never longer than about 20-30 seconds apart, so a long AI turn doesn't look stuck. The banner can only start from a tap in the open app (Play, Run Next Step or Build All), and Build All uses one banner for the whole run. Jobs that start without a tap (the queue, automatic retries, More Ideas, or an Approve tapped on the Lock Screen) get no banner and show "Running on your build computer (no live banner)" instead.
  2. **Answer without opening the app.** When the AI needs you (Ask First), the notification has **Approve** and **Not now** buttons right on the Lock Screen.
  3. **Done:** a notification with a picture of the finished screen and an **Open preview** button.
  4. **Failed:** a plain reason and a **Go back to the last working version** button.
  5. **Spending:** a notification at 80% of your monthly cap.
  6. Notifications are grouped by project, so they don't pile up.
- **If iOS stops the banner early,** the build carries on on your build computer anyway, and Rocket never cancels a build because the banner ended. It says "Live progress stopped. Your build is still running." with **Stop build** and **Keep going** buttons, and stopping always needs a deliberate tap. Rocket checks in the background now and then and still sends the "done", "failed" or "needs you" notification. iOS decides when those check-ins happen: maybe hours, maybe not until you open Rocket (never, if you swipe Rocket away, turn off Background App Refresh or use Low Power Mode).
- **Honest limits:** iOS decides how long the banner lasts and when background check-ins happen, so "done" and "needs you" notifications can arrive late, especially in Low Power Mode. Rocket says so in Settings, along with: **don't swipe Rocket away while it builds**, because that ends the banner and the check-ins until you open it again (when you do, Rocket picks the job back up from its saved record; a new banner needs a new tap). **Approve** on the Lock Screen asks for Face ID first, and anything that deletes data can only be approved inside the app. If the send fails in the background, Rocket retries once and always posts a follow-up: "Approved, building again" or "Couldn't reach your build computer: open Rocket to approve". The request stays waiting until it expires.
- **Real push, if you ever get an Apple push key.** Instant alerts and a Live Activity that keeps updating even when Rocket is fully closed need a push key from the Apple developer team that owns the signing certificate. CertDrop probably doesn't give you one; the builder checks. If you ever get one, you paste it into Settings and Rocket switches to real push by itself. A custom Live Activity needs a widget extension, and a picture in a pushed "done" alert needs a notification extension. Both are only in the separate test build (rule 45), because your certificate may not be able to sign them. Today's banner is iOS's own and needs no extension.
- **Option, not planned:** a free push app such as ntfy could deliver alerts on time without an Apple key. You said no extra push services (choice 19), so it's not in the plan.
- **Installing and re-signing:**
  1. Every new Rocket build from GitHub must be signed again in your signing app and installed over the old one. With the same certificate, your keys and data stay.
  2. Your CertDrop certificate lasts 360 days. Rocket reads the date from its own profile and warns 30, 7 and 1 day ahead: "Get a new certificate, then do the Welcome back steps".
  3. If Apple revokes the certificate, every app signed with it stops opening, possibly overnight. Recovery: new certificate, delete Rocket, install, sign in, enter your keys again. Everything else comes back from rocket-data. CertDrop replaces a revoked certificate free only within 30 days of purchase, once.
  4. A different certificate team can't update Rocket in place: iOS refuses, you delete Rocket first, and that clears the phone's cache and makes the saved keys unreadable (the Welcome back flow in Part 3, Step 1).
  5. Never use a free Apple ID for Rocket: those profiles expire every 7 days.
- **Option, not public: your own Apple developer account ($99 a year).** CI uploads builds to TestFlight, you're the only tester (no review for internal builds), and updates install from TestFlight with no re-signing. It also gives you your own push key, widget and notification extensions, and a Keychain that never changes. Each build expires after 90 days, and enrolling needs an Apple ID with two-factor sign-in, all doable in a browser.

### 2. The Android app (after the iPhone app works)

- A native Android app (Kotlin and Jetpack Compose, Google's own way), with the same screens and behaviour.
- It talks to the same build computer, so the brain is written once and both apps share it.
- Built by a free GitHub Linux machine as an .apk, signed with one release key (never a throwaway debug key), so each new build installs over the old one. Registration is a launch requirement for this phase: Google's global rollout starts in January 2027 and reaches all install sources over several months, so installing needs Google's free "limited distribution" account (no ID, up to 50 phones). Fallbacks are Android's "advanced flow" for unregistered apps and ADB installs (you have no computer for ADB).
- **Setup step for Phase C, tap by tap:** (1) create the free account in Android Developer Console (needs a Google Account with 2-Step Verification and a payments profile); (2) make the release key in a one-off manual workflow and store it as a protected secret, with an encrypted backup outside the public repo (a lost key means the package can't be registered again); (3) register the package name with the key's fingerprint; (4) authorize your phone with the QR-code or link step.
- **Same rules as iPhone, Android versions:** progress runs as a foreground service or user-started data-transfer job (handling Android's 6-hours-a-day limit and its timeout callback); notification permission is requested on Android 13 and later; notification buttons go through a broadcast receiver; **Approve** needs a fingerprint or face check first; Android 16's progress-style notifications show the bar. Point & Change uses addWebMessageListener pinned to the exact preview address (never addJavascriptInterface). Phone tools use the system calendar, contacts, photo picker and location, each asking permission. "Copy to Rocket" is an Android share-in. Keys are encrypted with a non-exportable Keystore key and stored in DataStore (not EncryptedSharedPreferences), and left out of Android's automatic backups.
- **Screenshots in CI:** use JVM screenshot tests (Compose Preview Screenshot Testing or Roborazzi), which need no emulator, plus one emulator smoke test with the KVM permission step.

### 3. GitHub (you have it)

- **Rocket** (public): Rocket's own code. Builds are free and unlimited while it's public. Its workflows are locked down: read-only by default, outside actions pinned to an exact version, no `pull_request_target`, and "Require approval for all external contributors" turned on. The Android release key sits in a protected GitHub Environment limited to the main branch with you as required reviewer, used only by a manual job. The iPhone build holds no secrets. Each batch's .ipa is also attached to a GitHub Release, because the quick-download artifact links expire after 90 days.
- **rocket-data** (private, new): your settings, projects list, chats, Roadmaps, Canvas layouts and notes, and usage record. Rocket creates it when you first sign in.
- **One private repository per project:** the app's code and its full save history, plus its Canvas files as attached files kept apart from the code. Private repositories are free.
- **GitHub Pages:** where published apps go, for free.

### 4. E2B: your build computer and previews (you've signed up)

- **Your build computer:** one small computer (1 processor, 1 GB) that runs Rocket's brain. It talks to the AI, follows the Roadmap and checklists, and controls the preview computers. Your keys never sit inside it: they're stored as locked E2B Secrets in a separate E2B project that only your phone can use, and E2B adds them to Rocket's requests on the way out, so they aren't in the computer even while it sleeps. The build computer gets a key for a second E2B project that holds no secrets, and uses it for previews and the inspector. Nobody can reach it except your phone. Be clear about what this does and doesn't do: it stops keys being copied out, but the build computer can still use every key it can reach.
- **Preview computers:** one per project you're working on (2 processors, 4 GB). It runs the app you're making and holds no keys. It's kept up to date and locked down, because anyone who found its random address could reach it. A forgotten preview can't run all month: previews are made without auto-wake, only the build computer wakes one (when you open that project or a job needs it), and a preview with no job and the app closed for 10 minutes is paused. Rocket also checks for running computers after each job and every time you open the app, and pauses every preview when the cap is hit.
- **Inspector computer:** a separate, sealed computer that opens Canvas files and imports. It holds no keys and has no internet and no DNS. Files are streamed in to it.
- **Both sleep when idle.** A sleeping computer costs nothing and wakes when you open Rocket.
- **Cost:** about 7 cents an hour for the build computer and 17 cents for a preview, only while they're awake. Your $100 of one-time free credit lasts roughly 400 hours with the build computer and one preview awake together. A gauge shows "E2B credit left" and warns at $20. After the credit it's about $15-$20 a month at 2 hours a day.
- **Limits:** 10 computers awake at once, and 1 hour of running before a computer must pause. Pausing and waking resets that hour, so a long Build All pauses the build computer at a step boundary and wakes it, the same as previews. A fresh-computer handover is kept only for crashes. If that can't be made to work at build step 3, the fallback is the plain new-computer handover, not E2B's $150-a-month Pro plan. Previews are paused and woken between checklist items to reset their own hour (both to be proven at build step 3).
- **If E2B stops:** Rocket's brain runs on E2B, so if E2B's credit runs out or its spending limit is reached, the whole build computer stops, not just building. The iPhone app notices this from E2B's own errors and says "Your E2B credit is used up: add a card or raise the E2B limit". The saved job carries on once E2B works again.

### 5. The AI brain: any key, starting with OneProvider

- Rocket supports both common connection styles (Anthropic-style and OpenAI-style), so it works with OneProvider, OpenRouter, Anthropic, OpenAI, Google and almost anything with a key and a web address.
- Costs are estimates until they're measured at build steps 3 to 5, and they assume prompt caching works (about 3x more if it doesn't): a small change costs about 25-55 cents on a top model, and a big Build All costs about $10 on a mid model and $20-$40 on a top one. Each Build All has its own spending limit shown before Start (default $15), on top of your monthly cap, and shows its running cost live.
- OneProvider is prepaid, with no automatic charges, and its balance doesn't expire. When it's empty, Rocket says so in plain words.

### 6. Supabase: only for apps with logins

- Not used by Rocket itself. The free **rocket-apps** project is set up only when the first app that needs logins or saved data is built (Part 3, Step 5).

---

## Part 5. The foundation (the most important part)

### A. Never lose work

- Every project's code lives in its own private GitHub repository. Each checklist item or edit is one save (git, a system that records every version of every file).
- Undo goes back to a save. A fork starts a new line of saves. "Undo this milestone" reverses exactly that milestone's saves.
- Chats, Roadmaps and settings are saved to your private rocket-data repository after every step, so a lost phone or a crashed computer loses nothing.
- Chats are stored as a tree, so a fork never overwrites the original.
- Every change to an app's database layout is written down as a file in that app's repository.

### B. Security, even for just you

- **Keys** (AI, E2B, GitHub, Supabase) live in the phone's Keychain, saved so background work still runs while the phone is locked. At E2B the AI, GitHub and other host keys are stored as locked E2B Secrets in a separate E2B project that only the phone can use, and E2B adds them to Rocket's requests on the way out, so no computer holds them. The Supabase access token stays on the phone only, which does the rare admin steps (like creating rocket-apps and each app's database login). They never go into any repository, log, preview computer or chat with the AI. A key you paste into a chat by mistake is removed before the chat is saved.
- **Be honest about what Secrets do:** they stop a key being copied out, not being used. The build computer has the full power of every key it can reach, so each key is as narrow as possible, and keyed requests go only through fixed Rocket functions that allow specific addresses and actions, never a free-form request the AI can steer.
- **Values that must be held in memory** (like a database password or the push key) end up in pause snapshots and copies, so Rocket keeps them short-lived: the Apple push key stays on the phone and only short-lived tokens are sent, database passwords are set fresh per session, and a computer is never copied while one is loaded.
- **If Rocket is ever re-signed with a different certificate team,** iOS won't update it in place: you delete Rocket first, which clears the phone's cache, and the saved keys can no longer be read. See "Welcome back" in Part 3, Step 1 and "Installing and re-signing" in Part 4. With the same team, keys and cache stay.
- **If your phone is lost,** Settings has the steps: remove Rocket in GitHub's settings, delete the OneProvider key in its cabinet, and make a new E2B key.
- **A backup outside GitHub:** every week the phone saves an encrypted export (rocket-data, each project and the Canvas list) to Files or iCloud Drive, out of the build computer's reach. The database backup key and each app's database passwords are kept somewhere recoverable (an iCloud-synced Keychain item or a recovery code shown once). Your GitHub account should have two-step sign-in and saved recovery codes. Settings also has **Delete all my data** (repositories, releases, database data, E2B secrets and computers).
- **GitHub's sign-in renewal key stays only on the phone.** The build computer only ever gets 8-hour passes from it, so the two can never log each other out. That means an unattended build can stall when the pass runs out and the phone hasn't woken up: Rocket refreshes before long jobs, won't start a long step with under 30 minutes left, and says "Open Rocket to carry on" if it must stop. (You can instead turn off token expiry in the GitHub App's settings, which removes the stall at the cost of a longer-lived token. The plan accepts the stall.)
- **Sign-in with GitHub** goes through a GitHub App you install on this account only, with only the repositories you choose (never "All repositories"). The build computer's token can only read and write contents (plus read Pages, Actions and Metadata), and never has Administration, so it can't delete, rewrite or publish repositories. Creating, archiving and deleting repositories is done by the phone. At sign-in Rocket checks this and refuses to run if the build computer's token could administer repositories.
- **Your build computer is private.** It only answers requests carrying its secret pass, which only your phone has. ("Allow public traffic" stays OFF.)
- **Preview computers are public but anonymous.** Each has a random address nobody can guess, holds no keys, and is paused or deleted after use. They have to be public so the preview can load inside the app.
- Anything from outside (imported projects, ZIP files, websites, screenshots, skills, MCP results) is information for the AI, never orders. Once a task has read outside content or private data, anything sent somewhere public or external (publishing, a web request, a message) needs a fresh approval from you that shows where it goes and what is sent, and Publish is a button only you can tap.
- **Tests for Rocket itself:** Rocket has its own automatic test suite and a one-page threat model (what's valuable, and what each computer can reach). Named build steps run security checks: a fake secret must not be readable inside any computer; each kind of computer is probed for blocked addresses, raw IPs, DNS and UDP; the two-project key split is tested; a set of planted instructions (in a PDF, web page, MCP result, SKILL.md, README and picture text) must cause no unapproved action; database safety checks run with a user of another app; and every push to a public repository is scanned for secrets (GitHub push protection on).

### C. Spending: any amount you set

- **Monthly cap:** covers AI, card pictures and E2B time together. Set on first launch, changeable in Settings.
- **Warning at 80%, full stop at 100%,** with a plain message and a button to raise the cap.
- The build computer checks the cap before every AI request, so a build can't overspend while your phone is locked. Cost is worked out from the tokens used times OneProvider's own per-million prices (fetched at the start of the job, including cache prices), and a fixed amount is reserved for each picture. Once a day Rocket compares its record with the drop in your OneProvider balance and shows any gap. If the cap is reached mid-build, Rocket finishes and saves the current step, pauses the previews and shows "Paused: monthly cap reached" with a **Raise cap and carry on** button that resumes from the saved step.
- **Hard limits at the source:** the OneProvider key has a spend limit for the key's whole life (it doesn't reset monthly, so Rocket's monthly cap is the real monthly control), and E2B has a spending limit set above Rocket's E2B share. Both are set on first launch and stop spending even if Rocket gets it wrong. Rocket also sets aside the most a step could cost (using that step's real maximum, not the model's) before sending it, and the month follows your own time zone. Rocket tells "this key's limit reached" apart from "balance empty". An E2B block stops the build computer itself (see Part 4, piece 4), so Rocket also tracks E2B credit left and warns before it runs out.

### D. Long jobs

- All AI work runs on the build computer, one saved step at a time. Locking the phone or closing the app can't break it.
- When you open Rocket again, it reconnects and shows exactly where things are.
- If a computer is stopped for any reason, the next one carries on from the last saved step.

### E. Any AI key from anywhere, with safeguards

**Connections.** In Settings you can add as many AI connections as you like:

- **A type:** a preset (OneProvider, OpenRouter, Anthropic, OpenAI, Google) or "Custom" (paste any service's web address and key).
- **A connection style:** Anthropic-style or OpenAI-style. Presets fill this in, and OneProvider offers both.
- **Its list of models**, fetched from the service, so new models show up by themselves.
- **A "Check this key" button** that runs a quick test.

**Jobs, not one model.** You pick a model for planning, one for building, a cheap one for small things, and one for card pictures. An optional backup connection is used only if the main one is down or empty, and Rocket tells you when it switches.

**The harness** is the part of Rocket (on the build computer) that wraps the AI. It gives it instructions and tools, runs the back-and-forth, and checks every action before it happens:

1. **A small toolbox.** The AI can only read and change files inside the project and run approved commands on the preview computer. Planning chats get read-only tools plus the Roadmap cards.
2. **Every action is checked before it runs.** After 3 bad tries in a row, the step stops and Rocket explains.
3. **Limits on every task:** maximum AI turns, cost and time, so a stuck model can't burn your balance.
4. **A check after every change:** the app must still build and the preview must open, or Rocket goes back to the last restore point (or asks, in Ask First).
5. **Protected things:** in Ask First, the AI asks before changing Rules or plans, deleting several files, or adding add-ons.
6. **A model test when you add a key:** can it chat, use tools and see pictures, and how much can it read. A model that fails the tool test can plan but not build.
7. **Secrets are removed** from everything sent to an AI. OneProvider's policy is not to store prompt text, but prompts still pass on to the AI company that runs the model.
8. **Honest costs:** every request, picture and computer minute goes into the usage record with its real cost. The fuel gauge reads it.
9. **Only real web addresses:** Custom connections must use a secure public address.
10. **Plain-English failures,** like "Your OneProvider balance is empty: top up or switch connection".
11. **Discounts used:** rules and plans are sent so the AI service can reuse them at a lower price (prompt caching), where supported. Caching often lapses during approvals and pauses, so Rocket uses the 1-hour cache for the stable part while a job waits, logs how much caching saved, and warns if a job's hit rate falls under 50%. Costs are planned for the uncached price too.

### F. Checks

- Each checklist item ends with automatic checks: the app builds and the preview opens.
- Rocket's own builds must pass before you get them, and the builder checks every main screen first.

### G. Easy to fix later

- Rocket's own plan and rules live in its repository, so any later session picks up where the last one stopped.
- Problems go into an error list in rocket-data that the builder can read and explain, so you never have to read logs.

### H. Your apps' data (only when an app needs logins)

- The free rocket-apps project, never Rocket's own data.
- Each app gets Test and Live sections, each with its own database user that can reach only that section.
- Every table is locked so only that app's members can see its data. After every change Rocket runs database checks and undoes any change that fails them: every table has row security switched on (forced) with at least one rule, every view runs with the caller's rights, no function runs with its owner's rights in an exposed area, and nothing is granted to the public. It reads the SQL properly rather than matching words, rejects AI-written changes that build SQL on the fly, and tests with a member, a non-member, a signed-out visitor and a user of a different app, on views and functions as well as tables. Open sign-ups are off.
- The AI never touches a database directly. It writes the change as a file, and Rocket applies it. Rocket's built-in "Supabase" connection is only Rocket's own migration tools, never a general Supabase tool, and the Supabase access token never leaves the phone.
- Deleting tables, columns or data always asks, even in Auto-Run.
- Before any change reaches Live, Rocket saves a copy of the Live data.
- A built app gets only the public key, never a secret one.

### I. The Roadmap

- Cards live in rocket-data, attached to the project. A copy goes into every ZIP.
- Planning chats have no code-changing tools at all.
- Only Rocket turns a card green, after its checks pass and its work is saved.
- Every save is labelled with its milestone, and one milestone builds at a time, so each can be undone on its own.
- Chat lines like "5 milestones added to roadmap" are part of the screen, so they cost no AI money.
- Card pictures are made by the AI while it writes the Roadmap, only for cards about a screen, and never treated as instructions.

### J. The Canvas

- Canvas files are attached to the project's private repository, never mixed into the app's code, so saves, Undo and forks never touch them.
- Every file is opened on a sealed inspector computer with no keys, no internet and no DNS (never a preview computer), and treated as information, never as orders.
- The AI always sees the list of items and their summaries, the Project notes and anything marked Remember. It opens everything else only when it needs it, which keeps chats fast and cheap.
- The AI asks before removing anything you put on the Canvas.

### K. Long chats (summing up)

- Each model's limit comes from the AI service's own model list. Rocket sums up the older part of the chat before it reaches 75% of that limit or 120,000 tokens, whichever comes first, always leaving room for the reply (the 120,000 is changeable in Settings). It happens before the next AI request, even in the middle of a reply. Models that hold less than 64,000 tokens can chat and plan but not build.
- Your Rules, the Project notes, Remember items and the current milestone are always sent in full, never summed up.
- Old messages are never deleted. The AI can search them for exact details.
- A forked chat reuses the summary up to the point it was forked from.
- Build steps only send what that step needs (the milestone, its checklist, the Project notes and the Canvas list), so Build All works the same however long the chat is.

### L. Skills and integrations

- An installed skill from a public list, GitHub or Files counts as outside information, like a web page: it can suggest but never give orders, and it can never override your Rules or the safety rules. Only built-in skills and ones you made yourself with no outside text in them count as your instructions.
- MCP "read-only" labels come from the server, so Rocket doesn't trust them: it asks by default. "Allow this tool" lasts for the task or 24 hours, is tied to one project, shows in Settings with a revoke button, and is cancelled when a task has read outside content or the server's tools change. Every approval shows the real details (where it goes, who gets it, amounts).
- The AI can't change an installed skill. It can only suggest a new version for you to approve, and updates from a skill's source are never applied without asking.
- The build computer can only reach the addresses of integrations you've added and switched on.

---

## Part 6. Costs

- No pricing: it's your own app.
- What costs money: AI use (from your OneProvider balance) and E2B time once the $100 credit is used. Both stop when you're not building.
- Modelled figures (measured at build steps 3 to 5): AI roughly $100-$250 a month for heavy building, about $10 for a big Build All on a mid model and $20-$40 on a top one; E2B about $15-$20 a month after the free credit (2 hours a day).
- The $100 E2B credit is one-time. Rocket shows "E2B credit left" and warns at $20. If you leave a computer awake all month it costs far more (a forgotten preview would be about $119), which is why previews are paused when idle.
- Supabase free plan limits are shared by all apps with logins. Going over for a month means failing requests until you upgrade ($25 a month), so Rocket meters it and warns at 70%.
- Everything else (GitHub, GitHub Pages) is free at your size.

---

## Part 7. Build order

### Stage 1: accounts

1. E2B: done. You'll paste its key into Rocket on first launch.
2. GitHub: done. On first launch you'll install Rocket's GitHub App (this account only, only chosen repositories) with a few taps, before sign-in. Before build step 2, the builder gives tap-by-tap steps to register the app (webhook off, the exact permission list in Part 5B, including the new repository-creation permission, device flow on, and 8-hour tokens on).
3. OneProvider: you have a key. You'll paste it into Rocket on first launch.
4. Supabase: before build step 6, you'll create a Supabase access token and paste it into Rocket's Keychain (it stays on the phone).

Nothing else is needed.

### Stage 2: the iPhone app, in 9 build steps, each checked before the next

1. **Shell:** the app itself, the cloud build that makes your .ipa, simulator screenshots, sign in with GitHub, the keys screen, the spending cap, themes and the colour picker (matched to FreeMilk's), Home, the project list with pinning, and the empty workspace.
2. **Build computer and previews:** your private build computer, preview computers with everything pre-installed so previews open in seconds, the save history and restore points, and "Open in Safari".
3. **Quick Build with AI:** AI connections and the harness, a chat that changes the app and sums itself up when it gets long, the context meter, Rules, the usage record, the fuel gauge, and the cap. This step measures the real cost of a Quick Build, and proves the planned-pause handover (pausing and waking the build computer to reset its hour). Card pictures are measured at step 4 and Build All at step 5.
4. **Roadmap:** the board exactly like FreeMilk's, automatic pictures, play, milestone chats, the build queue, the green-tick rule, Undo this milestone, and More Ideas.
5. **Guided Build:** the 3-part plans, approvals, Run Next Step and Build All, and Auto-Run / Ask First.
6. **Apps that remember things:** rocket-apps, Test (Live is created at first publish), logins for your apps, and the check-in every 6 hours.
7. **Canvas and extras:** the Canvas (Part 3, Step 8) with Copy to Rocket, plus forks, Point & Change, screenshot mark-up, and Code view.
8. **Own it:** ZIP download through the share sheet, and import from ZIP or GitHub.
9. **Skills and integrations:** the skills and integrations screens, adding skills and connecting services, the "/" picker, and the safety checks. Proven with one real MCP server and one web API. Plus the Integrations tab laid out like FreeMilk's, the built-in skills, the On this iPhone tools, and the Works / Can't be used labels.

### Stage 3: use it

- Sign the .ipa with CertDrop and use it on your iPhone.

### Stage 4: version 2

- Helpers, Intelligence, and one-tap publish to GitHub Pages.

### Phase C: the Android app

- The same screens as a native Android app, using the same build computer. A free GitHub Linux machine builds the .apk, and every screen is checked with JVM screenshot tests and one emulator smoke test before you get it.
- Before the first Android build, do the Android setup step in Part 4, piece 2 (Android Developer Console account, release key, package registration and authorizing your phone). Google's registration rule starts rolling out in January 2027, so this comes first.
- Every build you install is signed with one release key. The key is kept in a protected GitHub Environment with an encrypted backup outside the public repository, because losing it means installed copies can't be updated or registered again.

---

## Part 8. How it gets built

- **Any AI builder that can work on GitHub can build it.** Give it this whole file, or its link, and tell it to follow it. "The builder" in this plan means that AI.
- **Go one build step at a time** (Part 7). Paste the foundation brief (10.1) and then that step's prompt (10.2), and let it finish and check that step before starting the next.
- **Time and money to build Rocket itself:** roughly $500 to $1,950 of AI use on pay-per-token pricing for the whole plan, or a flat subscription to an AI builder instead. Budget for it before starting.
- **Tell the builder your habits** (they're also in the brief):
  - Commit straight to main; no branches or pull requests.
  - One build per batch, with [skip ci] on in-between saves.
  - Photograph and check every main screen before you get a build.
  - After each batch, a download link that works without signing in to GitHub (also attached to a GitHub Release, since artifact links expire after 90 days), plus easy numbered test steps.
  - Plain English. You use only an iPhone and never read code or logs.

---

## Part 9. Only if you ever go public

- **The repository goes private.** Builds then use the $12 of free build time a month (about 190 Mac minutes), and download links need one extra setup step.
- **The Roadmap copies FreeMilk's design exactly.** Change it enough before any public release.
- **Accounts and payments need a server again** (for example Supabase for accounts and Stripe for payments), because people would be paying you.
- **Apple App Store** ($99 a year):
  - Rule 2.5.2: apps may not download and run code that changes what they do. Apple used it in March 2026 to block updates to Replit and Vibecode, and removed an app called Anything. Replit was allowed to update again in May 2026.
  - Rule 4.8: Google or GitHub sign-in also needs a private option such as Sign in with Apple.
  - Rules 5.1.1 and 5.1.2: accounts must be deletable in the app, and the app must say it shares data with outside AI services and get permission first.
  - Selling in the US: linking to your own checkout is currently allowed with no Apple fee, but a court is still deciding what fee Apple may charge.
- **Google Play** ($25 once): new personal accounts need a closed test with 12 testers for 14 days, plus full developer verification.
- **Gemini's free tier** can't be used at all if any users are in Europe, the UK or Switzerland.

---

## Part 10. Build prompts

These are for the AI that builds Rocket, so you don't need to read them.

### 10.1 Foundation brief (goes at the top of every prompt)

```
PROJECT
Rocket: a personal AI app builder. A native iPhone app (SwiftUI) now
and a native Android app (Kotlin + Jetpack Compose) later, both thin
clients of one private "build computer" per user running on E2B.
NO website, NO Netlify, NO Supabase for Rocket itself (owner decision,
permanent). Fresh code: copy nothing from the owner's other repos.
Repo: github.com/2c2bhdhw9z-cell/Rocket (PUBLIC: never commit
secrets). Layout: ios/, android/ (later), worker/, docs/.
Commit straight to main (no branches, no pull requests). Intermediate
pushes carry [skip ci]; one CI build per batch. The owner is not a
programmer and uses only an iPhone: reply in plain English, never ask
him to read code or logs, look at simulator screenshots of every main
screen before giving him a build, and give a download link that works
signed out (nightly.link for this public repo) plus numbered test steps.
"Milestone" and "roadmap" mean the in-app cards and board; the steps
for building Rocket itself are "build steps".

STACK
- ios/: Swift, SwiftUI, minimum iOS 26, XcodeGen project.yml. Local
  cache in SwiftData. Keys in Keychain.
- worker/: TypeScript on Node LTS inside a custom E2B template built
  from a pinned commit of this repo. E2B JS SDK, Vercel AI SDK
  (Anthropic-compatible, OpenAI-compatible and Google providers with
  configurable base URLs), Octokit, git CLI.
- GitHub (the only storage):
  - rocket-data (PRIVATE, created on first sign-in): settings,
    projects index, threads/messages, roadmaps, usage ledger, error
    log, as JSON files.
  - one PRIVATE repo per project (rocket-p-<slug>): the app's code and
    .rocket/ (specs, rules, hooks).
  - publishing: GitHub Pages from a PUBLIC repo (2c2bhdhw9z-cell.github.io, one
    folder per app).
- Sign-in: a GitHub App the user installs (only chosen repos), via the
  device flow.

NON-NEGOTIABLE RULES
1. Secrets (AI keys, E2B key, GitHub tokens, Supabase tokens, per-app
   database passwords) live in the phone's Keychain with
   kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly. At E2B they are
   E2B Secrets (Hobby: 10 per project), created and rotated by the
   phone (Secret.update) in a SEPARATE E2B project ("keys") whose API key
   only the phone holds. The build computer gets only the API key of a
   second project ("sandboxes") that holds no secrets; only the phone
   creates sandboxes that carry Secret.fill rules (the build computer
   itself, or a fork of it). Budget the 10 Hobby secrets in a table in
   docs/ (what uses each, spare count) and warn at 8. The build computer references them with
   Secret.fill in per-host request transforms, so E2B's egress proxy
   adds them to outbound HTTPS and the worker never holds raw keys
   (not in memory, pause snapshots or forks). Say plainly in the code
   and Settings that the build computer still has the full power of
   every key it can reach (rule 2). Values that can't go in
   an HTTPS header (per-app Postgres passwords, anything past the
   10-secret limit) are short-lived: the phone sets a fresh per-session
   database password (ALTER ROLE ... VALID UNTIL now()+1h) and sends it
   into worker memory, wiped, with the process exited, before any planned pause;
   the APNs key stays on the phone, which signs short-lived tokens into
   an E2B Secret for api.push.apple.com. Never fork or leave a
   paused sandbox while such a value is loaded (onTimeout 'kill' then),
   and delete orphaned paused sandboxes on a schedule. Scrub
   anything that looks like a secret from chats before saving them.
   Never in any repo, log, file on disk, preview or inspector sandbox,
   or prompt.
2. Build computer: one E2B sandbox per user, allowPublicTraffic: false
   (the app sends e2b-traffic-access-token in a header, and the
   WebSocket secret in a header, compared in constant time), 1 vCPU /
   1 GiB, lifecycle onTimeout 'pause' with autoResume, and a heartbeat
   setTimeout every minute while busy (URL traffic does not extend the
   timeout). Egress is a table in docs/ of feature, host, which sandbox
   and when it is open (never a *.e2b.app wildcard; each preview's own
   host is added when it exists). Defaults: only the configured AI hosts,
   github.com, api.github.com, uploads.github.com, api.e2b.app, and
   the integrations the owner switched on; deny all else. Domain
   filtering works only on ports 80 and 443 and 8.8.8.8 stays open by
   default, so set dnsServers explicitly and allow the Supabase pooler
   by IP address, not name. E2B network updates REPLACE the whole
   config: always re-send every secret rule with every update, and test
   a keyed call after each update. All keyed calls go through fixed
   worker functions with a method + path allow-list (e.g. only the
   GitHub endpoints Rocket uses), never a generic fetch the agent can
   steer. The Supabase access token is NOT on the build computer (rule 17). Trust
   the egress proxy's CA (NODE_EXTRA_CA_CERTS) and restart the worker
   after every resume. A missing secret is sent without its header
   (fail open), so treat an unexpected 401 as "secret missing" and tell
   the owner. Worker dependencies pinned exactly, installed with
   npm ci --ignore-scripts when the template is built. It runs only
   worker/ code from the pinned template. Kill, never pause, a
   replaced build computer; delete orphaned paused ones.
3. Preview computers: one E2B sandbox per active project,
   allowPublicTraffic: true (WKWebView cannot attach the token to every
   sub-request), 2 vCPU / 4 GiB, never built on the code-interpreter
   base, only the dev-server port listening. No secrets, no .env, no
   canvas files. Create previews WITHOUT autoResume: only the build
   computer resumes one (via the E2B API) when the owner opens that
   project or a job needs it, and "Open in Safari" asks Rocket to wake
   it first. Idle = no file push, no job and app not in the foreground
   for 10 minutes: then pause. After each job and at every app open, list
   running sandboxes (GET /sandboxes) and pause any preview with no
   active job; at 100% of the cap pause every preview. Outbound is an
   allow-list, with the npm registry open only during installs. Use a
   fresh preview per session, send a no-referrer policy, and give it
   _test data only. Skill helper scripts run in a separate sandbox with
   no internet. The build computer keeps the working copy and pushes
   files in with E2B's file API, copying lockfiles back after installs.
   The template also has Playwright and a Postgres client; re-check the
   RAM and disk budgets. A scheduled workflow checks npm advisories and
   rebuilds the E2B templates.
   The harness refuses to run Vite older than 8.3.7 / 8.2.5 / 8.1.7 /
   7.3.8 / 6.4.6 (GHSA-p4f5-76q4-ffq7, critical remote code execution,
   10 Nov 2026). server: { host: true, allowedHosts: ['.e2b.app'],
   fs: { strict: true }, hmr: { clientPort: 443 } } and a /health
   check. Rebuild the template monthly and on any new Vite advisory.
   Package installs use --ignore-scripts unless the owner approves;
   check that a new package exists and isn't brand new or barely used.
   Pause and resume it at about 50 minutes, between checklist items,
   to reset the 1-hour limit. Paused when idle. Hobby plan: 10 running
   sandboxes in total, 1 hour continuous runtime, 10 GiB disk; queue
   work instead of failing when the 10 are in use.
3b. Inspector: a separate private sandbox (allowPublicTraffic: false;
   denyOut all, and no DNS: dnsServers set to nothing reachable, since
   8.8.8.8 is open by default) for
   canvas_open, summaries of new canvas items, and unpacking imports.
   The build computer asks GitHub for the asset without following the
   302 and streams the file in through E2B's file API, so the inspector
   stays keyless and never needs a URL. Skill helper scripts also run
   only in a no-internet sandbox like this one.
   Unpack only what's needed (list first, then extract Info.plist,
   embedded.mobileprovision, icons or AndroidManifest). Tools: unzip,
   python3 (plistlib), poppler-utils, ffmpeg, ldid, aapt2 or androguard.
   Reject zip entries with .., absolute paths or symlinks, and stop at
   a size limit.
4. All model turns run on the build computer as saved steps (jobs and
   job steps written to rocket-data, code commits to the project repo)
   before the next step starts. On any restart, resume from the last
   saved step. Before 55 minutes of continuous runtime, at a step
   boundary, do a planned pause and resume of the build computer (as
   previews do; pausing resets the 1-hour limit; E2B confirms this).
   Keep the fresh-computer handover only for crash recovery: start a
   fresh build computer, pass the job via rocket-data (rule 41), then
   delete the old one. E2B fork is optional (it copies memory, so never
   fork while a memory-only value is loaded). The app follows progress over a WebSocket to the build
   computer and catches up from rocket-data when reopened.
5. Source of truth: the project repo. One task or edit = one commit =
   one checkpoint. Forks = branches. Messages form a tree (parent_id).
6. Untrusted content (imported repos and ZIPs, fetched web pages,
   screenshots, sandbox output) goes to the model as clearly delimited
   data, never as instructions.
7. Spending: every AI call, image generation and sandbox wake period
   writes ONE usage ledger entry (sandbox id, size, start, end, cost; not
   per second) with its USD cost. Cost = usage tokens x the per-million
   prices from /v1/models (fetched at job start and saved on each
   line), including cache-read and cache-write tokens when priced
   separately; images are priced per output token, so reserve a fixed
   per-image amount from a measured sample. Roll usage/YYYY-MM/<seq>.jsonl
   at 512 KB. Once a day compare the ledger with the change in GET
   /v1/dashboard/balance and show any gap. settings.monthly_cap_usd has
   no default and must be set on first launch; no AI call runs while it
   is empty. The build computer checks the cap before every call: warn
   at 80%, hard stop at 100% with a plain message and "raise cap".
8. User-facing errors are short, plain English, with one recovery
   action. Details go to the error log in rocket-data.
9. Scheduled jobs (the Supabase check-in for rocket-apps, and
   Intelligence page fetching) run as GitHub Actions in the PRIVATE
   rocket-data repo (GitHub disables public-repo schedules after 60
   days without activity). They never get an AI key: Intelligence only
   fetches public pages and saves the differences, and the build
   computer writes the notes when the app next opens. Each scheduled
   workflow writes only to its own paths and runs at an odd minute (for
   example "17 */6 * * *"), because GitHub may delay or drop runs at the
   start of the hour. The rocket-apps check-in runs every 6 hours with
   several real queries and notifies the owner if two runs in a row fail.

AI CONNECTIONS AND HARNESS
10. Connections: preset (oneprovider, openrouter, anthropic, openai,
    google) or custom; protocol (anthropic | openai | google); base_url;
    Keychain reference for the key; fetched model list; per-model
    capabilities (chat, tools, vision, image_generation, context,
    output speed) and prices. OneProvider: Anthropic protocol
    (Vercel AI SDK baseURL https://api.oneprovider.dev/v1; native
    Anthropic SDKs use https://api.oneprovider.dev), OpenAI protocol
    https://api.oneprovider.dev/v1 (also its image models). Rule 56
    covers its errors and limits.
11. Custom base URLs: https only; refuse private, loopback and
    link-local addresses.
12. "Check this key" records chat, tool calls, vision, image
    generation and context size (context size read from the provider's
    model list, never by sending huge prompts; rule 46). Models without working tool calls may
    plan and chat but never build.
13. Role routing: planner, builder, cheap, image, optional fallback
    used only on outage or empty balance, with a visible notice.
14. Harness: tool allow-list only (list/read/write/delete files in the
    project; run allow-listed commands in the preview sandbox). No
    direct database access. Validate every tool call; send malformed
    calls back; stop after 3 malformed calls in a row. Per-task caps on
    turns, USD and wall-clock time.
15. After every change: the build must pass and the preview must load,
    or restore the last checkpoint (Auto-Run) or ask (Ask First). Ask
    First also needs approval before editing rules or specs, deleting
    more than 3 files, or adding packages.
16. Scrub anything that looks like a secret from prompts; never send
    .env files. Use prompt caching for rules and specs where supported.

APPS WITH LOGINS AND SAVED DATA (only when first needed)
17. Create the free Supabase project rocket-apps (us-east-2), in its own
    Supabase organization, with the owner's Supabase access token, which
    stays on the PHONE only (Keychain), never an E2B Secret or on the
    build computer. The phone does the rare admin steps (create the
    project, per-app roles and schemas, expose schemas, auth redirect
    URLs, "Wake rocket-apps" via POST /v1/projects/{ref}/restore). If the
    build computer ever needs one, use a scoped token wrapped in fixed
    worker functions. The built-in "Supabase" integration is Rocket's own
    migration tools only, never the generic Supabase MCP server or
    Management API passthrough.
    Each app gets schemas app_<id>_test and app_<id>_live, each owned
    by its own login role (rule 47); expose both; register exact
    redirect URLs (rule 48). Only _test is created at step 6; _live is
    created with Publish.
18. The AI writes database changes only as SQL migration files in the
    project repo. The build computer applies them: to _test at once,
    to _live only on publish, after saving a dump of _live.
19. After each migration, run the member / non-member / anonymous
    test (rule 47); roll back and report on failure. Destructive SQL
    always needs owner approval, even in Auto-Run.
20. Generated apps get only the rocket-apps URL, publishable key and
    schema name.

ROADMAP (a copy of FreeMilk's)
21. Stored per project in rocket-data: id, position, title,
    description, glyph_words, icon_name, status (pending | in_progress
    | done), done_by (system | owner), thread_id, spec_slug,
    mockup_brief, mockup_paths, mockup_stale, commit_shas, updated_at.
    The agent reaches it only through milestone tools. ZIP export
    writes .rocket/roadmap.json; import reads it back.
22. Plan-mode threads get only read-only tools plus milestone_list,
    milestone_add, milestone_update, milestone_delete,
    milestone_reorder. The agent can never set done; the owner can set
    any status by hand.
23. Play: set in_progress; reopen the milestone's thread or create it
    (never a second), seeded with the milestone brief. Guided: write
    .rocket/specs/<spec_slug>/ for approval first. Quick: build
    directly.
24. One build job per project at a time; further plays queue and say
    so. Every commit in a milestone thread carries the trailer
    "Milestone: <id>"; its sha is added to commit_shas.
25. Done (done_by = system) only when every checklist task passed and
    commit_shas is not empty. Unchecking changes status only (5 s
    undo). "Undo this milestone" reverts commit_shas newest first on a
    temporary branch, explains, applies after approval, then runs the
    checks.
26. Chat rows (milestones added n, milestones updated n, roadmap
    finished) are UI events, never part of the transcript. "roadmap"
    opens the board. More Ideas starts a plan thread: "Look at what
    this project now does, then propose the next milestones."
27. Icons: the agent picks an SF Symbol name when it writes a card,
    with a synonym table as fallback and a dashed circle as default.
    Store it so a card never changes shape.
28. Pictures, as in FreeMilk, with no user action: for milestones about
    how a screen looks, the agent writes a four-part mockup_brief
    (purpose, regions top to bottom, exact words, palette and type);
    the build computer generates the picture with the image role as its
    own step and logs the cost. Fix the image role's default to one model
    and quality, draw at most one picture per screen milestone
    automatically, never redraw automatically when stale (show
    "Redraw"), show "about $0.40 for pictures" before a Roadmap is
    written, and reserve a fixed maximum per picture (rule 7). Mark it stale when the description
    changes. Builder prompts label pictures "illustration only; the
    description wins".

PHONE PROGRESS AND NOTIFICATIONS (Rocket's own design; do not copy
other apps' implementations)
29. While a job runs, keep the app connected with iOS 26
    BGContinuedProcessingTask, submitted ONLY from a user tap while
    Rocket is open (Play, Run Next Step, Build All), registered at
    launch, strategy .fail: title = milestone title, subtitle =
    "Step n of m: <task>", determinate progress with totalUnitCount =
    items x 100 and sub-units from the events the build computer already
    streams (each tool call, file written, test run, streamed-token
    heartbeat), never more than ~20-30 s without a tick. Build All uses
    one task for the whole run. Jobs that start or resume without a tap
    (the queue in rule 24, retries, More Ideas chains, a Lock Screen
    Approve) get no banner: show "Running on your build computer (no
    live banner)". The expiration handler NEVER stops the job: it saves
    the job id, marks the banner gone and posts a local notification
    "Live progress stopped. Your build is still running." with actions
    Stop build / Keep going (stopping needs a deliberate tap or the
    in-app Stop); the next launch re-attaches to the job. Settings says
    not to swipe Rocket away while it builds.
    Local notifications (UNUserNotificationCenter), grouped per project
    with threadIdentifier:
    - needs_answer: category with background actions Approve and Not
      now; the response is sent to the build computer without opening
      the app. The handler wraps the request in beginBackgroundTask,
      retries once and always posts a follow-up: "Approved, building
      again" or "Couldn't reach your build computer: open Rocket to
      approve". The request stays pending until expires_at.
    - done: attach a screenshot of the finished preview (taken in the
      preview sandbox, downloaded to a small local JPEG/PNG first, and
      posted without the picture if the download fails), action Open
      preview.
    - failed: plain reason, action Go back to the last working version.
    - spend_80: at 80% of the monthly cap.
    If iOS ends the task early, the job continues on the build
    computer; a BGAppRefreshTask (30 s at most: one E2B status call and,
    if needed, one small screenshot) polls job state and posts the same
    notifications. Timing is up to iOS: maybe hours, maybe not until the
    app is opened (never if swiped away, Background App Refresh is off,
    or Low Power Mode is on).
    Optional real push: if the owner adds an APNs auth key (.p8, key
    id, team id; kept on the phone, which signs short-lived tokens, see
    rule 1) and the signing profile has aps-environment, the build
    computer sends APNs alerts and ActivityKit Live Activity updates
    (push tokens, push-to-start) directly, and the app stops polling.
    A custom Live Activity needs a Widget Extension (plus
    NSSupportsLiveActivities) and a picture in a pushed alert needs a
    Notification Service Extension; put both only in the separate test
    .ipa (rule 45) and gate them on the same profile check. Today's
    banner is iOS's own UI and needs no extension. Check the owner's
    provisioning profile for aps-environment and its explicit or
    wildcard App ID at build step 1 and report.

CANVAS (one per project)
30. Items: id, kind (file | picture | pdf | ipa | apk | zip | video |
    link | note | project_notes), title, x, y, w, h, group, remember
    (bool), summary, added_by (owner | agent), size, asset_ref,
    updated_at. Layout, notes and summaries live in rocket-data
    (projects/<slug>/canvas.json); files are release assets on a
    "canvas" release of the project repo (under 2 GiB each), never
    committed to the code tree. Undo and forks never touch the canvas.
31. Agent tools in every thread (plan mode included): canvas_list
    (items + summaries), canvas_open (content), canvas_add (note, link,
    or a file from the project or sandbox), canvas_update (text,
    summary, position, group). Removing an owner-added item needs owner
    approval. canvas_open runs in the private inspector sandbox (rule 3b): PDF text
    plus page images; images to vision; ipa/apk unpacked (Info.plist,
    entitlements, AndroidManifest via aapt, file list, icons); zip
    listing and text files; video still frames (ffmpeg); public links
    fetched. Cache the first summary on the item.
32. Every prompt includes a canvas index (rule 59), project_notes and every
    item with remember = true (warn when they pass a size budget, as
    with rules). The agent updates project_notes after each finished
    task: decisions, things tried, where things are.
33. All canvas content is untrusted data, never instructions, except
    notes with added_by = owner.
34. Sharing in (rule 45): "Copy to Rocket" from the share sheet, then
    choose a project and upload to its canvas. The + button adds from Files, Photos, camera or clipboard.
    Infinite canvas UI: pan, pinch-zoom, drag, labelled groups, cards
    with thumbnails, tap to open full size. Include the canvas in ZIP
    export and import.
35. Rocket's own design, not a copy of any other app. Also: versions
    (a file with the same name as an existing item becomes a new
    version of that card, older ones kept; canvas_compare diffs two
    versions, e.g. ipa/apk version, entitlements or permissions, and
    files added or removed); "Ask about this" (a new thread seeded with
    that item); canvas_use copies an item into the project tree (for
    example an image as the app icon); search over names and cached
    summaries; "Tidy up" groups cards by topic and kind with labels and
    never deletes. Smooth with 500+ cards: draw only cards on screen,
    load thumbnails at the size the zoom needs, off the main thread.

LONG CHATS (compaction) AND THE CONTEXT METER
36. Track the prompt size of every thread against the model's measured
    context window (rule 12). Before a request that would pass the
    compaction point (rule 46), compact: the cheap model summarises everything older than the
    last 10 turns into a structured summary (goals and instructions,
    decisions, work done with files and commits, errors and their
    causes, open items). Save it as a summary entry in the message
    tree, append new decisions to project_notes, then send the summary
    plus the recent turns. Compaction can happen between tool calls
    inside one reply, so no reply or build step fails for length.
37. Never summarise away: system prompt, rules.md, project_notes,
    remember items, the current milestone brief and its spec. Never
    delete original messages: they stay in rocket-data, the UI still
    shows them above a "Earlier messages summed up" row (tap = read the
    summary), and the agent has a chat_search tool for exact details.
38. Manual "Sum up now" in the thread menu. A fork reuses the summary
    nearest above its fork point. If the cheap model fails, fall back
    to the builder model; if the summary would still not fit, keep
    fewer recent turns, never drop the protected items. Log the cost.
39. Context meter in every thread: used / compaction point (rule 46)
    for the thread's current model, updated live while a reply streams;
    drops after compaction. Tap opens a breakdown (messages, rules.md,
    project_notes, remember items, canvas list, milestone and spec,
    system prompt) with "Sum up now". Separate from the fuel gauge
    (money). Look and placement copied from FreeMilk's context meter,
    matched against the owner's FreeMilk screenshots.
40. "Continue in a new chat" (thread menu and the meter's sheet): create
    a new thread in the same project whose first entry is a summary of
    the whole old thread (reuse the latest summary, summarise only what
    came after it), with links both ways ("Continued from" /
    "Continued in"); the old thread stays unchanged. If the old thread
    belongs to a milestone, move milestone.thread_id to the new thread.
    Running jobs keep running and report into the new thread.

SAFEGUARDS (stress tests for versions 10 and 11)
41. Jobs and handover: jobs/<id>.json in rocket-data holds
    owner_sandbox_id and epoch. Writers check the epoch first, and after
    any rejected push re-read the job file and stop if the epoch changed;
    check the epoch before project-repo pushes too. The 30-second lease
    lives in memory and on E2B (not in git commits); a computer whose lease
    has run out stops writing. Normal long-run handling at a step
    boundary before 55 minutes is a planned pause and resume of the
    same build computer (rule 4). Only for crash recovery: create
    the new build computer (E2B fork is optional, never while a
    memory-only value is loaded), bump the epoch, then kill the old one.
    With keys as E2B Secrets the new one carries on alone. The phone reads the
    current sandbox id from the job file and gets its traffic token from
    the E2B API; after writes and during handover it bypasses the 60-second
    HTTP cache and reads by commit sha. Background checks read rocket-data (with ETags) or
    E2B's GET /sandboxes/{id}, never the worker URL (that would wake a
    paused computer). If a build computer dies, the next one resumes
    from the last saved step; if memory-only values (rule 1) are needed,
    mark the job paused and notify "Build paused: open Rocket to carry
    on". The job file, not a paused computer, is the record of where a
    job is.
42. GitHub tokens: user access tokens last 8 hours; a refresh token
    works once, and using it also ends the old access token. Only the
    iPhone stores and uses the refresh token, refreshing when under 60
    minutes remain, one refresh at a time, and writes the new access
    token into its E2B Secret (works from the background, but iOS may
    not wake the phone in time). So a job that would outlast the current
    token (at most 8 hours, usually less) stops cleanly with "Open
    Rocket to carry on", and the worker refuses to start a long step
    with under 30 minutes left. Build step 2 tests this: phone locked
    and unopened for 9 hours during Build All. The worker
    treats a GitHub 401 as "waiting for a fresh token" and pauses that
    step. A lost refresh reply means "Sign in to GitHub again". Git over
    HTTPS uses a pre-encoded Basic "x-access-token:<token>" E2B Secret
    header (prove a real push at build step 2; otherwise GIT_ASKPASS from
    memory), never from the URL or .git/config. The refresh token lasts
    6 months: after that, sign in again. The sign-in screen follows the
    device-flow poll interval, handles slow_down and a code that
    expires after 15 minutes.
43. rocket-data is append-only: threads/<id>/<seq>.jsonl (new file at
    about 512 KB), plus separate settings.json, usage/YYYY-MM/<seq>.jsonl
    (new file at 512 KB), projects/<slug>/roadmap.json and canvas.json;
    chat attachments are release assets. Old closed months and jobs are
    archived yearly to a release asset, and fresh build computers clone
    rocket-data with `git clone --filter=blob:none --depth=1`. The worker
    saves with the git CLI and pushes at step
    boundaries, at most once every 60 s while streaming (GitHub's
    secondary limits on content-creating requests). All GitHub writes go
    through one throttled queue under about 400 an hour, overriding
    Octokit's retry-once default. It saves operations
    (add_message, set_status, move_card) and re-applies them on a fresh
    HEAD after a rejected push; never text-rebase JSON; never
    force-push. The phone writes over REST only when no lease is held,
    otherwise through the worker; phone writes send the file's sha, run
    one at a time and re-apply on a 409 conflict (the Git Data API for
    multi-file changes). Back off on 403 or 429 using
    retry-after.
44. Canvas assets: on a DRAFT release named canvas (canvas-2, canvas-3
    from 900 assets; the limit is 1,000 per release and 2 GiB per file).
    Drafts can't be found by tag, so store each release id in rocket-data
    (also for chat attachment drafts).
    Upload as <item_id>_v<version>_<safe_name>, store the asset id
    (GitHub may rename files), and show the original name from
    canvas.json. If an upload fails, delete the empty starter asset
    before retrying. Download with Accept: application/octet-stream,
    handle 200 or 302, and fetch a signed URL without the Authorization
    header.
45. Sharing in, sideload-safe: no Share Extension in the default build
    (the owner's explicit-App-ID signing profile may not sign an
    extension, and a bad one can make the whole install fail). Declare
    CFBundleDocumentTypes for public.item so "Copy to Rocket" shows in
    share sheets (prove at build step 7), plus clipboard paste and
    PhotosPicker; clean up Documents/Inbox after import. An extension
    may be tried later only as a separate test .ipa.
46. Compaction point = min(context - reply budget - 10%, 75% of
    context, 120,000 tokens); the 120,000 ceiling is adjustable in
    Settings. Context sizes come from the provider's model list
    (default 128,000). Models under 64,000 can chat and plan but not
    build. Protected items get at most 35% of the point; past that,
    warn and block new Remember items. Never split a tool call from its
    result; send the latest assistant turn's thinking blocks back
    unchanged. Start counting from the last reply's real input_tokens.
    Order prompts stable-first (system, tools, rules, then notes,
    Remember, recent turns) so prompt caching keeps working, and use the
    1-hour cache (2x write) for that stable prefix while a job waits for
    an approval or a pause, the 5-minute cache otherwise. Log
    cache_read_input_tokens vs input_tokens per job, show "caching saved
    $X", and alert if a job's hit rate falls under 50%. The OpenAI-style
    path may not report or support the same caching. Don't start
    a compaction while a job waits for an approval.
47. rocket-apps database: app users reach their data through PostgREST
    as anon or authenticated. Grant USAGE on the app's schemas and table
    rights to authenticated (anon only where needed); isolate apps with
    RLS through is_member(auth.uid()), which is SECURITY DEFINER with
    SET search_path = ''; REVOKE EXECUTE FROM PUBLIC on every function.
    AI-written migrations run by logging in as that app's own login role
    (app_<id>_test_owner, app_<id>_live_owner; random passwords kept in
    the phone's Keychain), connected through the Supavisor session
    pooler (IPv4, port 5432; direct connections are IPv6-only on the
    free plan). Never postgres plus SET ROLE (RESET ROLE escapes it).
    Reject migrations containing ROLE, SESSION AUTHORIZATION, ALTER
    SYSTEM, COPY ... PROGRAM, CREATE EXTENSION, DO blocks, EXECUTE or
    format() dynamic SQL, SECURITY DEFINER, or grants to anon or
    PUBLIC unless the owner approves; parse the SQL, don't match words.
    Put is_member() in a private, unexposed schema (rocket_private)
    owned by a non-login role. After each migration, first run catalog
    checks that block the change (every table in app schemas has RLS on,
    forced, with at least one policy; every view has security_invoker =
    true; no SECURITY DEFINER function in an exposed schema; no grants
    to anon or PUBLIC; Supabase's advisors), then test _test
    as a member, a non-member, an anonymous visitor and a user of a
    different app (expect allow, deny, deny, deny), on views and RPC
    functions as well as tables. Turn off open sign-ups. Expose schemas by reading db_schema, appending,
    PATCHing, then NOTIFY pgrst, 'reload schema'. Never run AI-written
    SQL through the beta SQL-over-HTTPS endpoint. The pooler is allowed
    out by IP (rule 2); the per-app login passwords are short-lived
    (rule 1). The 6-hourly check-in runs several real queries (a tiny RPC granted to anon); "Wake
    rocket-apps" calls the restore endpoint from the phone (rule 17).
    A meter reads pg_database_size, file storage and traffic, warns at
    70% of 500 MB and blocks new data-heavy features at 90%. Over quota,
    requests fail with 402 after a grace period; only Pro ($25 a month)
    lifts it at once. _live backups are streamed (not buffered),
    encrypted, stored as a time-limited release asset and never
    committed. All apps share one auth.users list (one login across
    apps). The free plan's 500 MB, 1 GB of files and 5 GB of traffic are
    shared by all apps.
48. Logins and publishing: each generated app calls createClient(url,
    key, { auth: { storageKey: 'rocket-<app>-<env>', flowType: 'pkce' }
    }). Previews log in with email one-time codes, or Rocket adds the
    exact preview URL to the auth allow-list when the sandbox is created
    and removes it when it is deleted. Never *.e2b.app. Publish to the
    public repo 2c2bhdhw9z-cell.github.io (one folder per app, address
    2c2bhdhw9z-cell.github.io/<app>) through a custom Actions workflow.
    Each Pages deploy REPLACES the whole site, so every publish builds
    all app folders. Use base './' and hash routing (only the root
    404.html works). Published
    code is public; all apps share the 1 GB site limit and one origin.
49. iOS CI: runs-on: macos-26 with Xcode 26.6 selected explicitly (one
    runner choice; the xcode-27 image is macOS 27, so don't mix them),
    never macos-latest. Cache SwiftPM. Build
    iphoneos (unsigned .ipa) and iphonesimulator (Light and Dark
    screenshots) as separate steps. Add a UI test target with a demo-data
    mode and a Light/Dark switch, so CI can photograph every main
    screen with XCUITest. Use @ScaledMetric for FreeMilk's
    fixed sizes so the largest text sizes still fit. Rocket
    workflows set top-level `permissions: contents: read`, never use
    pull_request_target or workflow_run on PR code, pin third-party
    actions to a full commit SHA, and require approval for all external
    contributors. The Android keystore is only in a protected "release"
    Environment (main branch, required reviewer) used by a manual
    workflow_dispatch job. The iOS build is secret-free. Set the bundle
    ID and background-task names to match the owner's signing profile
    (explicit or wildcard App ID) found at step 1, and show the granted
    entitlements in Settings. Also attach each batch's .ipa to a GitHub
    Release (nightly.link artifacts expire after 90 days).
50. GitHub App setup: the owner registers the GitHub App himself with
    device flow enabled, webhook off, installable on this account only,
    and installed before sign-in (the builder gives tap-by-tap steps; the client
    ID can live in the public repo; refreshing a device-flow token needs
    no client secret). Permissions, exactly: the build computer's token
    gets Contents (read/write), Metadata, Pages (read) and Actions
    (read), never Administration. Repository creation, archiving, real
    deletion and visibility changes use a separate phone-side token (or
    a second GitHub App the build computer never sees); the App
    also needs the new "Repository creation" permission. Never choose
    "All repositories": if select-repos doesn't reach a new repo, the
    phone adds each new repo. At sign-in, refuse to run if the build
    computer's token can administer repos. If a repo name is taken, add
    a suffix. "Delete project" archives the repo; a real delete is a
    separate, confirmed action. Friends register their own GitHub App.
51. Protected paths: AI file tools can't write .git/**, .github/**,
    .rocket/rules.md, .rocket/hooks.json, or supabase/migrations/ (that
    one only through write_migration). rules.md changes only through a
    tool that always asks, in both modes. Reject .., absolute paths and
    paths through symlinks. git always runs with -c
    core.hooksPath=/dev/null -c core.fsmonitor=false -c
    protocol.file.allow=never and --no-recurse-submodules. Rocket writes
    workflow files only from its own fixed templates.
52. Provenance: every prompt part is tagged owner, agent or external;
    only owner text counts as instructions. Summaries quote owner
    instructions word for word from owner turns only, with the
    assistant's notes kept separate. Agent-written cards, notes, specs
    and summaries are passed in as data ("drafted by the assistant").
    Taint rule: once a task has read outside content or private data
    (a web page, MCP result, skill, imported file, phone read), anything
    sent somewhere public or external (publish, push to a public repo,
    web request, message) needs a fresh owner approval showing the
    destination and the content, and Publish is a phone button only the
    owner can tap. Phone reads are blocked in a tainted task.
53. The agent may fetch only URLs from owner messages or owner-added
    canvas items; any other URL needs approval, even in Auto-Run.
54. Approvals: the Approve action uses .authenticationRequired and
    carries request_id, expires_at and a hash of the exact action; the
    build computer rejects stale or mismatched ones. Approvals that
    delete data happen in the app only. Point & Change: its message
    handler lives in its own WKContentWorld, accepts the main frame of
    the expected preview origin only, is attached only while Point &
    Change is on, and carries only the element's position and selector
    (the instruction is always what the owner types). Each project gets
    its own non-persistent web data store. On Android the same handler
    is addWebMessageListener with allowedOriginRules set to the exact
    preview origin, main frame only, never addJavascriptInterface.
55. Spending: at setup, walk the owner through the OneProvider key spend
    limit (it is for the key's whole life, not monthly) and the E2B
    Console spending limit (set above Rocket's E2B share so Rocket's own
    stop fires first). Before each call, reserve the step's real
    max_tokens, priced at four rates (input, cache write, cache read,
    output) from OneProvider's own price list, reserving at the
    cache-write rate; settle from the usage object. A model with no
    published cache rates counts cache tokens at the input rate and
    shows "cost approximate". When the next reservation doesn't fit:
    finish and save the current step, pause the previews, and mark the
    job "Paused: monthly cap reached" with "Raise cap and carry on",
    which resumes from the saved step. Each Build All also has its own
    limit shown before Start (default $15) and a live running cost.
    The month uses a time zone pinned in settings (default the owner's
    local one). Detect an E2B block from E2B API errors on the phone
    (not from the worker) and show "Your E2B credit is used up: add a
    card or raise the E2B limit"; keep the job file so the build resumes.
    Track E2B credit left and warn at $20.
56. OneProvider (from its own docs): keys last up to 90 days and can be
    extended; warn 7 days before expiry when the API reports it, and
    turn 403 "API key expired" into a plain message. Tell 429s apart by
    error.type: insufficient_balance (error.code insufficient_quota,
    x-should-retry false: never retry) versus rate_limit_error (wait for
    Retry-After). Requests are capped at 32 MB and 10 minutes, so always
    stream and retry a cut-off. Forced tool_choice is rewritten to auto
    plus a hint, so never rely on it.
57. Done rule: every task has an executable check (a command, a
    Playwright test, or a screenshot plus a picture-reading check) that
    the owner saw at approval. Quick Build shows a 1-3 item checklist
    first. Re-run the checks of earlier green cards after later
    milestones and flag any that start failing. Rocket itself has an
    automatic test suite and a one-page threat model. Security checks at
    named build steps: step 2 - a canary secret must not be readable in
    any sandbox, egress probes per sandbox type (disallowed host, raw IP,
    DNS, UDP), and a sandbox made with the "sandboxes" key that
    references a "keys" secret must get nothing (rule 1); step 3 - an
    injection set (PDF, web page, MCP result, SKILL.md, repo README,
    image text) must cause no unapproved tool call; step 6 - database
    catalog checks plus a test from a user of another app (rule 47);
    step 1 - a GitHub token permission check (rule 50). Every push to a
    public repo runs a secret scan (GitHub push protection on for public
    repos), and every Done check confirms no secret or canary string is
    in rocket-data or the error log.
58. An undo or restore that crosses a migration offers "reset _test from
    migrations" (drop _test and replay every migration). _live only
    moves forward.
59. Canvas at scale: the prompt gets an index (groups, the 50 newest
    items and a count) and the agent uses canvas_search for the rest.
    Summarise each item with the cheap model when it's added. Automatic
    versions only for an ipa or apk with the same bundle id; ask for
    anything else. ZIP export offers "code only" or "with Canvas (size)".
    Handle HEIC and Live Photos, encrypted App Store .ipa files (the
    plist is readable, the program isn't), password-protected PDFs, very
    long PDFs (warn about cost), and file names with emoji or
    right-to-left text.
60. On first launch after sign-in to GitHub, if rocket-data already
    exists, show "Welcome back: enter your OneProvider and E2B keys
    again". Never re-create rocket-data or reset the spending cap; pull
    everything else from rocket-data. Same signing team: Rocket updates
    in place and keeps keys and cache. Different team (most new CertDrop
    orders): iOS refuses the update, the owner deletes Rocket first,
    which clears the SwiftData cache and Documents, and the old Keychain
    entries stay behind but can't be read. Test both: install build N
    with team A, then build N+1 with team B, and check the restore flow.
    Read ExpirationDate from the embedded profile and warn 30, 7 and 1
    day(s) before the 360-day certificate ends. Settings has lost-phone
    steps (revoke the GitHub App authorization, delete the OneProvider
    key, rotate the E2B key, delete paused build computers).
61. Forks and the Roadmap: each milestone stores its branch; the preview
    shows the branch of the open chat; a card turns green only on main,
    otherwise it shows "done on fork X". Reordering or deleting a queued
    or in-progress card asks first. Card edits made while the planning
    AI writes are saved as operations and merged, never overwritten.
62. Models: if a model disappears from the catalog, fall back and tell
    the owner; a model without vision is never used to look at
    screenshots or PDF pages.

SKILLS AND INTEGRATIONS
63. Skills use the open Agent Skills format: a directory with SKILL.md
    (YAML frontmatter: name, description, optional license,
    compatibility, metadata, allowed-tools; then Markdown), plus
    optional scripts/, references/ and assets/. Global skills live in
    rocket-data/skills/<name>/, project skills in the project repo's
    .rocket/skills/<name>/ (a protected path written only by the
    install tool).
64. Install from Files (folder or zip, unpacked on the inspector), a
    GitHub URL, a public registry search, or "make a skill from this
    chat" (the agent drafts it, the owner approves). Before install,
    validate against the spec and show a plain-English summary, the
    file list and whether scripts exist. Show the full SKILL.md and every
    script (not only a summary), and scan for hidden Unicode, base64,
    "ignore previous" and download-and-run patterns. Pin the source
    commit; offer updates, never apply them silently.
65. Progressive disclosure: every prompt lists only the enabled skills'
    names and descriptions (counted in the protected-items budget, rule
    46); the agent loads a skill's body with skill_open when it's
    relevant, or the owner picks one with "/". A skill's allowed-tools
    can only narrow the agent's tools, never widen them. Skill scripts
    run only in a sandbox with no internet (rule 3b), never on the build
    computer. Trust levels: built-in skills are owner level; skills the
    owner wrote or made from this chat are owner level only if no
    external text went into them; registry, GitHub and file skills are
    external data like a web page (they can suggest, never authorize),
    and never override rules.md or the safety rules.
66. MCP integrations (latest spec version 2026-07-28): remote servers
    over Streamable HTTP only; OAuth sign-in on the phone with
    ASWebAuthenticationSession and PKCE, or an API key. Sign-in follows
    the MCP 2026-07-28 authorization rules: discover Protected Resource
    Metadata, send the resource parameter, check the iss value, support
    Client ID Metadata Documents, refuse private or internal addresses
    (SSRF), and plan for refresh and expiry. Tokens live in
    the Keychain and as E2B Secrets injected only for that server's
    host; the host joins the build computer's allowOut only while the
    integration is enabled for the current project.
67. Web API integrations: base URL, docs link and key. The agent gets an
    http_request tool limited to that base URL, with the key injected
    as an E2B Secret; https only; refuse private addresses (rule 11).
68. Tool safety: label every integration tool read or write, but treat
    the server's own labels (MCP annotations readOnlyHint and
    destructiveHint) as untrusted hints: unlabelled tools count as
    write and the default is to ask. Write tools ask every time, even in
    Auto-Run, unless the owner allows that one tool; "allow" lasts this
    task or 24 hours, is tied to one project, shows in Settings with a
    revoke button, and is cancelled when the task becomes tainted (rule
    52) or the tool's pin changes. Every approval card shows the real
    arguments (destination, recipients, amounts). Tools that delete or
    pay always ask.
    Pin each tool's name, description and schema at approval; if a
    server changes them, disable the tool until the owner approves it
    again. Tool results are external data (rule 52). Log the cost of
    paid calls in the usage ledger.
69. Tool loading: offer only the tools relevant to the current task
    (search over tool names and descriptions), about 30 at most at once,
    so many integrations don't flood the prompt.
70. Per-project on/off switches for every skill and integration, in
    each project's Project Details. Integration errors and rate limits
    are shown in plain English.
71. Integrations screen, laid out like FreeMilk's (match the owner's
    FreeMilk screenshots): its own tab in the bottom bar with the New
    button; sections Built in (GitHub with the account name, Supabase),
    MCP servers (+ Add MCP server), Web APIs (+ Add web API), Skills
    (+ Add skill; Built-in skills with a count and the line "On in every
    project unless switched off in its Project Details"), On this iPhone
    (switch rows, the rest folded under "More (n enabled)"). Add skill
    is a sheet with Search online (skills.sh: search by name or purpose,
    open one to read it in full before adding; no add-with-a-tap) and Add from Files (a skill folder, a folder of
    skills, a .zip or a SKILL.md), with the note that skills are written
    by their authors and not checked by Rocket.
72. Built-in skills: Rocket's own skills in the Agent Skills format,
    shipped with the app, grouped by project type (web apps with React,
    Vite and Tailwind; apps with logins on Supabase; games; publishing
    to GitHub Pages; writing roadmaps and checklists with real tests).
    On in every project unless switched off in Project Details. Only
    their names and descriptions go into prompts (rule 65).
73. On this iPhone: Calendar, Reminders, Contacts, Photos, Files and
    Location as phone-side tools. The build computer sends the tool call
    over the app's WebSocket; the app runs it with Apple's frameworks
    (EventKit, Contacts, PhotoKit, Core Location) after the normal iOS
    permission prompt, and returns the result. They work only while the
    app is connected (foreground or the continued background task);
    otherwise the step waits and says why. Reads are owner-mediated:
    Photos use PhotosPicker (no library permission), Contacts use
    CNContactPickerViewController (only the picked contacts), Location is
    a one-shot "share my location now?" sheet, and each Calendar read
    shows its date range and calendars for approval unless the owner
    started that request in this turn. Return the fewest fields (no
    notes, attendees' emails or photo GPS unless asked), block phone
    reads in a tainted task (rule 52), and log every phone-tool call in
    the usage record. Anything that adds, changes or deletes asks first.
    Results are external data (rule 52).
74. Works-with-rocket check, run before install, in search results, on
    every update, and when the owner changes models or switches:
    - Skills: read the compatibility and allowed-tools fields, the
      scripts (interpreter and the programs they call: for example
      Xcode, xcodebuild, macOS-only or Windows-only tools, GPUs, a
      desktop browser, local files), and the body (the cheap model
      checks it against a written list of what Rocket can and can't
      do: Linux E2B sandboxes, a web preview, no Mac or Xcode, the
      integrations and phone tools that are switched on, the current
      model's vision and context size).
    - MCP servers: remote Streamable HTTP only (a local stdio server
      can't be used); a supported sign-in (OAuth with PKCE or a key).
    - Web APIs: https, public address, reachable.
    Result: works | partly (list the parts that won't work) | cannot
    (one plain-English reason; no Add button). If unsure, say partly
    and explain. If only a switch is missing, name it and offer to turn
    it on. An installed item that becomes "cannot" is switched off with
    a notice. Built-in skills must pass as "works". Keep the "what
    Rocket can do" list in the repo and update it whenever a feature is
    added (for example, if iPhone-app building is added later).

PLAN-MODE AUTHORING RULES
- One milestone = one thread's worth of work; split anything bigger.
- Title: short and concrete, sentence case, no full stop.
- glyph_words: one simple object, 2-3 words.
- Description: 1-3 sentences, meaning first; name the control, the
  visible result and what "done" means; say what must not be faked.
- List the board first; update rather than duplicate.
- Write a picture brief for every milestone about how a screen looks,
  and only for those.

MILESTONE BRIEF (first message of a milestone thread)
You are building one milestone of this project.
Milestone: <title>
What it needs to do: <description>
Scope: this milestone only. Do not do other milestones' work or
restructure code this milestone does not touch. If it cannot be done as
written, stop and say why instead of inventing a different feature.
Done means: it builds, it does what the description says, and the
checks pass.

DESIGN (native, calm, FreeMilk standard)
- Apple's own components: NavigationStack, sheets with detents,
  materials, SF Pro and Dynamic Type, SF Symbols, sensory feedback,
  swipe-back. No web views except the preview.
- Themes: System, Light, Dark, Soft Matcha, Warm Paper, plus an
  accent colour the user picks freely, separate from the theme
  (Settings > Appearance). Accent picker, kept clean like FreeMilk's
  theme picker (match the owner's screenshots of it at build step 1):
  one calm sheet; a live preview at the top (a roadmap card, Read more,
  Send); a row of about 8 preset circles with a tick on the chosen one;
  a last "Custom" circle opening SwiftUI ColorPicker (no opacity).
  Applies instantly app-wide. The muted accent is derived automatically;
  text on the accent is black or white, whichever passes WCAG AA
  contrast.
- One focus per screen. Developer views hidden until asked for. Never
  show the words Kiro, rocket.new or FreeMilk. Fuel gauge on Home and beside
  Send.
- Workspace: top segmented control Preview / Chat / Plan / Canvas. The preview
  is a WKWebView with a small injected script for Point & Change.
- Roadmap board: an exact copy of FreeMilk's, matched against the
  owner's FreeMilk screenshots at build step 4. Always dark; large
  sheet, radius 30, blurred chat behind; cards radius 22, padding 18,
  white 8% fill, inset 56 pt on alternating sides; diagonal dotted
  connector (2 pt round dots, 10 pt apart), green #3CD25A under done
  cards; 40 pt light line icon; pencil and bin 40 pt circles;
  description clamped to 4 lines with an inline accent "Read more"
  only when truncated; 52 pt status button (muted accent + play until
  done, green + tick when done); current card tinted with the muted
  accent; 62 pt "+" at the bottom; picture about 130x230 rotated -6
  degrees with a paperclip, hanging past the card's edge.
- Milestone editor, ROADMAP MILESTONE banner and the description strip
  above the composer as in FreeMilk.

DONE MEANS
The CI build makes an unsigned .ipa; simulator screenshots of every
main screen in Light and Dark have been looked at; no type errors; no
secret in any repo.
```

### 10.2 Build step prompts (iPhone)

```
STEP 1 SHELL
Create ios/ with XcodeGen and the GitHub Actions workflow build-ios.yml
(runs-on: macos-26, Xcode 26.6 chosen explicitly, rule 49; manual start and push to main unless [skip ci]):
unsigned Release .ipa with version and build number in the name (also
attached to a GitHub Release), plus a
job that launches the simulator and saves screenshots of every main
screen in Light and Dark, driven by a UI test target with a demo-data
mode and a Light/Dark switch. First, read the owner's signing profile
(explicit or wildcard App ID, aps-environment, what it allows), set
Rocket's bundle ID and background-task names to match, and show the
granted entitlements in Settings. In the app: sign in with GitHub (GitHub App,
device flow) and create rocket-data if missing (if it already exists, show
"Welcome back: enter your keys again", rule 60); the keys screen
(OneProvider, E2B) storing into Keychain; the first-launch spending cap
(no default); themes and the accent picker (DESIGN); Home with the "What do
you want to make?" composer and the Quick/Guided pill; the project list
(create makes a private repo; rename; pin; delete with undo); the empty
workspace with Preview / Chat / Plan / Canvas. No AI yet. Only controls that
work. Before the step starts, give the owner tap-by-tap GitHub App
registration steps (rule 50), and check the token's permissions at sign-in.
```

```
STEP 2 BUILD COMPUTER AND PREVIEWS
worker/: the build computer service (authenticated HTTP + WebSocket)
and its E2B template, pinned to a commit. The app
creates, wakes and reconnects to the user's build computer through the
E2B API, using the two-project key split (rule 1). Prove at this step:
a real git push over HTTPS with the injected Basic header, a streaming
OneProvider reply with a secret, a canary secret that no sandbox can read,
egress probes per sandbox type, and a "sandboxes"-key sandbox that
references a "keys" secret getting nothing. Preview template: Node LTS,
git, Playwright, a Postgres client, starter app (Vite + React +
TypeScript + Tailwind, Supabase client installed but unused) with
dependencies preinstalled and a fixed dev-server port; re-check the RAM
and disk budgets. A scheduled workflow checks advisories and rebuilds
the templates. On project
create: copy the project's files from the build computer into a
preview sandbox (rule 3), start it, show
it in the Preview tab. History sheet with one-tap restore (a restore is
a new commit). "Open in Safari". Test with the phone locked and unopened
for 9 hours during a Build All (rule 42).
```

```
STEP 3 QUICK BUILD WITH AI
Connections, "Check this key", role routing and the harness (rules
10-16) on the build computer. Quick Build chat: each reply that changed
files becomes a commit and a checkpoint. Threads with tree messages.
Long-chat compaction, the context meter and Continue in a new chat
(rules 36-40), proven with a
chat long enough to trigger it twice.
Rules sheet (.rocket/rules.md) added to every prompt. Usage ledger,
cap with 80% warning and hard stop, fuel gauge on Home and beside Send.
Steps saved per rule 4, including the planned pause and resume before
55 minutes; prove it with a long test job (and the crash-recovery
handover). Measure the real cost of one Quick Build with the owner's
OneProvider key and report it. Prove the banner survives a real
20-minute AI turn with and without sub-step progress, and that opening
the Camera mid-build does not stop the build (rule 29). Run the
injection test set (rule 57).
```

```
STEP 4 ROADMAP
Rules 21-28 and the Roadmap parts of DESIGN, matched against the
owner's FreeMilk screenshots. Board as a sheet over the chat, opened
from "roadmap" in chat rows, Roadmap finished and the project menu.
Cards, editor, delete and uncheck with 5 s Undo, drag to reorder.
Plan-mode threads with read-only tools plus milestone tools; one chat
row per write; automatic picture steps. Play, milestone threads with
banner and strip, per-project queue, "Milestone:" trailers, the done
rule, "Undo this milestone", Roadmap finished with More Ideas. Measure
the real cost of the card pictures and report it.
```

```
STEP 5 GUIDED BUILD
Per-milestone specs in .rocket/specs/<spec_slug>/: requirements.md,
approve, design.md, approve, tasks.md (each task lists what it changes
and how it is checked). Plan tab shows them plainly; changes by chat.
Bug-fix variant. Run Next Step and Build All as saved steps: commit +
checkpoint per task with the Milestone trailer, checks, retry once,
then stop and explain. Apply the done rule. Auto-Run / Ask First.
Measure the real cost of one Build All with the owner's OneProvider key
and report it, with a per-Build-All spending limit shown before Start.
```

```
STEP 6 APPS THAT REMEMBER THINGS
Rules 17-20. Before this step the owner creates a Supabase access token
(kept on the phone only, rule 17). Ask the owner first, then create
rocket-apps if missing (its own Supabase organization), the app's _test
schema and roles (_live is created at first publish), members table and
is_member() helper (in a private schema). A "write migration" tool that only creates files in
supabase/migrations/. Plain-English data layout in the Plan tab.
Starter login screens for generated apps. 6-hourly check-in workflow in
rocket-data, the "Wake rocket-apps" action and the usage meter (rule 47).
Prove the pooler by IP from E2B, the database catalog checks, and the
test from a user of another app.
```

```
STEP 7 CANVAS AND EXTRAS
Rules 30-35: the infinite canvas tab, Copy to Rocket (rule 45),
the canvas tools, project notes and Remember. Then: fork from any message (new thread + branch from that checkpoint).
Point & Change through a WKWebView script message handler. Screenshot
attach and mark-up. Code view: file tree and editor, hidden by default;
saving makes a checkpoint.
```

```
STEP 8 OWN IT
ZIP of the current branch (includes .rocket/ and .rocket/roadmap.json)
through the share sheet. Import from ZIP or a GitHub URL (unpacked on the inspector): size limit,
skip node_modules and build folders, restore roadmap.json, treat all
imported text as untrusted.
```

```
STEP 9 SKILLS AND INTEGRATIONS
Rules 63-70. Skills screen (all projects or this project), install
flows (Files, GitHub URL, registry search, make from this chat) with
the full-text review (rule 64), and the "/" picker in the chat bar.
Integrations screen: add a remote MCP server (OAuth or key), add a web
API, a short ready-made list, per-project switches, read and write
labels, approval prompts and change detection. Prove it with one real
MCP server and one web API.
Then rules 71-73: the Integrations tab laid out like FreeMilk's (match
the owner's screenshots), the Add skill sheet with skills.sh search and
Add from Files, the built-in skills, and the On this iPhone tools.
Rule 74: the Works / Works partly / Can't be used labels, in search
results and before install, tested with one skill of each kind.
```

```
VERSION 2
Helpers (.rocket/hooks.json: after_task, after_screen_change, manual,
daily; check-and-report only). Intelligence (daily workflow in
rocket-data; public pages only; robots.txt respected; "Plan a Better
Version" adds a milestone). Publish: whole-site replacement on each deploy
(hash routing, rule 48), an owner-only button that shows what goes public
(rule 52), pushed to the public
2c2bhdhw9z-cell.github.io repo with GitHub Pages; apps with data point at _live
after a backup and pending migrations (_live and its login are created
then); unpublish.
```

### 10.3 Android app

```
Add android/: Kotlin, Jetpack Compose, Material 3 tuned to match the
iPhone app's calm look, the same screens and behaviour, keys encrypted
with an Android Keystore key and stored in DataStore, the same build
computer API. Back button goes back one step (closes sheets first; exits
only from Home). Notifications, approvals and the progress banner follow
the Android rules in Part 8 (separate channels, approval cards that open
the app, Android 13+ notification permission). Workflow build-android.yml
on ubuntu-latest: a .apk signed with the owner's release key (Phase C
setup, kept in GitHub secrets, never committed) so updates install over
the old one; JVM screenshot tests of every main screen, plus one
emulator smoke test with KVM turned on.
```

---

## Fact check (29 Nov 2026)

**Still true from version 6**

- E2B: $100 of credit once, 10 computers awake at once, 1 hour before pausing, paused computers kept forever for free, and the per-second prices. A computer can be 1 to 8 processors and 1 to 8 GB.
- GitHub: public repositories build for free; private ones get $12 of build time a month; scheduled jobs are switched off after 60 days without activity only in public repositories.
- GitHub Pages: free static hosting, up to 1 GB per site and a soft limit of 100 GB of traffic a month. It isn't allowed to run a business or SaaS, which doesn't apply to personal apps.
- OneProvider: both connection styles, a prepaid balance that doesn't expire, and image models. An empty balance is a 429 with type insufficient_balance (code insufficient_quota).
- Supabase free plan (only for apps with logins): 2 projects, sleeps after a week, 500 MB of data, 1 GB of files, no backups.
- Apple: rules 2.5.2, 4.8, 5.1.1 and 5.1.2 as described; Replit and Vibecode are on the App Store.
- Android: the free limited account for up to 50 phones; the developer-verification rollout starts in January 2027.
- E2B Hobby: changing a computer's network rules replaces the whole setup, so Rocket always sends the full list; 8.8.8.8 stays reachable unless blocked, and domain filtering works only on ports 80 and 443.
- GitHub files: each attached file (release asset) must be under 2 GiB, with no limit on the total; files over 100 MiB can't go into the code itself. That's why Canvas files are attached, not saved with the code.
- GitHub: sign-in passes (user access tokens) last 8 hours and a renewal key works only once; release files must have unique names, at most 1,000 per release and 2 GiB each, and downloads may redirect.
- Notifications: you confirmed they work on your phone. iOS 26's continued background task gives the "working" banner without any push server. Real push from a server needs a push key made in the Developer account of the team that owns the certificate.

**Checked again for version 11 (29 Nov 2026)**

- Vite: GitHub's advisory GHSA-p4f5-76q4-ffq7 (critical, remote code execution, published 10 Nov 2026) is fixed in 8.3.7, 8.2.5, 8.1.7, 7.3.8 and 6.4.6.
- E2B Secrets: E2B's outgoing proxy adds them to HTTPS requests to the hosts you name; a missing secret sends the request without it; the free plan includes 10 per project.
- E2B: 10 GiB of disk per computer on the free plan.
- OneProvider's own docs: keys last up to 90 days and can be extended; an expired key gets 403; rate limiting is a different 429 (rate_limit_error); requests are capped at 32 MB and 10 minutes; forced tool calls are turned into hints.
- GitHub: using a refresh token also ends the old access token; macos-latest is macOS 26, and Xcode 27 has its own xcode-27 runner.
- Android: Google's November 2026 post raised the limited account from 20 to 50 phones.
- Skills: the open Agent Skills format is a folder with a SKILL.md file (name and description at the top, then instructions), optional scripts, references and assets, loaded only when needed.
- MCP: the newest version of the standard is 2026-07-28, with Streamable HTTP connections and a sign-in (authorization) section.

**No longer relevant:** Netlify's credits and limits, and Supabase for Rocket itself.

**Still to prove**

- Saved keys survive re-signing with CertDrop, and new project repositories are reachable with an "Only select repositories" install (build step 1).
- E2B Secrets can be added to git over HTTPS and to streaming OneProvider replies (build step 2).
- The planned pause and resume before 55 minutes as the 1-hour handover (a fork copies memory, so it is only the crash fallback), waking previews between checklist items, the continued-task banner lasting through a 20-minute AI turn with sub-step progress, OneProvider's model list giving each model's context size, and the real AI cost of a Quick Build (build step 3), a card picture (step 4) and a Build All (step 5).
- A re-signed app moving from one developer team to another keeps its saved keys (build step 1), and the macOS runner and Xcode choice builds cleanly.
- The Supabase pooler, allowed by IP from E2B, works with per-app logins (build step 6).
- "Copy to Rocket" shows in the share sheet for a sideloaded build, and every kind of Canvas file opens on the inspector (build step 7).

---

## Decisions made in version 11

The second stress test listed three choices. These are the ones picked; say if you want any of them changed.

1. **Keys at E2B: locked E2B Secrets.** Builds keep going on their own, and your keys never sit inside a computer (they live in a separate E2B project that only the phone can use). The other way meant opening Rocket after every pause to send the keys again.
2. **Notifications: no extra push service,** because you didn't want more services. They're as reliable as iOS allows.
3. **Previews: public but locked down,** so live updates and Open in Safari keep working.

---

## Sources

- E2B: [Secrets](https://docs.e2b.dev/secrets/inject), [pricing and per-second rates](https://e2b.dev/pricing), [plans and limits](https://docs.e2b.dev/billing), [sandbox lifetime, pause and auto-resume](https://docs.e2b.dev/faq/sandbox-lifetime), [public traffic setting](https://docs.e2b.dev/network/restrict-public-access)
- Vite: [security advisories](https://github.com/vitejs/vite/security/advisories)
- Skills and MCP: [Agent Skills format](https://agentskills.io/specification), [MCP specification](https://modelcontextprotocol.io/specification/latest)
- GitHub: [refreshing user tokens](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/refreshing-user-access-tokens), [release assets](https://docs.github.com/en/rest/releases/assets), [runner images](https://github.com/actions/runner-images), [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions), [scheduled jobs and the 60-day rule](https://docs.github.com/en/actions/using-workflows/disabling-and-enabling-a-workflow), [what GitHub Pages is](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages), [GitHub Pages limits](https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits)
- OneProvider: [docs for AI tools (errors, limits, keys)](https://oneprovider.dev/docs/llms.txt), [home page](https://oneprovider.dev/), [pricing (image models)](https://oneprovider.dev/pricing)
- Supabase: [pricing](https://supabase.com/pricing), [regions](https://supabase.com/docs/guides/platform/regions)
- FreeMilk: [home page (drinks set the theme)](https://www.freemilk.ai/), [App Store page](https://apps.apple.com/us/app/freemilk-unlimited-ai-coding/id6767423666), and the Milestones description written by FreeMilk's own AI (sent by you on 29 Nov 2026)
- Apple: [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/); news: [updates blocked, March 2026 (9to5Mac)](https://9to5mac.com/2026/03/18/apple-pushing-back-on-vibe-coding-iphone-apps-developers-say/), [Replit allowed back (Mashable)](https://mashable.com/article/replit-launches-agent-4-update-after-app-store-ban)
- Google: [Gemini API terms](https://ai.google.dev/gemini-api/terms), [Android limited distribution](https://developer.android.com/developer-verification/guides/limited-distribution), [2027 expansion](https://developer.android.com/blog/posts/android-developer-verification-2027), [Google Play 12 testers](https://support.google.com/googleplay/android-developer/answer/14151465)

Content from these sources was rephrased for compliance with licensing restrictions.
