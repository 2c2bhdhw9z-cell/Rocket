# Stress test changes applied

Source: STRESS_TEST_REPORT.md. Applied to docs/PLAN.md (version 14). Rocket is personal use for the owner only, so release-only items were skipped. Merged IDs are listed together because one edit covers them. "Rule N" means a numbered rule in the 10.1 Foundation brief.

## Applied

- S1 - Keys moved to a separate E2B "keys" project only the phone can use; the build computer gets a "sandboxes" project with no secrets. Part 4.4, Part 5B, rule 1, step 2 prompt.
- S3 - Supabase access token kept on the phone; the "Supabase" built-in means Rocket's own migration tools only. Part 4.6, Part 5H, rule 17, step 6 prompt.
- S7/G4/R6 - Exact GitHub App permission list, Administration kept off the build computer, "All repositories" dropped. Part 4.3, rule 50, step 1 prompt.
- S4 - Approval rule for anything public or external after outside content was read; Publish is an owner-only button. Part 5B, rule 52, VERSION 2 publish line.
- S5 - Outbound allow-list for preview computers (npm open only during installs); skill scripts run with no internet. Part 5B, Part 5L, 10.1 rules.
- S8 - Catalog checks after every migration, parsed SQL, test with a user of another app. Part 5H, step 6 prompt.
- S13 - Registry, GitHub and file skills treated as outside data; full SKILL.md and scripts shown before install; "add with a tap" removed. Part 3 Step 9, Part 5L, rule 64, skills step prompt.
- S12 - Photo and contact pickers instead of blanket permissions; ask before each calendar read or location share (App Review part left out). Part 3 Step 9, Part 5B.
- S9/S17 - MCP "read-only" labels untrusted, default to ask, time-limited and revocable "allow this tool". Part 3 Step 9, Part 5L.
- S2 - Build computer holds the full power of every key it reaches; keyed calls go through fixed worker functions with method and path allow-lists. Part 4.4, Part 5B, rules 1-3.
- S15 - Encrypted backup outside GitHub, recovery for database passwords and backup unlock key, "Delete all my data". Part 5A, Part 5H.
- V2 - Network updates replace the whole config, so every secret rule is re-sent. Part 5B, Fact check.
- V1 - Supabase pooler allowed by IP, not by name. Part 4.6, Part 5B, step 2 and step 6 prompts, Still to prove.
- R1/S16 - Outbound table (feature, host, sandbox, when open); each preview's own host, no *.e2b.app wildcard. Part 5B.
- R7/G1/R8/E15 - Planned pause at a step boundary replaces the 1-hour handover; new-computer handover only for crash recovery; lease out of git commits. Part 5D, rule 4, step 2 and 3 prompts, Still to prove.
- G2 - Re-read the job file and stop if the epoch changed; epoch check before project-repo pushes. Part 5D.
- G5 - Whole-site Pages replacement; build all app folders every publish; hash routing. Part 3 Step 6, rule 48, VERSION 2 publish line.
- G6/R12/A5 - Unattended builds stall when the 8-hour token runs out; refresh before long jobs; 9-hour locked-phone test. Part 5D, step 2 prompt.
- E1 - Track E2B credit left and warn before it runs out. Part 5C, Part 6.
- E7 - Previews killed when idle, auto-wake off, so none runs all month. Part 4.4, Part 6.
- E3/E8/E13 - "$1 to $10" and "close to nothing" replaced with modelled ranges until measured. Part 6, My choices.
- R2/S18 - Rocket's own security test suite, threat model, canary secrets, egress probes, injection test set at named steps. Part 5F, rule 57, step 2 and 3 prompts.
- AN1/AN2 - One release key signs every Android build; Phase C setup creates key, registers the package, authorizes the phone. Phase C, 10.3 Android prompt.
- A4 - "Welcome back: enter your keys again" restore flow after re-signing with a different team; re-sign test added. Part 3 Step 1, rule 60, Still to prove.
- A1/A2/A17 - Progress ticks on every small step; banner starts only from a tap in the open app; iOS ending the task stops the progress display, not the build; Camera test. Part 5D, rule 29, step 3 prompt, Still to prove.
- A10/A13 - Read the signing profile at step 1; match bundle ID and background-task names; show entitlements in Settings. Part 3 Step 1, step 1 prompt.
- A11 - UI test target with demo-data mode and a Light/Dark switch. Part 5F, step 1 prompt.
- G3 - Phone writes send the file's sha, one at a time, re-apply on 409; Git Data API for multi-file changes. Part 5A.
- G18/E11/G12 - Usage ledger rolls daily or at 512 KB, sandbox time logged per step, old jobs archived, partial clone of rocket-data. Part 5C, Part 5D.
- G11 - Phone bypasses the 60-second cache and reads by commit sha after writes and during handover. Part 5A.
- G15 - Scheduled workflows write only to their own paths, at an odd minute. Part 5D.
- G10 - Release ids stored for Canvas and attachment drafts; roll attachments over at 900. Part 3 Step 8, Part 5J.
- G8 - One throttled GitHub write queue under about 400 an hour; Octokit retry-once default overridden. Part 5A.
- G9 - Pre-encoded Basic x-access-token secret for git pushes; real push proved at step 2. Part 5B, step 2 prompt.
- G7 - Sign-in handles poll interval, slow_down and 15-minute code expiry. Part 3 Step 1, step 1 prompt.
- G13 - Own repo CI: read-only default permissions, pinned actions, no pull_request_target; Android key in a protected environment. Part 8, rule 49, 10.3 Android prompt.
- S14/V4 - Memory-only values end up in snapshots and forks; APNs key on the phone, short-lived database passwords, never fork with such a value loaded. Part 5B, Still to prove.
- S6/V3 - Inspector computer gets no internet and no DNS; files streamed in; wording fixed that files open on a preview computer. Part 3 Step 8, Part 5J.
- S10 - MCP sign-in adds Protected Resource Metadata, resource parameter, iss check, Client ID Metadata Documents, SSRF checks, refresh plan. Part 5L, Fact check.
- R13 - Budget table for the 10 Hobby E2B secrets with a warning before the limit. Part 5B.
- R3 - "Keys in memory only" removed from the step 2 prompt. Step 2 prompt.
- R4 - Quick Build cost measured at step 3, card pictures at step 4, Build All at step 5. Part 6, step 3, 4, 5 prompts.
- R5 - "Register the GitHub App" and "Supabase token before step 6" added to Stage 1. Part 7 Stage 1, step 1 prompt.
- R10 - Scheduled workflow checks advisories and rebuilds the E2B templates. Part 5B, step 2 prompt.
- R11 - Playwright and a Postgres client in the templates; RAM and disk budgets re-checked. Part 4.4, step 2 prompt.
- E5/O1/E6 - Costs from tokens and /v1/models prices including cache tokens; fixed reserve per image; daily balance comparison; behaviour of a mid-build stop. Part 5C, Part 5E.
- E4 - Plan for prompt caching lapsing during approvals and pauses; 1-hour cache for the stable prefix. Part 5E, Part 6.
- E2 - "E2B credit left" gauge and the monthly cost once credit runs out. Part 4.4, Part 6.
- E9/E10 - Wake action and the over-quota-for-the-month behaviour of the shared Supabase project. Part 5H, step 6 prompt.
- E12 - Time and money budget for building Rocket itself. Part 6, Part 8.
- AN3 - Android registration treated as a launch requirement; rollout starts January 2027. Part 4.2, Fact check.
- AN4/AN5 - Android versions of progress, notification, approval, Point & Change, phone-tool and share-in rules. Part 4.2, 10.3 Android prompt.
- AN6 - Keystore-wrapped AES-GCM keys with DataStore, secrets excluded from Auto Backup. Part 4.2, 10.3 Android prompt.
- A3 - Swiping Rocket away ends the banner; Settings says so; progress resumes from the job file on next launch. Part 4.1, Part 5D.
- A8 - Follow-up "approved" or "couldn't send, open Rocket" notification after a Lock Screen Approve. Part 5D, Part 5B.
- A9 - When re-signing is needed, warning before the 360-day expiry, recovery if Apple revokes it. Part 4.1, Part 5B.
- A7 - Real-push path marked test-only because the profile may not sign extensions. Part 4.1, Part 5B.
- A6 - Alerts arrive late without a push key; a free push app listed as an option only (owner declined extra push services). Part 4.1, Decisions made in version 11.
- G14/A12 - One runner: macos-26 with Xcode 26.6. Part 8, rule 49, step 1 prompt, Still to prove.
- G16/R15 - Each .ipa also attached to a GitHub Release because artifacts expire after 90 days. Part 8, step 1 prompt.
- G17 - GitHub App registration taps completed: webhook off, this account only, install before sign-in. Part 7 Stage 1, rule 50, step 1 prompt.
- O2/E14 - Key limit is not monthly, "key limit" told apart from "balance empty", cap time zone fixed (friends' parts left out). Part 5C, Part 5E.
- R14 - Step 6 creates only _test; _live created at first Publish. Part 3 Step 5, step 6 prompt, VERSION 2 publish line.
- S19 - Fresh preview per session with no-referrer, _test data only. Part 4.4, Part 5B.
- AN7 - KVM step for the emulator smoke test, plus JVM screenshot tests. 10.3 Android prompt.
- A16 - Cheaper $99 account with TestFlight for the owner alone, listed as an owner-only option. Part 4.1, Part 9.

## Skipped as release-only

- R9 - Friend path (client-ID field, publish target, published E2B templates); friends are not a use case.
- V5 - Published E2B templates for friends' setup.
- AN8 - Whose 50-device limit friends' Android phones use.
- G19 - Private-repo iOS builds using up the $12 allowance; only matters for a public release.
- S11 - Login isolation between published apps on a shared origin; protects other users.
- A14 - App Store guideline 4.7 for mini apps; distribution rule.
- A15 - Guideline 4.8 and the age-rating step; distribution and compliance rule.
