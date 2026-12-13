# The Block

A native SwiftUI auction app for dealers who buy cars. It runs on iPhone, iPad and Mac from one codebase. You browse 200 vehicles, judge a car, place a bid, get outbid by a simulated rival, buy now, and track it all in My bids.

The original challenge text is in [docs/CHALLENGE.md](docs/CHALLENGE.md).

Version 1.0.0 (1).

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

TODO(Alireza): confirm hours.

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
| <img src="docs/screenshots/task-07-ios26.png" width="300"> | <img src="docs/screenshots/task-08-detail-light.png" width="300"> |

| iPhone, bid sheet | iPhone, outbid banner |
|---|---|
| <img src="docs/screenshots/task-09-bid-sheet.png" width="300"> | <img src="docs/screenshots/task-10-outbid-banner.png" width="300"> |

| iPad | Mac |
|---|---|
| <img src="docs/qa/shots/q1m-fixes/Q1M-04-after.png" width="360"> | <img src="docs/screenshots/task-07-mac.png" width="480"> |

Some of these screenshots come from earlier builds. The layout has changed a little since, mostly polish from QA.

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
- **App unit tests:** store, bid flow, copy, image pipeline, settings, motion, launch arguments. At the last log entry in [docs/WORKFLOW.md](docs/WORKFLOW.md): 196 package tests and 206 app unit tests, run on iOS 26.2, iOS 18.6 and macOS.
- **UI tests:** welcome, bid and buy now, My bids, Settings, iPad layout, rotation, network failures, and the accessibility audit (`performAccessibilityAudit`).
- **Devices:** iPhone 17 (iOS 26.2 and 27.2), iPhone SE 3rd gen (iOS 18.6), iPhone 17 Pro Max (iOS 26.2), iPad Pro 13-inch (iOS 26.2), iPad mini (iOS 18.6), and a Mac running macOS 27. Nothing was run on macOS 15 or 26, so the macOS 15 minimum is built but not run.
- **QA rounds:** device QA on iPhone, iPad and Mac, an accessibility round, a network and edge case round, and a motion round. Findings, fixes and screenshots are in [docs/qa/QA-REPORT.md](docs/qa/QA-REPORT.md).
- **CI:** [.github/workflows/ci.yml](.github/workflows/ci.yml) is configured to run the package tests, iOS and macOS builds, unit tests on iPhone 17 and macOS, UI tests on iOS 26.2, and a non-blocking accessibility audit job. GitHub Actions is currently disabled on my fork, so I ran the same commands locally and did not get green runs on GitHub. CI has no iOS 18 job because the runner image only ships iOS 26 simulators. iOS 18.6 was tested locally.

Known issues:
- On the iPhone SE (iOS 18.6) the bid screen accessibility audit fails. It looks like the audit sampling the bar material, not a real contrast problem. The same audit passes on iPhone 17 and iPad. The failure also happens on `main`.
- On GitHub's runners the audit reported different issues between runs on identical code, so CI treats it as informational.
- Smaller nice-to-have findings are listed in the QA report.

## Demo tips

Debug builds (the default when you run from Xcode) add a Testing section to Settings. The gear icon opens Settings on iPhone and iPad. Cmd-comma opens it on Mac.

- **Simulated network:** Realistic, Fast, Unreliable. Pick Fast for a smooth demo. Unreliable fails about one request in three.
- **Fail the next request:** the next bid or Buy now fails once, then the switch turns itself off. Use it to see the error and Try again.
- **Simulate offline:** shows the offline banner and pauses bidding, without touching the real network.
- **Other bidders:** turn the rival off to bid with nobody answering. Changing it restarts the demo auctions.
- **Reset demo auctions:** restarts every auction from now and clears your bids.
- **See an outbid:** open lot **B-0040**, the 2021 BMW 5 Series M550i, in the Live tab. Bid on it with Other bidders on. The rival answers within a few seconds and the outbid banner shows. A few demo lots end about 3 minutes after launch or reset.
- **Buy now:** use the Buy now filter. For example lot D-0014, the Hyundai Santa Fe, is $25,500.

A step-by-step script for a hands-on pass is in [docs/qa/MANUAL-TEST.md](docs/qa/MANUAL-TEST.md).

## What I'd Do With More Time

- Proxy (max) bidding, with a tiered bid increment table.
- A real backend and real-time updates, so there is no simulated rival.
- Watch list with notifications, and soft close rules.
- French text.
- More polish on the small findings left in the QA report.
- Performance numbers on a real device, and a run on macOS 15 and 26.
- A recorded VoiceOver pass on every screen.
