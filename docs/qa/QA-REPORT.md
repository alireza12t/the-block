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
