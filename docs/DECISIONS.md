# Decisions

Each real decision: the choice, the options, the tradeoff, and who decided.

| # | Decision | Options | Tradeoff | Who |
|---|---|---|---|---|
| 1 | Native SwiftUI app for iPhone, iPad and Mac, one codebase | React + Vite web app; iOS only | The role is Senior iOS, and a Mac target covers "desktop". Reviewers need a Mac with Xcode to run it. | Alireza |
| 2 | Frontend only, JSON bundled, bids saved on the device | A small backend | Nothing to host or configure. No real multi-user bidding. | Alireza |
| 3 | Reserve amount stays hidden; show met, not met or no reserve | Show the amount | Matches how real auctions work (ACV labels). Buyers can't see how far off they are. | Lead (Opus) |
| 4 | No proxy / max bidding | Add it | Real auctions all have it, but it doubles the bid logic. First item for "more time". | Lead (Opus) |
| 5 | Flat $100 increment, bids in whole steps | Our own tiered table ($50 to $500); eBay's table | The only real OPENLANE step we saw is "Quick bid +$100", and ACV uses flat $100 too. Simpler to test and explain. First draft was tiered; the second reviewer (Fable) pushed for flat. | Lead, after review |
| 6 | Grade words follow the data's report wording: Good, Average, Below average, Heavy damage | Excellent / Good / Fair / Poor; "Clean" for 4.0+ | The first mockup said "Good" above a report saying "Fair". The second draft used "Clean", which clashed with "Clean title". | Lead, caught by both reviewers |
| 7 | One app for both buyer types, no simple or pro mode | Two modes | One thing to build and test. Power features sit one tap away. | Alireza (goal), Lead (approach) |
| 8 | Liquid Glass look (iOS 26 design) | Flat custom chrome | It's the current Apple design, and stock SwiftUI controls get it for free when built with a current Xcode. Glass only on controls (tab bar, search, bid bar, sheets), never on prices or specs. Reduce Transparency and Increase Contrast turn it solid automatically with system materials. Cost: needs Xcode 26 or later to build. | Alireza |
| 9 | Simulated rival bidder, small and deterministic | No other bidders | Without it "outbid" and "sold to someone else" can never happen. It's seeded by lot, so demos repeat, and it has its own tests. Must be clearly documented as fake. | Coordinator, on Alireza's delegation |
| 10 | Parse times as America/Toronto, then a plain shift to now with a fixed length; re-anchor after 12 hours; Reset demo clears bids | Compress the span; never re-anchor | A standard ISO parser rejects zoneless strings, so we parse explicitly. Without re-anchoring, the demo is all ended the next day. | Lead, after second review |
| 11 | Image URLs rewritten to `.png` | Use as given | placehold.co returns SVG by default, which `AsyncImage` can't draw (checked with curl). | Lead, from the gap check |
| 12 | Minimum iOS 18 and macOS 15; newer looks only where the device has them | iOS 26 minimum; iOS 27 minimum | More buyers and reviewers can run it. Liquid Glass (`.glassEffect`, `.glassProminent`) and the SF Symbols Draw and Variable Draw animations sit behind one small `#available(iOS 26, macOS 26)` modifier each, with a material and a plain symbol as the fallback. Apple's SF Symbols page lists no animation API that is new in iOS 27 (it adds new symbols), so we don't gate on 27 and Xcode 26 can still build it. Cost: two looks to check in QA. | Alireza |
| 13 | One-step bid sheet: amount and confirm together, two taps to bid | Separate amount sheet, review, then confirm (three taps) | Still a deliberate confirm with the binding note, without an extra screen. | Lead, after second review |
| 14 | No typed bid amount: stepper and +$ chips | A text field | Removes the below-minimum and off-step errors entirely. A custom amount is a few taps on +$1,000. | Lead, after second review |
| 15 | Cut: watch heart, price / make / province / grade filters, "price moved" error screen | Keep them | Timebox. The heart had no list behind it, and the rival can't move the price while you confirm. | Lead, after second review |
| 16 | Search is `.searchable` on the list everywhere, not a separate search tab | iOS 26 search tab | A search tab has its own content and wouldn't filter the list under the Live / Upcoming / Ended switch. Same on Mac. | Lead, after second review |
