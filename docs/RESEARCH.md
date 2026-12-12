# Research: how dealer auction apps handle bidding

Done by a research agent (Sonnet) on 2026-12-12 from public help pages. It could not open the native apps, so anything about their UI is marked as inferred. Links are the sources it used.

## What buyers need

- A clear price state: current bid, am I the high bidder, reserve status, time left.
- A safe bid: bids are binding, so a confirm step matters.
- A condition read in seconds (grade, title, damage), with detail one tap down.
- Protection if the car is not as described (OPENLANE's "As Described" and arbitration, [source](https://www.openlane.ca/en/insights/a-car-dealers-guide-canada-marketplace-terms-and-words/)).

## What we copy

- **ACV**: the bid button places the next fixed-increment bid, then confirms, and "bids are binding" ([source](https://www.acvauctions.com/support-article/how-to-place-a-bid)).
- **ACV**: reserve labels "Reserve met", "Reserve not met", "No reserve" ([source](https://www.acvauctions.com/support)). Buy now is a fixed price with its own confirm ([source](https://www.acvauctions.com/support-article/understanding-auction-types)).
- **ACV**: a condition report with a damage list ([source](https://www.acvauctions.com/support-article/how-to-read-a-vehicle-condition-report)).
- **OPENLANE Canada**: "you've been outbid" wording ([source](https://www.openlane.ca/en/insights/a-car-dealers-guide-canada-marketplace-terms-and-words/)).
- **eBay**: the "outbid, raise your bid" loop and a tiered increment table ([source](https://www.ebay.com/help/buying/bidding/automatic-bidding?id=4014)).
- **Copart**: a custom amount above the minimum, our "+$" quick chips ([source](https://help.copart.com/22724/kb/article/120731/live-bid-max-bid-and-monster-bid)).

## What we skip and why

- Proxy / max bids (ACV, Manheim, OPENLANE all have them). Real value, but it needs a rival bidder model to mean anything. First thing to add with more time.
- Live-lane simulcast, make-offer and counter-offer, seller accept windows. Seller-side or live-event complexity.
- Arbitration, buyer fees, transport. We say fees are not included.
- Soft close (time extension). The agent found no official statement from ACV, OPENLANE or Copart, so we don't fake one.

## Bid increments (our own simplification, CAD)

Not any auction's published table. It follows the tiered shape of eBay's table, scaled up for wholesale prices. ACV uses a flat $100 step. No public OPENLANE Canada table was found.

| Current bid | Step |
|---|---|
| Under $5,000 | $50 |
| $5,000 to $14,999 | $100 |
| $15,000 to $29,999 | $250 |
| $30,000 and up | $500 |

Minimum next bid = current bid + step. With no bids yet, the minimum is the starting bid.

## Unverified

OPENLANE Canada's real increments and close rules, Copart's US increment chart, ACV's grade scale, and any native app UI.

## Real app screenshots (App Store, checked by the lead)

- **OPENLANE Canada** ([App Store](https://apps.apple.com/ca/app/openlane-canada/id886779098), 2.2 stars from 356 ratings when checked): list tabs Upcoming / Active / Simulcast / DealerBlock; dense rows with a photo left, title, km, drivetrain, tags, dealer, and the bid on the right; a heart to watch; long-press for "Quick bid +$100", "Place a bid", copy VIN; detail with photos, VIN, bid count, specs, and a sticky bottom bar with status, current bid, "Place bid / proxy" and a quick +$100 bid.
- **Copart** ([App Store](https://apps.apple.com/ca/app/copart-online-auto-auctions/id414275302)): screenshots are mostly marketing and a tile dashboard, not much to learn for the buyer flow.
- ACV's buyer app was not found on the Canadian App Store under that name.
