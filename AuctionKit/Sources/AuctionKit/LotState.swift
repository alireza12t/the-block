import Foundation

public enum Leader: Sendable, Hashable {
    case nobody
    case buyer
    case otherDealer
}

/// The reserve amount itself is never exposed (decision 3).
public enum ReserveStatus: Sendable, Hashable {
    case met
    case notMet
    case noReserve
}

public enum EndedOutcome: Sendable, Hashable {
    /// The buyer was the high bidder and the reserve was met or there was none.
    case won
    /// The buyer used Buy now.
    case wonByBuyNow
    /// The buyer was the high bidder but below the reserve. The seller decides.
    case reserveNotMet
    /// The buyer bid but another dealer was high at the close. Check `reserveStatus` to tell if it sold.
    case lostToHigherBid
    /// The buyer never bid. Another dealer was high and the reserve was met or there was none.
    case soldToOther
    /// The buyer never bid. Another dealer was high but below the reserve, so it didn't sell.
    case endedReserveNotMet
    case endedNoBids
}

public enum LotPhase: Sendable, Hashable {
    case upcoming(startsAt: Date)
    case live(endsAt: Date, endingSoon: Bool)
    case ended(EndedOutcome)
}

/// A bid from another dealer, in reply to one of the buyer's bids.
public struct RivalBid: Sendable, Hashable {
    public let amount: Int
    public let at: Date

    public init(amount: Int, at: Date) {
        self.amount = amount
        self.at = at
    }
}

/// Hook for the simulated rival (task 4). `derive` asks it once per accepted buyer bid and replays
/// the reply at its time. Replies after `now`, outside the live window or no longer valid are dropped.
public protocol RivalBidding: Sendable {
    func reply(toBuyerBid amount: Int, placedAt: Date, vehicle: Vehicle, window: AuctionWindow) -> RivalBid?
}

/// Nobody else ever bids.
public struct NoRival: RivalBidding {
    public init() {}

    public func reply(toBuyerBid amount: Int, placedAt: Date, vehicle: Vehicle, window: AuctionWindow) -> RivalBid? {
        nil
    }
}

/// Everything the UI needs about one lot at one moment. Derived from the seed data and the buyer's
/// actions every time, never stored or mutated.
public struct LotState: Sendable, Hashable {
    public let vehicleID: String
    public let window: AuctionWindow
    public let phase: LotPhase
    public let startingBid: Int
    /// Nil when nobody has bid. On upcoming lots the seed bids are pre-bids and count as bids.
    public let currentBid: Int?
    public let bidCount: Int
    public let leader: Leader
    /// The buyer's highest accepted bid on this lot, if any.
    public let buyerHighestBid: Int?
    public let reserveStatus: ReserveStatus
    /// The lot's buy now price, if it has one, even after it stops being available.
    public let buyNowPrice: Int?
    public let isBought: Bool

    public var minimumNextBid: Int {
        BidRules.minimumNextBid(currentBid: currentBid, startingBid: startingBid)
    }

    /// The buy now price while it still applies: not bought, and the current bid is below it.
    /// Bids must stay under it while it applies.
    public var buyNowPriceInPlay: Int? {
        guard !isBought, let buyNowPrice, (currentBid ?? 0) < buyNowPrice else { return nil }
        return buyNowPrice
    }

    /// Whether to show the Buy now button: only while live.
    public var buyNowAvailable: Bool {
        guard buyNowPriceInPlay != nil, case .live = phase else { return false }
        return true
    }

    public var outcome: EndedOutcome? {
        guard case .ended(let outcome) = phase else { return nil }
        return outcome
    }

    public var hasBuyerBid: Bool { buyerHighestBid != nil }

    /// The buyer bid on this lot or bought it. Use this to pick lots for My bids.
    public var buyerInvolved: Bool { hasBuyerBid || isBought }
}

extension LotState {
    /// Replays the seed data and the buyer's actions for this lot in time order, stopping at `now`.
    /// Actions for other lots, actions after `now`, and actions that break the rules at their moment
    /// are skipped, so the result never depends on the order of `actions`.
    public static func derive(
        vehicle: Vehicle,
        window: AuctionWindow,
        actions: [BuyerAction],
        rival: any RivalBidding = NoRival(),
        now: Date
    ) -> LotState {
        var book = Book(vehicle: vehicle, window: window)
        let ordered = actions
            .filter { $0.vehicleID == vehicle.id && $0.date <= now }
            .sorted(by: replayOrder)

        var pending: PendingReply?
        for action in ordered {
            // A reply at the same instant goes first, matching what `derive(now:)` showed the store then.
            if let reply = pending, reply.bid.at <= action.date {
                book.applyRival(reply)
                pending = nil
            }
            switch action {
            case .bid(_, let amount, let at):
                guard BidRules.validate(amount: amount, state: book.state(at: at), now: at) == .ok else { continue }
                book.applyBuyerBid(amount)
                if let bid = rival.reply(toBuyerBid: amount, placedAt: at, vehicle: vehicle, window: window) {
                    pending = PendingReply(bid: bid, answering: amount)
                }
            case .buyNow(_, let at):
                guard BidRules.validateBuyNow(state: book.state(at: at), now: at) == .ok else { continue }
                book.applyBuyNow()
                pending = nil
            }
        }
        if let reply = pending, reply.bid.at <= now {
            book.applyRival(reply)
        }
        return book.state(at: now)
    }

    /// Time order, with a tie-break on content so shuffled input replays the same way.
    private static func replayOrder(_ a: BuyerAction, _ b: BuyerAction) -> Bool {
        if a.date != b.date { return a.date < b.date }
        return a.tieBreakKey < b.tieBreakKey
    }
}

private struct PendingReply {
    let bid: RivalBid
    /// The buyer bid this reply answers. If the price has moved on, the reply is stale.
    let answering: Int
}

/// The running totals during a replay.
private struct Book {
    let vehicle: Vehicle
    let window: AuctionWindow
    var currentBid: Int?
    var bidCount: Int
    var leader: Leader
    var buyerHighestBid: Int?
    var isBought = false

    init(vehicle: Vehicle, window: AuctionWindow) {
        self.vehicle = vehicle
        self.window = window
        currentBid = vehicle.currentBid
        bidCount = vehicle.bidCount
        // Seed bids, including pre-bids on upcoming lots, all belong to other dealers.
        leader = vehicle.currentBid == nil ? .nobody : .otherDealer
    }

    mutating func applyBuyerBid(_ amount: Int) {
        currentBid = amount
        bidCount += 1
        leader = .buyer
        buyerHighestBid = max(buyerHighestBid ?? 0, amount)
    }

    /// Buy now ends the lot at the buy now price. It's a purchase, not a bid, so the count stays.
    mutating func applyBuyNow() {
        currentBid = vehicle.buyNowPrice
        leader = .buyer
        isBought = true
    }

    mutating func applyRival(_ reply: PendingReply) {
        let state = state(at: reply.bid.at)
        guard case .live = state.phase,
              state.leader == .buyer,
              state.currentBid == reply.answering,
              BidRules.checkAmount(reply.bid.amount, minimum: state.minimumNextBid, buyNowCap: state.buyNowPriceInPlay) == .ok
        else { return }
        currentBid = reply.bid.amount
        bidCount += 1
        leader = .otherDealer
    }

    var reserveStatus: ReserveStatus {
        guard let reserve = vehicle.reservePrice else { return .noReserve }
        // Only a real bid counts. With no bids the starting price doesn't meet the reserve.
        guard let currentBid else { return .notMet }
        return currentBid >= reserve ? .met : .notMet
    }

    func state(at now: Date) -> LotState {
        LotState(
            vehicleID: vehicle.id,
            window: window,
            phase: phase(at: now),
            startingBid: vehicle.startingBid,
            currentBid: currentBid,
            bidCount: bidCount,
            leader: leader,
            buyerHighestBid: buyerHighestBid,
            reserveStatus: reserveStatus,
            buyNowPrice: vehicle.buyNowPrice,
            isBought: isBought
        )
    }

    private func phase(at now: Date) -> LotPhase {
        if isBought { return .ended(.wonByBuyNow) }
        switch window.phase(at: now) {
        case .upcoming: return .upcoming(startsAt: window.startsAt)
        case .live: return .live(endsAt: window.endsAt, endingSoon: window.isEndingSoon(at: now))
        case .ended: return .ended(outcome)
        }
    }

    private var outcome: EndedOutcome {
        guard currentBid != nil else { return .endedNoBids }
        switch leader {
        case .nobody:
            return .endedNoBids
        case .buyer:
            return reserveStatus == .notMet ? .reserveNotMet : .won
        case .otherDealer:
            if buyerHighestBid != nil { return .lostToHigherBid }
            return reserveStatus == .notMet ? .endedReserveNotMet : .soldToOther
        }
    }
}

private extension BuyerAction {
    var tieBreakKey: (kind: Int, amount: Int) {
        switch self {
        case .bid(_, let amount, _): (0, amount)
        case .buyNow: (1, 0)
        }
    }
}
