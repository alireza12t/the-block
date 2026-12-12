# The Block: buyer app plan

Status: **draft 1, waiting for Alireza's review of the mockups.** Architecture and the task list are a first sketch and get finalized after the mockups are approved and the plan is cold-reviewed.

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

## Architecture (first sketch)

- One Xcode project, one multiplatform SwiftUI app target (iPhone, iPad, Mac). No third-party dependencies.
- A small local Swift package, `AuctionKit`, holds the pure logic: `Vehicle` model, `BidRules` (increments, validation), `AuctionClock` / time normalization, bid state machine. Its tests run with `swift test` on the Mac in seconds, no simulator needed.
- App layer: an `@Observable` store, `NavigationSplitView` for adaptive layout, feature folders for Inventory, Detail, Bidding, My bids.
- Persistence: a small JSON file in Application Support for the buyer's bids and the time anchor. Simpler to explain than SwiftData for this size.
- Risky parts: the bid state machine, time normalization vs persisted bids, Dynamic Type on dense cards, image placeholders offline.

## Task list (first sketch, finalized after review)

1. Scaffold: Xcode project, `AuctionKit` package, bundled JSON, `Vehicle` decoding with tests, CI build.
2. Time normalization and auction status, with tests. (Opus)
3. Bid rules and state machine, with tests. (Opus)
4. Persistence and the app store that ties logic to the UI.
5. Inventory list, search, sort, filters.
6. Vehicle detail with photo carousel and placeholders.
7. Bid sheet, confirm, result states, sticky bid bar, My bids.
8. iPad and Mac split view, keyboard shortcuts, accessibility pass, bid flow UI test.
9. Docs and screenshots.

## Mockups

Design canvas: https://claude.ai/artifact/AcdLq845iawi3fsGtnUt4w (inventory light, dark, filters, large text, detail light and dark, bid flow states, iPad and Mac split view, and a note on the two buyer types). A separate reviewer (Fable) did a UI/UX and accessibility review with measured contrast and color-blind simulation. Fixed from it: Live vs Ending soon was color only (now different fill, lightness, icon and words), two text pairs under 4.5:1, missing bid error states, missing My bids and empty states, missing Buy now confirm, grade wording that contradicted the report text, prototype copy in the UI, touch targets under 44pt, control borders under 3:1, "Raise bid" while already winning, and confirm buttons in the same spot as review (double-tap risk).

Not done yet, honestly:
- Dark mode is drawn for inventory and detail only. The other screens have a dark token board, not drawn screens.
- No offline banner or "submitting" state is drawn. The photo tile doubles as the offline placeholder.
- iPad portrait and a narrow Mac window are not drawn.
- The fixes were not re-reviewed by a second reviewer.

After a look at the real OPENLANE Canada App Store screenshots we added a Live / Upcoming / Ended segmented control on top of the list (they use Upcoming / Active tabs), a watch heart on each card, and kept the one-tap "Bid $X" button that opens the confirm (they have "Quick bid +$100").

Screenshots get exported into `docs/mockups/` once approved.
