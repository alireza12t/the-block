# The Block

A native SwiftUI auction app for dealers who buy cars. It runs on iPhone, iPad and Mac from one codebase. You browse 200 vehicles, judge a car, place a bid, get outbid by a simulated rival, buy now, and track it all in My bids.

<a href="docs/design-system/demo.mp4"><img src="docs/design-system/demo.gif" width="300" alt="Demo: photos load on the list, open lot A-0003, bid $10,400, the rival outbids at $10,500 and meets the reserve, then My bids"></a>

Demo on an iPhone 17 simulator (iOS 26.2): photos load, open A-0003, bid $10,400 and win, the rival answers $10,500 and the reserve lock opens, then My bids. [MP4 version](docs/design-system/demo.mp4).

### Learning material

Before building, I learned the domain from two short pages: [Car auctions, explained simply](https://claude.ai/artifact/7i5XadaMyfDjUeWUdjpCLY), an animated explainer, and [Car auction basics](https://claude.ai/artifact/Y3HTxCMsSGtjA7rWUnbavw), a written primer. Both are listed in [docs/learning/](docs/learning/README.md).

The original challenge text is in [docs/CHALLENGE.md](docs/CHALLENGE.md).

Version 1.0.0 (1).

## Contents

- [Learning material](#learning-material)
- [How to Run](#how-to-run)
- [Time Spent](#time-spent)
- [Assumptions and Scope](#assumptions-and-scope)
- [Stack](#stack)
- [What I Built](#what-i-built)
- [Notable Decisions](#notable-decisions)
- [Testing](#testing)
- [What I'd Do With More Time](#what-id-do-with-more-time)
- [Extras](#extras): design system, modules, motion, states gallery, demo tips, how AI was used, project docs

## How to Run

You need a Mac with **Xcode 26 or later**. The app targets iOS 18 and macOS 15 and up. There are no API keys, no packages to fetch and no backend to start.

1. Clone the repo and open `TheBlock.xcodeproj`.
2. Pick the **TheBlock** scheme.
3. Pick a destination: an iPhone or iPad simulator, or **My Mac**.
4. Press Run (Cmd-R).

No signing team is set in the project. Simulators and My Mac run without one (CI builds with `CODE_SIGNING_ALLOWED=NO`). A physical iPhone or iPad needs your own team in Signing & Capabilities.

The first launch shows a welcome screen that asks for Comfortable or Compact rows. You can change it later in Settings.

### Run the tests

Package tests (the auction rules, rival bidder, simulated backend):

```
cd AuctionKit
swift test
```

App unit tests, same commands as [.github/workflows/ci.yml](.github/workflows/ci.yml):

```
xcodebuild test -project TheBlock.xcodeproj -scheme TheBlock \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:TheBlockTests CODE_SIGNING_ALLOWED=NO

xcodebuild test -project TheBlock.xcodeproj -scheme TheBlock \
  -destination 'platform=macOS' \
  -only-testing:TheBlockTests CODE_SIGNING_ALLOWED=NO
```

UI tests (iPhone simulator):

```
xcodebuild test -project TheBlock.xcodeproj -scheme TheBlock \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:TheBlockUITests CODE_SIGNING_ALLOWED=NO
```

Use any simulator name you have installed if "iPhone 17" is missing. CI pins iOS 26.2 for the UI tests.

## Time Spent

About 2 calendar days from the brief to the wrap-up, but less than 1 day of my own working time. AI coding agents did most of the building and testing in parallel while I planned, reviewed and made the calls.

[docs/WORKFLOW.md](docs/WORKFLOW.md) is a timestamped working log of the whole build, including how AI tools were used and which reviews failed. The plan ([docs/PLAN.md](docs/PLAN.md)) first aimed for 3 to 4 hours of scope. I chose to go past that for quality, and the cuts below are what kept it bounded.

## Assumptions and Scope

Included:
- Browse, search and filter all 200 vehicles, with Live, Upcoming and Ended views.
- Vehicle detail with photos, condition, damage notes, title status, specs and the selling dealer.
- Bidding and Buy now with a confirm step, a simulated rival bidder, My bids, and bids saved on the device.
- A simulated network with delays and failures, and real offline handling.

Left out on purpose:
- Real backend, accounts, payments, fees and transport. The JSON is bundled and nobody else is really bidding.
- Proxy or max bidding. It is first on the "more time" list.
- Watch list, push notifications, French text.
- Typed bid amounts. You use a stepper and +$100, +$500 and +$1,000 chips.

Assumptions:
- The reserve amount stays private. The app shows reserve met, not met, or no reserve.
- Bids go up in flat $100 steps.
- The data has no live auctions, so times are shifted. Auctions run 24 hours from a reference time, parsed as America/Toronto. See decisions 10 and 17 in [docs/DECISIONS.md](docs/DECISIONS.md).
- Photos come from placehold.co, with the URL rewritten to `.png` because the default is SVG.
- The buyer is a used-car dealer, either a traditional one or a tech-forward one. The app is one product for both.

## Stack

- **Frontend:** SwiftUI, Swift 6, iOS 18 / macOS 15 minimum. Liquid Glass on iOS and macOS 26 and later, with materials as the fallback. No third-party dependencies.
- **Backend:** none. A simulated auction service (an actor) in the local Swift package `AuctionKit`, with random delays and failures.
- **Database:** a JSON file in the app's folder holds your bids and settings. Vehicle data is `data/vehicles.json`, bundled with the package.

## What I Built

- **Inventory.** Search by make, model, VIN or lot. Live, Upcoming and Ended switch, filters, and sort. Comfortable and Compact rows.
- **Vehicle detail.** Photo gallery, grade in plain words, damage notes, title warning, reserve status, specs, VIN copy, dealer.
- **Bidding.** One sheet with the amount and the confirm together. Buy now has its own confirm. Outbid banner and My bids with Winning, Needs attention and Won.
- **Offline and failure states.** An offline banner, bidding paused, cached photos, retry on failed loads.
- **Adaptive layout.** Tabs on iPhone, a list and detail split on iPad, a sidebar with a menu bar and shortcuts on Mac.

| iPhone, inventory | iPhone, detail |
|---|---|
| <img src="docs/design-system/list.png" width="300"> | <img src="docs/design-system/detail.png" width="300"> |

| iPhone, bid sheet | iPhone, outbid banner |
|---|---|
| <img src="docs/design-system/bid-sheet.png" width="300"> | <img src="docs/design-system/outbid.png" width="300"> |

## Notable Decisions

The full table, with who decided each one, is in [docs/DECISIONS.md](docs/DECISIONS.md). The ones that shaped the app:

- **One native SwiftUI codebase for iPhone, iPad and Mac.** The role is Senior iOS, and a Mac target covers desktop. Reviewers need Xcode.
- **Logic in a local package, `AuctionKit`.** Bid rules, time handling, the rival and the simulated backend are plain Swift with their own tests. The app target holds the views and the store.
- **A simulated backend actor.** Random delays (0.4 to 2 s), occasional failures, and rules checked when the request arrives. Profiles are Realistic, Fast and Unreliable. A seeded random source keeps tests repeatable. One actor owns the bid ledger and its saving.
- **Bid rules.** Flat $100 steps, no typed amounts, no bids on upcoming or ended lots, reserve shown as met or not met. One sheet, two taps to bid, and "Placing bid" stays up at least 600 ms so it never flashes.
- **Rival bidder.** Small and deterministic, seeded by lot with an explicit FNV-1a hash, so demos repeat. It has a ceiling on every lot so it cannot outbid forever. It is clearly fake and can be turned off in Settings, which restarts the demo auctions.
- **Persistence.** Bids and settings live in a versioned ledger file. A damaged ledger is not overwritten, and a failed save is reported.
- **Offline.** `NWPathMonitor` banner, bidding paused, inventory and bids still visible, photos in a 300 MB disk cache.
- **Scrolling performance.** Lazy list with stable IDs, downsampled thumbnails in an `NSCache`, prefetch, and only countdown labels redraw each second.
- **Motion.** Small animations (rolling prices, countdown ring, SF Symbols effects) gated by `#available`, each with a plain fallback. Reduce Motion turns them into simple state changes.
- **Accessibility.** Dynamic Type up to the largest accessibility sizes, VoiceOver labels in full words, status never by color alone, Reduce Transparency and Increase Contrast respected, Mac keyboard path.
- **Cuts.** Watch heart, price, make and province filters, and a "price moved" error screen. Decision 15 has the reasons.

## Testing

- **Package tests** (`swift test` in AuctionKit): bid rules, time normalization, rival, ledger, simulated backend, inventory query.
- **App unit tests:** store, bid flow, copy, image pipeline, settings, motion, launch arguments. The code now has 198 package tests and 211 app unit tests. The runs on iOS 26.2, iOS 18.6 and macOS are logged in [docs/WORKFLOW.md](docs/WORKFLOW.md).
- **UI tests:** welcome, bid and buy now, My bids, Settings, iPad layout, rotation, network failures, and the accessibility audit (`performAccessibilityAudit`).
- **Devices:** iPhone 17 (iOS 26.2 and 27.2), iPhone SE 3rd gen (iOS 18.6), iPhone 17 Pro Max (iOS 26.2), iPad Pro 13-inch (iOS 26.2), iPad mini (iOS 18.6), and a Mac running macOS 27. Nothing was run on macOS 15 or 26, so the macOS 15 minimum is built but not run.
- **QA rounds:** device QA on iPhone, iPad and Mac, an accessibility round, a network and edge case round, and a motion round. Findings, fixes and screenshots are in [docs/qa/QA-REPORT.md](docs/qa/QA-REPORT.md).
- **CI:** [.github/workflows/ci.yml](.github/workflows/ci.yml) is configured to run the package tests, iOS and macOS builds, unit tests on iPhone 17 and macOS, UI tests on iOS 26.2, and a non-blocking accessibility audit job. GitHub Actions is currently disabled on my fork, so I ran the same commands locally and did not get green runs on GitHub. CI has no iOS 18 job because the runner image only ships iOS 26 simulators. iOS 18.6 was tested locally.

Known issues:
- On the iPhone SE (iOS 18.6) the bid screen accessibility audit fails. It looks like the audit sampling the bar material, not a real contrast problem. The same audit passes on iPhone 17 and iPad. The failure also happens on `main`.
- On GitHub's runners the audit reported different issues between runs on identical code, so CI treats it as informational.
- Smaller nice-to-have findings are listed in the QA report.

## What I'd Do With More Time

- Proxy (max) bidding, with a tiered bid increment table.
- A real backend and real-time updates, so there is no simulated rival.
- Watch list with notifications, and soft close rules.
- French text.
- More polish on the small findings left in the QA report.
- Performance numbers on a real device, and a run on macOS 15 and 26.
- A recorded VoiceOver pass on every screen.
- A custom SF Symbol with draw data for time left, so the countdown could use Variable Draw. On iOS 26.2 the stock hourglass, timer, clock and stopwatch have none (probed in [docs/qa/shots/symbols2](docs/qa/shots/symbols2)), so the countdown ring stays. The same goes for a custom lock pair, so the reserve lock gets a true Magic Replace (the stock pair falls back to down and up), and a check of the effects on a real iOS 26 phone.

## Extras

Material beyond the template. The submission chapters above are the main read.

### Design system

The app should look like a stock Apple app that knows about car auctions. System fonts, system controls and SF Symbols do most of the work. On top of that sit a small set of color tokens, one status badge, a few motion tokens and a short list of accessibility rules. Every state has an icon and a word, so color is never the only signal. The look was drawn first as mockups on a design canvas (sources in [docs/mockups/source](docs/mockups/source)), then built, then checked in QA rounds with screenshots.

**Color.** 22 named colors in `Assets.xcassets`, each with a light and a dark value, wrapped in `BlockColor`. The token board below is the source. Text is at least 4.5:1 against its own fill, and control borders at least 3:1. Pairs that are easy to mix up (Live and Ending soon, Winning and Outbid) also differ in fill style or lightness.

| Token | Light | Dark | Used for |
|---|---|---|---|
| Accent | `#0B5FD3` | `#5AA2FF` | Links, primary buttons, the filled Winning, Won and Bought badges |
| LiveFill / OnLive | `#14532D` / white | `#166534` / white | Live badge |
| EndingSoonFill / OnEndingSoon | `#FBBF24` / `#111827` | same | Ending soon, under 5 minutes left |
| UpcomingFill / OnUpcoming | `#E0E7FF` / `#312E81` | `#27306B` / `#DDE3FF` | Upcoming badge |
| EndedInk | `#374151` | `#AEAEB2` | Ended badge, outline only |
| WarnFill / WarnInk / WarnLine | `#FFF7ED` / `#7C2D12` / `#B45309` | `#2A1F0A` / `#FBBF24` / `#7C5A12` | Outbid badge and warnings |
| WarnText | `#92400E` | `#FBBF24` | Inline warnings like "Salvage title" |
| ReserveMet | `#15803D` | `#4ADE80` | Reserve met |
| Ink / Ink2 | `#111827` / `#4B5563` | `#F5F5F7` / `#AEAEB2` | Primary and secondary text |
| ControlBorder | `#8E8E93` | `#6E6E73` | Chip outlines, 3:1 on the surface |

Background, Surface, Field, PhotoTile and Hairline fill out the set.

**Type.** System text styles only (`.subheadline`, `.footnote`, `.body`, `.headline`, `.title`), so Dynamic Type and Bold Text work everywhere, up to the largest accessibility sizes. Prices and times use monospaced digits so they don't jump when they change.

**Spacing and shape.** No custom spacing scale. Padding sits on the system rhythm (mostly 8, 12, 16 pt), cards use continuous rounded rectangles (mostly 12 and 14 pt radius), and touch targets are at least 44 pt.

**Liquid Glass.** Glass goes on controls only, never on prices, specs or status text. The tab bar, toolbars, search field and sheets are stock SwiftUI, so they get Liquid Glass from the system on iOS and macOS 26 and their usual look on iOS 18 and macOS 15. The two custom bars, the bid bar on a lot and the "updates waiting" pill on the list, use `glassBar()` in `Modifiers.swift`: Liquid Glass on 26 and later, a regular material before. Reduce Transparency and Increase Contrast make glass solid through the system.

**Haptics.** Only for the buyer's own outcomes: success when a bid or Buy now goes through, warning on outbid, error on a rejected request, and one light tap when the reserve is met on a car you bid on. Haptics stay on with Reduce Motion, since they are not motion.

**Accessibility rules.** One VoiceOver element per row with a full-words label. The countdown label changes once a minute, not every second. Outbid and bid placed are announced once, and focus moves to the result banner. The bid stepper is adjustable with a swipe. Photos ignore Smart Invert. The full list is in [docs/DESIGN-CHECKLIST.md](docs/DESIGN-CHECKLIST.md).

<img src="docs/design-system/tokens.png" width="640" alt="Color token board: each status in light and dark, with its contrast ratio">

The token board, rendered from the data in [Tokens.dc.html](docs/mockups/source/Tokens.dc.html). The number on each swatch is its WCAG contrast ratio. The Error row has no asset of its own.

### Modules

| Module | What it owns |
|---|---|
| **AuctionKit** (local Swift package) | Plain Swift with its own tests, no UI. |
| `Vehicle`, `VehicleLoader` | The vehicle model and loading the bundled JSON. |
| `BidRules`, `AuctionDesk` | Minimum bid, $100 steps, Buy now rules, and judging a request when it arrives. |
| `LotState` | One lot's phase, leader, reserve status and ended outcome. |
| `RivalBidder` | The fake other dealer: deterministic, seeded by lot, with a ceiling. |
| `InventoryQuery` | Search, filter and sort for the list, as a pure function. |
| `SimulatedAuctionService` | The fake server: random delays, failures, network profiles. |
| `AuctionBackend` (actor), `BuyerLedger` | Owns the buyer's bids, checks each one, and saves the ledger before the change it records. |
| `AuctionSchedule`, `AuctionClock` | Shifting the data's times to now, and a clock tests can freeze. |
| **Store** | `AuctionStore` is the one source of truth for the screens. `LedgerStore` reads and writes the ledger file. `NetworkMonitor` wraps `NWPathMonitor`. `SavedSettings` holds the Settings choices. |
| **Shell** | `AppShell`: tabs on iPhone, list and detail on iPad, sidebar on Mac. `OutbidBanner` shows each outbid once. `DetailSessions` keeps an open bid sheet across a layout change. |
| **Features** | `Inventory` (list, rows, filters, skeleton, countdown badge), `Detail` (gallery, auction card, bid bar), `Bid` (`BidFlow`, bid sheet, Buy now sheet), `MyBids`, `Settings`, `Welcome`. |
| **DesignSystem** | `BlockColor`, `Motion`, `StatusBadge`, `CountdownRing`, `RollingPrice`, `VehiclePhoto` with `PaintChip` and `ImagePipeline`, the offline and notice banners in `Banners.swift`, and the glass and symbol modifiers in `Modifiers.swift`. |

### Motion details

Animations use the tokens in `Motion.swift`, and each one has a Reduce Motion answer that keeps the information.

| Token | Value | Used for |
|---|---|---|
| `quick` | 150 ms snappy | Toggles, crossfades, and what Reduce Motion swaps to |
| `standard` | 250 ms smooth | Rows, banners, the updates pill, skeleton to card |
| `emphasis` | 450 ms spring, bounce 0.2 | One per screen: the bid result, the reserve lock, the photo zoom |
| `ambient` | 1.4 s | The skeleton sweep only, stops when the list loads |
| `roll` / `photoFade` / `clockStep` | 300 ms / 200 ms / 1 s linear | Price digits rolling, a photo fading in, the countdown ring |

SF Symbols effects are few, one per moment, each where it is on screen and still: the bid banner's check draws on after the sheet closes (iOS and macOS 26, a plain check before), the outbid warning wiggles (a bounce before 26), the reserve lock beside the price opens a beat after the reply, the LIVE radio waves fill in one by one, and the car on a paint chip breathes while its photo loads. All of them stay still with Reduce Motion, and none carries information the words don't. Clips are in [docs/qa/shots/symbols2](docs/qa/shots/symbols2).

### States gallery

Most shots below are from the current build on an iPhone 17 simulator (iOS 26.2), taken by the exploration UI tests in `TheBlockUITests` (`QMotionExploreUITests` and `DesignSystemShotsUITests`) with the DEBUG launch flags in [LaunchConfiguration.swift](TheBlock/App/LaunchConfiguration.swift). The offline, dark, large text and iPad shots are from the last QA rounds ([docs/qa/shots](docs/qa/shots)), on earlier builds. Each of those captions says so.

**Loading and lists**

| Loading skeleton | Loaded list | Empty search | Load failed, retrying |
|:-:|:-:|:-:|:-:|
| <img src="docs/design-system/skeleton.png" width="200"> | <img src="docs/design-system/list.png" width="200"> | <img src="docs/design-system/empty-search.png" width="200"> | <img src="docs/design-system/load-failed.png" width="200"> |
| Realistic network. Placeholder rows with a car outline until the list arrives. | Live tab, Comfortable rows, Ending soon badge. | "No matches" with a way out. | `-failFirstLoads 2`. Tries again by itself with a countdown. |

**Bidding**

| Bid sheet | Placing bid | Winning | Outbid |
|:-:|:-:|:-:|:-:|
| <img src="docs/design-system/bid-sheet.png" width="200"> | <img src="docs/design-system/placing-bid.png" width="200"> | <img src="docs/design-system/winning.png" width="200"> | <img src="docs/design-system/outbid.png" width="200"> |
| Amount and confirm on one sheet. Stepper and +$ chips. | Stays up at least 600 ms. | The button turns into the result. | Rival answers. Banner on top, price rolls, `+$100 · just now`. |

| Reserve met | Won, in My bids | Offline lot | Photo unavailable |
|:-:|:-:|:-:|:-:|
| <img src="docs/design-system/reserve-met.png" width="200"> | <img src="docs/design-system/won-mybids.png" width="200"> | <img src="docs/design-system/offline-detail-se.png" width="200"> | <img src="docs/design-system/photo-unavailable.png" width="200"> |
| A $10,400 bid on A-0003. The rival's answer meets the reserve. | B-0040 after it ended with the buyer on top. | Bidding paused, the lot still readable. iPhone SE, iOS 18.6, QA round. | `-failPhotos`. The outline stays, with a retry. |

**Appearance and size** (QA rounds, iPhone 17)

| Dark, loading | Dark, filters | Large text, list | Largest text, bid sheet |
|:-:|:-:|:-:|:-:|
| <img src="docs/design-system/dark-skeleton.png" width="200"> | <img src="docs/design-system/dark-filters.png" width="200"> | <img src="docs/design-system/large-text-list.png" width="200"> | <img src="docs/design-system/large-text-sheet.png" width="200"> |
| Same tokens, dark values. | Filters sheet. | Accessibility 3. | Accessibility 5. |

**iPad** (Q3 network QA round, iPad on iOS 26.2, earlier build)

<img src="docs/design-system/ipad-offline.png" width="560">

List and detail side by side, with Simulate offline on.

### Demo tips and manual test

Debug builds (the default when you run from Xcode) add a Testing section to Settings. The gear icon opens Settings on iPhone and iPad. Cmd-comma opens it on Mac.

- **Simulated network:** Realistic, Fast, Unreliable. Pick Fast for a smooth demo. Unreliable fails about one request in three.
- **Fail the next request:** the next bid or Buy now fails once, then the switch turns itself off. Use it to see the error and Try again.
- **Simulate offline:** shows the offline banner and pauses bidding, without touching the real network.
- **Other bidders:** turn the rival off to bid with nobody answering. Changing it restarts the demo auctions.
- **Reset demo auctions:** restarts every auction from now and clears your bids.
- **See an outbid:** open lot **B-0040**, the 2021 BMW 5 Series M550i, in the Live tab. Bid on it with Other bidders on. The rival answers within a few seconds and the outbid banner shows. A few demo lots end about 3 minutes after launch or reset.
- **Buy now:** use the Buy now filter. For example lot D-0014, the Hyundai Santa Fe, is $25,500.

A step-by-step script for a hands-on pass is in [docs/qa/MANUAL-TEST.md](docs/qa/MANUAL-TEST.md).

### How AI was used

AI coding agents did most of the building and testing in parallel while I planned, reviewed and made the calls. [docs/WORKFLOW.md](docs/WORKFLOW.md) is the timestamped working log of the whole build, including which reviews failed.

### Project docs

- [docs/CHALLENGE.md](docs/CHALLENGE.md): the original challenge text.
- [docs/PLAN.md](docs/PLAN.md) and [docs/PLAN-PHASE3.md](docs/PLAN-PHASE3.md): the plans.
- [docs/DECISIONS.md](docs/DECISIONS.md): every decision, with who made it.
- [docs/RESEARCH.md](docs/RESEARCH.md): research notes.
- [docs/DESIGN-CHECKLIST.md](docs/DESIGN-CHECKLIST.md): the full accessibility and design checklist.
- [docs/qa/QA-REPORT.md](docs/qa/QA-REPORT.md): QA findings, fixes and screenshots.
- [docs/qa/MANUAL-TEST.md](docs/qa/MANUAL-TEST.md): the hands-on test script.
- [docs/WORKFLOW.md](docs/WORKFLOW.md): the working log.
