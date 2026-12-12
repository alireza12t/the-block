# The Block: buyer app plan

Status: **mockups approved by Alireza (2026-12-12). Architecture and task list drafted, waiting for cold review and Alireza's approval.**

## Who the buyer is

A used-car dealer (or their buyer) restocking the lot from other dealers' trade-ins. They buy for resale, so they care about price, condition and risk more than looks. They decide fast and often bid on several cars at once.

There are two kinds, and the app has to work for both without a separate "simple" and "pro" mode:

| | Traditional dealer | Tech-forward dealer |
|---|---|---|
| Habits | Older, prefers a desktop or tablet, dislikes fiddly phone apps | Lives on the phone, doesn't want to miss a lot |
| Needs | Big readable text, plain words, nothing hidden behind gestures, a confirm before money is at stake | Speed, ending-soon first, quick bid steps, an instant "you're outbid", search by VIN or lot |
| How we serve them | A real Mac and iPad layout (not a stretched phone), labels on every button, grade, reserve and title explained in one line, Dynamic Type that never breaks the layout | Default sort "Ending soonest", +$ quick chips, a My bids tab, in-app outbid banner, Mac keyboard shortcuts |

One clean default for everyone. Power features sit one tap away and never in the way.

## Core jobs

1. **Find** cars worth a look: search by make, model, VIN or lot; switch Live / Upcoming / Ended; filter by body style, clean title, buy now available, reserve met or none; sort by ending soonest.
2. **Judge** a car in seconds: status and time left, current bid, reserve status, grade in plain words, title status, damage notes that stand out, then specs, photos, dealer and location.
3. **Bid** safely in two taps: "Bid $X" opens one sheet with the summary, a stepper and +$ chips, and a Confirm button (bids are binding). The result shows right away. Buy now has its own confirm.
4. **Know where I stand**: winning, outbid, won, lost, on the card, on the detail page and in My bids.

## What done looks like (minimum bar)

- Browse and search the 200 vehicles, with filters and sort.
- Detail view with specs, condition, damage notes, selling dealership and photos (clean placeholder while loading and when offline).
- Bid flow with confirm and updated visible state, which persists across launches.
- Works on iPhone (SE to Pro Max), iPad and Mac with one SwiftUI codebase.
- Dark mode, Dynamic Type up to accessibility sizes, VoiceOver labels, color-blind safe status.
- Unit tests for the bid rules and time normalization, one UI test for the bid flow.
- README that gets a reviewer from clone to running in one step.

## What we're not building, and why

- **Seller tools, dealer admin**: the challenge is the buyer side.
- **Checkout, payments, fees, transport**: out of scope per the README. We say fees are not included.
- **Accounts and login**: not required; one local buyer.
- **A backend or real-time multi-user bidding**: frontend only. The JSON is bundled.
- **Proxy / max bidding**: real auctions have it, but it needs a rival bidder model to mean anything. Top of the "more time" list.
- **French**: prices and numbers follow the device locale, so CAD formats correctly in French Canada, but the app text is English only.
- **Push notifications, watchlist sync, soft close**: nice, not core, and soft close rules aren't published by the auctions we looked at.

## Product rules (from research, see [RESEARCH.md](RESEARCH.md))

- **Increment**: a flat $100, the only real OPENLANE step we saw (their "Quick bid +$100"). Bids are whole $100 steps above the current bid. A tiered table is on the "more time" list.
- **Minimum next bid** = current bid + $100, or the starting bid if nobody has bid.
- **No typed amount**: a stepper and +$100 / +$500 / +$1,000 chips only, so a bid can't be below the minimum or off-step.
- **No bids** on upcoming or ended auctions.
- **Reserve**: show only "Reserve met", "Reserve not met" or "No reserve". The amount stays private.
- **Buy now**: fixed price, its own confirm, ends the auction as "Bought". Hidden once the current bid reaches it.
- **Grade in plain words**, matching the data's report wording: 4.0 and up "Good", 3.0 to 3.9 "Average", 2.0 to 2.9 "Below average", under 2.0 "Heavy damage". Not "Clean", which would clash with "Clean title".
- **Ended outcomes**: you won; you were high bidder but reserve not met (seller decides); sold to another buyer; ended with no bids; bought now. The bid button is hidden.
- **Can't bid**: the auction ended while the sheet was open (bid not placed); not open yet (button reads "Opens in 2h 30m").

## Other bidders (decided: simulated rival)

With no backend, nobody else ever bids, so "outbid" and "sold to someone else" could never happen. We add a small simulated rival. It's a pure function of the lot, your bid and the time, not a timer, so a relaunch can't lose its reply: given (lot seed, your bid, when you bid, now) it says whether the rival has answered and with what. It answers a few seconds after your bid, only on some lots, never above a ceiling that stays under the buy now price, and never in the last 30 seconds. Tests cover all of that, and the README says plainly that it's fake. Because it only answers your bids, a "price moved while you were confirming" error can't happen, so we don't build that screen.

## Look and feel: Liquid Glass

The app runs on iOS 18 and macOS 15 and up. On iOS 26 and later it uses Apple's current design (Liquid Glass) and the newer SF Symbols animations; older versions get a plain material and simple symbols, each through one small `#available` modifier. Stock SwiftUI controls get it for free: the tab bar, toolbar buttons (back, sort), `.searchable` on the list, sheets. The tab bar badge shows how many bids need attention. We add glass only to the floating bid bar, which holds buttons only, never status text or prices, and the tab bar hides on the detail screen so the two don't stack. On Mac and iPad the bid sheet is a centered sheet. Content (cards, prices, specs) stays solid so it's always readable. Reduce Transparency and Increase Contrast make the glass solid automatically. Mac keyboard shortcuts: ⌘F to search, Return to open the bid, arrow keys to move through results.

## Time normalization

The data's `auction_start` values have no time zone (2026-03-31 09:00 to 2026-04-06 20:00, all in the past). We parse them with a fixed-format date parser set to America/Toronto, since a standard ISO 8601 parser rejects a string with no zone. The zone barely matters after the shift, but parsing it explicitly avoids a silent failure.

Then a plain shift, no compression: every auction moves by the same offset so the data's middle lands a little before "now", and every auction runs a fixed length. The order and spacing stay real. Exact offset and length are picked in the build task so that some lots are ended, many are live and some are upcoming, and documented in the README.

**Stale demo**: the anchor is saved so bids stay consistent across launches, but a day later everything would be ended. So the app re-anchors on launch when the anchor is older than 12 hours, and "Reset demo auctions" (in the empty state, the Mac menu and My bids) re-times everything and clears your bids. The clock is injected, so tests and the UI test use a fixed time.

## Risks and data facts (from a gap check against the spec)

- **Images**: the placehold.co URLs return SVG by default (checked: `image/svg+xml`), which `AsyncImage` can't draw. Rewrite them to `.png` (checked: `image/png`) and keep a local placeholder for loading and offline.
- **Reviewers need a Mac with Xcode 26 or later** (decision 12: iOS 18 / macOS 15 minimum, newer looks gated). No signing team needed. Screenshots plus a short screen recording as a fallback.
- **UI test** runs with launch arguments: fixed clock, rival off, empty store.
- **Watch / watchlist**: cut. A heart with no list to go to is half a feature.
- **Time**: the data has only `auction_start`, all in the past, no timezone. Duration and timezone are our assumptions. The clock is injected so tests are deterministic.
- **Nullables**: `buy_now_price` null on 161 of 200, `reserve_price` on 60, `current_bid` on 112 (fall back to `starting_bid`). 68 cars have no damage notes and need an empty state. 30 non-clean titles (16 rebuilt, 14 salvage). Provinces are full names; we show the short code in lists.
- **Increments** aren't in the data. Existing bids are all multiples of $100.
- **Submission**: the fork must be public for OPENLANE to read it. The fork README replaces the challenge README and links to the original. Keep docs short, README first.
- **Evaluation** is product thinking, craft, technical quality, judgment (scope for the timebox) and workflow. Stretch work only after the basics.

## Architecture

Small on purpose. Two layers: a pure logic package with no UI, and a SwiftUI app on top.

```
TheBlock.xcodeproj
├── AuctionKit/                  local Swift package, no UI, iOS 18 / macOS 15
│   ├── Sources/AuctionKit/
│   │   ├── Vehicle.swift            Decodable model, PNG image URLs, grade band
│   │   ├── VehicleLoader.swift      reads the bundled vehicles.json
│   │   ├── AuctionSchedule.swift    time normalization: parse, anchor, shift, status
│   │   ├── BidRules.swift           $100 step, minimum next bid, what's allowed
│   │   ├── RivalBidder.swift        the simulated rival, a pure function
│   │   ├── LotState.swift           the bid state machine (derive state from events)
│   │   └── BuyerLedger.swift        the buyer's saved actions + anchor, Codable
│   └── Tests/AuctionKitTests/       unit tests, run with `swift test` in seconds
├── TheBlock/                    multiplatform app target (iPhone, iPad, Mac)
│   ├── App/                     TheBlockApp, Mac menu commands, launch arguments
│   ├── Store/AuctionStore.swift @Observable, @MainActor: the one source of truth for views
│   ├── DesignSystem/            color assets (light, dark), StatusBadge, formatters, glass and symbol-effect modifiers with #available fallbacks
│   ├── Features/Inventory/      list, row, search, Live/Upcoming/Ended switch, filter sheet, sort
│   ├── Features/Detail/         photos, condition, damage, title, specs, seller, bid bar
│   ├── Features/Bidding/        bid sheet, buy now sheet, result and outbid banners
│   ├── Features/MyBids/         needs attention, winning, ended
│   └── Resources/vehicles.json  copied from data/
└── TheBlockUITests/             one UI test: the bid flow
```

### Data model

- `Vehicle`: a straight `Decodable` copy of the JSON (snake_case keys), plus computed helpers: `imageURLs` (placehold.co rewritten to `.png`), `gradeBand` (Good, Average, Below average, Heavy damage), `provinceCode` (ON, BC...), `titleWarning` (rebuilt or salvage).
- `BuyerAction`: what the buyer did. `.bid(vehicleID, amount, at)` or `.buyNow(vehicleID, at)`. Codable.
- `BuyerLedger`: `anchor` (Date) plus `[BuyerAction]`. This is the only thing saved, as one JSON file in Application Support. Prices, rival replies and outcomes are never saved; they're recomputed.

### The bid state machine

The core idea, and the thing to show first in the walkthrough: **lot state is derived, never mutated.**

`LotState.derive(vehicle, window, actions, rival, now) -> LotState` is a pure function. It starts from the seed data (starting bid, current bid, bid count), replays the buyer's actions for that lot in time order, lets the rival answer each buyer bid, and stops at `now`. It returns:

- `phase`: `.upcoming(startsIn)`, `.live(endsIn, endingSoon)`, `.ended(outcome)`
- `currentBid`, `bidCount`, `leader` (`.nobody`, `.buyer`, `.otherDealer`)
- `minimumNextBid`, `reserveStatus` (`.met`, `.notMet`, `.none`), `buyNowAvailable`
- `outcome` when ended: `.won`, `.highBidderReserveNotMet`, `.soldToOther`, `.endedReserveNotMet`, `.noBids`, `.bought`

Placing a bid is a separate check, `BidRules.validate(amount, state, now)`, which returns `.ok` or a reason: `.notOpenYet`, `.ended`, `.belowMinimum`, `.notAStep`, `.alreadyBought`. The store appends the action only when it's `.ok`.

Why this shape: it's easy to test (feed events and a time, check the result), a relaunch can't get out of sync, the rival can't lose a reply, and "Reset demo" is just a new anchor and an empty list.

### The simulated rival

`RivalBidder` is a pure function of (vehicle, the buyer's bid, when it was placed, now). About half the lots, picked by a stable hash of the lot number, have a rival. A rival answers a buyer bid 4 to 10 seconds later (from the same hash) with one $100 step, as long as that stays under its ceiling (below buy now, or a little over the reserve when there's no buy now) and isn't in the last 30 seconds. A launch argument turns it off for the UI test.

### Time normalization

`AuctionSchedule` parses `auction_start` with a fixed-format parser in America/Toronto, then shifts every start by one offset: `anchor - referenceInstant`, where the reference is picked so the mix right after launch is part ended, part live and part upcoming. Every auction runs the same fixed length. Constants and a distribution test (enough lots in each phase at the anchor) live in the task. "Ending soon" means under 5 minutes left. The app re-anchors on launch when the anchor is older than 12 hours. The clock is injected (`now` is a parameter everywhere), so nothing in AuctionKit reads the system time.

### App layer

- `AuctionStore` (`@Observable`, `@MainActor`) loads vehicles once, holds the ledger, and exposes `state(for:)`, `place(bid:)`, `buyNow(_:)`, `resetDemo()`. It saves the ledger after each action.
- Countdowns use `TimelineView` so only the visible rows tick. A once-a-second task in the store notices new rival replies, then posts the outbid banner, the haptic and the VoiceOver announcement once.
- Layout: `TabView` (Inventory, My bids with a badge) on iPhone; `NavigationSplitView` on iPad and Mac. Bid and buy now are sheets (centered on iPad and Mac).
- Newer looks behind one modifier each: `glassBar()` uses `.glassEffect` on iOS/macOS 26 and `.regularMaterial` before; `symbolDraw()` uses Draw On on 26 and a plain symbol before.

### Risky parts, and how we handle them

| Risk | Handling |
|---|---|
| Bid logic edge cases | Pure functions, unit tests first, Opus writes it, Opus reviews it |
| Time normalization vs saved bids | Bids store absolute dates relative to the saved anchor; re-anchor clears bids |
| Images are SVG by default | Rewrite to `.png`; placeholder tile for loading and failure |
| Dynamic Type on dense rows | `ViewThatFits` / stack at accessibility sizes, checked in QA at the largest size |
| Two looks (iOS 18 vs 26+) | Only two small gated modifiers; QA runs both |
| Reviewer can't build | Xcode 26+ stated up front, no signing, a recording and screenshots as fallback |

## Task list

Each task is one branch (`task/N-name`) and one PR into `main` on the fork. A fresh reviewer agent checks every PR; only the lead merges, one at a time, after rebase, build and test. At most 2 build agents at once.

| # | Task | Builder | Reviewer | Depends on | Done when |
|---|---|---|---|---|---|
| 1 | **Scaffold**: Xcode project (iOS 18 / macOS 15, no signing team), AuctionKit package, bundled JSON, `Vehicle` + loader + helpers (PNG URLs, grade band, province code), README "how to run" stub | Sonnet | Sonnet | none | App launches on iPhone sim and Mac showing "200 vehicles"; `swift test` passes decode tests (all 200 decode, nullables handled, PNG rewrite) |
| 2 | **Time normalization**: `AuctionSchedule`, parsing, anchor, shift, fixed length, phases, ending soon, re-anchor rule | Opus | Opus | 1 | Tests: parsing zoneless strings, phase boundaries, ending soon at 5 min, distribution at the anchor, re-anchor after 12 h, all with an injected clock |
| 3 | **Bid engine**: `BidRules`, `LotState.derive`, `RivalBidder`, outcomes, `BuyerLedger` Codable | Opus | Opus | 1 (can run beside 2; takes the time window as input) | Tests: $100 step, minimum next bid with and without bids, can't bid below current / on upcoming / on ended, reserve met / not met / none, buy now ends it and hides at the price, every outcome, rival answers, rival ceiling, no reply in the last 30 s, replay after relaunch gives the same state |
| 4 | **Store and persistence**: `AuctionStore`, ledger file, reset demo, rival-reply watcher, launch arguments (fixed clock, rival off, clean store) | Sonnet | Opus | 2, 3 | Bids survive a relaunch; reset clears them; a store test covers place, outbid and reset |
| 5 | **Design system and inventory**: color assets (light, dark), StatusBadge, formatters (CAD by locale, km, province), `glassBar` and `symbolDraw` modifiers, inventory list, search, Live/Upcoming/Ended switch, filter sheet, sort, empty states | Sonnet | Sonnet | 4 | Matches mockup boards 1 and the token board; search finds by make, model, VIN and lot; previews for light, dark and largest text |
| 6 | **Vehicle detail**: photo carousel with arrows and placeholder, status and price block, condition with grade words, damage notes or "No damage reported", title warning, specs, seller, glass bid bar (buttons only), tab bar hidden | Sonnet | Sonnet | 5 | Matches detail boards; photos fall back to the placeholder offline; VoiceOver reads each section |
| 7 | **Bidding and My bids**: one-step bid sheet (stepper, chips, confirm), buy now sheet, can't-bid states, result and outbid banners, haptics, symbol animations (gated, Reduce Motion), VoiceOver announcements, My bids tab with badge | Sonnet | Opus | 6 | Full bid, outbid and buy now flow works by hand; every ended outcome shows the right copy |
| 8 | **iPad, Mac and accessibility pass**: NavigationSplitView, Mac menu commands and shortcuts, centered sheets, Dynamic Type stacking, VoiceOver labels, adjustable stepper, focus on banners, the bid flow UI test | Sonnet | Sonnet | 7 | UI test passes; Mac app works with keyboard only; largest text has no truncation on the main screens |
| 9 | **Docs, screenshots, CI**: README (per SUBMISSION.md, link to the original challenge), screenshots, WALKTHROUGH-PREP, finish WORKFLOW and DECISIONS, GitHub Actions running `swift test` and an app build | Sonnet (writing), Haiku (screenshot sorting, formatting) | Fable (final review) | 8 | A fresh clone builds from the README alone; CI is green |

Waves: 1, then 2 and 3 together, then 4, 5, 6, 7, 8, 9 in order. Phase 3 (QA on iPhone SE, large iPhone, iPad, Mac, usability pass, your 15-minute test plan) comes after 9.

## Mockups

Design canvas: https://claude.ai/artifact/AcdLq845iawi3fsGtnUt4w (inventory light, dark, filters, large text, detail light and dark, bid flow states, iPad and Mac split view, and a note on the two buyer types). A separate reviewer (Fable) did a UI/UX and accessibility review with measured contrast and color-blind simulation. Fixed from it: Live vs Ending soon was color only (now different fill, lightness, icon and words), two text pairs under 4.5:1, missing bid error states, missing My bids and empty states, missing Buy now confirm, grade wording that contradicted the report text, prototype copy in the UI, touch targets under 44pt, control borders under 3:1, "Raise bid" while already winning, and confirm buttons in the same spot as review (double-tap risk).

Not done yet, honestly:
- Dark mode is drawn for inventory and detail only. The other screens have a dark token board, not drawn screens.
- No offline banner or "submitting" state is drawn. The photo tile doubles as the offline placeholder.
- iPad portrait and a narrow Mac window are not drawn.
- The fixes were not re-reviewed by a second reviewer.

After a look at the real OPENLANE Canada App Store screenshots we added a Live / Upcoming / Ended segmented control on top of the list (they use Upcoming / Active tabs), a watch heart on each card, and kept the one-tap "Bid $X" button that opens the confirm (they have "Quick bid +$100").

Screenshots get exported into `docs/mockups/` once approved.
