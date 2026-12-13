import AuctionKit
import Foundation

/// How long is left (or until the start), as text. Pure, so tests can check every size.
enum CountdownFormat {
    /// "2d 3h", "1h 05m", "12m 40s", "42s". Never negative.
    static func short(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let days = total / 86_400
        let hours = total % 86_400 / 3_600
        let minutes = total % 3_600 / 60
        let seconds = total % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(String(format: "%02d", minutes))m" }
        if minutes > 0 { return "\(minutes)m \(String(format: "%02d", seconds))s" }
        return "\(seconds)s"
    }

    /// "12 minutes", "1 hour 5 minutes", "2 days 3 hours". Rounded down to the minute so a screen
    /// reader label doesn't change every second. Under a minute it says so.
    static func spoken(_ interval: TimeInterval, locale: Locale = .current) -> String {
        let minutes = max(0, Int(interval) / 60)
        guard minutes > 0 else { return "less than a minute" }
        let style = Duration.UnitsFormatStyle(
            allowedUnits: [.days, .hours, .minutes], width: .wide, maximumUnitCount: 2
        ).locale(locale)
        return Duration.seconds(minutes * 60).formatted(style)
    }
}

/// The reserve's symbol everywhere: a closed lock until it is met, then an open one. The shape and
/// the words carry it, so the green is never the only signal.
enum ReserveLock {
    static func symbol(for status: ReserveStatus) -> String {
        switch status {
        case .met: "lock.open.fill"
        case .notMet: "lock.fill"
        case .noReserve: "minus.circle"
        }
    }

    /// Spoken once when a car the buyer bid on crosses its reserve.
    static let metAnnouncement = "Reserve met. This car will sell."

    /// Whether a change from `old` to `new` is the moment the reserve was met, on a car the buyer bid on.
    static func isMetMoment(from old: LotState, to new: LotState) -> Bool {
        old.vehicleID == new.vehicleID && old.reserveStatus == .notMet && new.reserveStatus == .met && new.hasBuyerBid
    }
}

/// Where a buyer stands on a lot, for the small second badge on a row.
extension LotState {
    var buyerStatus: StatusKind? {
        switch phase {
        case .live:
            if leader == .buyer { return .winning }
            return hasBuyerBid ? .outbid : nil
        case .ended(let outcome):
            switch outcome {
            case .won: return .won
            case .wonByBuyNow: return .bought
            default: return nil
            }
        case .upcoming:
            return nil
        }
    }

    var statusKind: StatusKind {
        switch phase {
        case .upcoming: .upcoming
        case .live(_, let endingSoon): endingSoon ? .endingSoon : .live
        case .ended: .ended
        }
    }
}

/// Every word a list row shows, worked out once from a vehicle and its lot state. The row views
/// only lay these out. Nothing here reads the clock: the countdown is its own view.
struct LotRowContent: Equatable {
    let vehicle: Vehicle
    let state: LotState
    var locale: Locale = .current

    // MARK: Words on the row

    var title: String { vehicle.nameWithTrim }

    /// "2016 Jeep Wrangler" for the Compact view.
    var shortTitle: String { vehicle.name }

    var kilometres: String { AuctionFormat.kilometres(vehicle.odometerKm, locale: locale) }
    var province: String { Province.shortCode(vehicle.province) }
    var place: String { "\(vehicle.city), \(province)" }

    /// "Condition: Below average (2.0 of 5)"
    var condition: String { "Condition: \(AuctionFormat.gradeText(vehicle.conditionGrade))" }

    var damageNotes: String? {
        switch vehicle.damageNotes.count {
        case 0: nil
        case 1: "1 damage note"
        case let count: "\(count) damage notes"
        }
    }

    /// "Current bid", or "Starting bid" when nobody has bid. Ended lots say "Final bid".
    var priceLabel: String {
        guard state.currentBid != nil else { return "Starting bid" }
        if state.isBought { return "Bought for" }
        switch state.phase.kind {
        case .ended: return "Final bid"
        case .upcoming: return "Highest pre-bid"
        default: return "Current bid"
        }
    }

    var price: String { AuctionFormat.price(priceAmount, locale: locale) }

    /// The number behind `price`, for the rolling price.
    var priceAmount: Int { state.currentBid ?? state.startingBid }

    var bids: String {
        if state.isBought { return DetailCopy.boughtWithBuyNow }
        let noun = state.phase.kind == .upcoming ? "pre-bid" : "bid"
        return switch state.bidCount {
        case 0: "No bids yet"
        case let count: DetailCopy.plural(count, noun)
        }
    }

    var buyNow: String? {
        state.buyNowAvailable ? state.buyNowPriceInPlay.map { "Buy now \(AuctionFormat.price($0, locale: locale))" } : nil
    }

    /// Reserve in words. The amount is never shown.
    var reserve: String {
        switch state.reserveStatus {
        case .met: state.phase.kind == .ended ? "Reserve met" : "Reserve met: this car will sell"
        case .notMet: "Reserve not met"
        case .noReserve: "No reserve"
        }
    }

    var reserveShort: String {
        switch state.reserveStatus {
        case .met: "Reserve met"
        case .notMet: "Reserve not met"
        case .noReserve: "No reserve"
        }
    }

    var reserveSymbol: String { ReserveLock.symbol(for: state.reserveStatus) }

    /// "Salvage title" or "Rebuilt title". Nil for a clean title.
    var titleWarning: String? {
        switch vehicle.titleStatus.lowercased() {
        case "clean": nil
        case let other: "\(other.capitalized) title"
        }
    }

    // MARK: Compact view

    var compactDetails: String {
        "\(AuctionFormat.kilometresShort(vehicle.odometerKm)) · \(province) · \(AuctionFormat.gradeShort(vehicle.conditionGrade))"
    }

    /// The board writes "0 bids" in the Compact view.
    var compactReserveAndBids: String {
        if state.isBought { return "\(reserveShort) · \(DetailCopy.boughtWithBuyNow)" }
        let noun = state.phase.kind == .upcoming ? "pre-bid" : "bid"
        return "\(reserveShort) · \(DetailCopy.plural(state.bidCount, noun))"
    }

    // MARK: VoiceOver

    /// The whole row in full words. `timeText` is the spoken time from `timeLeftSpoken`.
    func accessibilityLabel(timeText: String?) -> String {
        var parts = [state.statusKind.word]
        if let buyer = buyerSpoken { parts.append(buyer) }
        if let timeText { parts.append(timeText) }
        parts.append(title)
        if let titleWarning { parts.append("Warning: \(titleWarning)") }
        parts.append("\(priceLabel) \(price)")
        parts.append(bids)
        if let buyNow { parts.append(buyNow) }
        parts.append(reserve)
        parts.append(AuctionFormat.kilometres(vehicle.odometerKm, locale: locale).replacingOccurrences(of: " km", with: " kilometres"))
        parts.append("\(vehicle.city), \(Province.spokenName(vehicle.province))")
        parts.append("Condition \(AuctionFormat.gradeText(vehicle.conditionGrade))")
        parts.append(damageNotes ?? "No damage notes")
        parts.append("Lot \(vehicle.lot)")
        return parts.joined(separator: ", ")
    }

    private var buyerSpoken: String? {
        switch state.buyerStatus {
        case .winning: "You're winning"
        case .outbid: "You've been outbid"
        case .won: "You won this car"
        case .bought: "You bought this car"
        default: nil
        }
    }

    /// "12 minutes left", "starts in 2 hours 14 minutes", nil once ended.
    func timeLeftSpoken(now: Date) -> String? {
        switch state.phase {
        case .live(let endsAt, _): "\(CountdownFormat.spoken(endsAt.timeIntervalSince(now), locale: locale)) left"
        case .upcoming(let startsAt): "Starts in \(CountdownFormat.spoken(startsAt.timeIntervalSince(now), locale: locale))"
        case .ended: nil
        }
    }
}
