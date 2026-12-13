# QA report

Sections are added by each QA step. This file holds Q1 iPhone so far.

## Q1 iPhone

Step Q1 of docs/PLAN-PHASE3.md, iPhones only. Build: main at b2263bd, Debug, simulator.

Devices (own simulators, prefix "TheBlock QA"):

| Short name | Device | OS |
|---|---|---|
| i17 | iPhone 17 | iOS 27.2 |
| SE | iPhone SE (3rd gen) | iOS 18.6 |
| PM | iPhone 17 Pro Max | iOS 26.2 |

How it was run: one scratch XCUITest (not committed) walked the flows and saved screenshots. Launch arguments: `-skipOnboarding -networkProfile fast -rival off -resetLedger -fixedNow 2026-12-12T15:00:00Z` for most flows, `-rival on` and a live clock for the outbid flow, `-networkProfile unreliable` for the failure flow. Rotation with `XCUIDevice.orientation`. Appearance with `simctl ui appearance`. Every screenshot named below was looked at by eye. Screenshots are in `docs/qa/shots/q1-iphone/`.

### Pass/fail table

Legend: **P** passed and the screenshots were looked at. **p** the flow ran with no failed step, but its screenshots were not each reviewed. **P\*** passed with the listed problems. **-** not completed (reason in the notes). **NT** not testable here.

Browsing view: every flow was run in Comfortable. Compact was run for flows 2, 3, 5 and 7 on all three devices in light, and for flows 2 and 5 in dark on i17 and SE. Both views were walked by eye on i17 and SE, and PM light.

Orientation: every flow was shot in portrait. Landscape was shot at the stable screens of each flow (list, detail, sheets where the sheet survives rotation, banners, My bids).

| # | Flow | i17 light | i17 dark | SE light | SE dark | PM light | PM dark |
|---|---|---|---|---|---|---|---|
| 1 | First launch, pick Compact | P | P | P | p | P | p |
| 2 | Browse, Live / Upcoming / Ended, Comfortable and Compact | P | P | P | p | P | p |
| 3 | Search "civic", body style plus clean title, clear | P* Q1-07 | P* Q1-07 | P* Q1-07 | p | P* Q1-02 | p |
| 4 | Detail: photos, condition, damage, title, specs, VIN copy | P* Q1-04 Q1-06 | p | P* Q1-04 | p | P* Q1-04 | p |
| 5 | Bid and winning | P* Q1-01 Q1-09 | P* Q1-01 | P* Q1-01 Q1-08 | P* Q1-01 | P* Q1-01 Q1-02 | p |
| 6 | Outbid and bid again | P* Q1-05 | P* Q1-05 | P* Q1-10 | - | P* Q1-05 | p |
| 7 | Buy now, shows as won | P* Q1-03 | P* Q1-03 | P* Q1-03 | P* Q1-03 | P* Q1-02 Q1-03 | p |
| 8 | Failure, Try again, nothing saved | P | p | P* Q1-08 | - | P | p |
| 9 | Offline | NT | NT | NT | NT | NT | NT |
| 10 | Reset demo | P | P | P | P | P | P |

Notes on the table:
- Flow 9: the app has no debug way to fake offline, and the simulator shares the Mac's network (Wi-Fi stays on). Marked "not testable here, covered by Q3".
- Flow 6, SE dark: not completed. In Comfortable on SE a row fills most of the screen, so my script could not reach the lot that has a rival without scrolling. SE light was done in Compact instead and passed. This is a script limit, not an app fault.
- Flow 8, SE dark: my script saw no failure in 14 tries, for the same reason (it could only reach the first row). SE light passed, so the failure path itself is proven on SE.
- Flow 3: the body style plus clean title combination was run in light on i17, SE and PM (live counts update, chips appear, Filters count shows "2", Reset and the chips clear it). It was not repeated in dark. Search with "civic" shows the right empty state ("No matches", with Show Upcoming (1), Show Ended (1), Clear search and filters).
- Flow 2: switching Comfortable to Compact in Settings works and takes effect when the sheet closes (checked on i17). One thing to know: with `-browsingView` passed as a launch argument, the in-app switch looks dead, because the argument overrides the saved value. A reviewer who runs with that argument may think the switch is broken. Not a bug in normal use.
- Flows 4 and 5 passed their asserted steps (bid sheet opens, step up changes the amount, "Placing bid..." shows, banner "Bid placed. You're winning at $X.", bar says you're winning, My bids shows Winning). The problems listed are visual.
- Flow 10: bids cleared, My bids back to "No bids yet", auctions restarted (timers back to 3m 00s), no stale banner.

### Problems

Counts: 1 must, 6 should, 6 nice. 13 in total.

**Q1-01 (must). The "You're winning." chip floats over the detail screen and hides text**
- Device: all three, light and dark. Worst on SE (iOS 18.6) and i17 (iOS 27.2).
- Steps: open any Live lot, place a bid, wait for the banner. Look at the card above the bid bar.
- Expected: the status note sits in a place of its own and covers nothing.
- Actual: a white pill "You're winning." sits on top of the auction card, just above the bid bar. On SE it covers the "ENDING SOON" badge and the "Ends in 3m 00s" time ("ENDING S... n 3m 00s"). On i17 and PM it covers the first line of the "You're winning" explanation. In landscape it sits over the photo. The same words are already shown in the card, so the pill adds nothing and hides the countdown.
- Screenshots: `shots/q1-iphone/se-bid-after-winning-chip-overlap.png`, `i17-bid-after-winning-chip-overlap.png`, `pm-bid-after-winning-chip-overlap.png`, `pm-bid-after-landscape.png`, `se-dark-bid-after.png`, `i17-dark-bid-after.png`.

**Q1-02 (should). On iPhone 17 Pro Max, rotating to landscape throws away open work**
- Device: PM, iOS 26.2. Not on i17 or SE (they keep everything).
- Steps: (a) open a lot, open the bid sheet, tap + once, rotate to landscape. (b) type "bmw" in the inventory search, rotate to landscape. (c) open Filters, pick Sedan and Clean title, rotate.
- Expected: the sheet, the typed search and the filter sheet stay, as they do on the other two phones.
- Actual: the screen switches from tabs to the split view on landscape (a Pro Max is wide enough). The bid sheet is gone (and does not come back when rotating to portrait, the amount you stepped to is lost), the search text is cleared, and the filter sheet closes. The Buy now sheet is lost the same way.
- Screenshots: `pm-rotate-bid-sheet-landscape-sheet-gone.png`, `pm-rotate-search-before.png`, `pm-rotate-search-after.png`, `pm-rotate-filters-landscape.png`.

**Q1-03 (should). A bought lot says "No bids yet" next to "Bought for $25,500"**
- Device: all. Flow 7, after Buy now.
- Steps: filter to Buy now available, open a lot, Buy now, confirm. Look at the detail screen and the My bids row.
- Expected: no "No bids yet" or "0 bids" on a lot you just bought.
- Actual: the detail card reads "Bought for $25,500 ... No bids yet". The My bids row (Comfortable) reads "Bought for $25,500, No bids yet". In Compact the row reads "No reserve, 0 bids". It reads as a contradiction.
- Screenshots: `i17-buynow-detail-no-bids-yet.png`, `i17-buynow-mybids-no-bids-yet.png`.

**Q1-04 (should). In landscape on iPhone (and in the Pro Max split view) the detail screen above the fold is only a photo and the bid bar**
- Device: i17, SE, PM.
- Steps: open any lot, rotate to landscape.
- Expected: at least the title and the current bid are visible.
- Actual: the photo fills the whole height and the floating bid bar covers its lower part and the photo arrows. No title, price or time shows until you scroll. After scrolling, the page works (condition, damage, specs, VIN, seller all fine).
- Screenshots: `i17-detail-landscape-top.png`, `pm-detail-landscape-top.png`.

**Q1-05 (should). The outbid banner is very tall in landscape and in the Pro Max sidebar**
- Device: i17 (landscape), PM (landscape split view). Fine on SE.
- Steps: flow 6, wait for the rival, rotate to landscape.
- Expected: a slim banner.
- Actual: on i17 the banner plus the "View" button takes about 40 percent of the screen height, so the photo, title and price are pushed under the bid bar. On PM the banner wraps to three lines inside the narrow list column and pushes the list down.
- Screenshots: `i17-outbid-landscape-banner.png`, `pm-outbid-landscape-banner.png`. Portrait for comparison: `i17-outbid-banner-portrait.png`.

**Q1-06 (nice). The same price is called different things in the list and on the detail screen**
- Device: all.
- Actual: the list row says "Opening bid" and the detail screen says "Starting bid" for the same $7,500. For Upcoming lots the list says "Current bid $30,500, 2 bids" and the detail says "Highest pre-bid $30,500, 2 pre-bids". Pick one term, or make the pre-bid wording the same in both.
- Screenshots: `i17-list-opening-bid.png`, `i17-detail-starting-bid.png`.

**Q1-07 (should). The Filters sheet hides most of its content at the first height**
- Device: SE worst, also i17 and PM.
- Steps: tap Filters.
- Actual: the sheet opens at half height. On SE you see Body style and a grey note, but none of the three switches (Clean title only, Buy now, Reserve), because the "Show results" button sits over them. You have to know to drag the sheet up. Also the note "Auction status is the Live / Upcoming / Ended switch on the list." sits under the heading "Title and buying" and reads like a stray line.
- Screenshots: `se-filters-medium-detent.png`.

**Q1-08 (nice). The bid sheet at its first height cuts the help sentence on SE**
- Device: SE, portrait. Also visible on the SE failure screen, where the "+$100 / +$500 / +$1,000" chips are half cut by the red error box.
- Actual: "...There's no maximum on this" stops mid sentence under the footer and the summary rows (reserve, time left, condition) are out of sight until the sheet is dragged up.
- Screenshots: `se-bid-sheet-medium-detent.png`.

**Q1-09 (nice). After you lead, the bar still shows a grey "Bid $7,700" button**
- Device: all.
- Actual: the disabled button reads like a bid you could place. The grey text on the grey glass is also faint. A label such as "You're winning" in the bar would be clearer.
- Screenshots: `i17-bid-after-winning-chip-overlap.png`.

**Q1-10 (nice). The outbid banner follows you and offers "View" on the lot you are already on**
- Device: all. Flow 6.
- Actual: the same banner shows on the lot, then on the list, then on My bids until you close it. On the lot itself the "View" button goes nowhere new. Showing it once, or hiding View on its own lot, is cleaner.
- Screenshots: `se-outbid-banner-on-own-lot.png`, `se-outbid-banner-on-mybids.png`.

**Q1-11 (nice). On SE a My bids row wraps its badge**
- Device: SE.
- Actual: "ENDING SOON · 3M 00S" wraps to two lines beside the "WINNING" badge in the Comfortable My bids row.
- Screenshots: `se-mybids-badges-wrap.png`.

**Q1-12 (should). The promised "Fail the next request" switch is not in Settings**
- Device: all. Plan gap, not a rendering bug.
- Expected (docs/PLAN-PHASE3.md, manual test step 5): a DEBUG switch in Settings that guarantees a failure.
- Actual: Settings has Browsing view, Simulated network, Other bidders, Reset, Show welcome. No such switch. Today a guaranteed failure needs the Unreliable network, which fails about one request in three, so Alireza's step 5 can need several taps. The plan also says it names a lot the rival always answers; the rival answers about half the lots, so the manual test should name one (for example Lot B-0040, the 2021 BMW 5 Series M550i, answered with a live clock).
- Screenshots: `i17-settings-no-fail-switch.png`.

**Q1-13 (nice). Welcome screen in landscape hides the Compact option**
- Device: all, landscape.
- Actual: only the Comfortable card shows above the Continue button, Compact is below the fold with no hint, so a landscape user can tap Continue without ever seeing it.
- Screenshots: `se-welcome-landscape.png`.

### Looked at and fine

- Welcome, inventory (both views), Live / Upcoming / Ended switch, sort and filters, search empty state, detail (photos, arrows, swipe, condition, damage, title, specs, copy VIN shows "Copied", seller), bid sheet, placing state, success banner, My bids sections (Needs attention, Winning, Won), outbid state and badge count, buy now sheet and result, failure with "Couldn't reach the auction. Your bid wasn't placed." and "Try again", the inventory "Couldn't load auctions" screen with Retry, reset dialog and reset result.
- Dark mode on every screen looked at: contrast and badges are readable, nothing washed out.
- Liquid Glass (i17, PM): tab bar and bid bar are readable over the photos. The tab bar floats over the bottom list row on i17 and PM (normal for iOS 26) and covers part of one row at rest. No unreadable glass text found, other than the faint disabled "Bid $7,700" (Q1-09).
- Keyboard: the search keyboard never covers the results that are shown; the sheets have no text fields. Nothing hidden under the keyboard.
- Failure: the sheet stays open with the red message and a Try again button, on all three phones, in portrait and landscape. "Nothing saved on failure" was not checked in My bids (the script did not open it after a failure), so that half of flow 8 is only partly covered.
- SE has a normal tab bar (no glass) and all screens fit at the default text size.

### Skipped or not covered

- Flow 9 (offline): see the table note.
- Ended lot detail was not captured (my script's navigation missed it). Upcoming detail was shot on i17 only.
- Dark mode was not repeated for the filter combination, and Compact in dark was run for flows 2 and 5 only on i17 and SE (PM not run in dark Compact).
- No timing numbers. Nothing slow or janky was seen by eye while scrolling the 30 Live rows or during transitions. Measured performance is Q4.
- Text sizes, Increase Contrast, Reduce Motion and Reduce Transparency are Q2.
- Photos are the bundled placeholder images; slow and failed photos are Q3.
- Test script limits, not app faults: edge swipes in the script opened the Control Center or lock screen on SE, so Settings steps after a swipe at the top were re-run with a different method. Comfortable rows on SE fill the screen, which limited flows 6 and 8 in dark on SE.

## Q1 iPad and Mac

Step Q1 of docs/PLAN-PHASE3.md, iPads and the Mac. Build: main at cf9575f, Debug.

Devices (own simulators, prefix "TheBlock QA"):

| Short name | Device | OS |
|---|---|---|
| Pro | iPad Pro 13-inch (M5) | iOS 26.2 |
| mini | iPad mini (A17 Pro) | iOS 18.6 |
| Mac | this Mac | macOS 27 |

How it was run: one scratch XCUITest (not committed) walked the flows and saved a full screenshot at each step. Launch arguments as in Q1 iPhone: `-skipOnboarding -networkProfile fast -rival off -resetLedger -fixedNow 2026-12-12T15:00:00Z` for most flows, a live clock with `-rival on` for the outbid flow (lot B-0040), `-networkProfile unreliable` for the failure flow. Both browsing views were run for flows 2, 3, 4, 5 and 7. Every flow screen was shot in portrait and then landscape (rotation by `XCUIDevice.orientation`). Dark mode was set with `simctl ui appearance dark`. Screenshots are in `docs/qa/shots/q1-ipad-mac/` (the ones the problems point to, resized to 1200 px). I looked at the screenshots named in the problems and a sample of the rest, not every one of the roughly 600 taken.

Two things that went wrong with my own method, so you can trust the table: (1) my first dark run set the appearance through `XCUIDevice.appearance`, which did nothing on these simulators, so every "dark" shot from that run was really light. I threw those away and re-ran with `simctl`. (2) Because of that and the time, dark was only re-run for flows 2, 5 and 6 on the Pro.

### Pass/fail table

Legend as in Q1 iPhone: **P** passed and the screenshots were looked at. **p** ran with no failed step, not every screenshot reviewed. **P\*** passed with the listed problems. **-** not run. **NT** not testable here.

| # | Flow | Pro light | Pro dark | mini light | mini dark | Mac |
|---|---|---|---|---|---|---|
| 1 | First launch, pick Compact | P | - | P* Q1M-01 | - | NT |
| 2 | Browse, Live / Upcoming / Ended, both views | P* Q1M-04 Q1M-06 Q1M-08 | p | P* Q1M-01 Q1M-02 | - | NT |
| 3 | Search, filters, clear | P* Q1M-04 Q1M-07 | - | P* Q1M-07 | - | NT |
| 4 | Detail: photos, condition, damage, title, specs, VIN copy | P | - | P | - | NT |
| 5 | Bid and winning | P* Q1M-04 Q1M-05 Q1M-07 | P* Q1M-05 | P* Q1M-02 Q1M-07 | - | NT |
| 6 | Outbid and bid again | P* Q1M-04 | p | P* Q1M-03 | - | NT |
| 7 | Buy now, shows as won | P* Q1M-09 | - | P* Q1M-09 | - | NT |
| 8 | Failure, Try again, nothing saved | P | - | P (landscape) | - | NT |
| 9 | Offline | NT | NT | NT | NT | NT |
| 10 | Reset demo | P | - | P | - | NT |

Notes on the table:
- Flow 9: no debug switch yet (the fix branch is adding it). Covered by Q3.
- Flow 8: run in Compact (rows are short enough for the script to reach several lots). On the Pro the first bid failed with "Couldn't reach the auction. Your bid wasn't placed." and Try again, and the next try placed the bid. The failed lot was checked in My bids afterwards: it was not there (only the lot that had succeeded), and its Bid button was still enabled. On mini it was run in landscape because the portrait layout hides the list (see Q1M-01). Passed there too.
- Flow 6: on the Pro the banner showed, the bar changed, the My bids badge showed "1", and bidding again worked ("Winning", $29,200). On mini the card said "You've been outbid" but no banner showed anywhere (Q1M-03).
- Flow 10: reset dialog, bids cleared, "No bids yet" in My bids, on both iPads.
- Flow 2: switching Comfortable to Compact in Settings takes effect on both iPads (sheet on iPad). Passed.
- Flow 4: photos arrows, swipe-scroll through condition, damage notes, specs, VIN "Copied" all fine on both iPads.
- Landscape: both iPads work well in landscape (three columns on the Pro, list plus detail on mini). Portrait is where the problems are.
- Mac: every cell NT. See "The Mac" below.

### Problems

Counts: 2 must, 7 should, 3 nice. 12 in total.

**Q1M-01 (must). iPad mini in portrait opens on an empty "Select a car" screen and the list is hidden**
- Device: mini, iOS 18.6, portrait (also after the welcome screen's Continue).
- Steps: launch, or finish the welcome screen. Look at the screen.
- Expected: the inventory list is visible, or at least obvious.
- Actual: the whole screen is "Select a car" with a small sidebar button at the top left and nothing else. To see any car you must tap that button, which shows the list as an overlay, and My bids is one more step behind a "The Block" back link. A reviewer on a mini in portrait would think the app is empty. Landscape is fine (list and detail), but there My bids and its badge are also behind the sidebar button.
- Screenshots: `shots/q1-ipad-mac/mini-collapsed-start-light-p.png`, `mini-collapsed-after-inventory-light-p.png`.

**Q1M-05 (must). The "You're winning." pill floats over the detail screen and hides text (same as Q1-01)**
- Device: Pro (light and dark), also mini.
- Steps: bid on any live lot and look above the bid bar.
- Actual: a pill sits on top of the content just above the bid bar and covers the "Damage notes" heading or the first lines of "No damage reported". The same words are already in the card above. On the Pro in landscape it sits over the winning card text.
- Screenshots: `pro-f5-after-comfortable-light-p.png`, `pro-f5-after-comfortable-dark-p.png`.

**Q1M-02 (should). On iPad mini in portrait the list overlay stays open after you pick a lot and blocks the Bid button**
- Device: mini, portrait.
- Steps: open the sidebar button, tap a lot.
- Actual: the detail loads behind the overlay, the list stays on top and the detail is dimmed, so the Bid button is not tappable. You have to know to tap the dimmed area. My script needed a tap on the dimmed area to continue.
- Screenshot: `mini-f5-before-bid-comfortable-light-p.png`.

**Q1M-03 (should). The outbid banner is invisible when the list column is hidden**
- Device: mini, portrait (and any iPad window where the list column is collapsed).
- Steps: bid on B-0040 with the rival on, stay on the lot, wait for the rival.
- Actual: the card says "You've been outbid", but there is no banner and the My bids badge is also hidden (the banner is drawn on top of the list column only). On the Pro the banner shows correctly in the list column. Check the Q1 iPhone item Q1-10 too: it is the same banner.
- Screenshot: `mini-f6-outbid-on-lot-light-p.png` (compare `pro-f6-outbid-on-lot-light-p.png`).

**Q1M-04 (should). iPad Pro portrait: the list column is too narrow, so text truncates and wraps**
- Device: Pro, portrait (sidebar plus list plus detail all open at 1032 pt wide). Rows in Compact are the worst.
- Actual: the segmented control shows "Upcomin..." cut off, "Ending soonest" wraps to two lines, the Filters button wraps to "Filters / 2", status badges wrap ("ENDING SOON · 3M 00S" on two lines), in My bids the badge text hyphenates as "WIN-NING", and Compact rows cut car names ("2018 Hyundai El...", "2026 BMW 5 S..."). The sidebar uses about a quarter of the width for two items, while the list gets less than a third.
- Screenshots: `pro-f2-live-compact-light-p.png`, `pro-f6-mybids-light-p.png`, `pro-f5-after-comfortable-light-p.png`.

**Q1M-06 (should). My bids shows a stale lot in the detail column**
- Device: Pro, both orientations.
- Steps: select a lot in Inventory, then tap My bids while it is empty.
- Actual: the list says "No bids yet" but the detail column still shows the lot you had open. It is not in My bids, so it reads like something is wrong.
- Screenshot: `pro-f2-mybids-empty-comfortable-light-l.png`.

**Q1M-07 (should). The Filters and Bid sheets are small form sheets that cut off their content**
- Device: Pro and mini.
- Actual: Filters opens at a short height and shows only the first of three switches (on mini the second is half cut). Buy now and Reserve are out of sight with no hint to scroll. The bid sheet cuts the help sentence on mini and hides the summary rows (same as Q1-07 and Q1-08 on iPhone). On the Pro in landscape the bid sheet is fine.
- Screenshots: `pro-f3-filters-open-comfortable-light-p.png`, `mini-f3-filters-open-comfortable-light-p.png`, `pro-f5-sheet-comfortable-light-l.png`.

**Q1M-09 (should). A bought lot says "No bids yet" next to "Bought for $25,500" (same as Q1-03)**
- Device: Pro, mini.
- Screenshots: `pro-f7-after-comfortable-light-p.png`, `mini-f7-after-comfortable-light-p.png`.

**Q1M-10 (should). The UI test target does not build for macOS**
- Device: Mac. The plan says the UI test target builds for macOS. It does not.
- Steps: `xcodebuild build-for-testing -scheme TheBlock -destination platform=macOS`.
- Actual: `BidFlowUITests.swift` fails to compile: `XCUIAccessibilityAuditType` has no member `dynamicType` (and none for `textClipped`). Those audit types are iOS only. I wrapped the file in `#if os(iOS)` in my scratch worktree to get it building; that change is not committed. Q8 (macOS CI job) and Q2 (Mac keyboard path as a UI test) need this fixed first.

**Q1M-08 (nice). A blue selection ring and a blue glow run across the sidebar**
- Device: Pro, both orientations, light and dark (mini shows the ring without the glow).
- Actual: the selected row has a blue outline, and the sidebar next to it shows a blue rectangle edge and a cyan glow at the same height. In dark mode it is stronger. This may be the keyboard focus ring and glass sampling that the test harness triggers, so please look at it by hand before fixing.
- Screenshots: `pro-f2-selected-comfortable-light-l.png`, `pro-f2-selected-compact-dark-l.png`.

**Q1M-11 (nice). On the Mac the bid sheet may have no Return key, and the Bid button has no shortcut (from reading code, not run)**
- `BidSheetParts.swift` sets `.cancelAction` (Escape) on Cancel but no `.defaultAction` on the confirm button; the detail Bid button has no shortcut. The plan's manual test step 7 ("bid with the keyboard") may need Tab then Space. Please check by hand.

**Q1M-12 (nice). iPad mini landscape hides My bids and its badge behind the sidebar button**
- Device: mini, landscape. The list and detail fill the screen and the sidebar is collapsed, so the badge count cannot be seen without opening it.
- Screenshot: `mini-f2-selected-comfortable-light-l.png`.

### Fix status (branch fix/qa-ipad)

Before and after shots are in `docs/qa/shots/q1m-fixes/` (before shots are the Q1 ones, taken on the older main).

- Already fixed by PR 14 and PR 13: Q1M-05, Q1M-07 (Filters and Bid sheets open large), Q1M-09, Q1M-10.
- Fixed here: Q1M-01, 02, 03, 04, 06, 11, 12. On iPad the sidebar is gone: the list column is always open, with an Inventory / My bids switch (and the outbid count) at its top. The Mac keeps the sidebar.
- Q1M-08: the blue ring is the selection focus ring that XCUITest triggers. The app has no focus effect code. Not checked by hand: the session could not tap the simulator.

### The Mac

Not tested. The Mac's screen was locked for the whole session (`CGSSessionScreenIsLocked = 1`), so `xcodebuild test` on macOS hung at the start and a launched TheBlock.app had no window to capture. I did not try to get around the lock. Nothing was verified by eye for: the window at 960x600 and full screen, the keyboard-only path (⌘F, arrow keys, Return, Tab to the bid button, ⌘, Settings, the View and Auction menus), light and dark, and the 10 flows. What I did check: the macOS target builds, and the Mac code reads as expected (split view with minimum window 960x600, ⌘F and ⌘R shortcuts, View menu toggles for Comfortable and Compact, Auction menu with Refresh and Reset, a Settings scene). Q1M-10 and Q1M-11 come from that. This needs a re-run on an unlocked Mac.

### Looked at and fine

- Welcome screen on the Pro, portrait and landscape: centered, readable, Compact card visible (unlike iPhone landscape, Q1-13).
- Pro landscape: sidebar, list and detail all fit, selection highlight follows the lot, Bid bar and banners fine, Settings sheet fine. Pro in dark mode: contrast and badges readable, glass bid bar readable.
- Search empty state with the keyboard up, "Clear search and filters", filter chips and the "Filters 2" count, Upcoming and Ended lists, sort.
- Bid sheet (Pro landscape, mini), placing state, success banner, bar, My bids "Winning", Buy now sheet and result, failure with Try again, reset dialog and result.
- Photo placeholders show a car icon while loading. No clipped car names on the Comfortable rows in landscape.

### Skipped or not covered

- The Mac, all of it (see above). Flow 9 (offline), covered by Q3.
- Dark mode: only flows 2, 5 and 6 on the Pro were re-run correctly. Not run in dark on mini at all.
- Narrow Split View and Stage Manager widths: not set up (no reliable way to drive it from a UI test). The iPad mini portrait layout is the closest thing to a narrow width.
- Flow 6 and 8 on mini were done once in light only. Flow 8 on the Pro was only checked in Compact. Ended and Upcoming lot detail screens were not opened.
- A few steps in the first Pro run hit script limits (the dark Compact filter test could not find its chips, and the first mini dark pass was thrown away), not app faults.
- The machine was under heavy load from other agents for part of the run (the RAM watchdog paused my test runner several times), so timing numbers were not taken.

## Q2 Accessibility

Step Q2 of docs/PLAN-PHASE3.md. Build: main at 2dc61e6, Debug, simulator. This is the part that can be driven and measured on the simulators: the accessibility audit, Dynamic Type, dark mode, and the Bold Text, Increase Contrast, Reduce Motion and Reduce Transparency switches. The VoiceOver walk is not part of this step. The Mac keyboard path was not done (see "Skipped or not covered").

Devices (own simulators, prefix "TheBlock QA A11y"):

| Short name | Device | OS |
|---|---|---|
| i17 | iPhone 17 | iOS 26.2 |
| SE | iPhone SE (3rd gen) | iOS 18.6 |
| iPad | iPad Pro 13-inch | iOS 26.2 |

How it was run:
- One new UI test class, `TheBlockUITests/AccessibilityAuditUITests.swift` (iOS only, so the Mac build is untouched). It has 14 tests that walk every screen and call `performAccessibilityAudit()` on each stop (about 60 stops per device): welcome, inventory (Comfortable, Compact, scrolled, Upcoming, Ended, loading, load failed, search with no results), filters sheet and filtered list, detail (live scrolled to the end, upcoming, ended), bid sheet (first detent, large, raised, placing, success, failure), Buy now sheet and result, the outbid banner on the lot, the list and My bids, My bids (empty, Needs attention, Winning, Won, Lost or ended), Settings (top, scrolled, both confirmations), and the offline states.
- What is not asserted, stated plainly. There is no blanket mask and no screen is skipped, but the test does not fail on these audit reports, because they cannot be judged (each is logged to `issues.jsonl` and counted under "What the audit got wrong"): reports with no frame, `textClipped` (the audit only predicts clipping), contrast that could not be measured, contrast measured under 3.0, and contrast on text in the top or bottom 100 points of a scrolling screen. One system dialog title is in `AuditException.all`. The consequence: real text under 3 to 1 on a screen would not fail the test (Q2-06 is such a case, and the audit never reported it; I found it by eye and measured it from the screenshot).
- Audit types: everything except `dynamicType` (see below). Every issue is written to `issues.jsonl` with its frame and element. An issue that matches `KnownFinding.all` is an expected failure tied to a Q2 item below. Any issue not covered by the rules above fails the test. Contrast reports are re-measured from a screenshot taken at that moment, because the audit's own frames and numbers were unreliable.
- Dynamic Type, dark mode and Increase Contrast were set on the simulator with `xcrun simctl ui <udid> content_size`, `appearance` and `increase_contrast`. Bold Text, Reduce Motion and Reduce Transparency were set with `xcrun simctl spawn <udid> defaults write com.apple.Accessibility ...` (`EnhancedTextLegibilityEnabled`, `ReduceMotionEnabled`, `EnhancedBackgroundContrastEnabled`). Proof that each setting really applied: every test writes the live `UIAccessibility` flags and the content size category into the run's `issues.jsonl` before it starts. Every run below shows the intended values (AX5 shows `UICTContentSizeCategoryAccessibilityXXXL`, the combined runs show Bold, Reduce Motion, Reduce Transparency and Increase Contrast all `true`).
- Setup that has to happen at the normal text size (placing the bids for My bids) keeps the app at Large for that launch with a launch argument and then goes back to the setting under test.
- Launch arguments, for most tests: `-skipOnboarding -networkProfile fast -rival off -fixedNow 2026-12-12T15:00:00Z`. The My bids states use a three stage ledger (bids placed at the fixed time, then the clock moved on twice) so that Needs attention, Winning, Won and Lost or ended all hold lots. The outbid banner uses the live clock and lot B-0040, which always gets a rival bid.
- The run scripts are not committed. The test class lists the environment variables it reads (`A11Y_SHOTS_DIR`, `A11Y_TAG`, `A11Y_AUDIT`, `A11Y_LAUNCH_ARGS`) in its header comment.

What was run (the whole class, 14 tests, in every run):

| Run | Device | Setting | Audit | Looked at by eye |
|---|---|---|---|---|
| i17 | iPhone 17 | default (Large) | yes | key screens |
| i17-xs | iPhone 17 | Extra Small | no | 8 screens, plus My bids in every state |
| i17-ax3 | iPhone 17 | AX3 (Accessibility Large) | no | 8 screens |
| i17-ax5 | iPhone 17 | AX5 (Accessibility Extra Extra Extra Large) | no | about 30 of 60 |
| i17-dark | iPhone 17 | dark | yes | 16 screens |
| i17-ic | iPhone 17 | Increase Contrast | yes | 8 screens |
| i17-bold-rm-rt | iPhone 17 | Bold Text, Reduce Motion, Reduce Transparency together | no | 8 screens |
| se | SE | default | yes | key screens |
| se-ax5 | SE | AX5 | no | about 25 of 55 |
| se-all | SE | dark, Increase Contrast, Bold Text, Reduce Motion, Reduce Transparency together | no | 8 screens |
| pad | iPad | default | yes | key screens |
| pad-ax5 | iPad | AX5 | no | about 12 of 55 |
| pad-all | iPad | dark, Increase Contrast, Bold Text, Reduce Motion, Reduce Transparency together | no | 8 screens |

The audit's `dynamicType` check was left out of the audit runs on purpose. Dynamic Type was judged by eye at XS, Large, AX3 and AX5, plus one scripted check (`testTextScalesWithDynamicType`, which measures that the countdown, the bid label, a spec label and the VIN grow by at least 1.6 times from Large to AX5). Reason: the audit type flagged 264 labels in one run, almost all of them standard text styles that do scale.

Final check on the committed test file: the whole class (14 tests, audit on, default size) was run once on each device after the last edit. Result: i17 14 of 14 passed, SE 14 of 14 passed, iPad 14 of 14 passed. Expected failures seen in those runs: i17 Q2-05 (4), Q2-11 (1), Q2-12 (1); SE Q2-11 (1) and one audit timeout (expected failure, that stop was not audited); iPad Q2-05 (17), Q2-11 (3), Q2-12 (1) and one audit timeout. Which Q2-05 reports show varies from run to run, because the audit is not steady. The AX5, XS, AX3, dark, Increase Contrast and combined runs above were made on earlier builds of the same file, with the audit off for the sizes and on for dark and Increase Contrast on i17; the later edits only changed how the test copes (searching on iPad, retries, reasons in comments), not what it checks.

### Pass/fail table

Legend: **P** passed and the screens were looked at. **P\*** passed with the listed problems. **p** ran with no failed step, screens not each reviewed. **-** not run.

| Check | i17 | SE | iPad |
|---|---|---|---|
| Audit, default size | P\* Q2-05 Q2-11 Q2-12 | P\* Q2-05 Q2-11 | P\* Q2-05 Q2-11 Q2-12 |
| Dynamic Type XS | P | - | - |
| Dynamic Type default | P | P | P |
| Dynamic Type AX3 | P\* Q2-04 | - | - |
| AX5, no clipped car names or prices | P | P | P |
| AX5, buttons reachable and nothing overlapping | P\* Q2-01 Q2-02 Q2-07 Q2-08 Q2-09 | P\* Q2-01 Q2-02 Q2-03 Q2-07 Q2-08 Q2-09 Q2-10 | P\* Q2-01 Q2-02 |
| Scripted text growth check (Large to AX5) | P | P | P |
| Dark mode | P\* Q2-06 | p (combined run) Q2-06 | p (combined run) Q2-06 |
| Increase Contrast | P (audit ran) | p (combined run) | p (combined run) |
| Bold Text | P | p (combined run) | p (combined run) |
| Reduce Motion | p, see note | p | p |
| Reduce Transparency | P | p (combined run) | p (combined run) |

Notes on the table:
- XS and AX3 were run on i17 only, to keep to one heavy job at a time.
- AX5, car names and prices: on all three devices every car name and every price wraps onto more lines. None is cut off or shrunk, in the list rows, the detail header, the bid sheet amount and My bids. The text that does get cut off is in Q2-01, Q2-03 and Q2-04.
- Reduce Motion: a still screenshot cannot show motion. The code was read instead. Every animation and symbol effect in the app (banner slide, price bounce, photo paging, bid amount change, the icon draw-on) is gated on `accessibilityReduceMotion`. The tests ran with it on and nothing failed. I did not record video.
- Reduce Transparency: the tab bar, the bid bar and the sheets stay readable. The app's own colours do not depend on transparency.

### Problems

Counts: 1 must, 5 should, 6 nice. 12 in total.

**Q2-01 (must). At AX5 the offline banner fills the screen and cannot be closed**
- Device and setting: SE (iOS 18.6) AX5, worst. i17 AX5 too. Light mode.
- Steps: Settings, turn on "Simulate offline", close Settings. Look at Inventory. Open a lot.
- Expected: the banner is a thin strip and the list is still usable.
- Actual: the banner text ("You're offline. Showing the last loaded auctions. Bidding is paused.") wraps to eight or nine lines at AX5 because the icon takes width. It is pinned at the top and has no close button, so it stays as long as the device is offline. On SE it covers the whole screen under the search field: no lot row can be reached, even after scrolling (my script could not open a lot and gave up). On i17 it covers about four fifths of the screen and the list is a sliver at the bottom. On iPad the banner takes about a quarter of the narrow list column and the list stays usable. On the lot screen of i17 the banner is cut off: its last line is hidden behind the "Bidding is paused while you're offline" card, so "auctions. Bidding is paused." never shows in the banner.
- Severity: must. Offline is a state the app is built for, and at the biggest text size the person cannot browse the cached list on a small phone.
- Screenshots: `shots/q2-a11y/se-ax5-offline-list-banner.png`, `shots/q2-a11y/i17-ax5-offline-list-banner.png`, `shots/q2-a11y/i17-ax5-offline-detail-banner-clipped.png`
- Fixed on `feat/motion`: at the accessibility sizes the banner drops its icon and the middle sentence ("Offline since 2:14 PM. Bidding is paused."), and its X folds it into a one line Offline strip that opens it again. The audit's offline test now asserts that a lot row can be reached. On the lot screen at those sizes the banner keeps only "Offline since 2:14 PM.", since the bid bar already says bidding is paused. Checked at AX5 on SE (iOS 18.6) and i17 (iOS 26.2): a lot row is reachable without folding the banner. After: `shots/motion/after-se-ax5-offline-list.jpg`, `shots/motion/after-se-ax5-offline-detail.jpg`, `shots/motion/after-ax5-offline-list.jpg`

**Q2-02 (should). At AX5 the "You've been outbid" banner takes most of the screen**
- Device and setting: SE and i17, AX5, and in a milder form on iPad. On the lot, the list and My bids.
- Steps: bid on lot B-0040 with Other bidders on, wait 4 to 10 seconds for the rival.
- Expected: a short note with a way to close it.
- Actual: the text wraps to seven or more lines, because the warning icon on the left and the close X on the right both keep their width. On i17 the banner is about two thirds of the screen on the lot, about three quarters on My bids. On SE it is almost the whole screen on the lot and only the Bid button peeks out at the bottom. The close X touches the right edge of the screen on SE. It can be closed, so the person is not stuck, which is why this is a should and not a must.
- Severity: should.
- Screenshots: `shots/q2-a11y/se-ax5-outbid-banner-on-lot.png`, `shots/q2-a11y/i17-ax5-outbid-banner-on-lot.png`
- Fixed on `feat/motion`: at the accessibility sizes the banner drops the icon, says "Outbid on <car>. Now <price>." with the full sentence kept for VoiceOver, and puts View and the X on their own line under the text. Checked at AX5 on SE and i17. After: `shots/motion/after-se-ax5-outbid-banner-on-lot.jpg`, `shots/motion/after-ax5-outbid-banner-on-lot.jpg`

**Q2-03 (should). On SE at AX5 the "Upcoming 105" menu label is cut off**
- Device and setting: SE, AX5.
- Steps: Inventory, switch to Upcoming (at AX5 the Live / Upcoming / Ended control becomes a menu).
- Expected: the whole label shows.
- Actual: "Upcoming" and "105" wrap to two lines and the second line ("105") is cut in half by the bottom edge of the header. The menu still works. "Live 30" fits on one line, so the problem only shows for Upcoming and Ended.
- Severity: should.
- Screenshot: `shots/q2-a11y/se-ax5-upcoming-label-clipped.png`

**Q2-04 (should). At AX3 the Condition line is cut off in list rows**
- Device and setting: i17, AX3. Inventory in Comfortable and My bids.
- Expected: the grade shows, as it does at AX5.
- Actual: "Condition: Average (3.0 of 5)" shows as "Condition: Average (..." and in My bids "Condition: Below average (2.6 of 5)" as "Condition: Below av...". The grade number is the part that is lost. At AX5 the same line wraps in full, so the one-line limit is only in force at the sizes below AX5.
- Severity: should. The car name and price are intact, but the grade is real information.
- Screenshots: `shots/q2-a11y/i17-ax3-condition-truncated.png`, `shots/q2-a11y/i17-ax3-mybids-condition-truncated.png`

**Q2-05 (should). Secondary text is about 3.3 to 1 on white**
- Device and setting: SE and iPad in every run, i17 in one of its two default runs (the audit's reports are not steady from run to run), default size, light. Settings sheet (the grey lines under Realistic, Fast, Unreliable and Instant) and the iPad's empty detail pane ("Pick a lot from the list to see its photos, condition and bid."). Measured 3.35 on Settings and 3.23 on the iPad pane. The audit reports them as contrast failures, and the pixels agree.
- Cause: the system secondary label colour on a white card. With Increase Contrast on (i17 run), the audit did not report them.
- Expected: 4.5 to 1 for small text.
- Severity: should. These are explanations of options, so they are meant to be read.
- Screenshot: `shots/q2-a11y/pad-settings-secondary-text.png`

**Q2-06 (should). In dark mode the "Show results" button has white text on light blue, about 2.6 to 1**
- Device and setting: i17 dark, SE and iPad (combined run with dark on). Filters sheet.
- Actual: the filled button is light blue (RGB 90, 162, 255) with white text. The other filled buttons in dark mode (Continue, Retry, Browse inventory, Bid, Place bid, Buy now) use dark text on the same blue. The audit did not report it. I measured it from the screenshot. It stays the same with Increase Contrast on.
- Severity: should. It is the main button of the sheet, but the label is large and bold.
- Screenshot: `shots/q2-a11y/i17-dark-filters-show-results.png`

**Q2-07 (nice). At AX5 the success banner is a third to half of the screen**
- Device and setting: i17 (about a third), SE (more than half), AX5. "Bid placed. You're winning at $7,500." and the Buy now one.
- Actual: the text wraps to six or seven lines. It goes away by itself and the X closes it.
- Severity: nice.
- Screenshots: `shots/q2-a11y/se-ax5-success-banner.png`, `shots/q2-a11y/i17-ax5-success-banner.png`

**Q2-08 (nice). The Bid button on the lot and in the bid sheet stops growing at AX1**
- Device and setting: all, AX3 and AX5.
- Actual: the text around the button is at AX5 and the "Bid $7,500" and "Place bid" buttons stay at the first accessibility size. They are still easy to read and tap (full width, with the label at a large size). It reads as a mismatch rather than a failure, and the code does this on purpose (capped to keep the bar from taking the screen).
- Severity: nice. A design call.
- Screenshot: `shots/q2-a11y/i17-ax5-bid-bar-stays-small.png`

**Q2-09 (nice). Welcome at AX5 breaks "Comfortable" in two and the card sits under the Continue button**
- Device and setting: SE and i17, AX5.
- Actual: "Comfort-able" is hyphenated across two lines, and the Comfortable card is partly behind the pinned Continue button. The Compact card is reached by scrolling.
- Severity: nice.
- Screenshot: `shots/q2-a11y/se-ax5-welcome.png`

**Q2-10 (nice). On SE at AX5 the "Browse inventory" button on the empty My bids screen sits half under the tab bar**
- Device and setting: SE, AX5. My bids with no bids.
- Actual: the button can be tapped (the test finds it tappable without scrolling), but its second line is behind the tab bar until the screen is scrolled. The "Retry" button on "Couldn't load auctions" is below the screen on SE at AX5 and one scroll brings it up.
- Severity: nice.
- Screenshot: `shots/q2-a11y/se-ax5-mybids-empty-button-under-tab-bar.png`

**Q2-11 (nice). The selected filter chip text is 4.4 to 1**
- Device and setting: all three, default size. A selected chip ("Sedan", "Clean title") has white text on the accent blue. The audit reports it as "nearly passed" and the pixels give 4.38 to 1 for 14 point text. The limit is 4.5.
- Severity: nice. A slightly darker blue fixes it.
- Screenshot: `shots/q2-a11y/pad-selected-chip-contrast.png`

**Q2-12 (nice). The search field's clear button is 20 by 20 points**
- Device and setting: all three, default size. Reported by the audit as a hit region that is too small.
- Cause: it is the system search field's own clear button, so the app cannot change it directly.
- Severity: nice.
- Screenshot: `shots/q2-a11y/i17-search-clear-button.png`


### What the audit got wrong

The audit is useful here but its reports needed sorting. On the final default-size runs (i17, SE, iPad) it reported 1,181 issues. What happened to them:
- Reports with no element and a zero-size frame: 702. They cannot be located, measured or fixed. Most are `contrast` reports on text that scrolls under the navigation or tab bar blur and `elementDetection` reports ("text that should be represented using the accessibility..."). The `elementDetection` ones appear on the detail screen from the Condition card on, and on the two Settings confirmations (system alerts). The most likely source on the detail screen is the condition grade ring ("3.0 of 5"): its text is hidden from accessibility on purpose and the same words are in the row's label ("Condition grade: 3.0 of 5. ..."). I could not confirm that. It goes to the VoiceOver walk as something to listen for.
- `textClipped`: 223 reports. The audit's message is "may be clipped at larger Dynamic Type sizes", so it is a prediction, and it counts text that shrinks with `minimumScaleFactor` or wraps as clipped. These are logged and not asserted. Whether text is really cut off is judged from the AX5 walk by eye. At AX5 the countdown, badges, bid amount, empty state text and VIN wrap or fit on i17, SE and iPad. What was really cut off is in Q2-01, Q2-03 and Q2-04.
- `contrast` reports measured under 3.0, or on text in the top or bottom 100 points of a scrolling screen. There the audit's frame is stale or the text sits under the bar blur, and the same text measured fine where it showed in the middle of the screen. Measured ratios between 3.0 and 4.5 in the middle of the screen are real and are in the problems list.
- A disabled control (the Reset button in the filters sheet when nothing is set) measures about 2:1. Disabled controls are not held to the contrast rule, so it is not a problem.

### Looked at and fine

- AX5 on i17, SE and iPad: every car name and price wraps and none is cut off or shrunk. Looked at in the list rows, the detail header, the auction card, the bid sheet amount, the Buy now sheet price (i17) and My bids. The detail screen scrolled to the end at AX5 (specs, VIN, Copy VIN and seller on i17; specs and seller on SE) wraps cleanly and nothing overlaps. Screenshots: `shots/q2-a11y/i17-ax5-inventory-pass.png`, `shots/q2-a11y/pad-ax5-inventory-pass.png`, `shots/q2-a11y/i17-ax5-detail-seller-pass.png`.
- AX5 reachable buttons: the filters sheet (Show results), the Settings rows, the bid sheet (Place bid, Cancel, Try again), the Buy now sheet, Retry on the failed load screen (one scroll on SE), Browse inventory. At AX5 the inventory Filters and Sort move into the toolbar's More menu and the Live / Upcoming / Ended control becomes a menu; both work.
- Extra Small on i17: every screen fits and reads well, and My bids in every state (Needs attention, Winning, Won, Lost or ended) is correct. Screenshot: `shots/q2-a11y/i17-xs-mybids-pass.png`.
- The scripted text growth check passes on all three devices: the countdown, the bid label, a spec label and the VIN each grow by more than 1.6 times from Large to AX5.
- Dark mode (i17, SE and iPad): badges, banners, sheets, the bid bar and the tab bar are readable. Only Q2-06 was found.
- Increase Contrast (i17 with the audit, SE and iPad in the combined run): nothing new appeared. In the i17 Increase Contrast run the audit did not report the Settings secondary text (it did in the default run on SE and iPad); I did not measure the pixels to confirm that it is darker.
- Bold Text (all three): text gets heavier and still fits at Large. Nothing cut off. Screenshot: `shots/q2-a11y/i17-bold-reduce-motion-transparency.png`.
- Reduce Transparency: the tab bar and bid bar stay readable over the photos and the list.
- Reduce Motion: see the note under the table (code read, tests ran with it on).
- System dialogs (the two Settings confirmations and the system alert for the rival switch) draw their own text; the dialog title measures 3.25 to 1 on SE in the iOS grey. I did not file that, it is the system's own style.
- Audit, whole default-size walk: no unexplained issue is left on i17, SE or iPad. What was left is in the problems list or in the section above.
- The Welcome screen, Compact browsing view, both confirmations in Settings, the offline states, the empty and error states and the loading state were walked at the sizes that were run. Not every one was reached everywhere (see below).

### Skipped or not covered

- Mac keyboard-only path (the 10 core flows): not done. The Mac's screen is locked (`IOConsoleLocked = true` in `ioreg`), so UI automation of a Mac app cannot run. Same limit as in Q1. The macOS build of the UI test target still compiles with the new file because the whole class is inside `#if os(iOS)`.
- VoiceOver: not in this step. Things to listen for, from this pass: the unlocated `elementDetection` reports on the detail screen (the condition grade ring) and the system `contrast` ones on the secondary text.
- Reduce Motion: the motion itself was not recorded. Only the code was read and the tests ran with it on.
- Increase Contrast on SE and iPad, Bold Text, Reduce Motion and Reduce Transparency on SE and iPad, and dark mode on SE and iPad were run as one combined run per device, not one switch at a time. A problem that only appears with one switch would still show up, but I could not tell which switch caused it. None appeared.
- XS and AX3 were run on i17 only. The audit was not run at AX5, AX3 or XS: the `dynamicType` audit type is too noisy to use (see above) and the other audit types were run at the default size. Landscape was not run.
- iPad: the two search screens (results for "civic" and "No matches") were not walked. In the filters test the search field did not take keyboard focus on the iPad simulator. Search does work on iPad in the other tests (the outbid test searches for lot B-0040) and those screens show it, so this is a script limit and not an app fault. The filters sheet and the filtered list were walked on iPad.
- Not reached at AX5 on SE: the Buy now sheet and result (my script could not get a lot row after filtering; I did not find out why, and it is not called an app fault) and the offline detail screen and the offline My bids screen (the offline banner covers the list, Q2-01). Those two were reached on i17 AX5 and the Buy now screens at the default size on all three devices.
- Dark mode, Increase Contrast and the combined settings were walked on every screen but my eyes were on about 8 to 16 of the 60 stops per run. The rest ran with no failed step and no unexplained audit report where the audit was on.
- Apple's audit timed out on a few long screens even after retries (in the final full runs: SE inventory-live-comfortable-scrolled and iPad detail-upcoming-scroll1; one stop each). Those stops were not audited in that run and show as expected failures in the test log, not as passes.
- Text under 3 to 1 would not fail the test (see "How it was run"). Q2-06 was found by eye, not by the audit.
- Reports from the audit that have no element and no frame cannot be located, so they could not be judged (see "What the audit got wrong").
