import Foundation

/// The simulated other dealer. It's fake, and a pure function of the lot, the buyer's bid and when
/// it was placed, so the same bids always get the same replies, across launches too.
///
/// About half the lots have a rival. It answers each buyer bid 4 to 10 seconds later with one $100
/// step, never in the last 30 seconds of the auction, and never above its ceiling.
public struct RivalBidder: RivalBidding {
    /// Off for UI tests, so nobody else ever bids.
    public let isEnabled: Bool

    /// The rival never replies when the reply would land this close to the end, or later.
    public static let quietPeriod: TimeInterval = 30
    static let minimumDelayMilliseconds: UInt64 = 4_000
    static let maximumDelayMilliseconds: UInt64 = 10_000

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public func reply(toBuyerBid amount: Int, placedAt: Date, vehicle: Vehicle, window: AuctionWindow) -> RivalBid? {
        guard isEnabled, Self.hasRival(vehicle) else { return nil }
        let replyAmount = amount + BidRules.increment
        guard replyAmount <= Self.ceiling(for: vehicle) else { return nil }
        let replyAt = placedAt.addingTimeInterval(Self.delay(for: vehicle, buyerBid: amount))
        guard replyAt >= window.startsAt,
              replyAt < window.endsAt.addingTimeInterval(-Self.quietPeriod)
        else { return nil }
        return RivalBid(amount: replyAmount, at: replyAt)
    }

    // MARK: Per-lot traits, all from the stable hash

    static func hasRival(_ vehicle: Vehicle) -> Bool {
        draw(vehicle, "rival") % 2 == 0
    }

    /// The highest the rival will go: the reserve plus 5 to 10%, or with no reserve the seed bid plus
    /// 10 to 20%. On buy now lots it also stays at least $100 under buy now, so the rival never ends
    /// the lot. Buy now alone isn't the ceiling, or the rival would grind up to it on every lot.
    static func ceiling(for vehicle: Vehicle) -> Int {
        let roll = draw(vehicle, "ceiling")
        let ceiling: Int
        if let reserve = vehicle.reservePrice {
            let percent = 5 + Int(roll % 6)
            ceiling = roundedDown(reserve * (100 + percent) / 100)
        } else {
            let seed = vehicle.currentBid ?? vehicle.startingBid
            let percent = 10 + Int(roll % 11)
            ceiling = roundedDown(seed * (100 + percent) / 100)
        }
        guard let buyNow = vehicle.buyNowPrice else { return ceiling }
        return min(ceiling, buyNow - BidRules.increment)
    }

    /// Mixed with the bid amount, so each bid on a lot gets its own delay.
    static func delay(for vehicle: Vehicle, buyerBid amount: Int) -> TimeInterval {
        let span = maximumDelayMilliseconds - minimumDelayMilliseconds + 1
        let milliseconds = minimumDelayMilliseconds + draw(vehicle, "delay:\(amount)") % span
        return TimeInterval(milliseconds) / 1_000
    }

    private static func roundedDown(_ amount: Int) -> Int {
        amount / BidRules.increment * BidRules.increment
    }

    /// One value per lot and purpose. FNV-1a alone has weak low bits (the last bit is just the
    /// parity of the input), so the result goes through the SplitMix64 finalizer before any `%`.
    private static func draw(_ vehicle: Vehicle, _ purpose: String) -> UInt64 {
        let lotHash = StableHash.fnv1a64(vehicle.id)
        return StableHash.mix(StableHash.fnv1a64("|" + purpose, continuing: lotHash))
    }
}

/// Hashes that give the same value on every launch and device, unlike Swift's `Hasher`.
enum StableHash {
    static let fnvOffsetBasis: UInt64 = 0xcbf2_9ce4_8422_2325
    static let fnvPrime: UInt64 = 0x0000_0100_0000_01b3

    /// FNV-1a, 64 bit, over the string's UTF-8 bytes.
    static func fnv1a64(_ string: String, continuing hash: UInt64 = fnvOffsetBasis) -> UInt64 {
        var hash = hash
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* fnvPrime
        }
        return hash
    }

    /// The SplitMix64 finalizer: spreads every input bit over the whole output.
    static func mix(_ value: UInt64) -> UInt64 {
        var z = value
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
}
