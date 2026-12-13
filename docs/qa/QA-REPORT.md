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
- Fixed in PR 23: at the accessibility sizes the status menu has its own label, which wraps and grows the header, so "Upcoming 105" shows in full. Checked on SE 18.6 at AX5. Before and after: `shots/fix-should/q2-03-before-se-ax5-upcoming.png`, `shots/fix-should/q2-03-after-se-ax5-upcoming.png`

**Q2-04 (should). At AX3 the Condition line is cut off in list rows**
- Device and setting: i17, AX3. Inventory in Comfortable and My bids.
- Expected: the grade shows, as it does at AX5.
- Actual: "Condition: Average (3.0 of 5)" shows as "Condition: Average (..." and in My bids "Condition: Below average (2.6 of 5)" as "Condition: Below av...". The grade number is the part that is lost. At AX5 the same line wraps in full, so the one-line limit is only in force at the sizes below AX5.
- Severity: should. The car name and price are intact, but the grade is real information.
- Screenshots: `shots/q2-a11y/i17-ax3-condition-truncated.png`, `shots/q2-a11y/i17-ax3-mybids-condition-truncated.png`
- Fixed in PR 23: the stacked row's detail lines are sized to their full height, so the Condition line wraps with its grade. Checked on i17 26.2 at AX3. Before and after: `shots/fix-should/q2-04-before-i17-ax3-condition.png`, `shots/fix-should/q2-04-after-i17-ax3-condition.png`

**Q2-05 (should). Secondary text is about 3.3 to 1 on white**
- Device and setting: SE and iPad in every run, i17 in one of its two default runs (the audit's reports are not steady from run to run), default size, light. Settings sheet (the grey lines under Realistic, Fast, Unreliable and Instant) and the iPad's empty detail pane ("Pick a lot from the list to see its photos, condition and bid."). Measured 3.35 on Settings and 3.23 on the iPad pane. The audit reports them as contrast failures, and the pixels agree.
- Cause: the system secondary label colour on a white card. With Increase Contrast on (i17 run), the audit did not report them.
- Expected: 4.5 to 1 for small text.
- Severity: should. These are explanations of options, so they are meant to be read.
- Screenshot: `shots/q2-a11y/pad-settings-secondary-text.png`
- Fixed in PR 23: the network summaries in Settings and the iPad's empty detail pane use Ink2 (7.6 to 1 on white, 7.7 to 1 on the dark card). `ColorTokenTests` checks Ink2 on Surface and Background in light and dark. After: `shots/fix-should/q2-05-q3-01-after-i17-settings.png`

**Q2-06 (should). In dark mode the "Show results" button has white text on light blue, about 2.6 to 1**
- Device and setting: i17 dark, SE and iPad (combined run with dark on). Filters sheet.
- Actual: the filled button is light blue (RGB 90, 162, 255) with white text. The other filled buttons in dark mode (Continue, Retry, Browse inventory, Bid, Place bid, Buy now) use dark text on the same blue. The audit did not report it. I measured it from the screenshot. It stays the same with Increase Contrast on.
- Severity: should. It is the main button of the sheet, but the label is large and bold.
- Screenshot: `shots/q2-a11y/i17-dark-filters-show-results.png`
- Fixed in PR 23: "Show results" uses OnAccent like the other filled buttons, so it is black on the light blue in dark mode (8.0 to 1). `ColorTokenTests` checks OnAccent on Accent in light and dark. Before and after: `shots/fix-should/q2-06-before-i17-dark-filters.png`, `shots/fix-should/q2-06-after-i17-dark-filters.png`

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

## Q3 Network and edge cases

Step Q3 of docs/PLAN-PHASE3.md. Build: main at e53e83a, Debug, simulator.

Devices (own simulators, prefix "TheBlock QA A11y"):

| Short name | Device | OS |
|---|---|---|
| i17 | iPhone 17 | iOS 26.2 (primary) |
| SE | iPhone SE (3rd gen) | iOS 18.6 (spot checks of the key offline, bid, rival, persistence cases) |
| iPad | iPad Pro 13-inch | iOS 26.2 (spot checks of offline, Fail next, Reset with a lot open) |

The iPhone 17 simulator with iOS 27.2 is not installed on this Mac (its runtime shows as unavailable), so the primary phone is the iOS 26.2 one.

How it was run:
- Two UI test classes, both iOS only in practice.
  - `TheBlockUITests/Q3NetworkUITests.swift`: 4 committed tests (fixed clock, no waiting for a lot to end, no files outside the app). They pass on all three devices, 3 runs each (numbers below).
  - `TheBlockUITests/Q3ExploreUITests.swift`: the exploration scripts I used for everything else. They are skipped unless the environment variable `Q3_EXPLORE` is set, so they never run in CI. They write screenshots and a notes log to the folder in `Q3_SHOTS_DIR`. Run one with `TEST_RUNNER_Q3_EXPLORE=1 TEST_RUNNER_Q3_SHOTS_DIR=<folder> TEST_RUNNER_Q3_TAG=<device> TEST_RUNNER_Q3_UDID=<udid> TEST_RUNNER_Q3_HOME=$HOME xcodebuild test-without-building ... -only-testing:TheBlockUITests/Q3ExploreUITests/<test>`.
  - `Q3Support.swift` holds the shared steps (Settings switches, Reset, the file helpers).
- Real time was needed for the "a lot ends" cases. `-fixedNow` freezes the clock, so no lot ever ends and no rival ever answers. Those cases run on the live clock: after `-resetLedger`, B-0040, A-0026 and D-0008 all end 3 minutes after launch. For Buy now I wrote a ledger file into the simulator's app folder with an anchor 2 hours in the past, so D-0014 (Hyundai Santa Fe, Buy now $25,500) ends 3 minutes after launch. A simulator test runner can write into the app folder; the helper is `Q3Container` in `Q3Support.swift` and only works on a simulator.
- Long gaps use `-fixedNow` with a different time on each launch and no `-resetLedger`, so the saved ledger is reused. The ledger-file cases write bytes into `ledger-fixedNow.json` before a launch.
- Network profiles: launch argument `-networkProfile`. Cold launches were timed from the moment `launch()` returned to the list showing.
- Every screenshot named below was looked at by eye. Screenshots that show a finding are in `docs/qa/shots/q3-network/`.

"Observed" below means I saw it run. "Code-read" means I read the code and did not run it. "Store level" means the case cannot be reached from the screen, and the existing unit tests in `TheBlockTests/AuctionStoreTests.swift` cover it (I read them; I did not add new ones).

### Pass/fail table

Legend: **P** passed and was looked at. **P\*** passed with the listed finding. **NT** not testable here (reason in the notes). **SL** store level only (see above). **-** not run on that device.

| # | Case | i17 | SE | iPad | Notes |
|---|---|---|---|---|---|
| 1 | Realistic profile: cold load, bids | P\* Q3-01 | - | - | List shows about 1.3 s after launch. 1 of 6 launches failed to load (10% is the setting). 6 of 6 bids placed, answer in 0.9 to 1.6 s. |
| 2 | Fast profile | P | - | - | No failures in 4 launches and 3 bids. Answer in 0.9 to 1.0 s (the 0.6 s spinner hold dominates). |
| 3 | Unreliable profile | P\* Q3-01 | - | - | 3 of 10 launches failed to load, Retry worked each time. 1 of 6 bids failed, Try again worked. Pull to refresh failure shows "Couldn't refresh". |
| 4 | Offline at launch | NT, SL Q3-03 | NT | NT | No launch argument, and the switch is not remembered. Store test `offlineFirstLoadStillShowsTheBundledLots` covers it. |
| 5 | Offline: banners, bid paused, My bids, refresh | P | P | P\* Q3-05 | Banner on list, detail and My bids. "Bidding is paused while you're offline." Bid button off. |
| 6 | Offline mid-bid (connection drops while the bid is on its way) | SL | SL | SL | A request lasts 1.5 s at most and Settings is behind the bid sheet, so it cannot be done from the screen. Store tests `offlineBidFailsAtOnceAndChangesNothing`, `aFailedBidLeavesTheLedgerAlone`. Code-read: the service checks the connection again after its wait. |
| 7 | Back online: state reconciles | P\* Q3-02 | P | P | Banner goes, Bid button comes back, no queued bids exist (a paused bid is simply refused). Refresh on reconnect: failure is silent (code-read). |
| 8 | Slow photos, no layout jump | P (partial) | - | - | Caches cleared, cold launch. Row frames identical at 0, 0.4, 1, 2 and 4 s. Photos arrived in under half a second, so a slow load was not seen. |
| 9 | Failed photos: placeholder, retry | NT Q3-04 | NT | NT | The photos are real placehold.co URLs and I did not cut the Mac's network. Code-read only. |
| 10 | Reset while a bid is in flight | SL | SL | SL | The sheet cannot be closed while sending (I tried a swipe: it stayed) and Settings is behind it. Store test `aBidInFlightDuringAResetIsRefusedAndNothingIsSaved`. |
| 11 | Reset with the bid sheet open | NT | NT | NT | Not reachable on iPhone or iPad (Settings sits behind the modal sheet). The Mac has a Reset menu item, not tested (Mac UI automation did not start). |
| 12 | Reset after an outbid: banner and badge clear | P | P | - | Outbid banner gone, My bids empty. |
| 13 | Reset with a lot open (winning banner) | - | - | P | Banner gone, Bid button back. |
| 14 | Re-anchor, partial gap (+5 min, +2 h 30) | P | - | - | Lots end, My bids shows Won, Bought and Lost or ended correctly. |
| 15 | Re-anchor, full gap (+5 days, then clock back) | P | - | - | "Auctions restarted. Your earlier bids were cleared." and "Auctions restarted." |
| 16 | Clock moved back 1 hour | P\* Q3-06 | - | - | Bids placed "in the future" are hidden until the clock catches up. |
| 17 | Lot ends while the bid sheet is open | P | - | - | Sheet shows "This auction has ended. Bids can't be placed.", "Closed", Place bid off, 177 s after launch. |
| 18 | Lot ends while the Buy now sheet is open | P | - | - | "This auction has ended. Buy now is closed.", confirm off. |
| 19 | Bid sent in the last second | P | - | - | Tapped at 176.7 s: "The auction ended before your bid arrived. Your bid wasn't placed." Nothing saved. |
| 20 | Winning lot ends | P | - | - | "You won at $29,000", the "You're winning" banner is gone, My bids shows Won. |
| 21 | Rival on: B-0040 answers, banner, bid again | P | P | - | Outbid banner 3 to 4 s after the bid is accepted. Current bid $29,100, button "Place a bid of $29,200". |
| 22 | Rival toggled off then on mid-auction | P | P | - | Dialog asks first, restart clears bids, no outbid in 14 s with it off, On again restarts. No stale banner. |
| 23 | Fail the next request: bid | P | P | P | Message, Try again works, My bids empty after a failed bid. |
| 24 | Fail the next request: Buy now | P | P | - | Message "Your purchase wasn't placed.", button reads Try again, second try buys. |
| 25 | Simulate offline switch | P | P | P | Both directions. |
| 26 | Both switches together | P | - | - | Armed failure survives the offline time, so the first bid after going online fails. By design (see notes). |
| 27 | Switches after relaunch | P | - | - | Neither switch is remembered. |
| 28 | Kill and relaunch after bid and Buy now | P | P | - | Both still in My bids, ledger file matches. |
| 29 | Kill while "Placing bid..." is held | P | - | - | The accepted bid is saved and shows after relaunch. |
| 30 | Kill with the request still on its way | P | - | - | Nothing saved, nothing shown, consistent. |
| 31 | Damaged ledger: garbage, empty, truncated, wrong shape, array, null anchor, text anchor | P | P | - | Moved aside as `ledger-damaged-<time>.json` with identical bytes, notice shown, app runs on a fresh ledger. |
| 32 | Future-schema ledger (version 2) | P\* Q3-07 | P | - | Moved aside, not crashing. Notice wording only. |
| 33 | Odd but valid ledgers (unknown lot, negative amount, no rival field, negative version) | P | P | - | Read without a notice. Odd actions are skipped by the replay. |
| 34 | Unreadable ledger file (permissions 000) | P | - | - | Left alone, notice "couldn't be opened ... won't be saved". |

Committed test runs (`Q3NetworkUITests`, 4 tests, each run 3 times on the final code): i17 12 of 12 passed, SE 12 of 12 passed, iPad 12 of 12 passed. Unit tests (`TheBlockTests`, 181 tests in 16 suites, run on i17): all passed. Earlier runs on SE and iPad failed because of my own test steps (a row that was not on screen, and a different row structure on iPad); they were fixed in the test, not in the app.

### Problems

Counts: 0 must, 1 should, 6 nice. 7 in total.

**Q3-01 (should). A first-time reviewer can land on "Couldn't load auctions", and the Unreliable choice sticks for good**
- Device: i17, SE. Observed on i17.
- Steps: launch with the default Realistic profile a few times. Or pick Unreliable in Settings, close the app, open it again with no launch argument.
- Expected: the first screen of the demo is the list. Anything that makes requests fail on purpose is easy to see and easy to turn off.
- Actual: Realistic fails the first load on about one launch in ten (1 of 6 observed), and Unreliable on one in three (3 of 10 observed). The error screen has a Retry button and says nothing about the setting, and the Retry usually works. The Unreliable choice is saved, so it comes back on every launch (observed: Unreliable still ticked after a relaunch). "Reset demo auctions" does not put it back (code-read: `resetDemo` never touches the saved profile). Someone who tried Unreliable once keeps seeing random failures, with no hint why.
- Severity: should. It is the simulated network doing its job, but a reviewer's first launch has about a 10% chance of showing an error.
- Screenshots: `shots/q3-network/i17-load-failed-on-launch.png`, `shots/q3-network/i17-unreliable-remembered.png`.
- Fixed in PR 23: the first inventory load of a launch never takes the simulated network's random failure (it still waits, and still fails when offline), so the demo opens on the list with any profile. Later loads, refreshes and bids fail as before, and `-failFirstLoads` still forces the error screen. "Reset demo auctions" now also puts the network back to the default (the launch argument's profile, or Realistic) and forgets the saved choice; switching Other bidders leaves it. Tests: `aSparedFirstLoadNeverFailsAtRandom`, `theFirstLoadIsSparedTheRandomFailure`, `resetPutsTheNetworkProfileBack`. After: `shots/fix-should/q2-05-q3-01-after-i17-settings.png` (the reset footer)

**Q3-02 (nice). A refresh that fails after the connection comes back says nothing (code-read)**
- Device: all. Not run, read from the code.
- Steps: be offline, go back online while the network profile is Realistic or Unreliable (10% and 33% failure for the inventory load).
- Expected: the same "Couldn't refresh. Showing the last loaded auctions." as after a pull to refresh.
- Actual: the reconnect refresh sets `store.refreshError`, and the only code that reads it runs after a pull to refresh (`InventoryView`, `MyBidsView`). On reconnect a failure leaves the old list with no message. The list is the bundled file, so nothing visible goes wrong, but the app does not say the refresh failed.
- Severity: nice.

**Q3-03 (nice). Offline cannot be shown at launch, and "Simulate offline" does not touch photos**
- Device: all.
- Steps: look for a way to start the app offline; turn on Simulate offline and look at photos on a cold cache.
- Expected: flow 9 of the plan ("offline banner, bidding paused, photo placeholders, back online refreshes") can be shown end to end.
- Actual: there is no launch argument for offline and the switch resets on every launch, so the offline-first-launch path (bundled lots) can only be reached in unit tests. The switch only changes the store's own idea of the connection; photos still come from the real network (`ImagePipeline` never reads it), so with Simulate offline on, photos still load (code-read, and seen with a warm cache). Placeholders offline are only seen when the Mac itself is offline.
- Severity: nice. A `-simulateOffline` launch argument, and photo loads that obey the switch, would let a reviewer see all of it.

**Q3-04 (nice). A photo that failed while online does not try again by itself (code-read)**
- Device: all. Not run: the photos are real placehold.co addresses and I did not cut the Mac's network.
- Expected: placeholder, then a retry (automatic, or a tap).
- Actual: `VehiclePhoto` keeps the placeholder after a failure. It loads again only when `reloadToken` changes, which only happens when the connection goes from offline to online, or when the row or page is built again (scrolling away and back in the list). There is no "tap to retry" on the detail gallery. The placeholder is a fixed-size tile, so there is no layout jump (also seen: row frames did not move when photos arrived).
- Severity: nice.

**Q3-05 (nice). On iPad the offline message shows three times**
- Device: iPad (iOS 26.2). On iPhone the detail screen shows two.
- Steps: Simulate offline on, open a lot.
- Expected: one clear message.
- Actual: the same sentence in the list column, again at the top of the detail, and "Bidding is paused while you're offline." on a card over the bottom of the page, which covers the first line of the section below. 
- Severity: nice.
- Screenshot: `shots/q3-network/ipad-offline-three-messages.png`.

**Q3-06 (nice). If the clock moves back, bids placed earlier disappear until it catches up**
- Device: i17 (`-fixedNow` one hour before the saved bids).
- Steps: place bids, quit, relaunch with a clock one hour earlier, open My bids.
- Expected: the bids are still listed (they are in the ledger file).
- Actual: My bids is empty and the lots show no bids. The replay ignores any action dated after "now". They return once the clock passes them. A real device rarely goes back by more than a second or two, so this is small.
- Severity: nice.
- Screenshot: `shots/q3-network/i17-clock-back-1h-my-bids-empty.png`.

**Q3-07 (nice). A ledger from a newer app is described as "cleared"**
- Device: i17, SE.
- Steps: put a ledger with `"schemaVersion": 2` in place, launch.
- Expected: a notice that says the saved bids are from a newer version.
- Actual: the file is moved aside correctly (bytes identical, no crash), but the notice is the same as for a broken file: "Your saved bids couldn't be read, so they were cleared." They are not cleared, they are kept in `ledger-damaged-<time>.json`, and a newer app would not look at that file. A file with a negative schema version is accepted without a notice.
- Severity: nice.
- Screenshot: `shots/q3-network/i17-future-ledger-notice.png`.

### Looked at and fine

- All three profiles behave as written in `NetworkProfile`: failure rates and waits matched the settings over the runs above.
- The error state: "Couldn't load auctions" with Retry, and "Couldn't refresh" after a pull. Both are plain and the buttons work.
- A failed bid or Buy now: message, Try again, nothing saved (My bids empty), banner and bar unchanged, on all three devices.
- Offline: banner on list, detail and My bids; the bid button is off with a reason; the banner goes when the switch is off and the Bid button comes back. A bid placed before going offline stays in My bids while offline.
- The sheets when a lot ends under them: the Bid sheet and the Buy now sheet both change to a closed message with the confirm button off. A bid sent in the last second gets "The auction ended before your bid arrived" and nothing is saved.
- A winning lot at the close: "You won", the winning banner goes, My bids moves it to Won.
- Rival: replies 4 to 10 s after a bid is accepted, once per bid, the outbid banner shows once, turning the setting off or on asks first and restarts cleanly.
- Persistence: the ledger survives a kill at three moments. A damaged file is never deleted or overwritten: it is renamed with its original bytes, and an unreadable file is left where it is.
- A long gap: lots that ended show as Won or Bought or Lost or ended in My bids; after more than about 4.3 days with no live lot the demo restarts with a notice. That also clears bids and purchases, and the notice says so (product choice, not filed).
- Photos: no layout jump. Row frames did not change while photos arrived on a cold cache.

### Skipped or not covered

- Offline at launch and offline mid-bid: not reachable from the screen (see the table). Covered at store level only.
- Failed and slow photos: needs a way to block or slow one host. I did not cut the Mac's network, edit hosts or change proxy settings. Code-read only (Q3-03, Q3-04).
- The Mac: not run. The Mac build compiles with the new tests, but the macOS UI test runner stopped at "Timed out while enabling automation mode". The Mac's Reset menu with a bid sheet open and Settings as its own window are untested. (`IOConsoleLocked` was "No" this time, so it is the automation permission, not a locked screen.)
- Rival on iPad, SE re-anchor and gap cases, long-gap and lot-ends cases on SE and iPad: run on i17 only (each of the live-clock ones takes 3 minutes of real time).
- Reset demo while a bid is on its way, and Reset with the bid sheet open: not reachable on iPhone or iPad (see rows 10 and 11).
- Dark mode, text sizes and rotation: other steps.
- Timing numbers are simulator numbers: the profile waits are measured from the test runner and include its own overhead.

## QMotion: motion and loading

Step: QA of the eight motion and loading ideas from PR 18. Build: main at a4e5380, Debug, simulator. No app code was changed.

### Devices

| Device | OS | Notes |
|---|---|---|
| iPhone 17 | iOS 26.2 | Liquid Glass |
| iPhone SE (3rd gen) | iOS 18.6 | no glass |
| iPad Pro 13 inch (M5) | iOS 26.2 | split view |

### How it was run

- One exploration class, `TheBlockUITests/QMotionExploreUITests.swift`, skipped unless `QMOTION_EXPLORE` is set. It walks skeleton, list, search, bid (rival on, slow send), offline, `-failFirstLoads`, `-failPhotos` and a reserve lot, saving a still at each step. Plus a 4 minute real clock run for the ring and the updates pill, and `-networkProfile` cold launches.
- Conditions were set with `simctl` (Reduce Motion, content size AX3 and AX5, dark, Increase Contrast). Each one's effect was logged by the test at start and confirmed.
- Stills cannot show motion. I made short videos of the default sweep and clock run on i17 and SE, and cut frames. Motion quality is judged from frames only.
- Full UI suite: SE 18.6 74 tests, 45 skipped, 1 failed (`BidFlowUITests.testBidScreensPassAccessibilityAudit`, Contrast, already failing on main). i17 75 tests, 46 skipped, 1 failed once (`AccessibilityAuditUITests.testMyBidsInEveryState`, a tap not found); it passed on two reruns, so treated as flaky. 0 new failures.

### Coverage (P pass, F finding, NC not checked)

| Idea | Default | Reduce Motion | AX3 | AX5 | Dark | Contrast | VoiceOver |
|---|---|---|---|---|---|---|---|
| 1 Odometer price roll | P | P | P (tag hidden by design) | P | P | P | NC (labels only) |
| 2 Bid button is the status | P | P | P | F QM-06 | P | P | labels read, NC spoken |
| 3 Reserve lock | P | P | P | P | P | P | NC (haptic, announcement) |
| 4 Countdown ring | P | P | P | P | P | P | labels P |
| 5 Skeleton | F QM-03 | P (static) | P | P | F QM-04 | P | NC |
| 6 Chips and zoom | P | P | P | P | P (light chips glare) | P | NC |
| 7 Updates pill | P | NC | NC | NC | NC | NC | label P |
| 8 Offline, retry, empty | F QM-01 QM-02 | P | P | F QM-05 | P | P | NC |

Columns above hold on i17 and SE. iPad ran the sweep in default, Reduce Motion, AX3, AX5, dark and Increase Contrast with no new problems; the iPad AX5 sweep (`shots/qmotion/pad-ax5-sheet.jpg`) looked right. Pill: i17, SE and iPad default only (4 minute clock). Network: `-failFirstLoads 2` recovers by itself on i17, SE and iPad; `-failFirstLoads 5` stops after 4 tries and manual Retry works (SE); `-failPhotos` shows the photo unavailable card and Retry photo (all). Profiles (i17, cold launches): Fast list in 0.2 s, 3 of 3. Realistic 1 of 5 launches showed the failed screen (list back after 4.7 s by itself). Unreliable 3 of 8 showed it (list back after 4 to 10 s by itself).

### Problems

Counts: 0 must, 1 should, 5 nice.

**QM-01 (should). On the offline lot, the "Bidding is paused" card covers the badge and countdown**
- Device: SE 18.6, default (also dark and Reduce Motion).
- Steps: Settings, simulate offline, open a live lot.
- Expected: the status badge and "Ends in" stay readable.
- Actual: at scroll top the floating card sits on the ENDING SOON badge and the countdown.
- Severity: should. The user is offline and cannot bid, but the clock is the one thing they still want.
- Screenshots: `shots/qmotion/se-default-14-offline-detail.png`.
- Fixed in PR 23: when the bid bar already says bidding is paused, the offline banner moves from above the photo to under the auction card, so on SE the badge and countdown sit clear of the bar at scroll top. Lots with no offline note in the bar keep the banner at the top. Before and after: `shots/fix-should/qm-01-before-se-offline-detail.png`, `shots/fix-should/qm-01-after-se-offline-detail.png`

**QM-02 (nice). Manual Retry taps use up the automatic tries, and the user can see it**
- Device: SE 18.6 (store logic, same on all).
- Steps: `-failFirstLoads 9`. Tap Retry now three times quickly.
- Expected: the automatic tries (2, 4, 8, 16 s) are about waiting, not tapping.
- Actual: each failed manual try counts. The wait after the second tap is 16 s, and after the third the screen says "It stopped trying by itself." after about 8 s.
- Severity: nice. A user who taps gets less help, not more.
- Notes: `shots/qmotion/se-testManualRetryCountsTowardAutoRetries-notes.log`.
- Fixed in PR 23: a tap on Retry now takes the place of the automatic try it cancelled, so the wait after a failed tap stays the same and the four automatic tries are only used by waiting. "It stopped trying by itself" shows only once those four are used. Test: `retryTapsDoNotUseUpTheAutomaticTries`.

**QM-03 (nice). The skeleton leaves out the search field, the segments and the Filters row**
- Device: i17, SE (iPad shows its own placeholder).
- Steps: launch with the realistic profile.
- Expected: the rows do not move when data lands.
- Actual: the first row jumps down about 250 pt.
- Severity: nice.
- Screenshots: `shots/qmotion/i17-default-02-skeleton-700ms.png`, `i17-default-03-list.png`.

**QM-04 (nice). In dark mode the headlight sweep is harsh**
- Device: i17, SE.
- Actual: the band is near white on the dark blocks and has a hard diagonal top edge.
- Severity: nice.
- Screenshots: `shots/qmotion/i17-dark-01-skeleton-100ms.png`.

**QM-05 (nice). SE at AX5: Retry now is below the fold on a failed first load**
- Device: SE 18.6, AX5.
- Actual: title and message fill the screen. Retry now is not hittable until one drag up (then it is).
- Severity: nice.
- Screenshots: `shots/qmotion/se-ax5-17-load-failed-1.png`.

**QM-06 (nice). At AX5 the bid sheet clips the +$100 chip behind the confirm button**
- Device: i17 AX5 (seen on the iPad AX5 and i17 contact sheets too).
- Severity: nice. Matches Q2-08 in spirit.
- Screenshots: `shots/qmotion/i17-ax5-06-bid-sheet.png`.

### Risks asked about

1. SE 18.6 search with filters: no problem. With two filters the field is visible without a pull, and `testSearchAndFilters` passes. See `se-testSearchPullDownWithFilters-41-filtered-list.png`.
2. Manual Retry counts toward the 4 tries and is visible: QM-02.
3. Banner-pushed lot, then My bids, then Back: not reachable by UI, because the tab bar is hidden on a pushed lot on iPhone. Code read: one `openedFromBanner` set keyed by lot id is shared by both stacks and cleared by a row tap. After Back the reachable flow showed no problem in stills.
4. Jank: not measured. No frame-time tool was used; stills and two videos only.
5. `testBidScreensPassAccessibilityAudit` on SE: the Contrast hits are on text that sits under the bid bar or the nav bar ("No reserve", "The highest bid wins...", "ENDING SOON" at the top edge). Elements clear of the bars pass. It looks like the audit sampling the bar material, not a real contrast problem, but I did not measure it by hand.

### Looked at and fine

- Odometer roll, "+$100 · just now" tag, outbid banner, bid button states (Place, Placing, You're winning) and its Reduce Motion crossfade.
- Reserve lock: label changes from "Reserve not met yet" to "Reserve met: this car will sell".
- Ring labels step "Ends in 2 minutes", "1 minute", "30 seconds"; no flashing in the frames.
- Updates pill: "3 updates waiting. Show them"; rows hold order; scrolling to the top clears it and applies. Counts in the segments update at once.
- Auto retry: 2, 4, 8, 16 s then stop; "Retrying in N s" in text with no ring under Reduce Motion.
- Zoom from the list and chips: no wrong-source frame seen.

### Could not verify

- Haptics, and any spoken VoiceOver output or announcements ("List updated", "Reserve met", countdown). Only accessibility labels were read.
- The "Still loading" note after 3 s: no launch flag can hold a load that long (realistic is 0.6 to 2 s). Code read only.
- Smoothness, dropped frames and CPU: not measured.
- Risk 3 by UI (unreachable).
- Pill on Reduce Motion, text sizes, dark and contrast: not run (clock run is default only).
- On iPad the pill rows list came back empty from the test query (cells, not buttons); the pill itself was found and cleared.
