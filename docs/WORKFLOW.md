# How AI was used

Working log, filled in as we go. Times are UTC.

## Phase 1: plan

| Time | Step | Who / model | Result |
|---|---|---|---|
| 17:46 | Brief from Alireza, phases and checkpoints | Alireza | |
| 17:47 | Fork, clone, read spec and data | Lead (Opus) | 200 vehicles; 60 have no reserve, 161 no buy now, 112 no bids yet |
| 17:47 | Competitor research (OPENLANE, ACV, Copart, Manheim, eBay) | Research agent (Sonnet) | docs/RESEARCH.md. Could not open native apps, UI claims marked inferred |
| 17:48 | Mockups in a Claude design canvas | Lead (Opus) | First 8 artboards, light and dark |
| 17:51 | Alireza adds: balance older traditional dealers and young tech-forward ones | Alireza | Persona note on the canvas and in PLAN.md |
| 17:53 | UI/UX and accessibility review, cold | Reviewer (Fable) | Failed 6 must-fix items, see PLAN.md Mockups section |
| 17:58 | Fix pass on the mockups | Lead (Opus) | Most must-fix items fixed, 11 artboards. Open items listed in PLAN.md |
| 18:00 | Advisor check of the lead's work | Advisor | Caught: competitor UI never actually looked at, iPad/Mac board missed the fixes, docs overclaimed, layout overflow |
| 18:00 | Gap check of the brief against the spec, asked for by Alireza | Coordinator's advisor | SVG image risk (confirmed with curl), nullables, submission details. Added to PLAN.md |
| 18:01 | Looked at real OPENLANE Canada and Copart App Store screenshots | Lead (Opus), in-app browser | Added status segmented control and watch heart |
| 18:10 | Alireza: use Liquid Glass; asked what else was missed; iOS 18 minimum with newer features gated; wants SF Symbols animations | Alireza | Mockups moved to Liquid Glass, design checklist written, decision 12 |
| 18:12 | Second cold review of mockups, plan and checklist | Reviewer (Fable) | Failed again: stale demo after a day, missing ended outcomes, watch heart with no list, three status models, two search models, glass holding text, three taps to bid, rival on timers, scope 8+ hours vs 3 to 4 |
| 18:15 | Fix pass | Lead (Opus) | Decisions 5, 6, 10, 13 to 16. One scripted edit deleted most of the iPad/Mac board by mistake; restored from the canvas history |
| 18:19 | Alireza approves the mockups and accepts going past 3 to 4 hours for quality | Alireza | |
| 18:20 | Architecture and first task list (9 tasks) | Lead (Opus) | |
| 18:21 | Cold plan review, a different model from the planner | Reviewer (Fable) | 8 must-fix items: auction length vs re-anchor, rival with no ceiling on 45 lots, unstable hash, JSON location vs package tests, project file conflicts, Xcode 26 claim unverified, task 2 and 3 overlap, shell too late. Measured the data and the toolchain |
| 18:25 | Fix pass, 11 tasks | Lead (Opus) | Decisions 17 to 19 |
| 18:36 | Alireza asks for onboarding plus a Settings toggle to balance older and younger dealers. New board 5 on the canvas, plan and tasks 7 and 10 updated | Alireza, Lead (Opus) | Lead first argued for no mode switch; Alireza chose onboarding + toggle |
| 18:44 | Alireza approves the plan and asks for a realistic simulated network (variable delays, failures, loading and error states). Folded into tasks 5, 7, 9 and 10. Phase 2 starts | Alireza, Lead (Opus) | |
| 18:47 | Plan merged to main. Task 1 (scaffold and CI) started in its own worktree | Builder (Sonnet) | |

## Models and effort per job

Effort was left at each model's default until 18:57, when Alireza asked about it. From task 2 on it's set per job.

| Job | Model | Effort |
|---|---|---|
| Lead (plan, delegate, review, merge) | Opus | default |
| Research, competitor screenshots | Sonnet | default |
| UI/UX reviews, cold plan review, final code review | Fable | default (high for the final review) |
| Task 1 scaffold and CI | Sonnet | default |
| Tasks 2, 3, 4 (time, bid rules, rival) and task 5's network rules | Opus | high |
| Feature tasks 5 to 10 | Sonnet | medium |
| PR reviewers | Sonnet, Opus for tasks 3, 4, 5, 9 | high |
| Screenshot sorting, mechanical docs | Haiku | low |
| QA and the first-time dealer usability pass | Sonnet | medium |

Rule from the brief: if a cheap model fails review twice, move up one model and log it here.
| 19:10 | PR 1 (scaffold and CI) built by Sonnet in about 24 min: CI green on macos-26 with Xcode 26.6, 8 package tests, iOS 18.6 and Mac builds. Reviewer (Sonnet, high) approved, with 2 small hardening items (silent image URL drop, URL rewrite edge cases) handed to task 6. Lead merged | Builder (Sonnet), Reviewer (Sonnet), Lead | |
| 19:08 | Tasks 2 and 3 (Opus, high) and task 6 (Sonnet, medium) started in parallel on top of task 1's branch, to keep pace | Lead | Alireza asked for more parallel work |
| 19:40 | PR 2 (time normalization, Opus high, about 5 min) approved by reviewer (Opus high) with 6 nits, 4 fixed by the builder, merged. Phase mix confirmed: 65 ended, 30 live, 105 upcoming | Builder, Reviewer (Opus), Lead | |
| 19:35 | PR 3 (bid rules, Opus high) failed review (Opus high): a bid placed at the exact instant of a rival reply vanished on replay after relaunch. Builder fixed it (`<` to `<=`) with a regression test, pinned the ledger JSON format, added `buyerInvolved`. Lead re-ran 68 tests | Builder, Reviewer (Opus), Lead | Failed review, fixed |
| 19:45 | PR 4 (rival, Opus high) approved, but the reviewer's UX finding taken: on buy now lots the rival fought up to buy now minus $100 (one lot needed 174 replies), so the ceiling now also respects the reserve | Builder, Reviewer (Opus), Lead | Lead product call |
| 19:42 | Task 5 (store, network, offline) started on Sonnet at high effort, not medium: it holds the network rules | Lead | Effort raised |
| 20:05 | PR 4 (rival) merged after the ceiling change; I resolved a docs conflict in DECISIONS.md myself. PR 5 (task 6, Sonnet medium, about 15 min) approved by reviewer (Sonnet high) with 6 small fixes (a diacritic test that proved nothing, photo upscaling in fill mode, grade rounding showing 4.0 for an Average car, glass holding text), fixed and merged. Main now has 146 package tests | Builders, Reviewers, Lead | |
| 20:05 | CI is the slowest step: each macOS app job takes about 9 minutes and runs queue | Lead | Noted for WORKFLOW honesty |
| 21:05 | PR 6 (task 5 store, Sonnet high, about 35 min) failed review (Opus high): a flaky test (failed 3 of 20 runs), a bid in flight could survive Reset demo, a damaged ledger could be overwritten, a failed save reported success, arrival time vs the clock tick, and one global redraw counter (every row redrew on any change). Builder fixed all 11 items, reviewer re-checked and approved, CI green, merged | Builder (Sonnet), Reviewer (Opus), Lead | Failed review, fixed |
| 21:05 | PR 7 (task 8 detail, Sonnet medium) failed review (Sonnet high): ended reserve wording contradicted the result, grade circle clipped at large text, Dynamic Type cap too wide, test gaps. Lead product call: reserve not met means "Not sold unless the seller accepts". Fix in progress | Builder, Reviewer, Lead | Failed review |
| 21:40 | PR 7 (task 8 detail) fixes re-checked by the lead (wording, 177 package tests), CI green, merged | Builder (Sonnet), Lead | Merged |
| 21:40 | PR 8 (task 7 inventory, Sonnet medium, about 26 min) failed review (Sonnet high): every row's VoiceOver label read the per-second clock, silent pull-to-refresh failures, label order, iPad/Mac selection highlight hidden, buy now filter used the static price. Fix in progress. Task 9 (bid flow) started in parallel from task 8's branch | Builder, Reviewer, Lead | Failed review |
| 22:05 | PR 8 (task 7 inventory) fixes checked by the lead (no row reads the per-second clock except the countdown badge), merged with task 8's detail (shared countdown formatter and offline banner, UI test now opens a lot), CI green, merged | Builder (Sonnet), Lead | Merged |
| 23:05 | PR 9 (task 10 welcome, Settings, My bids, outbid banner; Sonnet medium, about 26 min) failed review (Sonnet high): stale outbid banner after Reset demo, banner covered the nav bar, Mac Reset menu with no window, several Mac windows draining events. Fixed; lead caught on the retaken screenshot that the banner still replaced the nav bar, sent back once more, then CI green, merged | Builder (Sonnet), Reviewer (Sonnet), Lead | Failed review twice, fixed |
| 23:05 | Mac lost its internet connection for about 45 minutes; the task 9 builder stopped mid-work with uncommitted changes and was resumed | Lead | Interruption |
| 23:55 | PR 10 (task 9 bid and buy now, Sonnet high, interrupted once by the connection drop) failed review (Opus high): VoiceOver announced "You're winning" twice, the salvage warning sat below the fold in the Buy now sheet, accessibility audit exclusions were too broad, a stale winning banner if the lot ended during the send. All fixed, re-review approved, CI green, merged. Phase 2 (build) done: the minimum bar is met | Builder (Sonnet), Reviewer (Opus), Lead | Failed review, fixed |
| 01:10 | Final code review (Fable, high): would advance; one real bug (turning other bidders off rewrote past results), test hooks live in Release, dead code and copy drift. Notes kept outside the repo | Reviewer (Fable) | Review |
| 01:10 | PR 11 (fix: other bidders toggle restarts the demo, an actor owns the ledger and persistence, list no longer re-sorts on every lot change; Opus high) failed review once (Opus high): a tick could end a lot without a last-second bid, events could fire at a reset, the UI test couldn't fail, the rival setting lived apart from the bids. Fixed, the builder proved the two race tests fail without the fix, re-review approved, CI green, merged | Builder (Opus), Reviewer (Opus), Lead | Failed review, fixed |
| 01:45 | PR 12 (cleanup: test launch arguments only in Debug, dead code and build-process comments removed, one wording for "Starting bid" and car names, shared list for inventory and My bids, ledger schema version; Sonnet medium) approved by review (Sonnet high) with nits, nits fixed, CI green, merged | Builder (Sonnet), Reviewer (Sonnet), Lead | Merged |
| 03:50 | PR 13 (CI: macOS unit tests, UI tests job, informational accessibility audit job, concurrency, timeouts, runtime preflight; Sonnet medium). Two UI tests failed only on GitHub's iOS 26 runners: the Settings dialog had no Cancel on iOS 26 (changed to an alert, also better for VoiceOver), and the accessibility audit reported different issues run to run on identical code. Lead call: audit split into its own non-blocking CI job, still strict locally. Took 7 CI rounds. GitHub's runner image has no iOS 18 simulator, so iOS 18 is tested locally only | Builder (Sonnet), Lead | Merged |
| 04:40 | Q1 iPhone QA (Sonnet medium, about 2 h 15 m): 13 problems (1 must). Q1 iPad QA (Sonnet medium, about 1 h 45 m): 12 problems (2 must); Mac part not run because the Mac screen was locked. PR 14 (all 13 iPhone findings, DEBUG "Fail the next request" and "Simulate offline" switches; Sonnet medium) reviewed (Sonnet high): changes needed (hooks not compiled out of Release, broad audit mask, detail sessions shared between tabs, banner tap target), fixed, approved; contrast of masked labels checked by hand (all above 4.5:1, audit false positives under the bar material). Lead fixed one macOS test build break; CI green; merged | QA (Sonnet), Builder (Sonnet), Reviewer (Sonnet), Lead | Merged |
| 05:50 | PR 15 (all 12 iPad findings: no sidebar on iPad, the list column stays open with an Inventory / My bids switch; Return, Escape and Cmd-B in the bid flow on Mac; Sonnet medium) reviewed (Sonnet high): approved with fixes (Settings unreachable with the list hidden, Cmd-B could replace the Buy now sheet, two iPad Settings tests skipped for the wrong reason), fixed. GitHub Actions was off on the fork, so the CI steps ran locally: package, macOS unit tests (181, Swift Testing), iPad mini 18.6, iPad Pro 26.2, iPhone 26.2 and 18.6 all green; merged | Builder (Sonnet), Reviewer (Sonnet), Lead | Merged |
| 08:30 | PR 16 (Q2 accessibility QA, 12 findings, 1 must) and PR 17 (Q3 network and edge QA, 7 findings, 0 must) merged. PR 18 (all 8 motion and loading ideas from the motion board, Reduce Motion fallbacks, iOS 18 gating; fixes Q2-01 and Q2-02) reviewed: changes needed (auto retry cancelled itself when the view swapped, Back to top applied updates silently, photo placeholder contrast, skeleton, ring at AX sizes), fixed with the retry moved into the store, re-reviewed and approved. Local runs: swift test 196, unit tests 206 on iOS 26.2, 18.6 and macOS, full UI suite on iPhone 17 26.2 (0 failed) and SE 18.6 (1 known audit failure that also fails on main); merged | Builder, Reviewer, Lead | Merged |
| 18:30 | Wrap-up (owner asked to finish). PR 19 (motion QA: 0 must, 1 should, 5 nice), PR 20 and PR 22 (app icon, the owner's pick: the cube with a car and a price line), PR 21 (README per the submission template, manual test script, challenge text to docs/CHALLENGE.md), PR 23 (all open should findings: Q2-03 to Q2-06, Q3-01, QM-01, QM-02) merged. Fresh clone of main: swift test 198, unit tests 211 on iPhone 17 and macOS, all green. Secret scan clean. Nice-to-have findings stay listed in the QA report. Mac hands-on pass left to the owner | Builder, QA, Lead | Merged |
