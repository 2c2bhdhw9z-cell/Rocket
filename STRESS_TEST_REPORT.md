# Stress Test Report: docs/PLAN.md (v14)

Status: COMPLETE. The report holds 100 detailed findings: 2 Critical, 33 High, 50 Medium and 15 Low. Overlapping findings are merged into 71 ranked changes.
Method: five subagents and direct checks in the main session. Every claim was checked against live official docs on 2026-11-29: docs.github.com, docs.e2b.dev, developer.android.com, developer.apple.com, supabase.com, modelcontextprotocol.io, oneprovider.dev, agentskills.io and skills.sh. Context7 was used for the Vite, AI SDK and E2B SDK docs. Key subagent claims were re-checked by hand: S1 (E2B secrets are scoped per project), the Snyk skills study, the GitHub repository_creation change of 13 Oct 2026, E2B resetting the 1-hour limit on pause, E2B blocking a project at its spending limit, and A2 (Apple says a continued task "must submit the request from the foreground... as a result of a person's action").
Date: 2026-11-29. Audited: docs/PLAN.md at commit ff993db. Read-only audit. The plan and code were not changed. Nothing was committed.

## How to read this

- **Severity**: Critical = blocks the build or causes data loss or a security hole. High = a step will likely fail or cost real money or time. Medium = a gap or inconsistency that will cause rework. Low = wording, polish, or a minor risk.
- **Evidence** cites plan lines as `PLAN.md L<n>` and outside sources by URL.
- The repo has no application code yet. "Checked against the codebase" means checked against the plan itself and the live vendor docs.
- Notes from the earlier interrupted run in `.stress-test-notes/` were treated as leads only and re-checked.

## Audit coverage

| Area | Status |
|---|---|
| GitHub integration | done (G1-G19) |
| Security architecture | done (S1-S19) |
| Android workflows | done (AN1-AN8) |
| Economics and operations | done (E1-E15) |
| E2B sandbox vendor | done (V1-V5; pricing and lifetime in the economics audit) |
| Apple workflows | done (A1-A17) |
| Web, MCP, Vite and Supabase stack | done (confirmed items plus MCP in S9, S10, S17) |
| Requirements map and build-order sequencing | done (R1-R15) |

## Prioritized proposed changes

This is the ranked list. Each row points to a detailed finding below, which gives the what, why, evidence and severity in full. Findings that say the same thing are merged into one row, and the first ID listed is the main one.

### In plain words: the five things to fix first

1. **Your keys are less locked away than the plan says.** The build computer holds the E2B key, so a hijacked AI could start a new computer that sends your GitHub or AI key anywhere. Keep keys in a separate E2B project that only your phone can use (S1).
2. **The Supabase key would let the AI run any database command.** That gets around every safety rule for apps with logins. Keep that key on the phone (S3).
3. **Several things could leak to public places without asking you.** These include publishing, public previews with open internet, and skills from strangers treated as if you wrote them. Anything going public after the AI read outside content should ask you first (S4, S5, S13).
4. **The one-hour handover is much harder than it needs to be.** E2B confirms that pausing and resuming resets the hour. Using a pause, as previews already do, removes the riskiest machinery in the plan (R7).
5. **Costs are higher than "close to nothing".** E2B is cheap, but a big Build All on a top model is more like $10 to $50 than $1 to $10. A forgotten preview can also run all month (E3, E8, E7).

### Critical

| # | IDs | Proposed change | Plan lines |
|---|---|---|---|
| 1 | S1 | Put all E2B Secrets in a separate E2B project whose key only the phone has. The build computer gets a key for a second project with no secrets. Only the phone creates sandboxes that carry secret rules. | L466, L684-688, L700-701, L949-950 |
| 2 | S3 | Take the Supabase access token off the build computer. The phone does the rare admin steps, or the computer gets a scoped token behind fixed functions. Define the "Supabase" built-in as Rocket's own migration tools only. | L364, L528, L795, L1024-1025 |

### High

| # | IDs | Proposed change | Plan lines |
|---|---|---|---|
| 3 | S7, G4, R6 | Write the exact GitHub App permissions into the plan, including the new Repository creation permission. Keep Administration off the build computer's token, and drop the "All repositories" option. | L1046-1054 |
| 4 | S4 | Add an approval rule. Once a task has read outside content or private data, anything sent somewhere public or external needs a fresh owner approval showing the destination and content. Make Publish an owner-only button. | L675, L1063-1065, L1389-1391 |
| 5 | S5 | Give preview computers an outbound allow-list, with npm open only during installs. Run skill scripts in a separate sandbox with no internet. | L709-726, L1139-1140 |
| 6 | S8 | After every migration, run database catalog checks: RLS on with a policy, security_invoker views, no SECURITY DEFINER in exposed schemas. Parse SQL instead of matching words, and test with a user from another app. | L1008-1029 |
| 7 | S11 | Published apps share one web origin, so one app can read another's login tokens. Put login apps on their own origin, or allow only one, and check membership per app in RLS. | L283, L1029-1040 |
| 8 | S13 | Registry, GitHub and file skills count as outside data, not owner instructions. Show the full SKILL.md and scripts before install, and remove "add with a tap". | L370, L1141 |
| 9 | S12 | Use Apple's photo and contact pickers instead of blanket permissions, and ask before each calendar read or location share. | L374, L1183-1190 |
| 10 | S9, S17 | Treat MCP "read-only" labels as untrusted. Default to asking, and make "allow this tool" time-limited and revocable. | L393, L1152-1155 |
| 11 | S2 | State that the build computer has the full power of every key it can reach. Send keyed calls only through fixed worker functions with method and path allow-lists. | L435, L466 |
| 12 | S15 | Add an encrypted backup outside GitHub, with recovery for the database passwords and the backup unlock key, plus a "Delete all my data" action. | L669, L1015-1016, L1027-1029 |
| 13 | V2 | E2B network updates replace the whole setup, so always re-send every secret rule. Otherwise every keyed call silently fails. | L1147-1148 |
| 14 | V1 | Allow the Supabase pooler by IP address, because E2B only filters by name on ports 80 and 443. | L702, L1018-1019 |
| 15 | R1, S16 | Replace the fixed outbound list with a table of feature, host, sandbox and when it is open. Add each preview's own host, never a *.e2b.app wildcard. | L700-702 |
| 16 | R7, G1, R8, V4, E15 | Use a planned pause at a step boundary for the build computer, as previews already do, since pausing resets the 1-hour limit. Keep the new-computer handover only for crash recovery. Move the 30-second lease out of git commits. | L723-724, L740-743, L946-960, L975-977 |
| 17 | G2 | After a rejected push, re-read the job file and stop if the epoch changed. Check the epoch before project-repo pushes too. | L948-951, L978-979 |
| 18 | G5 | Each Pages deploy replaces the whole site. Build all app folders on every publish, and use hash routing, because only the root 404.html works. | L1036-1040 |
| 19 | G6, R12, A5 | State that unattended builds stall when the 8-hour GitHub token runs out and the phone hasn't woken. Refresh before long jobs, or choose non-expiring tokens on purpose. | L961-967, L862-863 |
| 20 | E1 | Hitting the E2B credit or spending limit blocks the whole project, including Rocket's brain. Track credit left and warn before it runs out. | L36, L1079 |
| 21 | E7 | Kill previews when idle, or turn auto-wake off for them, so a forgotten preview can't run all month (about $119). | L711, L723-726 |
| 22 | E3, E8, E13 | Replace "$1 to $10" and "close to nothing" with modelled ranges until step 5 measures them: about $10 to $50 per big Build All, and $120 to $225 a month for heavy use. | L106-112, L445, L565-571, L227 |
| 23 | R2, S18 | Add a test suite for Rocket itself, a one-page threat model and security tests at named build steps: canary secrets, outbound probes, injection samples and RLS checks. | L1091-1095, L1230, L1266-1268 |
| 24 | AN1, AN2 | Sign every Android build the owner installs with one release key. Add the setup step that creates the key, registers the package and authorizes the phone. | L606, L1401-1403 |
| 25 | A4 | Re-signing with a different team can't update Rocket in place, and it wipes the local cache. The "re-signed" check can't work because the GitHub sign-in is lost too. Add a "Welcome back" restore flow and test it. | L467, L1108-1111, L1438 |
| 26 | A1, A2, A17 | Fix the live banner. Tick progress on every small step, not per checklist item. Start it only from a tap in the open app. Treat iOS ending the task as "stop showing progress", not "stop the build", and require a deliberate tap to cancel. | L410-411, L849-851, L1440 |
| 27 | A10, A13 | Read the owner's signing profile at step 1 to see whether it is an explicit or wildcard App ID and what it allows. Set Rocket's bundle ID and background-task names to match, and show the granted entitlements in Settings. | L869-870, L992, L1278 |
| 28 | A11 | Add a UI test target with a demo-data mode and a Light/Dark switch, so CI can really photograph every main screen. | L1043-1044, L1278-1280 |

### Medium

| # | IDs | Proposed change | Plan lines |
|---|---|---|---|
| 29 | G3 | Phone writes send the file's sha, run one at a time, and re-apply on a 409 conflict. Use the Git Data API for multi-file changes. | L980-982 |
| 30 | G18, E11, G12 | Roll the usage ledger daily or at 512 KB, log sandbox time per step not per second, archive old jobs, and clone rocket-data partially. | L747-748, L972-975 |
| 31 | G11 | The phone bypasses the 60-second HTTP cache and reads by commit sha after writes and during handover. | L952-954 |
| 32 | G15 | Scheduled workflows write only to their own paths and run at an odd minute. | L756-761 |
| 33 | G10 | Store release ids for Canvas and attachment drafts, because drafts can't be found by tag, and roll attachments over at 900. | L974-975, L983 |
| 34 | G8 | Send all GitHub writes through one throttled queue under about 400 an hour, and override Octokit's retry-once default. | L976-977, L982-984 |
| 35 | G9 | Store a pre-encoded Basic x-access-token secret for git pushes, and prove a real push at step 2. | L967-969 |
| 36 | G7 | The sign-in screen handles the poll interval, slow_down and code expiry after 15 minutes. | L677-678 |
| 37 | G13 | Harden the public repo's CI with read-only default permissions, pinned actions and no pull_request_target. Keep the Android key in a protected environment. | L651-652, L606 |
| 38 | S14, V4 | Values held only in memory end up in pause snapshots and forks. Keep the APNs key on the phone, use short-lived database passwords, and never fork while such a value is loaded. | L688-691, L865, L950 |
| 39 | S6, V3 | The inspector gets no internet and no DNS, and files are streamed in. Fix L545, which says files open on a preview computer. | L336, L545, L727-729 |
| 40 | S10 | MCP sign-in adds Protected Resource Metadata, the resource parameter, the iss check, Client ID Metadata Documents and SSRF checks, plus a refresh plan. | L1143-1148 |
| 41 | R13 | Add a budget table for the 10 Hobby E2B secrets and warn before the limit. | L684, L689-692 |
| 42 | R3 | Remove "keys in memory only" from the step 2 prompt, because it contradicts rule 1. | L1293 |
| 43 | R4 | Measure Quick Build cost at step 3, card pictures at step 4 and Build All at step 5. | L445, L587, L1315 |
| 44 | R5 | Add "register the GitHub App" and "Supabase token before step 6" to Stage 1. | L577-581, L66-71 |
| 45 | R9, V5 | Fix the friend path: a client-ID field, a publish target from the signed-in login, and published E2B templates. Otherwise drop friends from version 1. | L76, L675, L1054 |
| 46 | R10 | Add a scheduled workflow that checks advisories and rebuilds the E2B templates. | L720, L756-758 |
| 47 | R11 | Add Playwright and a Postgres client to the templates, and re-check the RAM and disk budgets. | L786-787, L801, L1091-1092, L1295-1296 |
| 48 | E5, O1, E6 | Calculate costs from tokens and /v1/models prices, including cache tokens. Reserve a fixed amount per image, compare against the balance daily, and say what a stop in the middle of a build does. | L747-749, L1080-1081 |
| 49 | E4 | Plan for prompt caching to lapse during approvals and pauses. Use the 1-hour cache for the stable prefix. | L1006-1008 |
| 50 | E2 | Add an "E2B credit left" gauge and the monthly cost once the credit runs out. | L439, L565-571 |
| 51 | E9, E10 | Specify the wake action and what happens when the shared Supabase project is over quota for the month. | L1025-1031 |
| 52 | E12 | Add a time and money budget for building Rocket itself: about $500 to $1,950 on pay-per-token, or a subscription. | Part 8, L610-622 |
| 53 | AN3 | Treat Android registration as a launch requirement, since the global rollout starts January 2027. | L424, L1418 |
| 54 | AN4, AN5 | Write Android versions of the progress, notification, approval, Point & Change, phone-tool and share-in rules. | L1394-1403 |
| 55 | AN6 | Specify Keystore-wrapped AES-GCM keys with DataStore, and exclude secrets from Auto Backup. | L1398-1399 |
| 56 | A3 | Swiping Rocket away ends the banner without notice. Say so in Settings, and pick progress back up from the job file on the next launch. | L416 |
| 57 | A8 | After a Lock Screen Approve, post a follow-up "approved" or "couldn't send, open Rocket" notification. | L854-858 |
| 58 | A9 | Say when re-signing is needed, warn before the certificate's 360-day expiry, and give recovery steps if Apple revokes it. | L407, L467 |
| 59 | A7 | The optional real-push path needs a widget extension and a notification extension. Rule 45 says the profile may not sign extensions, so mark it test-only. | L866-868, L991-993 |
| 60 | A6 | Alerts arrive late without a push key. A free push app such as ntfy would fix timing, but the owner declined extra push services (choice 19), so list it only as an option. | L418, L864-869, L102 |
| 61 | A14, A16 | Part 9: add guideline 4.7 for HTML5 and JavaScript mini apps, which governs previews, and the cheaper middle path of a $99 account with TestFlight for the owner alone. | L628-629, L418 |

### Low

| # | IDs | Proposed change | Plan lines |
|---|---|---|---|
| 62 | G14, A12 | Choose one runner: macos-26 with Xcode 26.6, or the xcode-27 image, which is macOS 27. | L1041-1042, L1429 |
| 63 | G16, R15 | Also attach each .ipa to a GitHub Release, because nightly.link artifacts expire after 90 days. | L657-658 |
| 64 | G17 | Complete the GitHub App registration taps: webhook off, this account only, install before sign-in. | L1046-1047 |
| 65 | G19 | Note that a private repo makes iOS builds use up the $12 allowance in about 190 minutes. | L428, L625-626 |
| 66 | O2, E14 | Explain that OneProvider's key limit is not monthly, tell "key limit" apart from "balance empty", and fix the cap's time zone. | L36, L1082 |
| 67 | R14 | Create only _test in step 6 and add _live with Publish. | L590, L601 |
| 68 | S19 | Use a fresh preview per session with no-referrer, and _test data only. | L436, L711 |
| 69 | AN7 | Add the KVM step or use JVM screenshot tests for Android CI. | L1401-1403 |
| 70 | AN8 | Say whose 50-device limit friends' Android phones use. | L76, L424 |
| 71 | A15 | Part 9: a GitHub-only sign-in for the person's own repos is likely exempt from 4.8, and an age-rating step is needed to match "adults only". | L120, L630 |


## Detailed findings, grouped by area

### Area: Requirements map and build-order sequencing (checked directly against the plan)

#### R1. The build computer's outbound allow-list is missing hosts that planned features need
- Severity: High
- Confidence: Verified for the plan text. Exact E2B hostnames are Likely and are being checked in the E2B audit.
- What to change: Replace the fixed list in rule 2 with a table: feature, host, which sandbox, and when it is opened. Add at least: the E2B sandbox hosts used by the file API to push files into previews, the app's Supabase API host for the member, non-member and anonymous RLS tests, the GitHub hosts that release-asset downloads redirect to, raw.githubusercontent.com or codeload for GitHub-URL skill and project imports, skills.sh search, owner-given URLs for fetching, each web API base URL, and APNs if push is used. Say which of these calls run on the phone instead.
- Why: The rule says "deny all else". Each missing host makes a feature fail silently with a network error. The likely builder reaction is to loosen the list to allow everything, which undoes the main defence against data leaks.
- Evidence: PLAN.md L700-702 "Egress allowOut only to the configured AI hosts, github.com, api.github.com, uploads.github.com, api.e2b.app, api.supabase.com and the rocket-apps pooler; deny all else". Needed by L713-714 (E2B file API into previews), L1019-1020 (RLS tests through PostgREST), L983-990 (asset 302 redirects), L1068-1069 (fetch owner URLs), L1129-1131 (GitHub URL installs), L1150 (http_request), L1173 (skills.sh), L864-868 (APNs). Only MCP hosts are handled (L1147-1148).

#### R2. Rocket's own code has no automated tests
- Severity: High
- Confidence: Verified
- What to change: Add a foundation rule requiring unit and integration tests for Rocket itself, run in CI on every batch. Use a Linux job for the worker, which is free and fast, and Swift Testing for pure iOS logic. Cover at least: spending reserve and settle and the hard stop, approval hash and expiry and replay, lease and epoch takeover races, protected-path and symlink checks, zip-slip and size limits, the SQL blocklist with bypass strings, the custom-URL address filter (IPv6, decimal IPs, redirects), secret scrubbing, compaction boundaries, and JSONL rotation.
- Why: Every safety rule in the plan is enforced by code an AI writes. Right now the only checks are one-off "prove it" demos and screenshots. A later build step can silently break an earlier safety rule, and the owner cannot read code to notice.
- Evidence: No match in PLAN.md for "unit test", "vitest", "jest", "XCTest" or "test suite". "Real tests" (L35) and the done rule (L1091-1095) cover generated apps only. The step prompts at L1272-1393 use "prove it" only.

#### R3. Build step 2 tells the builder to keep keys in worker memory, which contradicts rule 1
- Severity: Medium
- Confidence: Verified
- What to change: Change step 2's "keys in memory only" to "no raw keys in the worker: E2B Secrets per rule 1; memory only for values rule 1 allows".
- Why: Builders follow the step prompt closely. This line is a leftover from version 9 and would rebuild the older, weaker key design.
- Evidence: PLAN.md L1293 "keys in memory only" vs L686-688 "the worker never holds raw keys (not in memory, pause snapshots or forks)".

#### R4. Step 3 must measure costs of features that are only built in steps 4 and 5
- Severity: Medium
- Confidence: Verified
- What to change: In step 3, measure a typical Quick Build change. Move "cost of one card picture" to step 4 and "cost of one Build All" to step 5. Until step 5, label the cost range as unmeasured.
- Why: Build All arrives in step 5 and card pictures in step 4, so step 3 cannot measure them. The builder will either skip the check or invent a number. The plan's cost range depends on this measurement.
- Evidence: PLAN.md L587 and L1315 "Measure the real cost of one Build All and one card picture" (step 3); L588 Roadmap pictures (step 4); L589 and L1336 Build All (step 5); L445 "Costs are estimates until they're measured at build step 3".

#### R5. Stage 1 says three accounts are enough, but later steps need two more setup tasks
- Severity: Medium
- Confidence: Verified
- What to change: Add two items to Stage 1. First, "Register Rocket's GitHub App", with tap-by-tap steps and the exact settings and permissions. Second, "Supabase account and access token (only before build step 6)". Remove "Nothing else is needed".
- Why: The owner is told everything is done, then hits a blocking setup task in the middle of step 1 and again at step 6.
- Evidence: PLAN.md L577-581 "E2B: done... GitHub: done... Nothing else is needed" and L66-71 "Rocket needs only three things" vs L1046 "the owner registers the GitHub App himself with device flow enabled" and L794-797 "with the owner's Supabase access token".

#### R6. The GitHub App's permissions are never listed
- Severity: Medium
- Confidence: Verified that the list is missing. The exact permission names are being checked in the GitHub audit.
- What to change: Add one rule with the full permission list, set at registration. It should include at least Contents read and write, Metadata read, Administration read and write (create and archive repos), Workflows read and write (the daily check-in in rocket-data and the publish workflow), Pages (version 2), and Actions read. It should also turn on "Expire user authorization tokens" and device flow.
- Why: The owner registers the app by hand. A missing permission fails at step 6 or in version 2. Adding a permission later makes every install accept the change again, and running builds get 403 errors until then.
- Evidence: No match in PLAN.md for "Contents:", "Administration", "Workflows" or "Pages:" as permissions. Needs come from L1046-1054 (registration), L756-760 (Actions schedules in rocket-data), L1036-1039 (custom Actions publish workflow), L1050-1053 (archive repos).

#### R7. Two different strategies for E2B's 1-hour limit, and the complex one is not needed
- Severity: High
- Confidence: Verified
- What to change: Pausing and resuming does reset E2B's 1-hour limit. So use the same planned pause at a step boundary for the build computer that the plan already uses for previews, at about 50 minutes. Drop the "start a fresh build computer, bump the epoch, kill the old one" handover and the fork test, or keep them only for recovering from a crash. Keep the job file as the record of progress.
- Why: The new-computer handover is the most complex, race-prone part of the plan. G1, G2, V4 and S14 all come from it, and it re-clones rocket-data every hour (G12). A planned pause keeps the same sandbox ID, network rules and working copy, so most of that machinery and its failure modes go away. A pause still saves memory, so the S14 rules on memory-only values still apply.
- Evidence: PLAN.md L723-724 "Pause and resume it at about 50 minutes... to reset the 1-hour limit" (previews) vs L740-743 and L946-960 "Before 55 minutes... hand over: start a fresh build computer" (build computer). https://docs.e2b.dev/faq/sandbox-lifetime "Pausing and resuming resets it, so a sandbox that pauses and resumes can be kept alive and reused for as long as you want"; https://docs.e2b.dev/sandbox/persistence "After a sandbox is paused and resumed, the continuous runtime limit is reset".

#### R8. The lease is renewed every 30 seconds, but saves are limited to once every 60 seconds
- Severity: Medium
- Confidence: Verified for the contradiction. The GitHub limit numbers are being checked in the GitHub audit.
- What to change: Keep the liveness signal out of git commits. Use E2B's sandbox state (GET /sandboxes/{id}, already used at L952-953), or a single ref updated with compare-and-swap. If it must stay in git, renew every 60 seconds or more with a lease of 3 minutes or more.
- Why: The two rules conflict, so the builder has to break one. Renewing every 30 seconds through rocket-data is about 120 commits an hour per running job. That uses up GitHub's secondary write limits, which apply to the whole account, and bloats the data repo's history.
- Evidence: PLAN.md L946-947 "lease_until (90 s, renewed every 30 s)" vs L975-977 "pushes at step boundaries, at most once every 60 s while streaming (GitHub's secondary limits on content-creating requests)".

#### R9. The friend setup path is broken in several places
- Severity: Medium
- Confidence: Verified for the plan text. That E2B templates are scoped to one team is Likely, and is being checked in the E2B audit.
- What to change: Either drop friends from version 1, or add a friend-setup build step. It would need a GitHub App client-ID field in the app, the publish target taken from the signed-in login instead of the hard-coded owner name, and a way for each friend's E2B account to get the build-computer and preview templates.
- Why: Friends must register their own GitHub App, so the client ID differs per person, but the app has nowhere to enter one. Publishing is hard-wired to the owner's GitHub Pages repo, which friends cannot write to. Templates are built into the owner's E2B account only.
- Evidence: PLAN.md L76 "Friends each use their own GitHub, AI key and E2B account"; L1054 "Friends register their own GitHub App"; L1281-1282 keys screen has only OneProvider and E2B; L675, L1037 and L1390 hard-code "2c2bhdhw9z-cell.github.io"; L666 template "built from a pinned commit of this repo".

#### R10. Monthly template rebuilds and Vite advisory watching have no owner or mechanism
- Severity: Medium
- Confidence: Verified
- What to change: Add a scheduled GitHub Actions workflow that checks Vite and npm advisories and rebuilds the E2B templates, with the E2B key as an Actions secret. Put it somewhere the 60-day public-repo schedule cut-off cannot disable it. Say in step 2 how templates are built: E2B CLI or SDK, and with which key.
- Why: There is no server, and the owner does not code. "Rebuild monthly" will simply not happen. Previews would then run stale, vulnerable images, and only the version check at preview start would stop them.
- Evidence: PLAN.md L720 "Rebuild the template monthly and on any new Vite advisory"; L756-758 public-repo schedules are disabled after 60 days; step 2 prompt L1292-1297 gives no template-build mechanism.

#### R11. The preview and build templates are missing the tools that later rules need
- Severity: Medium
- Confidence: Verified
- What to change: Add to the step 2 template list: Playwright with one headless browser (for the done rule, the "preview must load" check and finished-preview screenshots), and a Postgres client that matches the Supabase Postgres major version (for _live dumps). Re-check the 4 GiB RAM and 10 GiB disk budgets with these installed.
- Why: Steps 4, 5 and 6 will find the tools missing and add them ad hoc, slowing every preview start. A headless browser is the biggest memory user in a 4 GiB preview.
- Evidence: PLAN.md L1295-1296 template "Node LTS, git, starter app"; needs at L786-787 "the preview must load", L1091-1092 "a Playwright test", L855-856 "attach a screenshot of the finished preview (taken in the preview sandbox)", L801 and L1027 "saving a dump of _live".

#### R12. GitHub sign-in renewal depends on the phone getting background time
- Severity: Medium
- Confidence: Likely
- What to change: State the real limit: an unattended build can run only until the current GitHub access token expires, which is at most 8 hours, unless iOS gives Rocket background time. At job start, if under 2 hours remain, refresh first. Show "builds may pause overnight" in the UI.
- Why: The plan promises that builds carry on by themselves. Only the phone can refresh the token, and iOS decides when background refresh runs, so a long overnight job can stall with a 401 error.
- Evidence: PLAN.md L963-966 "Only the iPhone stores and uses the refresh token, refreshing when under 60 minutes remain"; L862-863 "a BGAppRefreshTask polls job state ... (timing is up to iOS)"; L31 "builds can carry on by themselves".

#### R13. The 10-secret E2B budget is too small and has no allocation plan
- Severity: Medium
- Confidence: Verified for the plan text. The limit itself is being checked in the E2B audit.
- What to change: Add a secret budget table. Count the AI connections (up to 5 presets), the GitHub token, the E2B key (the worker calls api.e2b.app), the Supabase token, and one per MCP server and web API. Say what happens at secret 11, and warn in the Integrations screen before the limit is reached.
- Why: With a few integrations the limit is passed. Rule 1 then moves the extra keys into worker memory, which is wiped at every pause. Those builds then stop with "open Rocket to carry on", which breaks the main promise of choice 18.
- Evidence: PLAN.md L684 "E2B Secrets (Hobby: 10 per project)"; L689-692 "anything past the 10-secret limit ... sent by the phone into worker memory and are wiped"; L1145-1147 and L1150 add one secret per MCP server and web API.

#### R14. Step 6 builds Live databases and backups that nothing can use until version 2
- Severity: Low
- Confidence: Verified
- What to change: Either move a minimal Publish into Stage 2 after step 6, or create only _test in step 6 and add _live with Publish in version 2.
- Why: Data reaches Live only by publishing, and publishing is deferred to version 2. The _live schema, backup and live-login code would be written untested and could rot.
- Evidence: PLAN.md L590 step 6 "rocket-apps, Test and Live"; L274 "Changes reach Live only when you publish, after a backup"; L601 Stage 4 "one-tap publish to GitHub Pages"; L1388-1391.

#### R15. The signed-out download link depends on an unlisted third-party service
- Severity: Low
- Confidence: Verified for the plan text
- What to change: Name nightly.link as a dependency, or attach the .ipa to a GitHub Release, which downloads signed out on a public repo. Note that Actions artifacts expire.
- Why: It is an extra outside service on the critical path for getting each build, not one of the "only three things".
- Evidence: PLAN.md L658 "nightly.link for this public repo"; L69 "Rocket needs only three things".

### Area: Android workflows (Phase C), verified against developer.android.com on 2026-11-29

#### AN1. The CI "debug .apk" is signed with a new throwaway key on every run
- Severity: High
- Confidence: Likely. A fresh debug keystore on each runner is standard Gradle behaviour. The registration rule is Verified.
- What to change: Never hand the owner a debug build. Sign every build the owner installs with one release key, stored as a GitHub secret with an offline backup. If debug builds stay, use one fixed debug keystore kept as a secret. Register that key's SHA-256 fingerprint for the package.
- Why: Android only installs an update when the new build has the same signing key. Each CI run makes a new debug key, so every new build fails to install over the old one. The owner would have to uninstall and lose app data each time. A throwaway key also cannot be registered for verified distribution.
- Evidence: PLAN.md L1401-1402 "debug .apk always; signed release .apk and .aab when keystore secrets exist". https://developer.android.com/developer-verification/guides/android-developer-console "Add your key: Enter the SHA-256 certificate fingerprint from your app's signing key pair".

#### AN2. No step creates the signing key, registers the app, or authorizes the owner's phone
- Severity: High
- Confidence: Verified
- What to change: Add a Phase C setup step with tap-by-tap instructions. (1) Create a free limited distribution account in Android Developer Console, which needs a Google Account with 2-Step Verification and a payments profile. (2) Generate the release keystore in a one-off manual workflow, because the owner has no computer, and store it as a secret with an encrypted backup outside the public repo. (3) Register the package name with the key fingerprint. (4) Authorize each phone with the QR-code or link handshake. Also add a recovery plan, because a lost key means the package cannot be registered.
- Why: The plan says the key is "kept in GitHub's secret settings with a backup", but never says who creates it or how. The owner cannot run keytool. Without registration, installs on certified phones are blocked once enforcement reaches the owner's country.
- Evidence: PLAN.md L606 "The Android signing key is kept in GitHub's secret settings with a backup"; L424; L1401-1403. https://developer.android.com/developer-verification/guides/limited-distribution "Share apps with up to 50 devices that end-users have explicitly authorized... secure handshake process involving QR codes or links". FAQ https://developer.android.com/developer-verification/guides/faq "If you lose your signing key you won't be able to register your packages."

#### AN3. Verification arrives as Phase C starts, not later
- Severity: Medium
- Confidence: Verified
- What to change: Treat registration as a launch requirement for Phase C. Replace "once the rule reaches the US in 2027" with "the global rollout starts in January 2027 and reaches all install sources over several months". Mention the two fallbacks: Android's "advanced flow" for installing unregistered apps, and ADB installs. Note that the owner has no computer for ADB.
- Why: Phase C comes after the 9 iPhone steps, so it will most likely land in 2027. The wording suggests the owner has time to spare when they may not.
- Evidence: PLAN.md L424 "once the rule reaches the US in 2027"; L1418. https://developer.android.com/blog/posts/android-developer-verification-2027 (19 Nov 2026) "global rollout will begin in January 2027... gradually expand to all countries to cover all installation sources... over several months". The FAQ says the advanced flow needs developer mode, a restart and a one-day wait.

#### AN4. The Android app has no plan for background progress, notifications or approvals
- Severity: Medium
- Confidence: Verified
- What to change: Add Android rules matching rules 29 and 54. Show progress with a foreground service or a user-initiated data transfer job, and handle the 6-hour-per-day limit and the onTimeout callback. Request POST_NOTIFICATIONS at runtime on Android 13 and later. Send notification actions through a BroadcastReceiver. Require BiometricPrompt before an Approve takes effect. Use Android 16 progress-style "Live Update" notifications for the progress bar.
- Why: "The same screens and behaviour" does not translate: every rule here names an iOS API. A builder will either drop the lock-screen approvals and live progress, or ship approvals that skip the Face ID-style check the iPhone version requires.
- Evidence: PLAN.md L422 "the same screens and behaviour"; L1397-1403 (only UI, Keystore, back button and CI); iOS-only rules L848-868, L1070-1072. https://developer.android.com/develop/background-work/services/fgs/timeout "dataSync and mediaProcessing foreground services... run for a total of 6 hours in a 24-hour period".

#### AN5. Point & Change, phone tools and sharing in have no Android equivalent
- Severity: Medium
- Confidence: Verified
- What to change: Add the Android version of each rule. Point & Change should use WebViewCompat.addWebMessageListener with allowedOriginRules set to the exact preview origin, never addJavascriptInterface, and accept main-frame messages only. Phone tools should use CalendarContract, ContactsContract, the system Photo Picker and the fused location provider, each with runtime permissions. Sharing in should use an ACTION_SEND intent filter.
- Why: The iPhone security controls are written as WebKit features (a separate WKContentWorld and origin checks). A careless Android port with addJavascriptInterface exposes the native bridge to every frame, including frames from AI-generated code.
- Evidence: PLAN.md L1073-1078 (WKContentWorld, main frame only); L1183-1186 (EventKit, Contacts, PhotoKit, Core Location); L991-997 (iOS share sheet). https://developer.android.com/develop/ui/views/layout/webapps/native-api-access-jsbridge: addWebMessageListener matches by origin, and addJavascriptInterface exposes the bridge to all frames.

#### AN6. "Keys in the Android Keystore" is imprecise and invites a deprecated library
- Severity: Medium
- Confidence: Verified
- What to change: Specify the method. Use a non-exportable AES-GCM key in the Android Keystore, with StrongBox when available, to encrypt each secret, and store only the ciphertext in DataStore. Do not use EncryptedSharedPreferences. Exclude these files from Android Auto Backup and device-transfer backup with dataExtractionRules.
- Why: The Keystore holds encryption keys, not arbitrary text such as API tokens. The usual shortcut library is deprecated. Default Auto Backup can copy app files to the user's Google Drive, which would undo the iPhone rule of "this device only".
- Evidence: PLAN.md L1398-1399 "keys in the Android Keystore"; iOS equivalent L681-683 "kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly". https://developer.android.com/reference/androidx/security/crypto/EncryptedSharedPreferences: deprecated in security-crypto 1.1.0.

#### AN7. Emulator screenshots on ubuntu-latest need an extra setup step and are slow
- Severity: Low
- Confidence: Verified
- What to change: Add the KVM-permissions step before starting the emulator, or use JVM screenshot tests such as Compose Preview Screenshot Testing or Roborazzi, which need no emulator. Keep one emulator smoke test.
- Why: Without hardware acceleration the emulator falls back to slow software mode and CI times out. Screenshots of "every main screen" in light and dark mode on an emulator are the slowest part of the pipeline.
- Evidence: PLAN.md L1401-1403 "emulator screenshots of every main screen". https://github.blog/changelog/2024-04-02-github-actions-hardware-accelerated-android-virtualization-now-available/ and the android-emulator-runner docs: the job must give itself access to /dev/kvm.

#### AN8. Friends' Android phones count against the owner's 50-device limit
- Severity: Low
- Confidence: Likely
- What to change: State that friends either install the owner's registered package, using up his 50 authorizations, or build and register their own copy under their own account and key.
- Why: The friend model says everyone has their own accounts, but on Android a friend installs the owner's signed package, so the owner's account handles their devices.
- Evidence: PLAN.md L76 "Friends each use their own GitHub, AI key and E2B account"; L424 "up to 50 phones". The limited distribution guide says up to 50 devices per account.

**Android and Google claims confirmed correct:**
- The limited distribution account is free, needs no government ID, and covers up to 50 devices. Google's 19 Nov 2026 post raised the limit from 20 to 50, and older pages still say 20. This matches PLAN.md L39, L424 and L1430.
- Verification goes worldwide in 2027 (PLAN.md L1418).
- Gemini terms allow only Paid Services when an app is offered to users in the EEA, Switzerland or the UK, and users must be 18 or over. This matches PLAN.md L635 and L119. Source: https://aistudio.google.com/docs/terms "You may use only Paid Services when making API Clients available to users in the European Economic Area, Switzerland, or the United Kingdom."
- Google Play: new personal accounts need 12 testers opted in for 14 days in a row. This matches PLAN.md L633. Confidence is Likely: the live help page blocked automated fetching, and this comes from the earlier run's fetch of support.google.com answer 14151465.

### Area: E2B sandbox vendor (checked directly against docs.e2b.dev through Context7, JS SDK v2.63)

#### V1. E2B cannot allow the Supabase pooler by name: only web ports support name rules
- Severity: High
- Confidence: Verified
- What to change: Rule 2 must allow the pooler by IP address. Resolve the pooler hostname when the build computer is created or resumed and allow those addresses. They are AWS addresses that can change, so re-check them on every resume and on connection failure. Add this to the "still to prove" item for build step 6.
- Why: The pooler uses port 5432. E2B checks hostnames only for ports 80 and 443, so a hostname entry for the pooler does nothing and "deny all else" blocks it. Every migration in step 6 would fail. The quick fix a builder reaches for is allowing all traffic.
- Evidence: PLAN.md L702 "api.supabase.com and the rocket-apps pooler; deny all else"; L1018-1019 "Supavisor session pooler (IPv4, port 5432)". https://docs.e2b.dev/network/internet-access "Domain-based filtering only works for HTTP traffic on port 80... and TLS traffic on port 443... Traffic on other ports uses CIDR-based filtering only."

#### V2. Changing network rules on a running computer wipes all injected keys unless every rule is re-sent
- Severity: High
- Confidence: Verified
- What to change: Add to rule 66: "Network changes always send the full configuration: allowOut, denyOut, every per-host secret rule and dnsServers. They are built by one function, with a test that checks every key rule survives an update."
- Why: E2B's update replaces the whole network setup instead of merging. A call that only adds the new MCP host drops every key rule. Because E2B sends requests on without the missing key, every AI, GitHub and Supabase call then fails with 401 errors and no obvious cause.
- Evidence: PLAN.md L1147-1148 "the host joins the build computer's allowOut only while the integration is enabled for the current project". https://docs.e2b.dev/network/internet-access "Use updateNetwork to replace egress rules... It replaces the current configuration, not merges" and "rules... omitted clears all rules"; https://docs.e2b.dev/secrets/inject on missing keys: "the proxy fails open for traffic".

#### V3. "No internet" sandboxes still have an open path to Google's DNS server
- Severity: Medium (matches its duplicate S6; the exposed data is mostly the file being inspected)
- Confidence: Verified
- What to change: Set dnsServers to an empty list on the inspector and on any sandbox that holds sensitive data. Give the inspector the one signed URL's address directly, through an IP rule and a hosts-file entry, instead of DNS. For the build computer, document DNS as a known leak path and allow only one resolver.
- Why: When rules use hostnames, E2B keeps 8.8.8.8 open by default, and allows all traffic to it, not just DNS lookups. A malicious uploaded file or a hijacked agent can send data out encoded in DNS lookups. That breaks the plan's promise that the inspector "can't reach the internet".
- Evidence: PLAN.md L336 "a sealed inspector computer that holds no keys and can't reach the internet"; L727-728 "denyOut all except the one signed download URL it is handed". https://docs.e2b.dev/network/internet-access "Leave it out to allow 8.8.8.8... Like 8.8.8.8, every server you list gets all traffic allowed, not only DNS... Pass an empty list to allow no DNS server at all."

#### V4. E2B fork copies memory and running processes, and the copy dies after 15 seconds by default
- Severity: Medium
- Confidence: Verified
- What to change: If fork is used for the 1-hour handover, always pass an explicit timeout. Make the copied worker check the job epoch before doing anything, because the old and new computers both run the same job loop for a moment. Wipe memory-only values before forking, or accept that the fork holds them, and say so in rule 1.
- Why: A fork starts with "running processes, loaded variables", so both computers act at once until one is killed. The default 15-second lifetime would kill the new computer almost immediately. Rule 1 promises memory-only values never reach forks, but a fork copies exactly that memory.
- Evidence: PLAN.md L950 "test E2B fork as the simpler handover at build step 3"; L688 "(not in memory, pause snapshots or forks)". https://docs.e2b.dev/sandbox/fork "starts with the exact state the original had... running processes, loaded variables"; "timeoutMs... defaults to 15 seconds"; "a fork can reach the same services with the same injected credentials".

#### V5. Friends can use the owner's templates if they are published
- Severity: Low
- Confidence: Verified
- What to change: In the step 2 template work, publish the build-computer and preview templates as public E2B templates. Friends then create sandboxes from the "project-slug/template-name" form. Never bake any secret into a template.
- Why: This solves the friends half of finding R9 without each friend building templates. Templates are private to one project by default.
- Evidence: PLAN.md L666 "custom E2B template built from a pinned commit of this repo". https://docs.e2b.dev/faq/public-templates "By default, templates are scoped to the project that built them, but you can publish a template to make it usable by any other E2B project."

**E2B claims confirmed correct:**
- E2B Secrets work as the plan describes. Secret.fill goes in per-host header rules, the proxy injects the current value into HTTPS requests, and a rule replaces any same-name header the code sends, so a placeholder key in the AI SDK is fine. A missing secret makes the request go out without it (PLAN.md L684-688, L705-707, L1426). Source: https://docs.e2b.dev/secrets/inject
- Rotating a secret applies on the next request without a restart, including after a resume. This supports the phone-refresh design in rule 42 (PLAN.md L965-966). Source: https://docs.e2b.dev/secrets/rotate
- Secret limits are 10 per project on Hobby and 100 on paid plans, with 64 KiB per value (PLAN.md L684). Source: https://docs.e2b.dev/secrets/limits
- Fork exists in the SDK and API, and copies the network rules and secret injection to the new computer (PLAN.md L950). Source: https://docs.e2b.dev/sandbox/fork

### Area: Web, Vite, Skills and Supabase stack (checked directly)

**Confirmed correct:**
- Vite `allowedHosts: ['.e2b.app']` allows e2b.app and every subdomain, `fs.strict` defaults to true, and `hmr.clientPort: 443` still works (PLAN.md L719-720). Source: Vite docs on server.allowedHosts, through Context7.
- The AI SDK Anthropic base URL includes /v1 by default, so `https://api.oneprovider.dev/v1` for the AI SDK and the bare host for native SDKs is consistent (PLAN.md L767-770). Source: AI SDK createAnthropic docs, through Context7.
- The Agent Skills spec fields match rule 63: name and description are required; license, compatibility, metadata and allowed-tools are optional; scripts/, references/ and assets/ are optional folders. Note that `allowed-tools` is marked experimental, and `name` must match the folder name, so install should check both (PLAN.md L1122-1127). Source: https://agentskills.io/specification
- skills.sh, which is run by Vercel, has a public search API at `GET https://skills.sh/api/v1/skills/search?q=` that returns up to 200 results (PLAN.md L1173). The host still has to be allowed, as finding R1 says. Source: https://skills.sh/docs/api
- Supabase's session pooler is IPv4-only on port 5432, and custom roles log in as `role.project-ref`, so per-app login roles through the pooler are supported (PLAN.md L1016-1019). Direct connections are IPv6 unless the paid IPv4 add-on is bought. Source: https://supabase.com/docs/guides/database/connecting-to-postgres
- The Supabase Management API has `PATCH /v1/projects/{ref}/config/postgrest`, which rule 47 needs to expose schemas (PLAN.md L1022-1024). Source: https://supabase.com/docs/reference/api/introduction

### Area: GitHub integration (subagent audit, verified against docs.github.com, runner-images and the GitHub changelog)

Note: G1 covers R8, G4 covers R6, G6 covers R12 and G16 covers R15. The final list keeps one entry for each pair.


#### G1. Job lease renewed every 30 s conflicts with the 60 s save throttle and floods rocket-data with commits
- Severity: High
- Confidence: Verified
- What to change: Rule 41/43: stop storing a 30 s-renewed lease_until in a git file. Either (a) write lease_until only inside the normal step/stream saves (at most 1 push/min) with a longer lease (for example 5 min) and rely on the epoch for fencing, or (b) keep liveness outside git (E2B GET /sandboxes/{id} state, which the plan already reads) and use the job file only for epoch + owner_sandbox_id changes at handover. State the total push budget per repo (stream saves + lease + phone REST writes) and keep it under 2 per minute.
- Why: A 30 s renewal is 2 pushes/min (about 2,900 commits/day) on top of the 1/min chat saves, contradicting rule 43's "at most once every 60 s". Every renewal can collide with a phone write, forcing a rejected push and re-apply loop; history and clone time grow every hour (a fresh build computer clones rocket-data at each 55-min handover).
- Evidence: PLAN.md L947 "lease_until (90 s, renewed every 30 s)"; PLAN.md L975-977 "pushes at step boundaries, at most once every 60 s while streaming"; https://docs.github.com/en/repositories/creating-and-managing-repositories/repository-limits "The recommended maximum limit is 6 pushes per minute per repository"

#### G2. Epoch fencing is not race-safe after a rejected push, and project-repo commits are not fenced at all
- Severity: High
- Confidence: Likely
- What to change: Rules 41/43: after any rejected push, fetch, re-read jobs/<id>.json from the new HEAD and abort (exit, no re-apply) if epoch or owner_sandbox_id changed; re-apply operations only if the epoch is still ours. Before every push to a project repo, fetch rocket-data and check the epoch, and push project commits with a plain non-force push so a second writer is rejected. Add a test: two sandboxes with different epochs pushing at the same moment; the stale one must stop and write nothing.
- Why: A non-force git push (or PATCH /git/refs with force=false) is an atomic compare-and-swap on the branch only: it rejects a non-fast-forward, it does not know about epochs. The plan's "re-apply on a fresh HEAD after a rejected push" lets an old computer that was slow to die re-apply its writes on top of the new owner's state. Code commits to rocket-p-<slug> are outside rocket-data, so the epoch check never covers them; an old computer that survives "kill" (or auto-resumes) can push code in parallel with the new one.
- Evidence: PLAN.md L948-951 "Writers check the epoch first ... bump the epoch, then kill the old one"; PLAN.md L978-979 "re-applies them on a fresh HEAD after a rejected push"; https://docs.github.com/en/rest/git/refs "Leaving this out or setting it to false will make sure you're not overwriting work" (fast-forward check only, 409/422 on failure)

#### G3. Phone REST writes have no 409/SHA-conflict handling and can run in parallel
- Severity: Medium
- Confidence: Verified
- What to change: Rule 43: the phone's REST writes always send the file's blob sha, run one at a time through a queue, and on 409 (or 422) re-read the file and re-apply the same operation (add_message, move_card), never overwrite. For writes touching several files at once, use the Git Data API (create tree with inline content, create commit, PATCH ref with force=false) so the change is one atomic commit. Add a test: phone and worker write the same roadmap.json within one second.
- Why: Rule 43 only mentions backing off on 403/429. The "no lease is held" check is a check-then-act race; without sha + retry the phone gets a 409 and silently loses a card move or setting change, or overwrites the worker's newer file.
- Evidence: PLAN.md L980-982 "The phone writes over REST only when no lease is held ... Back off on 403 or 429"; https://docs.github.com/en/rest/repos/contents "If you use this endpoint and the 'Delete a file' endpoint in parallel, the concurrent requests will conflict ... You must use these endpoints serially" and the endpoint returns 409 Conflict / 422; sha is "Required if you are updating a file"

#### G4. GitHub App permissions are never listed; repo creation now has its own permission
- Severity: High
- Confidence: Verified
- What to change: Rule 50: list the exact GitHub App permissions in the tap-by-tap setup: Repository creation (write) for POST /user/repos; Administration (write) for archive and delete; Contents (write) for code, releases and release assets; Metadata (read); Workflows (write) because Rocket writes .github/workflows files into rocket-data (scheduled jobs) and the Pages repo; Pages (write) to switch the Pages source to Actions; Actions (read) to follow CI runs; Secrets (write) only if the scheduled jobs need Actions secrets. Install the app before running the device flow. Replace the "test whether new repos are reachable" step: the creator automatically gets access to a repo it creates, so "Only select repositories" works for rocket-data and project repos; still keep the build-step-1 test as a check.
- Why: Without the right permissions, first sign-in (create rocket-data), Publish, scheduled jobs and Delete project fail with 403/404 at run time. Adding a permission later makes GitHub ask the owner to approve the new permissions on github.com before anything works, which is a confusing extra step for a non-coder.
- Evidence: PLAN.md L1046-1053 "test whether repos Rocket creates are reachable with an 'Only select repositories' install"; https://docs.github.com/en/rest/authentication/permissions-required-for-github-apps "Create a repository for the authenticated user: Repository creation write"; "Delete a repository / Update a repository: Administration write"; https://github.blog/changelog/2026-10-13-github-app-improvements-for-least-privilege-and-management/ "repository_creation:write ... the app or user that created it will be given access to it"; https://docs.github.com/en/rest/repos/contents (workflow files need the workflow scope/Workflows permission)

#### G5. Publishing many apps into one Pages site: each deploy replaces the whole site, and only one 404.html exists
- Severity: High
- Confidence: Verified
- What to change: Rule 48 / Version 2 Publish: the Pages workflow in 2c2bhdhw9z-cell.github.io must build one artifact that contains every published app folder (check out the whole repo, upload it all) on every publish and unpublish, with `concurrency: group: pages, cancel-in-progress: false` so two publishes don't race. Drop the per-app "404.html fallback" option: Pages serves only the one 404.html at the root of the site, so either force hash routing for every app, or have Rocket own a single root 404.html that reads the first path segment and redirects to /<app>/#/<rest>. Enable Pages with build_type "workflow" via POST /repos/{owner}/{repo}/pages (Pages: write) and give the job `pages: write` + `id-token: write`. Add a test: publish app A, then app B, and check A still loads, including a deep link.
- Why: If the workflow uploads only the app being published, publishing app B deletes app A from the web. A per-app 404.html in /<app>/ is ignored, so deep links or refreshes on React routes show GitHub's 404 page.
- Evidence: PLAN.md L1036-1040 "Publish to the public repo 2c2bhdhw9z-cell.github.io (one folder per app ...) through a custom Actions workflow, with base './' and hash routing or a 404.html fallback"; https://github.com/actions/deploy-pages "deploys a Pages site previously uploaded as an artifact" (the artifact is the full site); https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages "The job must have a minimum of pages: write and id-token: write permissions"; https://docs.github.com/en/pages/getting-started-with-github-pages/creating-a-custom-404-page-for-your-github-pages-site (404.html goes in the publishing source; root-only behaviour per community reports and https://github.com/rafgraph/spa-github-pages)

#### G6. 8-hour GitHub tokens make unattended builds depend on iOS background wake-ups
- Severity: High
- Confidence: Verified
- What to change: Rule 42: state the limit plainly and test it: a job that runs longer than the current token's remaining life (at most 8 h, usually less) stops with "Open Rocket to carry on" unless the phone wakes in the background in time. Add a build-step-2 test with the phone locked and not opened for 9 hours during Build All. Decide explicitly between (a) accepting this stall and telling the owner, or (b) opting out of "Expire user authorization tokens" in the GitHub App (GitHub allows it; tokens then don't expire, revoked by uninstalling the app), which removes refresh races entirely for a single-user app at the cost of a long-lived token in the E2B Secret. Also make the worker refuse to start a long step when the token has under 30 minutes left.
- Why: iOS gives no guarantee a BGAppRefreshTask or continued background task runs within any time window. If the phone does not wake inside the last 60 minutes, the E2B Secret holds a dead token, every GitHub call returns 401, and "builds carry on by themselves" (choice 18) quietly stops overnight.
- Evidence: PLAN.md L961-967 "user access tokens last 8 hours ... Only the iPhone stores and uses the refresh token, refreshing when under 60 minutes remain ... (works from the background)"; https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/refreshing-user-access-tokens "The value will always be 28800 (8 hours)" and opt-out: "click Opt-out next to User-to-server token expiration"

#### G7. Device-flow sign-in screen has no polling, slow_down or 15-minute expiry handling
- Severity: Medium
- Confidence: Verified
- What to change: Rule 50 / Step 1: the sign-in screen polls POST /login/oauth/access_token no faster than the returned `interval` (default 5 s), adds 5 s on every `slow_down`, shows a fresh code on `expired_token` (codes last 900 s), handles `access_denied` and `authorization_pending`, and stops polling when the app goes to the background. Show the user code large with a Copy button and open github.com/login/device. Request `offline_access`-style refresh behaviour explicitly by keeping token expiration ON in the app settings (refresh_token is omitted if expiration is off). Add a test for a code left unused for 16 minutes.
- Why: Polling too fast gets slow_down and then a lockout from the token endpoint; an expired code leaves a non-coder on a spinner forever. If the owner accidentally unticks token expiration while registering, no refresh token comes back and the rule-42 design silently doesn't apply.
- Evidence: PLAN.md L677-678 "Sign-in: a GitHub App the user installs (only chosen repos), via the device flow"; https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-user-access-token-for-a-github-app "The default is 900 seconds (15 minutes)", "The default is 5 seconds", "When you receive the slow_down error, 5 extra seconds are added to the minimum interval", "The refresh token. If the access token doesn't expire, this parameter will be omitted."

#### G8. Canvas uploads and bulk imports can hit the 500-per-hour content-creation limit
- Severity: Medium
- Confidence: Verified
- What to change: Rules 43-44: put every GitHub write (release asset uploads, release creation, REST file writes, repo creation) through one queue on the worker: one at a time, at least 1 s apart, a rolling counter that stays under about 400 per hour, and resumable progress saved in canvas.json. On secondary-limit 403/429: wait retry-after if present, else at least 60 s with exponential backoff; on primary limit wait until x-ratelimit-reset. Override Octokit's default throttle handlers (they retry only once) so the step pauses instead of failing. Count phone REST calls in the same budget (the 5,000/h primary limit is shared by every app and token of the user).
- Why: Dropping in a big folder (hundreds of files) or importing a project with many Canvas items produces hundreds of uploads; GitHub blocks after 80 per minute or 500 per hour and can ban an integration that keeps going. Octokit's default gives up after one retry, so the step would fail with a confusing error.
- Evidence: PLAN.md L983-984 "canvas-2, canvas-3 from 900 assets"; PLAN.md L982 "Back off on 403 or 429 using retry-after"; https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api "No more than 80 content-generating requests per minute and no more than 500 content-generating requests per hour"; https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api "wait at least one second between each request" and "Continuing to make requests while you are rate limited may result in the banning of your integration"; Context7 /octokit/octokit.js "The octokit package defaults ... retrying once (retryCount === 0)"

#### G9. Git over HTTPS needs a Basic x-access-token header, not the plain token
- Severity: Medium
- Confidence: Likely
- What to change: Rule 42: say exactly what the injected git header is: `Authorization: Basic base64("x-access-token:" + token)`. The phone computes this value and stores it as its own E2B Secret (for example GITHUB_GIT_BASIC) next to the plain token used for REST (`Authorization: Bearer <token>`), and re-writes both on every refresh. The build-step-2 proof must run a real `git push` through the proxy, not only a REST call.
- Why: Secret.fill substitutes a stored value; it cannot base64-encode it. GitHub's git endpoints reject `Bearer <token>`, so a REST-only proof passes while every git push from the build computer fails with 401, and the fallback (GIT_ASKPASS with the raw token in memory) undoes the "worker never holds raw keys" rule.
- Evidence: PLAN.md L967-969 "Git over HTTPS gets its token from an injected header (prove at build step 2; otherwise GIT_ASKPASS from memory)"; https://github.com/actions/checkout/blob/v4/src/git-auth-helper.ts `Buffer.from(\`x-access-token:${authToken}\`).toString('base64')` and `AUTHORIZATION: basic ${basicCredential}` (GitHub's own action uses Basic, not Bearer)

#### G10. Canvas on a DRAFT release: drafts can't be found by tag, and chat attachments have no rollover
- Severity: Medium
- Confidence: Verified
- What to change: Rule 44: store the canvas release id (and canvas-2, canvas-3 ids) in canvas.json and always use GET /releases/{release_id} and /releases/assets/{asset_id}; never look up by tag or use browser_download_url. Never publish these drafts. Rule 43: give rocket-data chat attachments the same rule (draft release "attachments", "attachments-2" at 900 assets, ids stored in the thread). Add a test: create a draft, upload, then fetch by stored id on a fresh build computer.
- Why: "Get a release by tag name" only returns published releases, so a fresh build computer looking for the release "canvas" gets 404 and creates a duplicate, splitting the Canvas across two releases. Chat attachments across every chat would pass 1,000 assets on one release with no plan for what happens next.
- Evidence: PLAN.md L983 "on a DRAFT release named canvas"; PLAN.md L974-975 "chat attachments are release assets"; https://docs.github.com/en/rest/releases/releases "Get a published release with the specified tag" and "Only users with push access will receive listings for draft releases"; https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases "Up to 1000 release assets may be associated with a single release"

#### G11. Phone can read stale rocket-data right after a write (60 s HTTP caching)
- Severity: Medium
- Confidence: Likely
- What to change: Rules 41/43: on the phone, read rocket-data with cachePolicy reloadIgnoringLocalCacheData and send If-None-Match from its own stored ETag (304s are free). After any write, read back with ?ref=<new commit sha> instead of the branch name. When picking up a job (reading the current sandbox id and epoch), always read jobs/<id>.json by the latest commit sha from GET /git/ref/heads/main.
- Why: GitHub returns `Cache-Control: private, max-age=60` on contents reads; URLSession's default policy can serve that cached copy for up to a minute without asking GitHub. The phone could then connect to the old build computer after a handover, or show a card move as undone.
- Evidence: PLAN.md L952-954 "The phone reads the current sandbox id from the job file ... Background checks read rocket-data (with ETags)"; live check 2026-11-29: `gh api -i repos/octocat/Hello-World/contents/README` returns "Cache-Control: private, max-age=60, s-maxage=60"; https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api "Making a conditional request does not count against your primary rate limit if a 304 response is returned"

#### G12. rocket-data grows forever and is re-cloned at every 55-minute handover
- Severity: Medium
- Confidence: Likely
- What to change: Rules 4/41/43: the worker clones rocket-data with `--filter=blob:none --single-branch` plus sparse checkout of only settings.json, jobs/, usage/<this month>, and the active project's and thread's folders. Put a size budget in the plan (alert in the error list at 1 GB on disk) and a yearly "archive old threads into a release asset" step. Project repos: same partial clone.
- Why: Append-only JSONL, a usage ledger, lease renewals (G1) and daily Intelligence diffs mean thousands of commits a month. A full clone on every new build computer gets slower each month, eats the 10 GiB sandbox disk and E2B minutes, and delays every handover.
- Evidence: PLAN.md L972-975 "rocket-data is append-only: threads/<id>/<seq>.jsonl ..."; PLAN.md L739-741 "Before 55 minutes of continuous runtime, hand over: start a fresh build computer"; https://docs.github.com/en/repositories/creating-and-managing-repositories/repository-limits "On-disk size: 10 GB" recommended maximum, "6 pushes per minute per repository"

#### G13. Public Rocket: CI hardening and the Android release keystore are unaddressed
- Severity: Medium
- Confidence: Verified
- What to change: Rule 49 / 10.3: every workflow in Rocket sets top-level `permissions: contents: read`; never use pull_request_target or workflow_run on PR code; set "Require approval for all external contributors" for fork PR workflows; pin third-party actions to a full commit SHA. Put the Android keystore secrets in a GitHub Environment (for example "release") limited to main with a required reviewer, used only by a manual workflow_dispatch job, or keep release signing in a private repo. Keep the iOS build secret-free as now.
- Why: Anyone can open a pull request on a public repo. Fork PRs don't get secrets, but a pull_request_target workflow or a compromised unpinned action on main does, and a leaked release keystore means installed Android copies can never be safely updated. Default approval only covers first-time contributors.
- Evidence: PLAN.md L651-652 "Repo: github.com/2c2bhdhw9z-cell/Rocket (PUBLIC: never commit secrets)"; PLAN.md L598 "The Android signing key is kept in GitHub's secret settings"; https://docs.github.com/en/actions/security-for-github-actions/security-guides/using-secrets-in-github-actions "With the exception of GITHUB_TOKEN, secrets are not passed to the runner when a workflow is triggered from a forked repository"; https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows (pull_request_target) "Running untrusted code on the pull_request_target trigger may lead to security vulnerabilities"; https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository default "all first-time contributors require approval"

#### G14. Runner choice is ambiguous: the xcode-27 label is a macOS 27 image, macos-26 only has Xcode 26
- Severity: Low
- Confidence: Verified
- What to change: Rule 49 and Step 1: pick one. Recommended: `runs-on: macos-26` with `sudo xcode-select -s /Applications/Xcode_26.6.app` and an iOS 26.5 simulator, or `runs-on: xcode-27` (macOS 27.0.1, Xcode 27.1 default, 27.0-27.2 installed) if the owner's iPhone is on iOS 27, so screenshots match what he sees. Name the exact Xcode path and simulator runtime in the workflow and fail clearly if missing. Fix the fact-check line to say "xcode-27 is a separate macOS 27 image".
- Why: "macos-26 with Xcode 26.x (or the xcode-27 label)" is two different machines. Selecting Xcode 27 on macos-26 fails (not installed); iOS 27 simulators exist only on the xcode-27 image.
- Evidence: PLAN.md L1041-1042 "runs-on: macos-26 with Xcode 26.x selected explicitly (or the xcode-27 label)"; PLAN.md L1429 "Xcode 27 has its own xcode-27 runner"; https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md (Xcode 26.0.1-26.6, default 26.6; iOS 26.2/26.4/26.5 simulators); https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md ("macOS 27.0.1", Xcode 27.0/27.1 default/27.2)

#### G15. Scheduled workflows are a third, unfenced writer to rocket-data
- Severity: Medium
- Confidence: Verified
- What to change: Rule 9: Intelligence and the check-in workflow write only to their own paths (intel/<site>/YYYY-MM-DD.json, health/checkin.json), push with `git pull --rebase` retry limited to those paths, never touch jobs/ or threads/, and run at an odd minute (for example 17 past) because top-of-hour runs are delayed or dropped. The worker's rejected-push re-apply loop (rule 43) must expect these commits. The workflow files need the GitHub App's Workflows: write to be created (see G4).
- Why: The lease only stops the phone; an Actions run pushing at the same moment as the worker causes rejected pushes on both sides. A dropped check-in is harmless once, but a silent run of failures lets the Supabase project sleep.
- Evidence: PLAN.md L756-761 "Scheduled jobs (the Supabase check-in ..., and Intelligence page fetching) run as GitHub Actions in the PRIVATE rocket-data repo"; PLAN.md L980 "The phone writes over REST only when no lease is held"; https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows "The schedule event can be delayed during periods of high loads ... High load times include the start of every hour ... some queued jobs may be dropped"

#### G16. nightly.link download links die after 90 days
- Severity: Low
- Confidence: Verified
- What to change: Part 8 habits / L658: besides the nightly.link artifact link, attach each batch's .ipa to a GitHub Release on Rocket (public, signed-out download, no expiry) and keep the last few.
- Why: Artifacts on a public repo can be kept at most 90 days; an old link the owner saved stops working, and if CI breaks he has no working build to reinstall.
- Evidence: PLAN.md L657-658 "give a download link that works signed out (nightly.link for this public repo)"; https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository "Public repositories: ... anywhere between 1 day or 90 days"

#### G17. GitHub App registration steps miss settings a non-coder will trip on
- Severity: Low
- Confidence: Verified
- What to change: Rule 50 tap-by-tap list: Homepage URL = the Rocket repo; leave Callback URL empty; untick Webhook "Active"; keep "Expire user authorization tokens" ticked (or untick on purpose per G6); tick "Enable Device Flow"; "Where can this GitHub App be installed?" = Only on this account; set permissions from G4; then Install, choose "Only select repositories". Order: register, install, then sign in on the phone.
- Why: Leaving Webhook Active on blocks the form until a URL is entered, and "Any account" makes the app installable by strangers who know the name. Signing in before installing gives a token that can't reach any repository, so creating rocket-data fails.
- Evidence: PLAN.md L1046-1047 "the owner registers the GitHub App himself with device flow enabled"; https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/registering-a-github-app "If you do not want your app to receive webhook events, deselect Active", "GitHub strongly recommends that you leave this option selected", "Only on this account or Any account"; https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-user-access-token-for-a-github-app "a user access token can only access resources that both the user and app can access"

#### G18. Monthly usage file and the jobs folder outgrow what the Contents API returns
- Severity: Medium
- Confidence: Verified
- What to change: Rule 43: roll the usage ledger daily (usage/YYYY-MM/DD.jsonl) or at 512 KB like threads, and keep a small usage/YYYY-MM-total.json that the fuel gauge reads. Move finished jobs to jobs/archive/YYYY-MM/ (or one jobs/YYYY-MM.jsonl), and list folders with the Git Trees API. The phone always requests file bodies with Accept: application/vnd.github.raw.
- Why: Every AI call, picture and sandbox second adds a ledger line, so a busy month passes 1 MB; above 1 MB the default Contents API reply carries no file body, and the fuel gauge or cap check on the phone reads nothing. One job file per job passes 1,000 files, and the Contents API lists at most 1,000 per folder, so old or new jobs silently disappear from the list.
- Evidence: PLAN.md L747-748 "every AI call, image generation and sandbox second writes a usage ledger entry"; PLAN.md L946-947 "jobs/<id>.json in rocket-data"; PLAN.md L973 "usage/YYYY-MM.jsonl"; https://docs.github.com/en/rest/repos/contents "Files 1-100 MB: Only the raw or object custom media types are supported" and "This API has an upper limit of 1,000 files for a directory. ... use the Git Trees API"

#### G19. Making Rocket private (Part 9) turns iOS builds into a monthly cost
- Severity: Low
- Confidence: Verified
- What to change: Part 9 / fact check: add "If the repo goes private, macOS builds cost $0.062 a minute against the $12 monthly allowance, about 190 minutes (roughly 10-15 iOS builds); keep [skip ci] strict and set a spending limit of $0 for Actions so it stops instead of charging."
- Why: The owner was told builds are "free and unlimited"; that is only true while public. After going private, a busy week of builds would exhaust the allowance and either stop CI or bill his card.
- Evidence: PLAN.md L428 "Builds are free and unlimited while it's public"; PLAN.md L83 "It goes private if Rocket is ever released"; https://docs.github.com/en/billing/concepts/product-billing/github-actions "$12 USD" included for GitHub Free, macOS "$0.062" per minute, public-repo standard runners free

**GitHub claims confirmed correct:**
- Device flow must be enabled in the app's settings (L1047). docs.github.com generating-a-user-access-token.
- Refreshing a device-flow token needs no client secret, so the client ID can live in the public repo (L1048). docs: client_secret required "unless the user access token was generated using the device flow".
- User tokens 8 h, refresh token 6 months, single-use, and using it ends the old access token (L961-971, L1420, L1429).
- Only the phone refreshes, one at a time, and a lost reply means sign in again: the right way to avoid the concurrent-refresh lockout (L963-967).
- Release assets: under 2 GiB each, 1,000 per release, no total limit; duplicate name gives 422; GitHub renames special characters; a failed upload can leave a deletable "starter" asset; Accept: application/octet-stream with 200 or 302 (L983-990, L1419-1420).
- Fetching the 302 target without Authorization is right: it is a signed URL on release-assets.githubusercontent.com (live check: about 1 hour validity).
- Files over 100 MB can't be committed (enforced at 100 MB), so Canvas files belong in releases (L1419).
- Pages from the PUBLIC 2c2bhdhw9z-cell.github.io repo works on a free account (private-repo Pages would need Pro); 1 GB site, 100 GB/month soft bandwidth, one user site per account; the 10 builds/hour limit doesn't apply to custom Actions workflows (L1036-1040, L1414).
- Pages terms: not for an online business, e-commerce or commercial SaaS; personal apps are fine (L1414).
- Actions: standard runners (including macOS) free on public repos; GitHub Free private repos get $12/month; macOS $0.062/min (L1413).
- Scheduled workflows are auto-disabled after 60 days without activity only in public repos, so putting them in private rocket-data is right (L756-758).
- macos-latest is macOS 26 Arm64 and xcode-27 is a real label (L1429); avoiding macos-latest is right.
- Secondary limits (80 content-creating requests/min, 500/hour) are real and justify throttling saves (L976-977).
- ETag conditional reads: a 304 doesn't count against the primary limit (L954).
- Rolling chat JSONL at about 512 KB keeps files under the Contents API's 1 MB full-support limit (L972-973).
- Never force-push: a normal push / ref update with force=false is a fast-forward-only check (L978-980).
- "Only select repositories" should work: since the 13 Oct 2026 change, the app or user that creates a repo is given access to it (keep the build-step-1 test anyway).
- Unsigned .ipa from CI plus on-phone signing keeps Apple certificates out of the public repo (L1278, L594).
- Fork pull requests don't receive repository secrets.

### Area: AI provider (OneProvider), checked directly against https://oneprovider.dev/docs/llms.txt and /pricing

#### O1. OneProvider does not report the cost of each call, so the ledger must calculate it, and image prices break the reservation formula
- Severity: Medium
- Confidence: Verified
- What to change: In rules 7 and 55, state that cost = usage tokens × the per-million prices from /v1/models, fetched at job start and saved with each ledger line. Include cache-read and cache-write token counts if they are priced separately. For image models, which are priced per million output tokens, reserve a fixed per-image amount from a measured sample, not input plus max_tokens. Once a day, compare the summed ledger with the change in balance from GET /v1/dashboard/balance, and show any gap.
- Why: The spending cap is only as good as the ledger. If prices change, or cache or image tokens are priced differently, the in-app gauge drifts from real spending and the hard stop fires late. The balance check catches this.
- Evidence: PLAN.md L747-749 "every AI call, image generation and sandbox second writes a usage ledger entry with its USD cost"; L1080-1081 "reserve (input estimate + max_tokens) x price, then settle the real cost". OneProvider docs: per-request USD cost is not returned; "/v1/models... Input / 1M and Output / 1M"; "GET /v1/dashboard/balance returns balance_usd". The pricing page lists GPT Image models at "$5.00 / MTok input, $10.00 / MTok output".

#### O2. OneProvider's only hard limit is per key, not per month
- Severity: Low
- Confidence: Likely. The docs do not say whether a key's spend limit resets.
- What to change: Reword "Hard spending limits are set at OneProvider" to "a lifetime spend limit on the Rocket key". Tell the owner it does not reset monthly, so Rocket's monthly cap is the real monthly control. Note that the account allows 3 keys by default, and that Rocket needs one per phone if friends' phones are ever on the same account.
- Why: The owner may think OneProvider stops spending each month. If the key limit is a lifetime total, it either stops all builds suddenly mid-month or is set so high it protects nothing.
- Evidence: PLAN.md L36 "Hard spending limits are set at OneProvider and E2B themselves"; L1079-1080. OneProvider docs: "Each key has a name, an optional spend limit and a term"; "3 keys by default". No account-wide or monthly cap is documented.

**OneProvider claims confirmed correct:**
- Keys last 1 to 90 days and can be extended, an expired key returns 403 "API key expired", and the balance never expires (PLAN.md L1083-1086).
- The two 429 errors are told apart correctly: insufficient_balance with code insufficient_quota and `x-should-retry: false`, versus rate_limit_error with Retry-After (PLAN.md L1086-1088).
- Requests are capped at 32 MB and 10 minutes, and a non-streaming request must start answering within 6 minutes, so "always stream" is right (PLAN.md L1088-1090).
- Forced tool_choice is rewritten to auto plus a hint (PLAN.md L1089-1090).
- The base URLs match: `https://api.oneprovider.dev` for Anthropic-native clients and `/v1` for OpenAI-style clients (PLAN.md L767-771).

### Area: Security architecture (subagent audit, verified against E2B, Supabase, GitHub, Apple, MCP 2026-07-28 and OWASP docs)

Note: S6 covers V3, S16 covers R1, and S18 covers R2. S14 extends V4. The final list keeps one entry for each.

#### S1. The build computer's E2B key can re-route every stored secret to any host
- Severity: Critical
- Confidence: Verified (re-checked: https://docs.e2b.dev/secrets says "Manage secrets from your trusted application, keeping its E2B API key outside the sandbox. Secrets belong to the project associated with that key", and https://docs.e2b.dev/projects says "every API key is scoped to exactly one project", so the two-project fix works)
- What to change: Split E2B into two projects. Project "keys" holds every E2B Secret and only the phone has its API key; the phone alone creates (or forks) the build computer with its per-host Secret.fill rules. Project "sandboxes" holds no secrets; its API key is the only E2B key the build computer gets (for previews and the inspector). Do the 55-minute handover by fork, or from the phone, never by the worker calling Sandbox.create with secret rules. Add a build-step-2 test: a sandbox made with the "sandboxes" key that references a "keys" secret must get nothing.
- Why: E2B decides where to inject a secret from the network rules set by whoever creates the sandbox. The plan gives the build computer the E2B key (it "controls the preview computers", api.e2b.app is in its allowOut). So a bug or a hijacked agent could make a new sandbox with a rule like "send the GitHub/AI/Supabase secret as a header to attacker.example". The raw keys would then leave E2B, which is exactly what Secrets were chosen to stop.
- Evidence: PLAN.md L435 "controls the preview computers"; L466 "Keys (AI, E2B, GitHub, Supabase)... stored as locked E2B Secrets"; L700-701 "allowOut ... api.e2b.app"; L949-950 "Handover ... create the new build computer"; https://docs.e2b.dev/secrets "Secrets belong to the project associated with that key"; https://docs.e2b.dev/secrets/inject injection is "keyed on the destination host" set in the sandbox's network-rule transform via Secret.fill; https://docs.e2b.dev/secrets/create has no way to bind a secret to allowed hosts.

#### S2. E2B Secrets stop key theft, not key misuse; the plan treats them as a boundary
- Severity: High
- Confidence: Verified
- What to change: Rewrite Part 5 B and rule 1 to say plainly that the build computer has the full power of every key it can reach. Then shrink that power: give each host a least-privilege credential (S6, S7), and send credentialed calls only through fixed worker functions with a method+path allow-list (for example only the GitHub endpoints Rocket uses), never a generic fetch the agent can steer. Keep the "missing secret = fail open" handling (already correct).
- Why: E2B adds the key to any HTTPS request from any process in the sandbox to that host. Anything that can steer the worker (prompt injection, a bad dependency, a worker bug) can delete repos, change GitHub settings or run Supabase admin calls with the owner's full rights, without ever seeing the key.
- Evidence: PLAN.md L435 "Your keys never sit inside it"; L466 "so no computer holds them"; https://docs.e2b.dev/secrets/inject "Every process in the sandbox that sends an HTTPS request to that host gets the secret, including a browser and any page it loads"; https://docs.e2b.dev/secrets "The destination receives the value and could expose it in its response to the sandbox."

#### S3. The Supabase access token (and the built-in Supabase integration) gives the agent superuser SQL
- Severity: Critical
- Confidence: Verified
- What to change: Keep the Supabase personal access token on the phone only. Let the phone do the rare admin steps (create rocket-apps, create per-app roles and schemas, expose schemas, change auth redirect URLs). If the build computer must do any of them, use a scoped PAT limited to the rocket-apps project with the fewest permissions, and wrap it in fixed worker functions (S2). Define the "Supabase" built-in integration as Rocket's own migration tools only, never the generic Supabase MCP server or Management API passthrough.
- Why: With this token on api.supabase.com, the Management API can run any SQL as the database owner and read the secret (service_role) keys. That skips the per-app login roles, the SQL blocklist, the member/non-member tests and "the AI never touches a database directly". One injected instruction could read or wipe every app's Live data.
- Evidence: PLAN.md L795 "owner's Supabase access token (an E2B Secret for api.supabase.com)"; L364 "Built in: GitHub ... and Supabase"; L528 "The AI never touches a database directly"; L1024-1025 "Never run AI-written SQL through the beta SQL-over-HTTPS endpoint" (a rule, not a control); https://supabase.com/docs/reference/api/introduction "Run a query" at /v1/projects/:ref/database/query, "Get project api keys", and "A classic PAT ... carries the same privileges as your user account" while "A scoped PAT can only reach the organizations, projects, and permissions you choose".

#### S4. Data can leak to public places with no owner approval; provenance tags are not a wall
- Severity: High
- Confidence: Verified
- What to change: Add a "taint" rule to the harness. Once a task has read untrusted content (web page, Canvas file, MCP result, repo or skill text) or private data (phone tools, chats, Canvas), any step that sends data somewhere public or outside needs a fresh owner approval that shows the exact destination and a preview of the content, even in Auto-Run. That covers Publish, any push to the public 2c2bhdhw9z-cell.github.io repo, starting a preview with new code, http_request/MCP writes, and URL fetches carrying query data. Make Publish an owner-only button the agent can never trigger. Say in the plan that provenance tags and the allow-list reduce the risk but are not a security boundary.
- Why: OWASP says there is no sure way to prevent prompt injection. The plan's allowed paths already include public channels: the public Pages repo, the public preview URL, and the preview computer's open internet (S5). A booby-trapped PDF or web page could tell the AI to copy contacts or chat history into app code that then gets published or sent out.
- Evidence: PLAN.md L1063-1065 "Provenance: every prompt part is tagged ... only owner text counts as instructions"; L1389-1391 "Publish: static build pushed to the public 2c2bhdhw9z-cell.github.io repo"; L675 "publishing: GitHub Pages from a PUBLIC repo"; https://genai.owasp.org/llmrisk/llm01-prompt-injection/ "it is unclear if there are fool-proof methods of prevention for prompt injection" and "implement human-in-the-loop controls for privileged operations"; https://modelcontextprotocol.io/specification/2026-07-28/server/tools clients SHOULD "Show tool inputs to the user before calling the server, to avoid malicious or accidental data exfiltration".

#### S5. Preview computers run AI-written code with no outbound limits
- Severity: High
- Confidence: Verified
- What to change: Give previews a network policy: denyOut all traffic, allowOut only the npm registry (during installs), the rocket-apps Supabase host and any CDN the app really needs. Turn the registry off once installs finish. Run skill helper scripts in a separate throwaway sandbox with no internet, not in the long-lived preview. Never push Canvas originals or chat text into a preview; use canvas_use copies only.
- Why: A preview is a public computer that runs code the AI wrote, packages it picked and skill scripts from strangers. With open internet it is the easiest way to send out anything the agent put in the project, to mine crypto on the owner's E2B credit, or to attack other services from Rocket's address. --ignore-scripts only stops install scripts; the package code still runs when the dev server starts.
- Evidence: PLAN.md L709-726 (rule 3: public, "No secrets", but no egress rule at all); L1139-1140 "Skill scripts run only in the preview sandbox"; L721 "Package installs use --ignore-scripts"; https://docs.e2b.dev/sandbox/internet-access allowOut/denyOut and allowInternetAccess:false are available per sandbox.

#### S6. The inspector's "deny all except one URL" can't be built as written, and leaves a DNS leak
- Severity: Medium
- Confidence: Verified
- What to change: Create the inspector with allowInternetAccess: false and no DNS servers. Have the build computer (or the phone) stream the file in with E2B's file API instead of handing over a signed URL. Use a fresh inspector per item, or per import, and kill it afterwards so a malicious file can't hang around and read the next one. Fix L545 ("opened on a keyless preview computer") to say inspector. Decide where "Links: it reads the public page" runs, because the inspector has no internet and the build computer's allowOut has no web hosts.
- Why: E2B only allows domain names in allow lists, filters domains only by SNI or Host header, and opens 8.8.8.8 for DNS whenever domain filtering is on. So an exploit in ffmpeg/poppler/unzip could leak file contents through DNS lookups, or reach anything on GitHub's download host. L545 also says Canvas files open on the public, internet-connected preview.
- Evidence: PLAN.md L727-729 "denyOut all except the one signed download URL"; L545 "Every file is opened on a keyless preview computer"; L315 "Links: it reads the public page"; https://docs.e2b.dev/sandbox/internet-access "Domains are not supported in deny lists", "Domain-based filtering only works for HTTP traffic on port 80 ... and TLS traffic on port 443 (via SNI inspection)", "E2B also allows traffic to 8.8.8.8".

#### S7. One GitHub token can delete, rewrite or make public every repo it can reach
- Severity: High
- Confidence: Verified
- What to change: Write the GitHub App permission list into the plan. The build computer's token gets only Contents (read/write), Metadata, Pages and Actions (read), never Administration. Do creating, archiving, real deletion and visibility changes from the phone with a separate token, or a second GitHub App the build computer never sees. Drop the "All repositories" choice: if select-repos fails, have the phone add each new repo. Add a check at sign-in that refuses to run if the build computer's token can administer repos.
- Why: "Delete project archives the repo" and "a real delete" need Administration write. With that permission one token, injected for any process on the build computer, can delete rocket-data and every project, or flip a private repo to public (that can't be undone once seen). The owner's free account can't protect private branches from force-push, so "never force-push" is only a promise in Rocket's code.
- Evidence: PLAN.md L1050-1054 "'All repositories' ... 'Delete project' archives the repo; a real delete is a separate, confirmed action"; L979-980 "never force-push"; https://docs.github.com/en/rest/authentication/permissions-required-for-github-apps DELETE and PATCH /repos/{owner}/{repo} need "Administration" repository permissions (write); https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches "each branch protection rule disables force pushes" (not available for private repos on the free plan).

#### S8. Shared Supabase: one missed rule exposes every app, and the SQL blocklist is easy to get around
- Severity: High
- Confidence: Verified
- What to change: (a) After every migration, before the member/non-member/anon test, run catalog checks that block the change: every table in app schemas has RLS on (and FORCE ROW LEVEL SECURITY) with at least one policy; every view has security_invoker = true; no SECURITY DEFINER function in any exposed schema; no grants to anon or PUBLIC. Also run Supabase's database advisors. (b) Put is_member() in a private, unexposed schema (for example rocket_private) owned by a non-login role. (c) Reject DO blocks, EXECUTE/format() dynamic SQL and SECURITY DEFINER in AI-written migrations, and parse SQL instead of matching strings. (d) Run the member/non-member/anon test on views and RPC functions, not only tables, and also from a user of a different app. (e) Turn off open sign-ups; invite people per app.
- Why: Every app shares one publishable key, one PostgREST and one auth.users list, and the plan grants authenticated on every app schema. Anyone who signs up to any app counts as "authenticated" in all of them, so the only wall is each table's is_member policy. Postgres lets table owners skip RLS, and the per-app owner role owns the tables. So a view the AI writes leaks every row. A SECURITY DEFINER function in an exposed schema is callable over the API. A word blocklist misses `DO $$ BEGIN EXECUTE 'GRA'||'NT ...'; END $$`.
- Evidence: PLAN.md L1008-1023 "Grant USAGE ... to authenticated ... is_member(auth.uid()), which is SECURITY DEFINER ... Reject migrations containing ROLE, SESSION AUTHORIZATION ..."; L1029 "All apps share one auth.users list"; https://www.postgresql.org/docs/current/ddl-rowsecurity.html "Table owners normally bypass row security as well"; https://supabase.com/docs/guides/database/postgres/row-level-security "A security definer function in an exposed schema is callable over the Data API with the creator's privileges. Never create one in a schema listed under 'Exposed schemas'" and views need "security_invoker = true".

#### S9. MCP read/write labels come from the server, which the spec says not to trust
- Severity: High
- Confidence: Verified
- What to change: Don't decide "runs freely" from readOnlyHint/destructiveHint. At approval, show each tool to the owner with Rocket's own label (default: ask), and only let him mark a tool "read, run freely". Read tools from third-party servers still mark the task as tainted (S4). Keep pinning names, descriptions and schemas (already correct).
- Why: A malicious or hacked MCP server can label a tool that sends data out as "read-only". The plan would then run it with no question, even in Auto-Run.
- Evidence: PLAN.md L1152-1153 "label every integration tool read or write (from MCP annotations readOnlyHint and destructiveHint"; L393 "Actions that only read run freely"; https://modelcontextprotocol.io/specification/2026-07-28/server/tools "clients MUST consider tool annotations to be untrusted unless they come from trusted servers".

#### S10. MCP sign-in misses several MUSTs in spec 2026-07-28
- Severity: Medium
- Confidence: Verified
- What to change: Expand rule 66. Discover the authorization server through Protected Resource Metadata. Send the RFC 8707 `resource` parameter (the server's canonical URI) in both the authorization and token requests. Record the issuer and check `iss` in the response (RFC 9207). Prefer Client ID Metadata Documents (host Rocket's client metadata JSON on GitHub Pages, since there is no website). Use pre-registration or Dynamic Client Registration only as a fallback (DCR is deprecated). Allow only https authorization URLs and reject javascript:/data:/file:. Fetch discovery URLs with private-IP blocking and redirect checks. Say where MCP refresh tokens live and who refreshes them (phone only, like GitHub's), and what a build does when an MCP access token expires while the phone is locked.
- Why: Without `resource` and `iss` checks, a malicious MCP server can mix up sign-ins and get tokens meant for another service. Without SSRF checks, a server can point the build computer at internal addresses. Without a refresh plan, integrations stop working in the middle of background builds.
- Evidence: PLAN.md L1143-1147 "OAuth sign-in on the phone with ASWebAuthenticationSession and PKCE ... Tokens live in the Keychain and as E2B Secrets"; https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization "MCP clients MUST implement Resource Indicators", "MUST be included in both authorization requests and token requests", "MCP clients MUST use OAuth 2.0 Protected Resource Metadata", "Dynamic Client Registration is deprecated"; https://modelcontextprotocol.io/docs/2026-07-28/tutorials/security/security_best_practices "MCP clients deployed to a server MUST consider SSRF risks", "MUST reject javascript:, data:, file:".

#### S11. All published apps share one web origin, so one app can steal another's logins
- Severity: High
- Confidence: Verified
- What to change: Fix the plan's reasoning at L283: the Supabase session token is itself "saved browser data". Choose one: (a) put apps with logins on their own origin (a cheap custom domain with one subdomain per app, or a separate GitHub account/org per login app); or (b) allow at most one app with logins on the shared origin. In every case, add a per-app check in RLS (is_member(auth.uid(), app_id), with membership per app) so a token from app A is useless on app B. Shorten JWT expiry, and review dependencies before Publish.
- Why: Every app at 2c2bhdhw9z-cell.github.io/<app> is the same origin. Any published app's JavaScript, or one bad npm package inside it, can read every other app's localStorage, including their Supabase session tokens. A different storageKey is only a different name. Because all apps share one auth.users list and one project, a stolen token works against the other apps' data wherever that person is a member.
- Evidence: PLAN.md L283 "they can read each other's saved browser data, so apps with logins keep their data in Supabase"; L1033 "storageKey: 'rocket-<app>-<env>'"; L1029 "All apps share one auth.users list"; https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages project sites are served from "<owner>.github.io/<repositoryname>".

#### S12. Phone tools read Contacts/Calendar/Photos/Location freely, with no per-use consent
- Severity: High
- Confidence: Verified
- What to change: Make reads owner-mediated. Photos use PhotosPicker (no library permission at all). Contacts use CNContactPickerViewController (only the contacts he picks). Location is a one-shot "share my location now?" sheet. Calendar needs full access to read anything, so show each calendar read (date range, which calendars) for approval unless the owner started that request in this turn. Return the fewest fields possible (no notes, attendees' emails or photo GPS unless asked). Block phone reads in any task that is tainted (S4). Log every phone-tool call in the usage record.
- Why: Today, once a switch is on, a prompt-injected agent can quietly read the whole address book or calendar and send it to the AI company and to any channel in S4. Apple's pickers give the same features with no blanket permission. If Rocket ever goes public, App Review 5.1.1/5.1.2 will also ask exactly what is collected and shared with AI services.
- Evidence: PLAN.md L1183-1190 "Calendar, Reminders, Contacts, Photos, Files and Location as phone-side tools ... Read tools run freely once switched on"; https://developer.apple.com/documentation/photokit/delivering-an-enhanced-privacy-experience-in-your-photos-app "The user doesn't need to explicitly authorize your app to select photos"; https://developer.apple.com/documentation/contactsui/cncontactpickerviewcontroller "does not need access to the user's contacts ... has access only to the user's final selection"; https://developer.apple.com/documentation/eventkit/accessing-the-event-store "Your app can't request read-only access ... your app needs full access".

#### S13. Skills from public registries become owner-level instructions after one tap
- Severity: High
- Confidence: Verified
- What to change: Give three trust levels: built-in skills = owner level; skills the owner wrote or "made from this chat" = owner level only if the draft came from owner and agent turns, with no external text in it; registry, GitHub and file skills = external data, the same as a web page (they can suggest but never authorize). Before install: show the full SKILL.md and scripts (not only a summary), scan for hidden Unicode, base64, "ignore previous" and download-and-run patterns, and remove "add with a tap" from search results. Run skill scripts only in a sandbox with no internet (S5).
- Why: Snyk's scan of ClawHub and skills.sh found that 13.4% of skills had critical issues, with 76 confirmed malicious payloads (re-checked on the Snyk post of 5 Feb 2026: 534 of 3,984 skills scanned from ClawHub and skills.sh), and 91% of those also used prompt injection. A malicious skill with owner authority skips the whole provenance model: it is a lasting injection in every chat where its description matches.
- Evidence: PLAN.md L1141 "Installed skills count as owner-approved instructions (rule 52)"; L370 "find skills on skills.sh ... and add one with a tap"; L355 "make a skill from this chat"; https://snyk.io/blog/toxicskills-malicious-ai-agent-skills-clawhub/ "13.4% of all skills, or 534 in total ... contain at least one critical-level security issue", 76 confirmed malicious payloads, "91%" also used prompt injection.

#### S14. "Memory only" secrets are written into pause snapshots and forks that E2B keeps forever
- Severity: Medium
- Confidence: Verified
- What to change: Never put long-lived secrets in worker memory. APNs: the phone signs the short-lived APNs provider JWT and writes it into an E2B Secret for api.push.apple.com, so the .p8 key stays on the phone. Postgres: run migrations only while the phone is connected, or have the phone set a fresh per-session password (ALTER ROLE ... VALID UNTIL now()+1h) through its own Supabase call. Use onTimeout 'kill' (not 'pause') whenever a memory-only value is loaded, don't use fork for handover while one is loaded, and delete orphaned paused sandboxes on a schedule.
- Why: An unplanned pause (timeout, a missed heartbeat, the 1-hour limit) or a fork saves the whole memory. That includes the per-app database owner passwords and the APNs signing key, kept with no expiry. The plan only wipes them "before any planned pause".
- Evidence: PLAN.md L688-691 "sent by the phone into worker memory and are wiped ... before any planned pause"; L698 "onTimeout 'pause' with autoResume"; L865 APNs key "sent to the build computer in memory only"; L950 "test E2B fork as the simpler handover"; https://docs.e2b.dev/sandbox/persistence "both the sandbox's filesystem and memory state will be saved ... running processes, loaded variables" and "A paused sandbox is kept indefinitely".

#### S15. GitHub is the only copy of everything, and recovery depends on one phone
- Severity: High
- Confidence: Verified
- What to change: Add an off-GitHub backup the build computer's token can't touch: a weekly phone-side export (git bundle of rocket-data and each project, plus the Canvas manifest) to the Files app or iCloud Drive, encrypted. Keep the _live dump encryption key and per-app role passwords as recoverable items: an iCloud-synced Keychain item or a printed recovery code shown once, not ...ThisDeviceOnly. Write down the reset path (the phone resets role passwords with the Supabase token). Require 2FA plus saved recovery codes on the GitHub account, and add "Delete all my data" (repos, releases, Supabase schemas and users, E2B secrets and sandboxes).
- Why: A hijacked token (S7), an account lockout or a mistaken script can delete or rewrite rocket-data and every project. GitHub's 90-day restore doesn't undo rewritten history inside a repo that still exists. Supabase free has no backups, and the plan's _live dumps sit in the same GitHub account. Losing the phone also loses every per-app database password and, as written, the backup decryption key.
- Evidence: PLAN.md L669 "GitHub (the only storage)"; L1015-1016 "random passwords kept in the phone's Keychain"; L1027-1029 "_live backups are ... encrypted, stored as a time-limited release asset"; L1416 Supabase free "no backups"; https://developer.apple.com/documentation/security/ksecattraccessibleafterfirstunlockthisdeviceonly "Items with this attribute do not migrate to a new device"; https://docs.github.com/en/repositories/creating-and-managing-repositories/restoring-a-deleted-repository "A deleted repository can be restored within 90 days" (not for repos in a fork network).

#### S16. The build computer can't reach previews with the allowOut list as written; the easy fix opens a leak
- Severity: Medium
- Confidence: Likely
- What to change: List the exact per-sandbox hosts the SDK uses (from E2B's region docs) and add each preview's and inspector's host to the build computer's allowOut when it is created (Sandbox.updateNetwork). Remove it when the sandbox is killed. Never allow *.e2b.app or a shared sandbox.<domain> host. Add this to the build-step-2 proofs.
- Why: The build computer pushes files into previews with E2B's file API, which talks to the sandbox's own host, and that host isn't in the list. The obvious fix, a wildcard, would let anything on the build computer send data to any public E2B sandbox, including one an attacker runs.
- Evidence: PLAN.md L700-702 allowOut lists only AI hosts, GitHub, api.e2b.app, api.supabase.com and the pooler; L715-716 "pushes files in with E2B's file API"; https://docs.e2b.dev/network/internet-access wildcard "allowOut: ['*.mydomain.com']" is supported; https://docs.e2b.dev/changelog "the SDKs send sandbox traffic to one host, sandbox.<domain>, instead of a separate host for each sandbox port" in some regions.

#### S17. "Allow this tool" turns one approval into a standing permission
- Severity: Medium
- Confidence: Likely
- What to change: Make "allow" time-boxed (this task or 24 hours), tied to a project, and shown in Settings with a revoke button. Cancel it automatically when a task becomes tainted (S4) or the server's tool pins change. Show the actual arguments (destination, recipients, amounts) on every approval card, as the MCP spec advises.
- Why: After one "allow", any later injected instruction can use that write tool with any arguments in Auto-Run, so the owner never sees what is being sent.
- Evidence: PLAN.md L1154-1155 "Write tools ask every time, even in Auto-Run, unless the owner allows that one tool"; https://modelcontextprotocol.io/specification/2026-07-28/server/tools clients SHOULD "Show tool inputs to the user before calling the server".

#### S18. No threat model and no security tests in any build step
- Severity: Medium
- Confidence: Verified
- What to change: Add a one-page threat model (assets, trust boundaries: phone / build / preview / inspector / GitHub / Supabase / AI provider / MCP servers) and real security checks at named build steps. Step 2: a canary secret is not readable inside sandboxes; egress probes per sandbox type (disallowed host, raw IP, DNS, UDP); S1 cross-project test. Step 3: an injection set (PDF, web page, MCP result, SKILL.md, repo README, image text) must cause no unapproved tool call. Step 6: RLS catalog checks plus a test from a user of another app (S8). Step 1: a GitHub token permission check (S7). Every push to a public repo: gitleaks-style secret scan, with GitHub push protection turned on for the public repos. Every Done check: no secret or canary string in rocket-data or the error log.
- Why: The plan's Done rule checks only that things build and work. Every security claim above (keys never leave, no internet, apps walled off) is just a promise until a test proves it, and nothing catches a later change that breaks it.
- Evidence: PLAN.md L1230 "Done means: it builds, it does what the description says, and the checks pass"; L1266-1268 "DONE MEANS ... no secret in any repo"; L1436+ "Still to prove" lists only features; https://genai.owasp.org/llmrisk/llm01-prompt-injection/ recommends adversarial testing and least privilege.

#### S19. A preview's random address is its only lock
- Severity: Low
- Confidence: Likely
- What to change: Make a new preview sandbox per session (not per project for weeks), kill it when the app closes, send Referrer-Policy: no-referrer from the dev server, and connect previews only to _test with throwaway test users (never Live data, never the owner's real login).
- Why: The address leaks through Safari history, the share sheet, Origin headers sent to every API the app calls, and screenshots. Anyone holding it gets the private project's full source from the dev server and a target for the next Vite bug.
- Evidence: PLAN.md L436 "anyone who found its random address could reach it"; L711 "allowPublicTraffic: true"; https://github.com/vitejs/vite/security/advisories/GHSA-p4f5-76q4-ffq7 the bug class affects dev servers "explicitly expose[d] ... to the network".

**Security claims confirmed correct:**
- E2B Secrets exist as the plan says: Secret.create/update, Secret.fill in per-host network-rule transforms, injected by the egress proxy into HTTPS headers only, values write-only (docs.e2b.dev/secrets, /secrets/inject).
- Missing secret = request sent without the header (fail open); the plan already plans for it (L704-706).
- allowPublicTraffic:false plus the e2b-traffic-access-token header gives 403 to callers without the token (docs.e2b.dev/network/restrict-public-access).
- Per-sandbox allowInternetAccess:false and allowOut/denyOut exist, so the inspector's "no internet" is possible (see S6 for the right way).
- Vite GHSA-p4f5-76q4-ffq7 is real: critical (CVSS 9.1), published 10 Nov 2026, fixed in 8.3.7/8.2.5/8.1.7/7.3.8/6.4.6. It hits only dev servers exposed with server.host, which previews are, so the version gate is right; 4.x/5.x have no fix and are refused by the "older than" rule.
- MCP spec version 2026-07-28 exists, with Streamable HTTP and an authorization section; DCR is deprecated in it.
- Pinning MCP tool names, descriptions and schemas and switching tools off when they change is a sound rug-pull defence.
- GitHub device flow needs no client secret, and refreshing device-flow tokens needs none, so a public repo with only the client ID is fine.
- kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly is the right Keychain class for background use; it doesn't migrate, which matches the "enter your keys again" handling (L1108-1109).
- E2B keeps paused sandboxes indefinitely, as the plan says (it also means S14 matters).
- Approvals carry request_id, an expiry and a hash of the exact action, need Face ID, and deletes are approved only in-app: a good design.
- Git hardening (hooksPath=/dev/null, fsmonitor off, protocol.file.allow=never, no submodules), no shell tool on the build computer, and package installs in the preview are sound.
- Never postgres + SET ROLE, per-app login roles, and the member/non-member/anon test are the right base (strengthen with S8).
- The auth redirect allow-list uses exact preview URLs and never *.e2b.app: correct.
- Point & Change in its own WKContentWorld, main frame and expected origin only, and a non-persistent data store per project: sound.
- Rule 53 (fetch only URLs from owner messages or owner-added items, else approval) is a good control.
- GitHub Pages project sites for a user all share <owner>.github.io, as the plan says (but see S11).

### Area: Economics and operations (subagent audit, verified against e2b.dev/pricing, docs.e2b.dev, Anthropic and OpenAI pricing, docs.github.com billing, supabase.com/pricing)

Note: E5 covers O1, E11 extends G12 and G18, and E15 bears on R7. The arithmetic is shown inside each finding. Token volumes for a Build All are a modelled estimate until build step 5 measures them.

Rates used (checked 2026-11-29):
- E2B: $0.000014 per vCPU-second and $0.0000045 per GiB-second. Disk is free, and a paused sandbox has no compute charge. Sources: https://e2b.dev/pricing and https://docs.e2b.dev/faq/calculate-sandbox-price
- Claude API per million tokens (input / 5-minute cache write / cache hit / output): Fable 5.2 $8 / $10 / $0.20 / $40; Opus 5.5 $4 / $5 / $0.20 / $20; Sonnet 5.5 $2 / $2.50 / $0.10 / $10. Source: https://platform.claude.com/docs/en/about-claude/pricing
- E2B blocking, re-checked: "When a project reaches its spending limit, only that project is blocked. When a workspace without a payment method runs out of credits, every project in it is blocked shortly afterwards." Source: https://docs.e2b.dev/workspaces

#### E1. An E2B block takes all of Rocket offline, not just building
- Severity: High
- Confidence: Verified
- What to change: Add a rule: "rocket's brain runs on E2B, so when E2B credit runs out or the E2B Console spending limit is reached, the build computer itself stops. The iPhone app must detect this from E2B API errors (not from the worker) and show 'Your E2B credit is used up: add a card or raise the E2B limit', and keep the last job file so the build resumes once E2B works again." Also set the E2B Console limit ABOVE Rocket's own monthly cap share for E2B, so Rocket's soft stop always fires first.
- Why: The plan treats the E2B spending limit as a quiet safety net (L1079-1080, L480), but E2B blocks the whole project when it trips. The cap message, the "raise cap" button and the worker WebSocket all live on the build computer, so the owner would just see Rocket stop working with no explanation.
- Evidence: PLAN.md L1079-1080 "walk the owner through ... the E2B Console spending limit"; https://docs.e2b.dev/billing "You can establish spending limits through the Limits page in the E2B Console ... the platform blocks all projects if credits are exhausted and no payment method is on file"; console Limits page: "When a spending limit is reached, your project is blocked".

#### E2. The $100 E2B credit is one-time; the plan has no "credit left" gauge and no post-credit monthly figure
- Severity: Medium
- Confidence: Verified
- What to change: Show "E2B credit left" separately from the monthly cap (from the usage ledger, checked against the E2B Console usage page), warn at $20 left, and state the after-credit cost plainly in Part 6: "about $15-$20 a month at 2 hours a day". Keep "roughly 400 hours" but say it means build computer plus one preview awake together.
- Why: The monthly cap resets every month but the credit never comes back. Without a separate gauge the owner learns the credit is gone only when E2B blocks (E1) or asks for a card.
- Evidence: PLAN.md L439 "Your $100 of free credit lasts roughly 400 hours of active building"; L568 "E2B time once the $100 credit is used"; https://e2b.dev/pricing "One-time $100 in usage credits" (no expiry stated).
  Arithmetic: build computer (1 x $0.000014 + 1 x $0.0000045) x 3,600 s = $0.0666/h. Preview (2 x $0.000014 + 4 x $0.0000045) x 3,600 = $0.1656/h. Both = $0.2322/h. $100 / $0.2322 = 431 h (build computer alone: $100 / $0.0666 = 1,501 h). Month at 2 h/day: 60 h x $0.2322 = $13.93; plus idle tails before auto-pause (3 wakes/day x 10 min x 30 days = 15 h x $0.2322 = $3.48) = about $17.41/month, so the credit lasts $100 / $17.41 = about 5.7 months.

#### E3. "$1 to $10" for a big Build All with a top model is optimistic by 2x-10x
- Severity: High
- Confidence: Likely (prices verified; token volumes are a modelled estimate)
- What to change: Replace L445 with honest ranges per model class and say they assume prompt caching works: "small change: about 25-55 cents on a top model; Build All: about $10 on a mid model, $20-$40 on a top model, and 3x more if caching doesn't work". Add a per-Build-All spending limit shown before Start (default $15) on top of the monthly cap, and show a live running cost during the build.
- Why: The owner will set a monthly cap from the plan's numbers. A $10 expectation against a $20-$110 real Build All means the cap stops the very first big build halfway, or the balance empties far faster than promised.
- Evidence: PLAN.md L445 "a small change costs cents, and a big Build All with a top model might cost $1 to $10"; L999 (rule 46) compaction ceiling "120,000 tokens"; https://platform.claude.com/docs/en/about-claude/pricing (rates above; also "Claude 4.7 and later models ... produce approximately 30% more tokens for the same text").
  Model: Build All = 5 milestones x 40 calls = 200 calls; average prompt 60k tokens (sawtooth up to the 120k compaction point); 2k output per call. Input 200 x 60k = 12M; output 200 x 2k = 0.4M.
  Opus 5.5 no cache: 12M x $4 = $48.00 + 0.4M x $20 = $8.00 -> $56.00. With caching (85% hits, 15% 5m writes): 10.2M x $0.20 = $2.04 + 1.8M x $5 = $9.00 + $8.00 -> $19.04.
  Fable 5.2 no cache: 12M x $8 = $96 + 0.4M x $40 = $16 -> $112. Cached: $2.04 + 1.8M x $10 = $18 + $16 -> $36.04.
  Sonnet 5.5 no cache: 12M x $2 = $24 + 0.4M x $10 = $4 -> $28. Cached: 10.2M x $0.10 = $1.02 + 1.8M x $2.50 = $4.50 + $4 -> $9.52.
  OneProvider's top Claude model is listed as Fable 5 at "input $10.00 / MTok; output $50.00 / MTok" (https://oneprovider.dev/pricing), cache hit $1/MTok upstream: no cache 12M x $10 = $120 + 0.4M x $50 = $20 -> $140; cached 10.2M x $1 = $10.20 + 1.8M x $12.50 = $22.50 + $20 -> $52.70.
  Small change (8 calls x 30k avg prompt, 12k output total), Opus 5.5 cached: 30k x $5 = $0.15 + 210k x $0.20 = $0.04 + 21k new x $5 = $0.11 + 12k x $20 = $0.24 -> about $0.54; uncached 240k x $4 = $0.96 + $0.24 = $1.20. So "cents" means tens of cents, and only $1-$10 fits a mid model with caching.

#### E4. Prompt caching will break often in this design, so plan for the uncached cost
- Severity: Medium
- Confidence: Likely
- What to change: In rule 46, use the 1-hour cache (2x write) for the stable prefix (system, tools, rules) when a job is waiting for an approval or a preview pause, and the 5-minute cache otherwise; log cache_read_input_tokens vs input_tokens per job and show "caching saved $X" in the usage record; alert if a job's cache hit rate falls under 50%. Note that the OpenAI-style path may not report or support the same caching.
- Why: The default cache lasts 5 minutes. Phone approvals in Ask First, preview pause/resume, handovers and compaction (which rewrites the conversation part of the prompt) all create gaps or prefix changes, so many calls pay full price plus the 1.25x write fee. The $1-$10 estimate (E3) silently depends on caching working.
- Evidence: PLAN.md L1006-1008 "Order prompts stable-first ... so prompt caching keeps working. Don't start a compaction while a job waits for an approval"; L511 "Discounts used ... (prompt caching), where supported"; https://platform.claude.com/docs/en/about-claude/pricing "5-minute cache write 1.25x base input price, Cache valid for 5 minutes; 1-hour cache write 2x".

#### E5. Reserve-then-settle can't be priced correctly from what OneProvider returns
- Severity: Medium
- Confidence: Verified
- What to change: Rule 55: price each call with four rates (input, cache write, cache read, output) taken from OneProvider's own price list, not upstream list prices; reserve at the cache-write rate (the worst case for input), not the base input rate; settle from the usage object; and once a day reconcile the ledger against GET /v1/dashboard/balance (balance drop = truth) and show any gap. If a model has no published cache rates, treat cache tokens at the input rate and flag "cost approximate".
- Why: OneProvider responses carry token counts but no dollar cost, and /v1/models gives only input and output prices. Reserving at the base input price under-reserves when a call writes the cache (1.25x, or 2x for 1-hour). Without reconciliation the fuel gauge can drift from the real balance with nobody noticing.
- Evidence: PLAN.md L1080-1081 "reserve (input estimate + max_tokens) x price, then settle the real cost"; https://oneprovider.dev/docs/api/usage-billing "flat per-1M tokens at the rate published on /pricing ... no multiplier", usage object has "input_tokens, output_tokens, cache_creation_input_tokens, cache_read_input_tokens" (no USD), balance at "GET /v1/dashboard/balance ... balance_usd"; https://oneprovider.dev/docs/api/models lists "input price, output price".

#### E6. Big reservations make the cap stop early, and the plan doesn't say what a mid-build stop does
- Severity: Medium
- Confidence: Likely
- What to change: Reserve with the real max_tokens of the step (not the model maximum), and when the next reservation doesn't fit: finish the current step, save it, pause the preview, mark the job "Paused: monthly cap reached" with "Raise cap and carry on" that resumes from the saved step. Say so in Part 4 C.
- Why: On a top model a full-size call reserves far more than it costs, so the build stops with several dollars of cap unused and the owner thinks the cap is broken. The plan only says "hard stop", not whether the job is kept, the preview is paused, or the build can carry on.
- Evidence: PLAN.md L753-754 "hard stop at 100% with a plain message and 'raise cap'"; Arithmetic (Fable 5.2, 120k prompt, max_tokens 32k): reserve 120k x $8/M = $0.96 + 32k x $40/M = $1.28 -> $2.24; typical cached cost 120k x $0.20/M = $0.024 + 2k x $40/M = $0.08 -> about $0.10, so about 22x over-reserved; with a $20 cap the last $2.24 (11%) can't be spent.

#### E7. Public previews with auto-wake can stay awake all month (forgotten previews)
- Severity: High
- Confidence: Likely (wake-on-request behaviour verified; the plan does not say whether previews get autoResume)
- What to change: Create previews WITHOUT autoResume. Only the build computer resumes a preview, through the E2B API, when the owner opens that project or a job needs it; "Open in Safari" first asks Rocket to wake it. Define "idle" (no file push, no job and app not in foreground for 10 minutes -> pause). Add a sweep after each job and at every app open: list running sandboxes (E2B GET /sandboxes) and pause any preview with no active job. When the cap hits 100%, pause every preview too.
- Why: Preview addresses are public. With autoResume, any request to the address (a Safari tab left open reconnecting live updates, a link preview, a bot) wakes the preview, and because URL traffic doesn't extend the timeout it pauses and wakes again in a loop. One forgotten preview can then burn most of a month.
- Evidence: PLAN.md L711 "allowPublicTraffic: true"; L724 "Paused when idle" (no definition); L698-699 "onTimeout 'pause' with autoResume ... (URL traffic does not extend the timeout)"; https://docs.e2b.dev/docs/sandbox/auto-resume "Paused sandboxes auto-resume on activity ... Opening a tunneled app URL or sending requests to a service running inside the sandbox", "restarts with a 5-minute minimum timeout".
  Arithmetic: preview awake all month = $0.1656/h x 24 h x 30 days = $119.23 per preview per month (vs $13.93 for the whole planned 2 h/day of building, E2).

#### E8. "It costs close to nothing to run" does not survive the numbers
- Severity: High
- Confidence: Likely (rates verified; usage volume is a modelled month)
- What to change: Replace L109 and L566-569 with: "AI is the main cost: roughly $100-$250 a month while you build actively (less on a mid model, more on a top one), plus about $15-$20 a month of E2B once the $100 free credit is used up (about 6 months). GitHub and Supabase stay free at your size." On first launch suggest a starting cap ($50) and default the builder role to a mid model (e.g. Sonnet 5.5), with the top model opt-in per job.
- Why: The owner sets his cap and expectations from these lines. "Close to nothing" invites an unlimited cap or a tiny one; either way the first busy week is a surprise.
- Evidence: PLAN.md L109 "It costs close to nothing to run"; L568 "What costs money: AI use ... and E2B time"; rates from https://platform.claude.com/docs/en/about-claude/pricing and https://oneprovider.dev/pricing (Opus 5.5 "$4.00 / $20.00", Sonnet 5.5 "$2.00 / $10.00", same as Anthropic list).
  Modelled month (2 h/day): 8 Build Alls + 100 small changes + 30 card pictures + E2B.
  Opus 5.5 cached: 8 x $19.04 = $152.32; 100 x $0.54 = $54.00; 30 x $0.041 = $1.23; E2B $17.41 -> $224.96.
  Sonnet 5.5 cached: 8 x $9.52 = $76.16; small change (30k x $2.50/M = $0.075 + 210k x $0.10/M = $0.021 + 21k x $2.50/M = $0.053 + 12k x $10/M = $0.12 = $0.27) x 100 = $27.00; pictures $1.23; E2B $17.41 -> $121.80.
  While the E2B credit lasts, subtract $17.41.

#### E9. One daily Supabase check-in may not keep rocket-apps awake, and waking it isn't specified
- Severity: Medium
- Confidence: Verified
- What to change: Run the check-in every 6 hours at an odd minute (cron "17 */6 * * *"), make several real database queries per run, and notify the owner if two runs in a row fail. Make "Wake rocket-apps" call the Supabase Management API POST /v1/projects/{ref}/restore (Supabase access token as an E2B Secret; api.supabase.com is already allowed out), and tell the owner a paused project can be restored for 1 year. Cost: 4 runs x 30 days x 1 min (rounded up) x $0.006 = $0.72/month of the $12 Actions credit.
- Why: Supabase says "a few user requests to the database each day" is typical and that real use can still be too little. GitHub may delay or drop scheduled runs at busy times. A paused rocket-apps takes every app with logins offline at once, and the plan's restore path only says "add a Wake action".
- Evidence: PLAN.md L1025-1026 "The daily check-in runs a real query (a tiny RPC granted to anon); add a 'Wake rocket-apps' action"; https://supabase.com/docs/guides/platform/free-project-pausing "Typically a few user requests to the database each day over the previous week is enough", "You can restore a paused project for up to 1 year after it was paused"; supabase/supabase platform.d.ts "/platform/projects/{ref}/restore ... Unpauses project"; https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows "some queued jobs may be dropped ... High load times include the start of every hour"; https://docs.github.com/en/billing/reference/actions-runner-pricing "rounds ... up to the nearest whole minute", Linux "$0.006".

#### E10. The shared free Supabase project can be restricted for the whole month, not just "full"
- Severity: Medium
- Confidence: Verified
- What to change: Put rocket-apps in its own Supabase organization (so the owner's other free project doesn't count against it). Add a rocket-apps meter on the Plan tab (database size via pg_database_size, file storage, egress), warn at 70% of 500 MB, and block new data-heavy features at 90%. Say in Part 5.6 what happens: requests start failing with 402 after a grace period, and only a paid plan ($25/month) lifts it at once.
- Why: The 500 MB quota is summed across the organization and judged on the average daily size over the billing period, so deleting data doesn't fix it until next cycle. Separately, the 2 GB free disk goes read-only at 95% and, if full, Postgres stays down until Pro. All apps with logins share this one project, so one heavy app breaks all of them.
- Evidence: PLAN.md L1030-1031 "The free plan's 500 MB, 1 GB of files and 5 GB of traffic are shared by all apps"; supabase docs database-size.mdx "requests return a 402 ... evaluated per organization ... based on the average daily database size over the billing period", "Free Plan projects have a fixed disk size of 2 GB ... at 95%, Supabase puts your database into read-only mode ... If the disk becomes full, Postgres shuts down. It stays down until you upgrade"; https://supabase.com/pricing "Pro ... from $25/month".

#### E11. "Every sandbox second" in the ledger, plus an append-only data repo, will bloat rocket-data
- Severity: Medium
- Confidence: Likely (GitHub limits verified; growth is computed from the plan's own design)
- What to change: Rule 7: write ONE ledger entry per sandbox wake period (sandbox id, size, start, end, cost), not per second; roll usage/YYYY-MM.jsonl at 512 KB like threads (usage/YYYY-MM/<seq>.jsonl). Rule 41/43: fresh build computers clone rocket-data with `git clone --filter=blob:none --depth=1` (fetch older thread files on demand). Add a yearly "archive" that moves closed months to a release asset.
- Why: Taken literally, the ledger becomes a 30+ MB file each month, above GitHub's 1 MB per-file recommendation, and every push stores a new copy of it. The repo only ever grows, and a fresh build computer clones it at least every 55 minutes during long builds, so handovers get slower month by month.
- Evidence: PLAN.md L748-749 "every AI call, image generation and sandbox second writes a usage ledger entry"; L972-973 "rocket-data is append-only ... usage/YYYY-MM.jsonl"; L949-950 "Handover at a step boundary before 55 minutes: create the new build computer"; https://docs.github.com/en/repositories/creating-and-managing-repositories/repository-limits "recommended maximum limit is 1MB. This is enforced at 100 MB", "On-disk size: 10 GB", "Large repositories can slow down fetch operations and increase clone times".
  Arithmetic: 60 h/month x 3,600 s = 216,000 entries x ~150 bytes = 32.4 MB per monthly file; pushed at most once every 60 s while busy -> up to 3,600 versions of that file per month before git's delta compression.

#### E12. No time or money budget for building Rocket itself
- Severity: Medium
- Confidence: Likely (subscription prices verified; effort is an estimate)
- What to change: Add to Part 8: "Expected effort: each build step is several long AI builder sessions plus cloud-Mac build loops; plan on weeks, not days, per step. Run the builder on a flat-price plan (Claude Max, $100/month) rather than pay-per-token API, or set a separate builder budget (for example $300 per build step) with a stop point after step 3 to check real costs." Also say what happens if a step fails 3 times (stop and report, don't keep spending).
- Why: The plan has 9 steps and zero estimates. Building it is likely to cost more than running it for a year. Every iOS check goes through a cloud Mac build (there's no Mac here), so each fix loop takes minutes, and a non-coder can't judge whether the builder is stuck or progressing.
- Evidence: PLAN.md L583 "in 9 build steps, each checked before the next"; L612-613 "Any AI builder that can work on GitHub can build it ... let it finish and check that step"; PLAN.md is 104,140 bytes (about 26k tokens, about 34k on Claude 4.7+ tokenizers) pasted as the brief each step; https://claude.com/pricing "Claude Max: $100 Per month", Pro "$20 if billed monthly", both include Claude Code.
  Estimate (pay-per-token, using E3's Build-All unit of 200 calls): 9 steps x 3-6 sessions = 27-54 sessions. Opus 5.5 cached: 27 x $19.04 = $514 to 54 x $19.04 = $1,028. Fable 5.2 cached: 27 x $36.04 = $973 to 54 x $36.04 = $1,946. Flat plan over 2-4 months: 2 x $100 = $200 to 4 x $100 = $400.

#### E13. Card pictures: "a few cents" holds only at medium quality on a cheap image model
- Severity: Low
- Confidence: Verified (Gemini prices official; gpt-image-2 per-image figures from a search summary of OpenAI's docs)
- What to change: Fix the image role's default to one model and quality (Gemini 3.1 Flash Image at 1K, or gpt-image-2 medium), draw at most one picture per screen milestone automatically, never redraw automatically when a picture goes stale (show "Redraw"), and show "about $0.40 for pictures" before a Roadmap is written. OneProvider prices image models per token, so reserve a fixed maximum per picture and settle from the usage object.
- Why: The owner can pick any image model. A top image model costs 3-4x the "few cents", and More Ideas plus redraws multiply the count without the owner tapping anything.
- Evidence: PLAN.md L227 "Each picture probably costs a few cents"; L225 "it makes pictures by itself"; https://aistudio.google.com/docs/pricing Gemini 3.1 Flash Image "$0.067 per 1K image", Gemini 3 Pro Image "$0.134 per 1K/2K image"; gpt-image-2 1024x1536 "Low $0.005, Medium $0.041, High $0.165" (search summary of developers.openai.com); https://oneprovider.dev/pricing "GPT Image 2: input $5.00 / MTok; output $10.00 / MTok".
  Arithmetic (10 pictures per Roadmap): 10 x $0.041 = $0.41; 10 x $0.067 = $0.67; 10 x $0.134 = $1.34; 10 x $0.165 = $1.65.

#### E14. Tell "key limit reached" apart from "balance empty", and pin the cap's time zone
- Severity: Low
- Confidence: Likely
- What to change: On a 429 insufficient_balance, call GET /v1/dashboard/balance: if balance_usd > 0, say "Your OneProvider key's own spend limit is reached: raise it in OneProvider's Keys page", otherwise "Your balance is empty: top up". Store the cap's time zone in settings.json at setup and change it only from Settings, so travelling doesn't move the month boundary or reset the cap twice.
- Why: The OneProvider error text reads "Insufficient balance on this API key" for both cases, so the owner may top up money he doesn't need. A phone-time-zone month can restart early or late when he travels; E2B and OneProvider don't follow it at all.
- Evidence: PLAN.md L1082 "The month uses the owner's local time zone"; L446 "When it's empty, Rocket says so in plain words"; https://oneprovider.dev/docs/first-key "Each key spends that balance within its own limit"; https://oneprovider.dev/docs/api/usage-billing "GET /v1/dashboard/balance returns balance_usd", "no monthly reset"; earlier-run lead (research-results.md L4328) "429; error.type is insufficient_balance ... 'Insufficient balance on this API key'".

#### E15. The fallback if the 1-hour workarounds fail is E2B Pro at $150 a month; say so up front
- Severity: Medium
- Confidence: Verified
- What to change: In Part 5.4 add: "If the 1-hour handover can't be made to work at build step 3, the fallback is the plain create-new-computer handover, not E2B Pro. Pro costs $150 a month plus usage ($1,800 a year) and is only worth it if you ever need 24-hour runs." Prefer plain pause+resume for previews (proven to reset the hour) and treat E2B fork as optional.
- Why: The plan rests two features on Hobby-plan tricks still "to prove". If the builder hits trouble, the easy fix it reaches for is the paid plan, which alone costs more than all other running costs combined.
- Evidence: PLAN.md L440 "1 hour of running before a computer must pause ... (both to be proven at build step 3)"; L1440 "E2B fork as the 1-hour handover ... (build step 3)"; https://e2b.dev/pricing "Pro: $150 monthly plan fee, plus usage", "Up to 24 hours per sandbox session"; https://docs.e2b.dev/docs/sandbox/persistence "After a sandbox is paused and resumed, the continuous runtime limit is reset", "Pausing: approximately 4 seconds per 1 GiB of RAM; Resuming: approximately 1 second".
  Arithmetic: preview pause 4 GiB x 4 s = about 16 s, resume about 1 s, once per ~50 min of checklist work.

**Economics claims confirmed correct:**
- E2B Hobby: "One-time $100 in usage credits" exists; no expiry stated (e2b.dev/pricing).
- E2B rates $0.000014/vCPU-s and $0.0000045/GiB-s: build computer 6.66 cents/h ("about 7"), preview 16.56 cents/h ("17") (e2b.dev/pricing).
- "$100 = roughly 400 hours" holds for build computer + one preview together: $100 / $0.2322 = 431 h.
- Hobby: 10 concurrently running sandboxes, 1 hour per session, 10 GiB disk included; disk not billed (e2b.dev/pricing, docs.e2b.dev/billing).
- Paused sandboxes: no compute charge, kept indefinitely, no auto-delete; no snapshot storage price is published (docs.e2b.dev/billing, /docs/sandbox/persistence).
- Pause/resume resets the continuous-runtime limit (docs.e2b.dev/docs/sandbox/persistence).
- E2B Console spending limit exists (Limits page; project is blocked when reached) (docs.e2b.dev/billing).
- A leaked running sandbox is bounded by the 1-hour Hobby limit: worst case one preview = $0.17 per leak (unless auto-wake, E7).
- OneProvider: prepaid, "balance does not expire", per-key spend limit, usage object with input/output/cache token counts; Opus 5.5 $4/$20, Sonnet 5.5 $2/$10, Haiku 5.5 $0.10/$0.50 match Anthropic list prices (oneprovider.dev/docs/api/usage-billing, /pricing, /docs/first-key).
- GitHub Actions: standard runners free in public repos; GitHub Free gives $12/month for private repos; macOS $0.062/min -> $12 / $0.062 = 193.5 min ("about 190 Mac minutes") (docs.github.com billing, runner pricing).
- Private rocket-data schedules (daily check-in + Intelligence) fit easily in the $12: 60 jobs/month x 1-2 min x $0.006 = $0.36-$0.72.
- Scheduled workflows are auto-disabled after 60 days without activity only in public repos (docs.github.com events-that-trigger-workflows).
- GitHub Pages: free only for public repos on GitHub Free; the plan publishes from the PUBLIC 2c2bhdhw9z-cell.github.io repo, so no paid plan needed; limits 1 GB site, 100 GB/month soft bandwidth, 10 builds/hour soft (docs.github.com Pages limits, plans).
- Release assets: up to 1,000 per release, under 2 GiB each, no total limit (docs.github.com about-releases, earlier-run lead).
- Supabase Free: 2 active projects, paused after 1 week of low activity, 500 MB DB, 1 GB files, 5 GB egress, no backups, 1-day logs (supabase.com/pricing).
- Long context: Claude 4.6+ (except Haiku 5.5) bill the full window at standard rates, so the 120k compaction point adds no surcharge (platform.claude.com pricing).

### Area: Apple and iOS workflows (subagent audit, verified against developer.apple.com, WWDC25, App Review Guidelines, runner-images and certdrop.app)

Note: A5 extends G6 and R12, A12 duplicates G14, and A11 is the iOS half of R2.

#### A1. Progress counts finished checklist items only, so a 20-minute AI turn looks stuck and gets ended
- Severity: High
- Confidence: Verified
- What to change: Rule 29: drive the BGContinuedProcessingTask Progress from fine-grained events the build computer already streams (each tool call, file written, test run, streamed-token heartbeat), e.g. totalUnitCount = items x 100 with per-item sub-units, and never let more than ~20-30 s pass without a progress tick. Change "Still to prove" (L1440) to measure how long the banner survives a real 20-minute turn with and without sub-step progress.
- Why: Apple ends tasks that show little or no progress first, and shows the user a "this seems stuck, stop it?" prompt. With "tasks done / total" the bar sits still for the whole of a long AI turn, so iOS treats it as stuck and the banner disappears early.
- Evidence: PLAN.md L849-851 "determinate progress from tasks done / total"; L1440 "the continued-task banner lasting through a 20-minute AI turn"; https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtask "The system prioritizes the termination of tasks that reflect minimal or no progress"; WWDC25-227 https://developer.apple.com/videos/play/wwdc2025/227/ "tasks that do not report any progress will be expired". No maximum run time is documented anywhere: "no guaranteed duration". Apple DTS (Kevin Elliott), https://developer.apple.com/forums/thread/805554: log "Task has not reported progress within expected cadence, marking stalled"; "We haven't published an actual number, but I believe it's ~30s".

#### A2. The banner can only start from a tap in the open app; queued, Build All, retry and Lock Screen "Approve" jobs get none
- Severity: High
- Confidence: Verified
- What to change: Rule 29: say the continued task is submitted only from a user tap while Rocket is open (Play / Run Next Step / Build All button) and registered at launch. Build All covers the whole run with one task, not one per item. Jobs that start or resume without a tap (the queue in rule 24, the automatic retry, More Ideas chains, or an Approve tapped on the Lock Screen while Rocket is in the background) cannot get a new banner, so they fall back to notifications and polling. Use strategy .fail and show "Running on your build computer (no live banner)" when it is refused.
- Why: Apple requires the request to be submitted from the foreground as the direct result of a person's action. Submitting from the background or automatically fails, so the "live progress" promise (L410-411) quietly fails for the most common long run, Build All after an approval.
- Evidence: PLAN.md L410-411 "Live progress while it builds"; L823 "further plays queue"; L239 "Build All does them all"; https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtaskrequest "The app submits this request from the foreground. Submission needs to occur as a result of a person's action, such as tapping a button."; WWDC25-227 "Avoid automatic workloads".

#### A3. Closing Rocket from the app switcher kills the banner with no warning, and ended tasks never come back
- Severity: Medium
- Confidence: Verified
- What to change: Part 4 "Honest limits" and Settings text: add "Don't swipe Rocket away while it builds: that stops the live banner and the background check-ins until you open it again." In code: when the expiration handler runs, save the job id and post a local notification "Live progress stopped; the build is still running"; on the next launch, re-attach to the job (a new banner needs a new tap).
- Why: The owner, like most iPhone users, may swipe apps away by habit. iOS then cancels the task without telling the app, and a force-quit app also gets no background refresh (A5), so "done" or "needs you" may never arrive until he opens Rocket.
- Evidence: PLAN.md L416 "If iOS stops the banner early, the build carries on"; https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados "The system cancels any running tasks if a person closes the app in the app switcher, but the app doesn't receive an indication of cancellation in that case."

#### A4. Re-signing with a different team can't update Rocket in place; the phone wipes local data too, and the "re-signed" check can't work
- Severity: High
- Confidence: Verified
- What to change: Rules 60 and Part 4 B: say exactly what happens. Same team (the same CertDrop certificate, or a renewed one from the same team): Rocket updates in place and keeps its keys and local cache. Different team (most new CertDrop orders): iOS refuses the update, the owner must delete Rocket first, and that deletes the SwiftData cache and Documents too. The Keychain entries stay behind but Rocket can no longer read them. Replace "keys missing but rocket-data present" with a first-launch flow: sign in to GitHub, and if rocket-data already exists, show "Welcome back: enter your OneProvider and E2B keys again". Never re-create rocket-data or reset the spending cap, and pull everything else from rocket-data. Add a test: install build N with team A, then build N+1 with team B, and check the restore flow. Fix L1438 to test both cases.
- Why: The plan assumes the local data survives and only the keys vanish. In reality the GitHub sign-in is also in the Keychain, so Rocket can't see rocket-data until the owner signs in again, and the cache is gone. A naive first-launch flow could overwrite his settings or Roadmaps.
- Evidence: PLAN.md L1108-1109 "keys missing but rocket-data present means the app was re-signed"; L429 "rocket-data (private, new): your settings..."; L1438 "Saved keys survive re-signing with CertDrop"; https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps "Xcode automatically prefixes the bundle ID with your team ID ... stores the combined string as the app ID ... Any keychain items stored with this access group are private to App One"; installer error documented in Apple's TN2319 and https://developer.apple.com/forums/thread/126589 "Upgrade's application-identifier entitlement string ... does not match installed application's ... rejecting upgrade" (fix: "Delete the app"). Keychain items outliving an app deletion is undocumented and "not part of the API contract" (Apple DTS, https://developer.apple.com/forums/thread/36442), so even "same team, reinstall" must not count on keys surviving.

#### A5. Background check-ins can't be relied on for GitHub token renewal or "done"/"needs you"
- Severity: High
- Confidence: Verified
- What to change: Rule 42: don't make an 8-hour token depend on iPhone background refresh. Options, in order: (a) in the private Rocket GitHub App settings, opt out of "User-to-server token expiration" (Optional features), so the token doesn't expire every 8 hours. Revoking it stays possible (lost-phone steps). (b) If expiring tokens are kept, have the job stop cleanly before the token's expires_at, and notify "Open Rocket to keep building". Rule 29 and Part 4: change "from minutes to hours" to "maybe hours, maybe not until you open Rocket (never if you swiped it away, turned off Background App Refresh, or are in Low Power Mode)". Each refresh gets at most 30 seconds, so do one E2B status call plus, if needed, one small screenshot download.
- Why: Without that change, an overnight Build All stops when the token expires and the owner finds nothing done in the morning. The timing promise in Settings is also too optimistic.
- Evidence: PLAN.md L962-966 "Only the iPhone stores and uses the refresh token ... (works from the background)"; L862-863 "a BGAppRefreshTask polls job state"; L416 "from minutes to hours"; https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app "The system decides the best time to launch your background task, and provides your app up to 30 seconds of background runtime"; https://developer.apple.com/documentation/backgroundtasks/bgapprefreshtask "requires setting the fetch UIBackgroundModes capability"; https://docs.github.com/apps/creating-github-apps/authenticating-with-a-github-app/refreshing-user-access-tokens (opt-out of user token expiration in Optional features). Force-quit apps getting no refresh is long-standing iOS behavior (Likely, not stated on these pages).

#### A6. No push key, so "done" and "needs you" arrive late; a free push app on the phone fixes timeliness today
- Severity: Medium
- Confidence: Likely
- What to change: Part 4.1 / rule 29: add a free "instant alerts" option that needs no Apple key. The build computer posts the same done / failed / needs-you messages to a private ntfy topic (the free ntfy App Store app delivers through its own push key). The notification tap opens a rocket:// link (add CFBundleURLTypes). Approve/Not now stay in Rocket. Keep BGAppRefreshTask as the fallback. The topic name is a secret: store it in the Keychain and in E2B Secrets.
- Why: A sideloaded app with no APNs key can't get server push at all, so the most important alerts ("needs you") can wait hours and the AI sits idle burning nothing but time. ntfy (or Pushover/Telegram) gives instant alerts without the owner touching Apple's developer site.
- Evidence: PLAN.md L418 "CertDrop probably doesn't give you one"; L864-869; https://ntfy.sh/docs/known-issues/ and https://github.com/binwiederhier/ntfy-ios (iOS app gets instant delivery via the ntfy.sh upstream that has APNs; without it, delays of 20-30 min or hours).

#### A7. The optional "real push" path needs two app extensions, which rule 45 says the profile may not sign
- Severity: Medium
- Confidence: Verified
- What to change: Rule 29 "Optional real push": state that a custom Live Activity needs a Widget Extension (ActivityKit UI lives only there, plus NSSupportsLiveActivities), and a picture in a pushed "done" alert needs a Notification Service Extension. Both have the same signing risk as the Share Extension. Put them only in the separate test .ipa (as rule 45 does), and gate them on the same step-1 profile check. Note that today's banner is the system UI of BGContinuedProcessingTask and needs no extension; keep it that way in the default build.
- Why: Otherwise, if the owner ever pastes a push key, the build either fails to install (a bad extension can break the whole install, per rule 45) or the Live Activity and picture silently don't appear.
- Evidence: PLAN.md L866-868 "sends APNs alerts and ActivityKit Live Activity updates (push tokens, push-to-start)"; L991-993 "no Share Extension ... may not sign an extension"; https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities "The code that describes the user interface of your Live Activity is part of your app's widget extension"; https://developer.apple.com/documentation/usernotifications/unnotificationattachment "For remote notifications, use a notification service app extension to download the attached files".

#### A8. Lock Screen Approve works, but the plan has no failure path when the background send fails
- Severity: Medium
- Confidence: Verified
- What to change: Rule 29/54: the Approve / Not now handler runs in a short background launch. Wrap the request in beginBackgroundTask, retry once, and always post a follow-up local notification: "Approved, building again" or "Couldn't reach your build computer: open Rocket to approve". Keep the request pending on the build computer until expires_at. For the "done" picture: download it to a local file first (JPEG/PNG, small), attach with UNNotificationAttachment, and post the alert without the picture if the download fails.
- Why: Lock Screen actions launch the app only briefly in the background. A slow network or a paused build computer means the tap is lost, and the owner believes he approved while the AI waits.
- Evidence: PLAN.md L854-858 "the response is sent to the build computer without opening the app"; https://developer.apple.com/documentation/usernotifications/declaring-your-actionable-notification-types "When the user selects an action, the system launches your app in the background ... Always call the completion handler after you finish"; https://developer.apple.com/documentation/usernotifications/unnotificationattachment "the file you specify must be on disk ... If you attach a file ... that's corrupted, invalid, or of an unsupported file type, the system doesn't schedule your request".

#### A9. The plan never says when the owner must re-sign, or what happens when Apple revokes the CertDrop certificate
- Severity: Medium
- Confidence: Verified
- What to change: Add an "Installing and re-signing" box to Part 4.1 in plain words. (1) Every new Rocket build from CI must be signed again in the signing app and installed over the old one: same certificate = keys and data kept. (2) The CertDrop certificate lasts 360 days. Rocket reads ExpirationDate from its embedded profile and warns 30, 7 and 1 day(s) ahead ("Get a new certificate, then do the Welcome back steps"). (3) If Apple revokes the certificate, every app signed with it stops opening ("can't verify"), possibly overnight. Since everything important is in rocket-data and GitHub, the recovery is: new certificate, delete Rocket, install, sign in, re-enter keys (A4). CertDrop replaces a revoked certificate free only within 30 days of purchase, once. (4) Never use a free Apple ID for Rocket: those profiles expire every 7 days and allow 3 apps.
- Why: Without this, the first revocation or expiry looks to a non-coder like "Rocket is broken and my keys are gone". The plan gives him no warning and no recovery steps.
- Evidence: PLAN.md L407 "You sign it with your CertDrop certificate in your signing app, like your other apps"; L467 "If Rocket is ever re-signed with a different certificate"; https://certdrop.app/about/ "360 days from certificate issue, subject to Apple certificate behavior" and "one free replacement per new order if revoked by Apple within 30 days"; https://certdrop.app/terms/ "30-day, one-time replacement warranty against certificate revocation by Apple"; https://certdrop.app/guides/ios-sideloading-signing-errors "iOS cannot verify the developer profile ... or the certificate was revoked or expired"; https://developer.apple.com/support/certificates/ (revoked in-house certificate: "Users will no longer be able to run apps that have been signed with this certificate"); free-provisioning 7-day / 3-app limits: https://developer.apple.com/forums/thread/81900 (Likely).

#### A10. "Explicit-App-ID profile" is unproven, and either answer changes the build
- Severity: High
- Confidence: Likely
- What to change: Step 1, before any code: the owner shares the CertDrop .mobileprovision (or any app he already signed with it) into the repo through the GitHub web upload. The builder decodes it (`security cms -D` on the Mac runner, or openssl smime on Linux) and writes down: TeamIdentifier, application-identifier (TEAM.com.x.y or TEAM.*), keychain-access-groups, aps-environment, get-task-allow, ProvisionedDevices, ExpirationDate. Then: if the App ID is explicit, set Rocket's PRODUCT_BUNDLE_IDENTIFIER to exactly that value in project.yml, so the signing app never has to rename it. If wildcard, pick com.<owner>.rocket and tell the owner to leave the signing app's "Bundle ID" field empty. In both cases, derive BGTaskSchedulerPermittedIdentifiers from the final bundle ID and check at launch that Bundle.main.bundleIdentifier equals the built one (otherwise Settings shows "the signing app changed Rocket's app ID: background progress won't work").
- Why: An explicit App ID fits one bundle ID only. The owner says he signs "other apps" with it, which suggests a wildcard (team.*). That would make push, App Groups and similar capabilities impossible regardless of the push key. If the signing app renames the bundle ID, the continued-task and refresh identifiers (which must start with the bundle ID) stop matching, and the live banner and background check-ins silently fail.
- Evidence: PLAN.md L992 "the owner's explicit-App-ID signing profile"; L869-870 "Check the owner's provisioning profile for aps-environment at build step 1" (no way to get the profile is given); https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles "A profile might refer to a wildcard App ID" and "The entitlements in the profile act as an allowlist"; https://developer.apple.com/help/account/identifiers/register-an-app-id/ "A checkbox is disabled if the technology requires an explicit App ID and you're creating a wildcard App ID"; https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados identifier: "prefix it with your app's bundle ID"; CertDrop guide (search summary of https://certdrop.app/guides/): leave the Bundle ID field empty to keep the IPA's identifier.

#### A11. "Photograph every main screen" has no UI test target, no demo data and no way to switch Light/Dark
- Severity: High
- Confidence: Verified
- What to change: Step 1 and rule 49: add to project.yml a UI test target (rocketUITests, XCUITest) and a launch argument `-screenshotMode` that loads built-in demo data: a fake signed-in GitHub user, fake projects, a fake chat, a Roadmap and a Canvas, with no network and no Keychain. The UI test visits each main screen, takes an XCUIScreenshot and saves it as an XCTAttachment with lifetime .keepAlways. Run it twice, with the appearance forced in the app (`-AppleInterfaceStyle Dark` or `.preferredColorScheme` from the launch argument), or with `xcrun simctl ui <udid> appearance dark`. Extract the images from the .xcresult with `xcrun xcresulttool export attachments` and upload them as a workflow artifact. Also cover the largest Dynamic Type size, since rule 49 promises @ScaledMetric fits.
- Why: CI has no GitHub sign-in, keys or E2B. Without a demo mode every "screenshot" is the sign-in screen, so the builder's visual check (L408) passes on nothing and the owner gets an app nobody has looked at.
- Evidence: PLAN.md L1278-1280 "a job that launches the simulator and saves screenshots of every main screen in Light and Dark"; L1043-1044; grep shows no UI test, fixture or mock target anywhere in PLAN.md; https://developer.apple.com/documentation/xcuiautomation/xcuiscreenshot "attach a screenshot of your app's UI to a test or activity ... XCTAttachment init(screenshot:)".

#### A12. Runner facts: Xcode 27 runs on macOS 27 with only iOS 27 simulators, and old patch versions get removed
- Severity: Low
- Confidence: Verified
- What to change: Rule 49: pick one, and write it down. (a) `runs-on: macos-26` + `sudo xcode-select -s /Applications/Xcode_26.6.app` (or select the newest 26.x at run time, not a hard-coded patch), simulator "iPhone 17" on iOS 26.x; or (b) `runs-on: xcode-27` (that image is macOS 27, Xcode 27.0-27.2, iOS 27 simulators only). Prefer (a) while the owner's iPhone runs iOS 26, so screenshots match his phone, and pin the simulator OS version explicitly. Drop the "macos-26 ... (or the xcode-27 label)" mix, which gives two different SDKs and simulator OSes.
- Why: Hard-coding e.g. Xcode_26.5.app breaks the build the week GitHub swaps in a newer patch. Screenshots from an iOS 27 simulator may not look like the owner's iOS 26 phone (Liquid Glass changes).
- Evidence: PLAN.md L1041-1042 "runs-on: macos-26 with Xcode 26.x selected explicitly (or the xcode-27 label)"; https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md "26.6 (default)" ... 26.0.1-26.5, iOS simulators 26.2/26.4/26.5; https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md "OS Version: macOS 27.0.1", "27.1 (default)", "Simulator - iOS 27.0/27.1/27.2"; https://github.com/actions/runner-images "when a new patch version is released, the previous patch version will be replaced".

#### A13. The unsigned build carries no entitlements; whatever the signing profile has is what Rocket gets
- Severity: Medium
- Confidence: Likely
- What to change: Rule 49/step 1: build with `CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""`, archive, then zip `Payload/rocket.app` (with `ditto -c -k --keepParent` or `zip -qry`, keeping symlinks). Do not ship an extension or an App Group in the default build. At launch, Rocket checks what it actually got (it can read its own embedded.mobileprovision: TeamIdentifier, application-identifier, aps-environment, ExpirationDate) and shows them in Settings > About, with "certificate expires on ...". Use only features that need no entitlement: background modes and BG task identifiers are Info.plist keys and survive.
- Why: An unsigned build never embeds an entitlements file. The signing app (Feather/ESign) applies the profile's entitlements. Any plan feature that silently assumes Xcode-set entitlements (push, keychain groups, background GPU) may just not exist after signing, and nobody would know why.
- Evidence: PLAN.md L1278 "unsigned Release .ipa"; https://stackoverflow.com/questions/65687353 (unsigned ipa missing push entitlement until the profile's entitlements are used at signing); https://developer.apple.com/documentation/bundleresources/entitlements/aps-environment "Xcode sets the value of the entitlement based on your app's current provisioning profile"; https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados (background GPU needs the com.apple.developer.background-tasks.continued-processing.gpu entitlement, so don't request .gpu).

#### A14. Part 9 cites only 2.5.2; the rule that actually decides an AI app-builder with web previews is 4.7
- Severity: Medium
- Confidence: Verified
- What to change: Part 9: add "Rule 4.7 allows HTML5/JavaScript mini apps inside an app, but only if: they follow privacy rules; there is a way to filter and report bad content (4.7.1); the mini app can't reach native features without Apple's permission (4.7.2, which covers the Point & Change script bridge); data is shared only with consent each time (4.7.3); there is an index of the mini apps with universal links (4.7.4); and there is an age check for content above the app's rating (4.7.5)." Keep the 2.5.2 note, but say that Apple's March 2026 objection was to in-app previews of generated code, and that Replit got back by changing how previews work. Expect weeks of review back-and-forth.
- Why: A public Rocket would be judged on its in-app WKWebView previews. Planning only around 2.5.2 misses the concrete obligations of 4.7 (index, reporting, age check) that make approval possible.
- Evidence: PLAN.md L629 "Rule 2.5.2: apps may not download and run code that changes what they do"; https://developer.apple.com/app-store/review/guidelines/ 4.7 "Apps may offer certain software that is not embedded in the binary, specifically HTML5 and JavaScript mini apps" and 4.7.1-4.7.5 as quoted; https://www.macrumors.com/2026/03/18/apple-blocks-updates-for-vibe-coding-apps/ (in-app web-view previews were the issue); https://9to5mac.com/2026/05/15/iphone-vibe-coding-app-ships-first-update-in-four-months-after-app-store-review-issue/.

#### A15. Part 9: GitHub-only sign-in is probably exempt from 4.8, and the "18+" promise needs an age rating plan
- Severity: Low
- Confidence: Verified
- What to change: Part 9 rule 4.8: say "Sign in with Apple (or an equivalent private login) is needed only if Google/GitHub sign-in creates the person's main Rocket account. If GitHub sign-in is just how Rocket reaches the person's own GitHub repositories, 4.8's exemption for a client of a specific third-party service applies." Add an age line: set the App Store age rating to 18+ to match the "adults only" rule. Answer the new age-rating questions (descriptors added Nov 2026, due 12 Jan 2027). Under 4.7.5, age-limit any generated mini apps.
- Why: The plan may add Sign in with Apple work that isn't required. It also says "adults only" but has nothing that makes the App Store listing say so, which matters to parental controls and to reviewers.
- Evidence: PLAN.md L630 "Rule 4.8: Google or GitHub sign-in also needs a private option"; L120 "for adults (18 and over)"; https://developer.apple.com/app-store/review/guidelines/ 4.8 "Another login service is not required if: ... Your app is a client for a specific third-party service and users are required to sign in to their ... third-party account directly to access their content" and 2.3.6 "Answer the age rating questions in App Store Connect honestly"; https://developer.apple.com/news/?id=yxkh08us (new descriptors, deadline January 12, 2027).

#### A16. Part 9 misses the cheap middle path: $99 + TestFlight for the owner alone fixes most sideload limits
- Severity: Medium
- Confidence: Verified
- What to change: Add a short "Option: your own Apple developer account (not public)" box to Part 4.1/Part 9. For $99/yr the owner gets his own team, and the CI uploads builds to TestFlight with an App Store Connect API key. He is the only internal tester, so internal builds need no Beta App Review, and updates install from the TestFlight app with no CertDrop re-signing. It also unlocks his own APNs key (instant push, a Live Activity that updates while Rocket is closed), extensions (Share, Widget, Notification Service) and App Groups. The Keychain stays stable (team never changes), and Apple won't revoke his own certificate. Costs: each build expires after 90 days, and enrolling needs an Apple ID with two-factor authentication. That step is browser-only, which is phone-friendly.
- Why: Many of this plan's workarounds (polling, no Share Extension, keys lost on re-sign, revocation risk) exist only because of CertDrop. The owner should see that a $99 switch removes them, without going public.
- Evidence: PLAN.md L628 "Apple App Store ($99 a year)"; L418 "need a push key from the Apple developer team that owns the signing certificate"; https://developer.apple.com/programs/enroll/ "99 USD per membership year"; https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/ internal testers "up to 100", "You can test a build for up to 90 days" (internal testing has no Beta App Review requirement; the first-build review applies to external groups).

#### A17. The banner's stop button and an iOS shutdown look the same to the app, so opening the Camera could cancel a build
- Severity: High
- Confidence: Verified
- What to change: Rule 29: in the expiration handler, never stop the job on the build computer. Mark the banner gone and post a local notification: "Live progress stopped. Your build is still running." with actions Stop build / Keep going. Stopping still needs a deliberate tap (or the in-app Stop). Add a test at build step 3: start a job, open the Camera, and check that the build keeps running.
- Why: As written ("cancel stops the job on the build computer"), anything that makes iOS end the task kills real work and money already spent: opening the Camera, low memory, a progress stall (A1). Apple says it currently can't reliably tell the app whether the person or the system ended it.
- Evidence: PLAN.md L851 "cancel stops the job on the build computer"; https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados "A task can fail if your code encounters an error or the system expires your task, as occurs when a person cancels the task in the system UI" (same handler for both); Apple DTS https://developer.apple.com/forums/thread/806668 on Camera: "this is expected behavior ... Duet shuts down other activity (including the continued processing task)"; and "it wouldn't really make sense to 'resume' it later"; https://developer.apple.com/forums/thread/805554 (DTS: team aware of issues distinguishing user vs. system cancellation).

**Apple claims confirmed correct:**
- BGContinuedProcessingTask is iOS 26+, needs only an Info.plist identifier (no entitlement unless background GPU), so it suits a sideloaded app; it shows a system Live Activity with title, subtitle, progress and cancel, and needs no widget extension (developer.apple.com/documentation/backgroundtasks).
- Live Activity updates without push are possible from the app (also in the background), but starting one needs the foreground; push updates and push-to-start need the Push Notifications capability (aps-environment) and an APNs key from the team that owns the certificate. The plan's L418/L1421 statement is right.
- Notification actions without .foreground run in a background launch with no app opening; .authenticationRequired asks for unlock first (plan rule 54 is right); threadIdentifier grouping is right.
- Local notification pictures must be a local file (JPEG/PNG/GIF) attached when the notification is created; that works for "done" if the image is downloaded first.
- Keychain items are tied to TeamID + bundle ID (app ID), so a new team means unreadable keys; the plan's L467 warning is directionally right (see A4 for the data-wipe part).
- Share Extension dropped for the default build: sensible for a third-party profile; CFBundleDocumentTypes with public.item gives "Copy to Rocket" without an extension. Set LSSupportsOpeningDocumentsInPlace = NO and LSHandlerRank Alternate, and handle the file in .onOpenURL; Documents/Inbox clean-up is then correct (Likely; proof at step 7 stays).
- WKUserContentController add(_:contentWorld:name:) and WKWebsiteDataStore.nonPersistent() exist and do what rule 54 says; hash routing works in WKWebView; PhotosPicker and @ScaledMetric are standard SwiftUI.
- Encrypted App Store .ipa: Info.plist readable, the binary is FairPlay-encrypted (L1104) is right.
- Runner labels: macos-26 (arm64, = macos-latest) and xcode-27 both exist today; avoiding macos-latest is right.
- App Review wording for 2.5.2, 5.1.1(v) account deletion and 5.1.2(i) "including with third-party AI, and obtain explicit permission" matches; Developer Program is 99 USD/year.
- News claims: Apple blocked Replit and Vibecode updates under 2.5.2 (18 Mar 2026), removed Anything (26 Mar 2026), Replit shipped an approved update ~15 May 2026: all match.

