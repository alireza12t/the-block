import Foundation

/// The rules for a request that has just arrived, as a pure function so the backend and the tests
/// judge requests the same way.
public enum AuctionDesk {
    /// Derives the lot at `now`, checks the request, and on success appends the action to `ledger`
    /// with `at` = `now`. That is the same `now` the rules were checked at, which the replay needs.
    /// On failure the ledger is untouched.
    public static func receive(
        _ request: BidRequest,
        vehicle: Vehicle,
        window: AuctionWindow,
        ledger: inout BuyerLedger,
        rival: any RivalBidding,
        now: Date
    ) -> Result<BidReceipt, AuctionServiceError> {
        func lot() -> LotState {
            LotState.derive(
                vehicle: vehicle,
                window: window,
                actions: ledger.actions(for: vehicle.id),
                rival: rival,
                now: now
            )
        }

        let action: BuyerAction
        switch request {
        case .bid(let amount):
            let reason = BidRules.validate(amount: amount, state: lot(), now: now)
            guard reason == .ok else { return .failure(.bidRejected(reason)) }
            action = .bid(vehicleID: vehicle.id, amount: amount, at: now)
        case .buyNow:
            let reason = BidRules.validateBuyNow(state: lot(), now: now)
            guard reason == .ok else { return .failure(.buyNowRejected(reason)) }
            action = .buyNow(vehicleID: vehicle.id, at: now)
        }
        ledger.append(action)
        return .success(BidReceipt(action: action, lot: lot()))
    }
}
