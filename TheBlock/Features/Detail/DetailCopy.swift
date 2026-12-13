import AuctionKit
import Foundation

/// Every sentence the detail screen shows, as pure functions, so the wording is tested without a view.
enum DetailCopy {
    // MARK: Time

    /// "1d 4h", "2h 30m", "12m 40s", "40s". Shared with the inventory badge.
    static func remaining(until end: Date, now: Date) -> String {
        CountdownFormat.short(end.timeIntervalSince(now))
    }

    /// The same time for VoiceOver. Under an hour it names minutes only, so it doesn't change every second.
    static func spokenRemaining(until end: Date, now: Date) -> String {
        let total = max(0, Int(end.timeIntervalSince(now)))
        let days = total / 86_400, hours = total % 86_400 / 3_600, minutes = total % 3_600 / 60
        if days > 0 { return "\(plural(days, "day")) \(plural(hours, "hour"))" }
        if hours > 0 { return "\(plural(hours, "hour")) \(plural(minutes, "minute"))" }
        if minutes > 0 { return plural(minutes, "minute") }
        return "less than a minute"
    }

    static func plural(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }

    // MARK: Price block

    /// The small label above the big price.
    static func priceLabel(for state: LotState) -> String {
        switch state.phase {
        case .upcoming: state.currentBid == nil ? "Starting bid" : "Highest pre-bid"
        case .live: state.currentBid == nil ? "Starting bid" : "Current bid"
        case .ended(.wonByBuyNow): "Bought for"
        case .ended: state.currentBid == nil ? "Starting bid" : "Final bid"
        }
    }

    /// "9 bids · opened at $26,500", "No bids yet", "3 pre-bids · opened at $9,000", or
    /// "Bought with Buy now" once a Buy now ended it (a bid count would contradict "Bought for").
    static func bidSummary(for state: LotState, locale: Locale = .current) -> String {
        if state.isBought { return boughtWithBuyNow }
        let noun: String
        if case .upcoming = state.phase { noun = "pre-bid" } else { noun = "bid" }
        guard state.bidCount > 0 else { return "No bids yet" }
        return "\(plural(state.bidCount, noun)) · opened at \(AuctionFormat.price(state.startingBid, locale: locale))"
    }

    static let boughtWithBuyNow = "Bought with Buy now"

    // MARK: Reserve

    struct ReserveLine: Equatable {
        let headline: String
        let detail: String
    }

    static func reserve(_ status: ReserveStatus, ended: Bool) -> ReserveLine {
        switch status {
        case .met:
            ReserveLine(
                headline: ended ? "Reserve met" : "Reserve met: this car will sell",
                detail: ended ? "The seller's minimum price was reached." : "The seller's minimum price has been reached."
            )
        case .notMet:
            ReserveLine(
                headline: ended ? "Reserve not met" : "Reserve not met yet",
                detail: ended
                    ? "The seller's minimum price wasn't reached."
                    : "The seller's minimum price hasn't been reached. If bidding ends below it, the seller decides whether to sell."
            )
        case .noReserve:
            ReserveLine(headline: "No reserve", detail: "The highest bid wins, whatever the price.")
        }
    }

    // MARK: Where the buyer stands

    struct Standing: Equatable {
        enum Tone: Equatable { case winning, outbid, ended, neutral }
        let tone: Tone
        let headline: String
        let detail: String?
    }

    /// The buyer's position on a live lot, or nil when there is nothing to say.
    static func liveStanding(for state: LotState, locale: Locale = .current) -> Standing? {
        guard case .live = state.phase else { return nil }
        let current = state.currentBid.map { AuctionFormat.price($0, locale: locale) } ?? ""
        switch state.leader {
        case .buyer:
            return Standing(tone: .winning, headline: "You're winning", detail: "Nothing to do. If someone outbids you, it shows here and in My bids right away.")
        case .otherDealer:
            guard let mine = state.buyerHighestBid else { return nil }
            return Standing(
                tone: .outbid, headline: "You've been outbid",
                detail: "Another dealer bid \(current). Your bid was \(AuctionFormat.price(mine, locale: locale))."
            )
        case .nobody:
            return nil
        }
    }

    /// The result of an ended lot in plain words, one case per outcome (board D).
    static func endedStanding(for state: LotState, title: String, locale: Locale = .current) -> Standing? {
        guard let outcome = state.outcome else { return nil }
        let final = state.currentBid.map { AuctionFormat.price($0, locale: locale) } ?? ""
        let mine = state.buyerHighestBid.map { AuctionFormat.price($0, locale: locale) } ?? ""
        switch outcome {
        case .won:
            let why = state.reserveStatus == .noReserve ? "No reserve, so the highest bid wins." : "Your bid met the reserve."
            return Standing(tone: .winning, headline: "You won at \(final)", detail: "\(title). \(why)")
        case .wonByBuyNow:
            return Standing(tone: .winning, headline: "Bought for \(final)", detail: "You used Buy now, so bidding closed for everyone.")
        case .reserveNotMet:
            return Standing(tone: .ended, headline: "You were high bidder, reserve not met", detail: "Your \(mine) was the top bid. Not sold unless the seller accepts.")
        case .lostToHigherBid:
            if state.reserveStatus == .notMet {
                return Standing(tone: .ended, headline: "Another dealer outbid you", detail: "The top bid was \(final). Not sold unless the seller accepts. Your bid was \(mine).")
            }
            return Standing(tone: .ended, headline: "Sold to another buyer at \(final)", detail: "You were outbid before it closed. Your bid was \(mine).")
        case .soldToOther:
            return Standing(tone: .ended, headline: "Sold to another buyer at \(final)", detail: "You didn't bid on this one.")
        case .endedReserveNotMet:
            return Standing(tone: .ended, headline: "Ended, reserve not met", detail: "The top bid of \(final) stayed below the reserve. Not sold unless the seller accepts.")
        case .endedNoBids:
            return Standing(tone: .ended, headline: "Ended with no bids", detail: "Nobody bid on this one.")
        }
    }

    // MARK: Condition and title

    static func gradeSummary(_ grade: Double) -> String {
        switch GradeBand(grade: grade) {
        case .good: "Better than most cars of its age and mileage."
        case .average: "Expected wear for its age and mileage. Check the damage notes below."
        case .belowAverage: "More wear than expected. Read the report and damage notes closely."
        case .heavyDamage: "Expect major repairs."
        }
    }

    /// How many of the five grade segments are filled: the grade rounded to the nearest whole number.
    static func filledSegments(_ grade: Double) -> Int {
        min(5, max(0, Int((grade + 0.5).rounded(.down))))
    }

    enum TitleKind: Equatable {
        case clean, rebuilt, salvage, other(String)

        init(_ status: String) {
            switch status.lowercased() {
            case "clean": self = .clean
            case "rebuilt": self = .rebuilt
            case "salvage": self = .salvage
            default: self = .other(status)
            }
        }

        /// Salvage and rebuilt get a warning block under the price.
        var isWarning: Bool {
            switch self {
            case .rebuilt, .salvage: true
            default: false
            }
        }

        var headline: String {
            switch self {
            case .clean: "Clean title"
            case .rebuilt: "Rebuilt title"
            case .salvage: "Salvage title"
            case .other(let text): text.capitalized
            }
        }

        var explanation: String {
            switch self {
            case .clean: "No salvage or rebuilt brand."
            case .rebuilt: "Once a total loss, since repaired and inspected. It can usually be registered, but check resale value and insurance."
            case .salvage: "Declared a total loss by an insurer. Can't be registered for the road in most provinces until rebuilt and inspected."
            case .other: "Check the seller's report for what this means."
            }
        }
    }

    // MARK: Places and names

    /// "Truck · Dark Green · 58,993 km · Surrey, BC"
    static func subtitle(of vehicle: Vehicle, locale: Locale = .current) -> String {
        [sentenceCase(vehicle.bodyStyle), vehicle.exteriorColor, AuctionFormat.kilometres(vehicle.odometerKm, locale: locale),
         "\(vehicle.city), \(Province.shortCode(vehicle.province))"].joined(separator: " · ")
    }

    /// "sedan" to "Sedan", but "SUV" and "CVT" stay as they are.
    static func sentenceCase(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    static func place(of vehicle: Vehicle) -> String {
        "\(vehicle.city), \(Province.spokenName(vehicle.province))"
    }
}

/// What the floating bid bar shows and allows, decided in one place.
struct BidBarModel: Equatable {
    enum Primary: Equatable {
        case bid(Int)
        case opensAt(Date)
    }

    var primary: Primary
    /// False when you already lead: the bar then has no Bid button (board B), only Buy now.
    var showsBid = true
    var canBid: Bool
    /// The Buy now price when the button should be there, else nil.
    var buyNowPrice: Int?
    var canBuyNow: Bool
    /// Why the bid button is off, in words, for the solid card above the buttons. Nil when it works,
    /// when the label says it (opens in ...), or when you lead: the card in the page says "You're winning".
    var reason: String?
    /// Whether the bar announces `reason` to VoiceOver when it appears. Off for "still sending" (the
    /// bid sheet announces that).
    var announcesReason = true

    /// Nil when there is nothing to show: ended lots, or you lead and there is no Buy now and no reason.
    static func make(state: LotState, isOnline: Bool, requestInFlight: Bool) -> BidBarModel? {
        switch state.phase {
        case .ended:
            return nil
        case .upcoming(let startsAt):
            return BidBarModel(primary: .opensAt(startsAt), canBid: false, buyNowPrice: nil, canBuyNow: false, reason: nil)
        case .live:
            let minimum = state.minimumNextBid
            let buyNow = state.buyNowAvailable ? state.buyNowPriceInPlay : nil
            let leads = state.leader == .buyer
            let reason: String? = if !isOnline {
                "Bidding is paused while you're offline."
            } else if requestInFlight {
                "Your last request is still sending. Please wait."
            } else if leads {
                nil
            } else if let cap = state.buyNowPriceInPlay, minimum >= cap {
                "Bids can't go higher. Use Buy now."
            } else {
                nil
            }
            // You lead, nothing to say and no Buy now: the bar would be an empty strip, so there is none.
            if leads, reason == nil, buyNow == nil { return nil }
            return BidBarModel(
                primary: .bid(minimum),
                showsBid: !leads,
                canBid: reason == nil && !leads, buyNowPrice: buyNow,
                canBuyNow: buyNow != nil && isOnline && !requestInFlight,
                reason: reason,
                announcesReason: !requestInFlight
            )
        }
    }
}
