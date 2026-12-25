---
name: roadmaps-and-checklists
description: Writing Roadmap milestones and Guided Build checklists with real, runnable checks. Use when planning, writing specs or tasks.
license: MIT
---
# Roadmaps and checklists

- A milestone is one thing the owner can see working. Its description ends with "Done when ..." that a person can check on the phone.
- A task changes a few files and names a check that fits the project: `npm run build`, `npm test` or `npx tsc --noEmit` for a web app, `cargo test`, `cargo build` or `cargo clippy` for Rust, `swift build` or `swift test` for a Swift package. An iPhone app names `xcodebuild build`; Rocket's computer has no Mac, so it marks those items as not checked.
- Prefer a test that fails before the change and passes after it.
- Never mark anything done yourself; Rocket does that when every task's check passed.
