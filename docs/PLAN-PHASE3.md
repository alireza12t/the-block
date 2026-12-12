# Plan, Phase 3: QA, fixes and submission

Status: approved by Alireza (2026-12-12) with one change: **full QA once every build feature is merged, not a reduced pass.** Revised after a cold review by Fable (changes listed at the end). Same routine as Phase 2: one agent per job, findings become PR tasks, a fresh reviewer per PR, only the lead merges, everything logged in WORKFLOW.md.

Bug-fix PRs (Q6 and later): no visible Claude mention in commits or PR bodies (no "Requested by" line, no Co-Authored-By, no "Generated with" footer), per Alireza. WORKFLOW.md still records honestly which model did what.

Starts when every build feature (tasks 9 and 10) is merged. Task 11 (docs) is folded into Q9, because the README needs the final QA screenshots. Deadline: Alireza sends the repo link to the recruiter by Monday 2026-12-14. **Feature freeze: Sunday 18:00 Vancouver time.** After that, only fixes for broken flows.

## Goal

A reviewer at OPENLANE clones the repo, runs it from the README in under 5 minutes, and finds nothing broken, clipped, unreadable or confusing on iPhone, iPad or Mac. Every claim in the README is backed by a test, a screenshot or a QA note, and says exactly what was tested where.

## Steps, in order

| # | Step | Who (model, effort) | Output | Done when |
|---|---|---|---|---|
| Q1 | **Device QA, full**: all 10 core flows on every device in the matrix, in light and dark, with rotation on every iPhone and iPad, and both browsing views (Comfortable and Compact) | Sonnet, medium. One agent at a time (RAM) | `docs/qa/QA-REPORT.md` with a pass/fail table, `docs/qa/shots/` | Every cell filled; each fail has a screenshot and steps |
| Q2 | **Accessibility, full**: `performAccessibilityAudit()` UI tests on every screen; Dynamic Type at XS, default, AX3 and AX5 on every screen; Bold Text, Increase Contrast, Reduce Motion, Reduce Transparency, dark mode on every screen; Mac keyboard-only path through all flows. A real VoiceOver walk of one flow goes in Alireza's manual test (agents can't do it well) | Sonnet, high | Section in QA-REPORT, audit tests in a PR | Audits pass on all screens; no clipped car names or prices at AX5 |
| Q3 | **Network and edge cases**: realistic, fast, unreliable profiles; offline at launch, offline mid-bid, back online; slow and failed photos; Reset demo during a bid; re-anchor after a long gap (`-fixedNow`); a lot ending while the bid sheet is open; rival on and off | Sonnet, high | Section in QA-REPORT | Each case has expected vs actual |
| Q4 | **Performance**: an XCTest that scrolls all 200 rows in both views with `XCTOSSignpostMetric.scrollingAndDecelerationMetric` and `XCTMemoryMetric`, launch time with `XCTApplicationLaunchMetric`, and one Instruments run (SwiftUI and Time Profiler) on iOS 18.6 to spot needless redraws. Numbers are reported as simulator numbers, with no device claims | Sonnet, medium | Test in a PR, numbers in QA-REPORT | Runs green, numbers recorded |
| Q5 | **Final code review** (moved up): a cold read of the whole repo as an OPENLANE senior iOS interviewer would read it (architecture, naming, tests, dead code, comments, README truth) | Fable, high | Findings in QA-REPORT | Read-only, so it can run alongside Q1 to Q4 |
| Q5b | **Usability review** (optional, cut first if time is short): an agent plays a 60-year-old traditional dealer and a 28-year-old tech-forward buyer doing five jobs cold | Opus, high | `docs/qa/USABILITY.md` | Findings ranked |
| Q6 | **Triage and fix pass**: the lead merges all findings into one list (must-fix, should-fix, won't-fix with a reason). If a fix changes product behaviour, Alireza sees it first. Then one builder per file area, at most 2 at once, fresh reviewer per PR (Opus for the store or bid logic), CI green, lead merges. After that, a diff-only re-check by the Q5 reviewer | Lead (Opus); Sonnet medium builders; Sonnet high reviewers | PRs | All must-fix closed; failed QA cells re-run and green |
| Q7 | **Alireza's manual test** (moved before the docs): the 15-minute plan below, before the freeze so his findings still fit | Alireza | His notes | He's happy, or fixes go through Q6 |
| Q8 | **CI gaps**: add an iOS 18.6 test job and a macOS unit test job to CI (today CI only runs tests on the iPhone 17 simulator), plus a concurrency group and timeouts. If 18.6 isn't available on the runner, say so in README Testing instead | Sonnet, medium | PR | CI green on main with the new jobs |
| Q9 | **Submission pack** (task 11 ends here): README per SUBMISSION.md, final screenshots and a short screen recording of the bid flow (GIF or MP4 under 10 MB), real time spent from WORKFLOW.md, honest Testing section (what ran where). WALKTHROUGH-PREP and the learning material are private: written to `~/Desktop/OPENLANE private/` on Alireza's Desktop, never committed and not linked from the README | Sonnet medium, Haiku for sorting screenshots | README and docs; private folder on his Desktop | Alireza approves the README |
| Q10 | **Repo hygiene**: close stale PRs, delete merged remote branches and local worktrees (to the Trash), CI green on main, secrets scan (`git log -p` grep for keys and tokens), confirm no Claude attribution in any commit, no `podcast/` or audio in git | Haiku, low; lead checks | Note in WORKFLOW.md | All checks pass |
| Q11 | **Fresh-clone check** (last gate): clone from the GitHub URL into a temp folder, clean DerivedData, follow the README word for word, build and test iOS and Mac | Sonnet, medium | Note in WORKFLOW.md | Works with no step outside the README |
| Q12 | **Hand-off**: version stays 1.0.0 (1). Tag `v1.0.0`, check the fork is public and the README renders on GitHub, give Alireza the link and a short message he can send. He sends it himself. Also write `~/Desktop/openlane-prs.md` listing only the PRs with no visible Claude mention that still carry the hidden attribution tag (the bug-fix PRs), with number, title and link, so he can remove the tag himself | Lead | Link, PR list on his Desktop | Alireza has sent it |

## Device matrix

This Mac runs macOS 27.2.1 with Xcode 27.2. CI builds with Xcode 26.6 on macos-26. Nothing here runs macOS 15 or 26, so the README will say "builds with Xcode 26 and 27, tested on macOS 27" and no more.

| Device (simulator) | OS | Coverage |
|---|---|---|
| iPhone 17 | iOS 27.2 | **Primary**, all flows. Newest OS, likely what a reviewer runs. Issues here are must-fix |
| iPhone SE (3rd gen) | iOS 18.6 | **Primary**, all flows. Smallest screen, oldest OS, no Liquid Glass |
| iPad Pro 13-inch | iOS 26.2 | **Primary**, all flows. Split view, portrait and landscape |
| Mac (this Mac) | macOS 27.2 | **Primary**, all flows. Window at 960x600 and full screen, keyboard-only path |
| iPhone 17 Pro Max | iOS 26.2 | All flows. Big screen, Liquid Glass |
| iPad mini | iOS 18.6 | All flows. Narrow split view, compact width in portrait |

QA simulators get a `TheBlock QA` prefix and are shut down by UDID after each run. Other projects' simulators are never touched.

## The 10 core flows

1. First launch: welcome, pick Compact, land on inventory.
2. Browse: switch Live, Upcoming, Ended; switch Comfortable and Compact in Settings.
3. Search and filter: "civic", then body style plus clean title only, then clear.
4. Detail: photos with arrows and swipe, condition, damage, title warning, specs, VIN copy.
5. Bid: open the sheet, step up, confirm, placing, success banner, the bar says you're winning.
6. Outbid: the rival replies, the banner shows once, the My bids badge updates, bid again.
7. Buy now: confirm, the lot ends as bought and shows in My bids as won.
8. Failure: unreliable profile, a bid fails, Try again works, nothing saved on failure.
9. Offline: offline banner, bidding paused, photo placeholders, back online refreshes.
10. Reset demo: bids cleared, auctions restart, no stale banners.

## Alireza's 15-minute manual test (final copy goes in docs/qa/MANUAL-TEST.md)

The build is ready before he starts. The steps don't depend on luck: the plan names a lot the rival always answers, and Settings gets a "Fail the next request" switch in DEBUG builds so a failure is guaranteed.

1. (2 min) Run on an iPhone simulator from Xcode. The welcome screen shows. Pick Comfortable.
2. (2 min) Live tab: open the named lot, read the condition, reserve and damage. Does anything read unclear?
3. (3 min) Bid on it, wait about 10 seconds: the rival outbids you, the banner shows. Bid again, check My bids.
4. (2 min) Find a lot with Buy now, buy it, check My bids shows it won.
5. (2 min) Settings: switch to Compact, turn on "Fail the next request", bid, see the failure, tap Try again.
6. (2 min) Turn on VoiceOver in the simulator (Accessibility Inspector) and go through one lot's detail screen.
7. (2 min) Run the Mac app: resize the window, use ⌘F, arrow keys and Return, bid with the keyboard.

Offline is covered by Q3. Turning Wi-Fi off on this Mac would also stop the running agents and CI pushes, so it's not in his test.

## Risks

- **RAM:** QA agents run one at a time; at most 2 builders in the fix pass; `nice` on builds.
- **Usage limit:** if it's hit, stop and wait for the reset (his rule). No extra credit.
- **Time:** if the freeze comes with must-fix items open, they go in the README's "What I'd do with more time", honestly, instead of rushed fixes.
- **CI queue (about 10 minutes a run):** batch small fixes per PR.
- **CI coverage:** CI tests only iPhone 17 today. Q8 adds 18.6 and Mac, or the README says what didn't run in CI.

## Rough time

Q1 to Q5: about 5 to 6 hours of agent time for the full matrix, run one agent at a time, with Q5 alongside. Q6: 2 to 3 hours. Q7: Alireza, 15 minutes. Q8 to Q11: about 2 hours. Q12: 10 minutes.

## What changed after the cold review

- The Mac row now says macOS 27 (the real OS here), and iOS 27.2 is a primary, must-fix device.
- The final code review moved before triage, so there's one fix pass, not two.
- Alireza's manual test moved before the docs, with a Sunday 18:00 freeze.
- The fresh-clone check moved to the very end, from the GitHub URL, on Sonnet.
- The reviewer suggested a smaller QA matrix; Alireza chose full QA on every device instead. QA agents still run one at a time for RAM, so it takes longer (about 5 to 6 hours of agent time).
- Performance is a single XCTest metric run, not an Instruments study.
- VoiceOver moved into Alireza's manual test; agents run the automated audits.
- Manual test made deterministic, the clone step removed, and the Wi-Fi step replaced (it would cut off the agents).
- Added the repo hygiene step and the CI gap fix.
- WALKTHROUGH-PREP and the learning material moved out of the public repo to a private folder on Alireza's Desktop (his call, after the reviewer flagged it).
