# Final code review (Q5)

Reviewer: Fable, high effort, cold read of main at b2263bd as an OPENLANE senior iOS interviewer. AuctionKit: 177 tests pass, no warnings.

Verdict: advance. The logic layer is strong; one real state bug and some leftover scaffolding to fix.

## Must-fix
1. The "Other bidders" toggle rewrites history: rival replies aren't saved, so turning it off re-derives lots without them (a bid vanishes, an outcome flips). Fix: changing the toggle restarts the demo, behind a confirmation. Branch `fix/store-and-rival`.
2. Test launch arguments (`-resetLedger`, `-networkProfile instant`, and others) work in Release builds. Fix: parse them only in DEBUG. Cleanup branch.
3. Comments that are wrong or mention build tasks ("Task N"); `DetailPlaceholder` is the real detail host; the template test file name. Cleanup branch.

## Should-fix
4. The store also plays the fake server's database (a closure back into the store, an implicitly unwrapped service, a disk write on the main actor). Fix: one actor owns the ledger, epoch, persistence and arrival-time checks. Branch `fix/store-and-rival`.
5. The Buy now filter is defined twice (static price in AuctionKit, live state in the app). Branch `fix/store-and-rival`.
6. The inventory list reads all 200 lot states in its body, so any lot change re-sorts everything. Branch `fix/store-and-rival`.
7. "Sending" is three flags combined in three places. Branch `fix/store-and-rival`.
8. Dead code: `ImagePipeline.prefetch(urls:)`, `BlockColor.errorInk`, `LaunchConfiguration.browsingView`, `DetailCopy.offlineBanner`, part of AppShell, `AuctionStore.unscheduled`. Cleanup branch.
9. Copy drift: "Opening bid" on the list, "Starting bid" on detail; the car name built four ways; My bids copies the inventory row code, swallows refresh errors and passes no photo reload token; the prefetch cache key is copied. Cleanup branch.
10. Tests: real-time races in three tests, a wait helper that times out silently, an accessibility audit that passes every unnamed issue; no tests for selection carry-over, the prefetcher or filter counts. CI runs no UI, macOS or iOS 18 tests (Q8).

## Nice
Previews build the live store; Settings saves from the view; an empty SF Symbol name in FilterSheet; no ledger schema version; one bad image URL fails the whole decode; `vehicles.json` exists twice with no drift check; the tick re-derives 200 lots every second; every Live badge pulses; hard-coded English plurals; SUBMISSION.md still the template (README stage).

## What impressed
Lot state derived by a pure replay with arrival-time rules and a tested same-instant tie rule; injected clock; epoch-guarded reset; a damaged ledger moved aside, never overwritten; Swift 6 clean; deep accessibility work.

## What worried
WORKFLOW.md and DECISIONS.md show AI agents made many calls, so the candidate must explain `derive`, the epoch guard and the image waiter counting unaided. About 11k lines against a 3 to 4 hour timebox.

## Likely walkthrough questions
1. Rival replies aren't saved. What happens to bids if the rival is turned off or its algorithm changes in an update?
2. Walk through one bid from tap to disk. Why does the service call back into the store, and what changes with a real server?
3. You say only countdown labels redraw each second. What does the inventory body observe, and how did you measure it?
4. In the image pipeline, what happens when one of two waiters cancels, and when a cancel races a new request?
5. Which decisions were yours, where did you overrule the AI, and what would you cut to fit the timebox?
