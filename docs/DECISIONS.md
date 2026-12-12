# Decisions

Each real decision: the choice, the options, the tradeoff, and who decided.

| # | Decision | Options | Tradeoff | Who |
|---|---|---|---|---|
| 1 | Native SwiftUI app for iPhone, iPad and Mac, one codebase | React + Vite web app; iOS only | The role is Senior iOS, and a Mac target covers "desktop". Reviewers need a Mac with Xcode to run it. | Alireza |
| 2 | Frontend only, JSON bundled, bids saved on the device | A small backend | Nothing to host or configure. No real multi-user bidding. | Alireza |
| 3 | Reserve amount stays hidden; show met, not met or no reserve | Show the amount | Matches how real auctions work (ACV labels). Buyers can't see how far off they are. | Lead (Opus) |
| 4 | No proxy / max bidding | Add it | Real auctions all have it, but it doubles the bid logic. First item for "more time". | Lead (Opus) |
| 5 | Increment table is our own: $50 / $100 / $250 / $500 by price band | Flat $100 (ACV); eBay's table | No public OPENLANE table. Tiered steps feel right at wholesale prices. | Lead (Opus), from research |
| 6 | Grade words follow the data's own report wording: Clean, Average, Below average, Heavy damage | Excellent / Good / Fair / Poor | The first mockup said "Good" above a report saying "Fair". Matching the data avoids a trust gap. | Lead, caught by reviewer (Fable) |
| 7 | One app for both buyer types, no simple or pro mode | Two modes | One thing to build and test. Power features sit one tap away. | Alireza (goal), Lead (approach) |
| 8 | Liquid Glass look (iOS 26 design) | Flat custom chrome | It's the current Apple design, and stock SwiftUI controls get it for free when built with a current Xcode. Glass only on controls (tab bar, search, bid bar, sheets), never on prices or specs. Reduce Transparency and Increase Contrast turn it solid automatically with system materials. Cost: needs Xcode 26 or later to build. | Alireza |
| 9 | Simulated rival bidder, small and deterministic | No other bidders | Without it "outbid" and "sold to someone else" can never happen. It's seeded by lot, so demos repeat, and it has its own tests. Must be clearly documented as fake. | Coordinator, on Alireza's delegation |
| 10 | Auction times assumed to be America/Toronto, then shifted to now | UTC; device time zone | The data has no time zone. Most lots are in Ontario. Documented in the README. | Lead |
| 11 | Image URLs rewritten to `.png` | Use as given | placehold.co returns SVG by default, which `AsyncImage` can't draw (checked with curl). | Lead, from the gap check |
| 12 | Minimum iOS 18 and macOS 15; newer looks only where the device has them | iOS 26 minimum; iOS 27 minimum | More buyers and reviewers can run it. Liquid Glass (`.glassEffect`, `.glassProminent`) and the SF Symbols Draw and Variable Draw animations sit behind one small `#available(iOS 26, macOS 26)` modifier each, with a material and a plain symbol as the fallback. Apple's SF Symbols page lists no animation API that is new in iOS 27 (it adds new symbols), so we don't gate on 27 and Xcode 26 can still build it. Cost: two looks to check in QA. | Alireza |
