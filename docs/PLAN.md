# The Block: buyer app plan

Status: **plan approved by Alireza (2026-12-12). Phase 2 (build) in progress.**

## Who the buyer is

A used-car dealer (or their buyer) restocking the lot from other dealers' trade-ins. They buy for resale, so they care about price, condition and risk more than looks. They decide fast and often bid on several cars at once.

There are two kinds, and the app has to work for both. It stays one app (no separate "simple" and "pro" apps), with one choice the buyer makes on first launch:

| | Traditional dealer | Tech-forward dealer |
|---|---|---|
| Habits | Older, prefers a desktop or tablet, dislikes fiddly phone apps | Lives on the phone, doesn't want to miss a lot |
| Needs | Big readable text, plain words, nothing hidden behind gestures, a confirm before money is at stake | Speed, ending-soon first, quick bid steps, an instant "you're outbid", search by VIN or lot |
| How we serve them | A real Mac and iPad layout (not a stretched phone), labels on every button, grade, reserve and title explained in one line, Dynamic Type that never breaks the layout | Default sort "Ending soonest", +$ quick chips, a My bids tab, in-app outbid banner, Mac keyboard shortcuts |

One clean default for everyone. Power features sit one tap away and never in the way.

**Browsing view (Alireza's call).** A one-time welcome screen asks "How would you like to see cars?": **Comfortable** (preselected; big photo rows, about 1.5 cars per screen, every term spelled out: "Current bid", "Condition: Below average (2.0 of 5)", "Reserve met: this car will sell") or **Compact** (thumbnail rows, about 6 cars per screen, short forms: "246k km · ON · 2.0 Below avg"). Settings changes it any time (gear on iPhone and iPad, ⌘, on Mac). Only the Inventory and My bids rows change. Bidding, prices, alerts, confirm steps and VoiceOver labels (always full words) are the same in both, and at accessibility text sizes both use the same stacked row. Settings also holds "Reset demo auctions" and "Show welcome screen again". Launch arguments `-skipOnboarding` and `-browsingView compact|comfortable` keep UI tests and screenshots deterministic.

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

The data's `auction_start` values have no time zone (2026-03-31 09:00 to 2026-04-06 20:00, all in the past, always on the hour). We parse them with a fixed-format parser set to America/Toronto, since a standard ISO 8601 parser rejects a string with no zone.

Then a plain shift: every start moves by `anchor - reference`, where **reference = 2026-04-03 12:57 Toronto** and the anchor is the moment of first launch. **Every auction runs 24 hours.** Measured on the data, right after launch: **65 ended, 30 live, 105 upcoming, and 3 end within 10 minutes**, so the demo shows endings straight away. The last auction ends about 4 days 7 hours after the anchor.

**Re-anchor rule**: on launch, if no lot is live any more, the app re-anchors and clears bids (they're all on ended lots by then), with a one-line notice. "Reset demo auctions" does the same on demand, from Settings and the empty state (with a confirm). The clock is injected everywhere, so tests and the UI test use a fixed time.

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
│   │   ├── VehicleLoader.swift      decodes vehicles.json from Data
│   │   ├── Resources/vehicles.json  bundled with the package, so `swift test` sees it too
│   │   ├── InventoryQuery.swift     search, filter, sort (pure)
│   │   ├── AuctionSchedule.swift    time normalization: parse, anchor, shift, status
│   │   ├── BidRules.swift           $100 step, minimum next bid, what's allowed
│   │   ├── RivalBidder.swift        the simulated rival, a pure function
│   │   ├── LotState.swift           the bid state machine (derive state from events)
│   │   ├── BuyerLedger.swift        the buyer's saved actions + anchor, Codable
│   │   ├── AuctionService.swift     protocol + SimulatedAuctionService (random delay, occasional failure)
│   │   └── AuctionBackend.swift     actor: the pretend server's ledger, judged and saved on arrival
│   └── Tests/AuctionKitTests/       unit tests, run with `swift test` in seconds
├── TheBlock/                    multiplatform app target (iPhone, iPad, Mac)
│   ├── App/                     TheBlockApp, Mac menu commands, launch arguments
│   ├── Store/AuctionStore.swift @Observable, @MainActor: the one source of truth for views
│   ├── DesignSystem/            color assets (light, dark), StatusBadge, formatters, glass and symbol-effect modifiers with #available fallbacks
│   ├── Features/Inventory/      list, row, search, Live/Upcoming/Ended switch, filter sheet, sort
│   ├── Features/Detail/         photos, condition, damage, title, specs, seller, bid bar
│   ├── Features/Bidding/        bid sheet, buy now sheet, result and outbid banners
│   ├── Features/MyBids/         needs attention, winning, ended
└── TheBlockUITests/             one UI test: the bid flow
```

### Data model

- `Vehicle`: a straight `Decodable` copy of the JSON (snake_case keys), plus computed helpers: `imageURLs` (placehold.co rewritten to `.png`), `gradeBand` (Good, Average, Below average, Heavy damage), `provinceCode` (ON, BC...), `titleWarning` (rebuilt or salvage).
- `BuyerAction`: what the buyer did. `.bid(vehicleID, amount, at)` or `.buyNow(vehicleID, at)`. Codable.
- `BuyerLedger`: `anchor` (Date) plus `[BuyerAction]`. This is the only thing saved, as one JSON file in Application Support. Prices, rival replies and outcomes are never saved; they're recomputed.

### The bid state machine

The core idea, and the thing to show first in the walkthrough: **lot state is derived, never mutated.**

`LotState.derive(vehicle, window, actions, rival, now) -> LotState` is a pure function. It starts from the seed data (starting bid, current bid, bid count), replays the buyer's actions for that lot in time order, lets the rival answer each buyer bid, and stops at `now`. It returns:

- `phase`: `.upcoming(startsAt)`, `.live(endsAt, endingSoon)`, `.ended(outcome)`. Absolute dates, so the state doesn't change every second.
- `currentBid`, `bidCount`, `leader` (`.nobody`, `.buyer`, `.otherDealer`), `buyerHighestBid`, `buyerInvolved` (bid or bought, for My bids)
- `minimumNextBid`, `reserveStatus` (`.met`, `.notMet`, `.noReserve`), `buyNowAvailable`
- `outcome` when ended: `.won`, `.wonByBuyNow`, `.reserveNotMet` (you were high, below reserve), `.lostToHigherBid` (you bid, another dealer was high), `.soldToOther` and `.endedReserveNotMet` (you never bid), `.endedNoBids`

Placing a bid is a separate check, `BidRules.validate(amount, state, now)`, which returns `.ok` or a reason: `.notOpenYet`, `.ended`, `.belowMinimum`, `.notAStep`, `.alreadyLeading`, `.atOrAboveBuyNow` (use Buy now instead), `.alreadyBought`. `BidRules.validateBuyNow(state, now)` does the same for Buy now. The store appends the action only when it's `.ok`, stamped with the same `now` it validated against. A rival reply at the same instant as a buyer action replays first. More rules: you can't bid while you're the high bidder; Buy now only while live; on upcoming lots the seed current bid shows as "pre-bids"; a bid placed before the rival answers is just the next event in the replay.

Why this shape: it's easy to test (feed events and a time, check the result), a relaunch can't get out of sync, the rival can't lose a reply, and "Reset demo" is just a new anchor and an empty list.

### The simulated rival

`RivalBidder` is a pure function of (vehicle, the buyer's bid, when it was placed, now). It uses an explicit stable hash of the vehicle id (FNV-1a, not Swift's `Hasher`, which changes every launch), checked with golden-value tests. About half the lots have a rival (107 of 200). It answers a buyer bid 4 to 10 seconds later with one $100 step, never in the last 30 seconds, and never above its ceiling: the reserve plus 5 to 10% when there is one, else (45 lots have no reserve and no buy now) the seed current or starting bid plus 10 to 20%, and on buy now lots never more than $100 under buy now. A launch argument turns it off for the UI test.

### Time normalization

`AuctionSchedule` parses `auction_start` with a fixed-format parser in America/Toronto, then shifts every start by one offset: `anchor - reference`, with reference 2026-04-03 12:57 Toronto and a 24 hour length (see Time normalization above for the measured mix). "Ending soon" means under 5 minutes left. On launch it re-anchors only when no lot is live. The clock is injected (`now` is a parameter everywhere), so nothing in AuctionKit reads the system time.

### App layer

- `AuctionBackend` (an actor in AuctionKit) is the pretend server's side: it owns the ledger, judges each request when it arrives, writes the ledger to disk before accepting a change (off the main actor), handles the re-anchor and reset, and refuses a request sent before a reset. The simulated service talks to it.
- `AuctionStore` (`@Observable`, `@MainActor`) loads vehicles, mirrors the backend's ledger snapshots, and exposes `state(for:)`, `placeBid`, `buyNow`, `resetDemo()`. It publishes `listFacts` (phase, window, Buy now, reserve per lot) and `listPrices`, which change only when the list's membership or order can, so the inventory list never reads all 200 lot states.
- The "Other bidders" setting is saved in the ledger and changes only through `resetDemo(rivalEnabled:)`, behind a confirmation: rival replies are replayed, not saved, so switching it with bids on the books would rewrite their history. The Settings value is only the default for a fresh ledger.
- The store owns `now` (from the injected clock) and updates it once a second; only the small countdown views read `store.now` (so the tick doesn't redraw whole rows), instead of `TimelineView`, so a fixed clock in tests freezes everything consistently. Each tick the store diffs lot states in memory: a lot newly outbid posts the banner, haptic and VoiceOver announcement once (never at launch), and lots that change phase move between the Live / Upcoming / Ended lists.
- Search, filter and sort are a pure `InventoryQuery` in AuctionKit, with tests. Search covers the selected Live / Upcoming / Ended list; when it's empty, the empty state offers the other two.
- The ledger file creates its folder, and a damaged file is set aside and replaced with an empty ledger instead of crashing.
- `BrowsingView` (`comfortable` / `compact`) and `hasSeenWelcome` live in `@AppStorage`, overridable by launch arguments. Row views switch on it; nothing else reads it.
- Layout: `TabView` (Inventory, My bids with a badge) on iPhone; `NavigationSplitView` on iPad and Mac. Bid and buy now are sheets (centered on iPad and Mac).
- Newer looks behind one modifier each: `glassBar()` uses `.glassEffect` on iOS/macOS 26 and `.regularMaterial` before; `symbolDraw()` uses Draw On on 26 and a plain symbol before.

### Simulated network (Alireza's request)

There's no real server, but the app should feel like it has one. Every call goes through an `AuctionService` protocol: `loadInventory()`, `placeBid(lot, amount)`, `buyNow(lot)`. `SimulatedAuctionService` waits a random, non-fixed time and sometimes fails:

| Call | Delay | Failure rate (Realistic) |
|---|---|---|
| Load inventory | 0.6 to 2.0 s | about 1 in 10 |
| Place bid, buy now | 0.4 to 1.5 s | about 1 in 12 |

- The delay and the failure come from an injected random source, so tests use a seeded one (or zero delay, no failures) and are deterministic.
- The server rules run when the request "arrives", after the delay, against the state at that moment. So a bid can come back "The auction ended before your bid arrived" or "Another bidder got there first. The new minimum is $X" (the rival bid during the wait). Both are normal `BidRules` reasons, no new screens.
- A failed bid never adds an action to the ledger. The message says plainly: "Couldn't reach the auction. Your bid wasn't placed." with Try again.
- Network profile in Settings: **Realistic** (default: delays and occasional failures), **Fast** (short delays, no failures, for demos), **Unreliable** (failures about 1 in 3, to show the error states). Launch argument `-networkProfile instant|realistic|unreliable`; UI tests use `instant`.
- UI states: inventory shows skeleton rows while loading, a full-screen error with Retry if the first load fails, and pull to refresh. The bid sheet's confirm button becomes a spinner with "Placing bid…", the sheet can't be dismissed while it's in flight, and a failure shows an inline error with Try again. Buy now works the same. VoiceOver announces "Placing bid", then the result.

### Offline and caching

- `NetworkMonitor` wraps `NWPathMonitor` (Apple's Network framework, no dependency) and publishes online / offline to the store.
- Offline banner at the top of Inventory, Detail and My bids: "You're offline. Showing the last loaded auctions. Bidding is paused." VoiceOver announces it once when it appears and when the connection is back.
- When the device is offline, the simulated service fails straight away with `.offline` (no fake delay), in every network profile. Bid and Buy now buttons are disabled with the reason in words, and the bid sheet shows "You're offline. Your bid wasn't placed." When the connection returns, the banner goes away and the list refreshes once.
- Inventory and bids stay visible offline: vehicles are bundled with the app and the ledger is saved on device, so there's nothing to lose.
- Photos: the app sets `URLCache.shared` to a 50 MB memory and 300 MB disk cache at launch, and the photo view loads through `URLSession.shared` with `returnCacheDataElseLoad`, so any photo seen once also shows offline. A photo that was never loaded shows the placeholder tile.

### Performance

- The list is a `List` (lazy) with stable IDs (the lot id), so rows are reused and SwiftUI diffs cheaply.
- JSON is decoded once, off the main actor, at launch (`Task.detached` into the store). It's 200 cars, so this is about keeping launch smooth, not about size.
- Photos: an `ImagePipeline` actor sits on top of `URLCache`. It downsamples each image to the size it's shown at (ImageIO thumbnail, so a row never decodes a full photo), keeps the results in an `NSCache` in memory, and joins duplicate requests for the same URL.
- Preloading: when a row appears, the pipeline starts loading the thumbnails for the next 6 rows. Loads are tied to `.task`, so a row that scrolls away cancels its load.
- Countdowns: only a small `CountdownText` view reads `store.now`. With Observation, the once-a-second tick re-renders those labels, not whole rows or the list.
- Check in QA: scroll all 200 rows on the iOS 18.6 simulator with Instruments (SwiftUI and Time Profiler templates) and note any hitches; `os_signpost` marks around the inventory load and image decode.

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

Each task is one branch (`task/NN-name`) and one PR into `main` on the fork. A fresh reviewer agent checks every PR. Only the lead merges, one at a time, after rebase, build and test. At most 2 build agents at once. Every UI PR builds for iPhone and Mac and includes simulator screenshots (light, dark, largest text). Accessibility is part of each feature's done check, not a late pass.

| # | Task | Builder | Reviewer | After | Done when |
|---|---|---|---|---|---|
| 1 | **Scaffold and CI**: Xcode project with folder-synced groups and all targets up front (app, app unit tests, UI tests), shared scheme, Mac sandbox with outgoing network, Xcode `.gitignore`; AuctionKit package (low `swift-tools-version`, Swift 6 mode) with `vehicles.json` as a resource; `Vehicle`, loader, helpers; shared `AuctionWindow` and `AuctionPhase` types; GitHub Actions running `swift test` and an app build on an Xcode 26 runner (verify the image exists) | Sonnet | Sonnet | none | CI green; `swift test` decodes all 200 with nullables and PNG URLs; app launches on the iOS 18.6 simulator and the Mac showing "200 vehicles" |
| 2 | **Time normalization**: `AuctionSchedule` (parse, anchor, shift, 24 h length, phase, ending soon, re-anchor rule) | Opus | Opus | 1 | Tests with an injected clock: zoneless parsing, phase boundaries, ending soon at 5 min, the 65 / 30 / 105 mix at the anchor, re-anchor when nothing is live |
| 3 | **Bid rules and state machine**: `BidRules`, `LotState.derive`, outcomes, `BuyerLedger` (no rival yet) | Opus | Opus | 1 (beside 2) | Tests: $100 step, minimum with and without bids, every `validate` reason, reserve met / not met / none, buy now ends it and hides at the price, every outcome, replay gives the same state |
| 4 | **Simulated rival**: `RivalBidder` plugged into `derive` | Opus | Opus | 3 | Tests: golden hash values, about half the lots, delay range, ceiling on all three lot types, no reply in the last 30 s, no reply when off |
| 5 | **Store, persistence and simulated network**: `AuctionService` + `SimulatedAuctionService` (random delay, failures, profiles, rules checked on arrival, instant `.offline` failure), `NetworkMonitor` (NWPathMonitor), `AuctionStore` with loading / loaded / failed states and in-flight bids, clock, once-a-second tick and diff, ledger file (folder, bad file), reset, re-anchor notice, launch arguments | Sonnet | Opus | 2, 4 | Unit tests with a seeded random source: place, failed bid leaves the ledger unchanged, auction ended during the delay, rival bid during the delay, outbid once (not at launch), reset, relaunch against a temp file restores state |
| 6 | **Design system, shell and query**: URLCache setup, `ImagePipeline` (downsample, NSCache, joined requests, prefetch API) and a cached photo view with placeholder, color assets, StatusBadge, formatters (CAD by locale, km, province), `glassBar` and `symbolDraw` modifiers, adaptive shell (TabView on iPhone, NavigationSplitView on iPad and Mac) with placeholder screens, `InventoryQuery` with tests | Sonnet | Sonnet | 1 (beside 2 to 4) | Query tests pass; shell runs on iPhone, iPad and Mac; token colors match the token board (light, dark) |
| 7 | **Inventory**: prefetch next 6 thumbnails as rows appear, `CountdownText` as the only view reading the clock, offline banner (shared view, also used by Detail and My bids), refresh when back online, skeleton loading rows, first-load error with Retry, pull to refresh; list rows in both browsing views (Comfortable and Compact), search, Live / Upcoming / Ended switch, filter sheet, sort, empty states, combined VoiceOver row labels, rows that stack at large text | Sonnet | Sonnet | 5, 6 | Screenshots match board 1 and board 5 (both views) in light, dark and largest text; search finds by make, model, VIN and lot |
| 8 | **Vehicle detail**: photos with arrows and placeholder, status and price, condition with grade words, damage or "No damage reported", title warning, specs, seller, glass bid bar (buttons only), tab bar hidden | Sonnet | Sonnet | 7 | Screenshots match board 2; offline shows placeholders; VoiceOver labels on every section |
| 9 | **Bid and buy now**: one-step bid sheet (stepper with adjustable action, chips, confirm), "Placing bid…" in-flight state, bidding paused while offline, inline failure with Try again, ended-or-outbid-while-sending messages, buy now sheet, can't-bid states, result banner, the bid flow UI test with `performAccessibilityAudit()`. **Minimum bar is done here.** | Sonnet | Opus | 8 | UI test passes on iPhone; audit passes; all bid states reachable |
| 10 | **Welcome, Settings, My bids and polish**: first-launch welcome screen and Settings (browsing view, network profile, Reset demo, show welcome again; ⌘, on Mac), My bids tab with badge (rows follow the browsing view), outbid banner, haptics, symbol animations (Draw On, bounce, pulse; off with Reduce Motion), Mac menu commands and shortcuts | Sonnet | Sonnet | 9 | Welcome shows once and Settings switches the view live; a UI test picks Compact on first launch; screenshots of My bids; outbid shows once; Mac keyboard path works (⌘F, Return) |
| 11 | **Docs and screenshots**: README per SUBMISSION.md (link to the original challenge), screenshots, WALKTHROUGH-PREP, finish WORKFLOW and DECISIONS; `docs/learning/` with the auction brief, podcast scripts and the animated explainer (link to the explainer artifact, audio left out of git or linked), plus a short README and WORKFLOW note on how the domain was learned with AI. Sources: explainer `podcast/kids-explainer/` (index.html, mp3, audio/manifest.json; needs http serving for audio), primer Claude Doc exported to Markdown, scripts `podcast/car-auction-podcast-script.txt` and `podcast/kids/scenes.txt`. Both pages are public now, so the README links them directly (explainer https://claude.ai/artifact/7i5XadaMyfDjUeWUdjpCLY, primer https://claude.ai/artifact/Y3HTxCMsSGtjA7rWUnbavw), with committed copies as a backup | Sonnet, Haiku for screenshot sorting | Fable (final review) | 10 | A fresh clone builds from the README alone; CI green |

Waves: 1; then 2, 3 and 6 can overlap (max 2 builds at once; 2 and 3 are logic-only and build fast); 4 after 3; 5 after 2 and 4; then 7 to 11 in order.

Cut first if time runs short: task 10's symbol animations and haptics (keep the welcome screen, Settings and My bids), then Mac shortcuts beyond ⌘F and Return. The variable-draw countdown ring is cut already.

### Environment notes

- This Mac has Xcode 27.2 only, so "builds on Xcode 26" is checked by CI, not locally.
- Only the iOS 18.6 simulator runtime is installed. That tests the iOS 18 fallback on iPhone. Seeing Liquid Glass on iPhone needs an iOS 26 or 27 simulator runtime (a several-GB download, Alireza's call). The Mac app shows Liquid Glass already (macOS 27).
- The macOS 15 fallback can't be run on this Mac at all. It's covered by the same gated modifier as iOS 18.
- Reviewer agents can't open the private design canvas, so the mockup sources are in `docs/mockups/source/` (HTML they can read).

## Mockups

Design canvas: https://claude.ai/artifact/AcdLq845iawi3fsGtnUt4w (private). Source files for agents: `docs/mockups/source/`. Boards: (inventory light, dark, filters, large text, detail light and dark, bid flow states, iPad and Mac split view, first launch with Comfortable vs Compact and Settings, and a note on the two buyer types). The first-launch board was added after approval, at Alireza's request, and hasn't had a separate review. A separate reviewer (Fable) did a UI/UX and accessibility review with measured contrast and color-blind simulation. Fixed from it: Live vs Ending soon was color only (now different fill, lightness, icon and words), two text pairs under 4.5:1, missing bid error states, missing My bids and empty states, missing Buy now confirm, grade wording that contradicted the report text, prototype copy in the UI, touch targets under 44pt, control borders under 3:1, "Raise bid" while already winning, and confirm buttons in the same spot as review (double-tap risk).

Not done yet, honestly:
- Dark mode is drawn for inventory and detail only. The other screens have a dark token board, not drawn screens.
- No offline banner or "submitting" state is drawn. The photo tile doubles as the offline placeholder.
- iPad portrait and a narrow Mac window are not drawn.
- The fixes were not re-reviewed by a second reviewer.

After a look at the real OPENLANE Canada App Store screenshots we added a Live / Upcoming / Ended segmented control on top of the list (they use Upcoming / Active tabs), a watch heart on each card, and kept the one-tap "Bid $X" button that opens the confirm (they have "Quick bid +$100").

PNG exports go in `docs/mockups/` (Share › Export on the canvas).
