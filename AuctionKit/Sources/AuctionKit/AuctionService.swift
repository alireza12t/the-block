import Foundation

/// What the buyer asks the auction to do.
public enum BidRequest: Sendable, Hashable {
    case bid(amount: Int)
    case buyNow
}

/// The auction's answer to an accepted request: what was saved, and the lot right after it.
public struct BidReceipt: Sendable, Hashable {
    /// The saved action. Its `at` is when the request arrived, not when the buyer tapped.
    public let action: BuyerAction
    public let lot: LotState

    public init(action: BuyerAction, lot: LotState) {
        self.action = action
        self.lot = lot
    }

    public var vehicleID: String { action.vehicleID }
    public var acceptedAt: Date { action.date }
}

/// Why a request didn't go through. A network failure means nothing was placed. A rejection
/// means the request arrived and the rules said no (the world moved while it was on the way).
public enum AuctionServiceError: Error, Sendable, Hashable {
    case offline
    case timedOut
    case serverUnavailable
    /// The bid arrived and broke a rule. Never carries `.ok`.
    case bidRejected(BidValidation)
    /// Buy now arrived and broke a rule. Never carries `.ok`.
    case buyNowRejected(BuyNowValidation)
    case unknownVehicle
    /// The store allows one request per lot at a time.
    case requestInProgress
    /// The demo was reset while the request was on its way, so it was refused.
    case auctionsRestarted
    /// The request was fine but couldn't be written to the device, so it wasn't accepted.
    case couldNotSave

    /// The request never got an answer, so trying again can work.
    public var isNetworkFailure: Bool {
        switch self {
        case .offline, .timedOut, .serverUnavailable: true
        default: false
        }
    }

    /// A plain sentence for the screen. Network failures say nothing was placed. Pass nil when the
    /// kind of request isn't known.
    public func message(for request: BidRequest?) -> String {
        let thing: String
        switch request {
        case .bid: thing = "bid"
        case .buyNow: thing = "purchase"
        case nil: thing = "request"
        }
        switch self {
        case .offline:
            return "You're offline. Your \(thing) wasn't placed."
        case .timedOut, .serverUnavailable:
            return "Couldn't reach the auction. Your \(thing) wasn't placed."
        case .unknownVehicle:
            return "This vehicle isn't available any more."
        case .requestInProgress:
            return "Your \(thing) is still being sent."
        case .auctionsRestarted:
            return "The auctions restarted. Your \(thing) wasn't placed."
        case .couldNotSave:
            return "Couldn't save your \(thing) on this device, so it wasn't placed."
        case .bidRejected(let reason):
            return Self.message(for: reason)
        case .buyNowRejected(let reason):
            return Self.message(for: reason)
        }
    }

    private static func message(for reason: BidValidation) -> String {
        switch reason {
        case .ok: ""
        case .notOpenYet: "This auction hasn't opened yet."
        case .ended: "The auction ended before your bid arrived."
        case .belowMinimum(let minimum): "Another bidder got there first. The new minimum is \(dollars(minimum))."
        case .notAStep: "Bids go up in steps of \(dollars(BidRules.increment))."
        case .alreadyLeading: "You're already the high bidder."
        case .atOrAboveBuyNow: "That's at or above the Buy now price. Use Buy now instead."
        case .alreadyBought: "You already bought this vehicle."
        }
    }

    private static func message(for reason: BuyNowValidation) -> String {
        switch reason {
        case .ok: ""
        case .notOpenYet: "This auction hasn't opened yet."
        case .ended: "The auction ended before your purchase arrived."
        case .alreadyBought: "You already bought this vehicle."
        case .noBuyNowPrice: "This vehicle has no Buy now price."
        case .bidReachedBuyNow: "The price reached the Buy now price, so Buy now is no longer available."
        }
    }

    private static func dollars(_ amount: Int) -> String {
        amount.formatted(.currency(code: "CAD").precision(.fractionLength(0)))
    }
}

extension AuctionServiceError: LocalizedError {
    public var errorDescription: String? { message(for: nil) }
}

/// The auction's side of the app, as the app sees it. Everything goes through here so the screens
/// have real loading and error states.
public protocol AuctionService: Sendable {
    func loadInventory() async throws -> [Vehicle]
    func placeBid(vehicleID: String, amount: Int) async throws -> BidReceipt
    func buyNow(vehicleID: String) async throws -> BidReceipt
}

/// Where the service finds the buyer's ledger. A request that has arrived is judged and saved in
/// one step, so nothing can change the lot between the check and the save.
public protocol LedgerAccess: Sendable {
    /// Checks `request` against the lot as it is at `now`. If it is allowed, saves the action
    /// stamped with that same `now` and returns the receipt. If not, saves nothing.
    func receive(_ request: BidRequest, vehicleID: String, at now: Date) async -> Result<BidReceipt, AuctionServiceError>
}
