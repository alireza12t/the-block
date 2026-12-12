import AuctionKit
import Foundation

/// What decides whether a lot is in the inventory list and where, apart from its price.
struct LotListFacts: Equatable {
    let phase: AuctionPhase
    let window: AuctionWindow
    let buyNowInPlay: Bool
    let reserveMetOrNone: Bool

    init(state: LotState, window: AuctionWindow) {
        phase = state.phase.kind
        self.window = window
        buyNowInPlay = state.buyNowPriceInPlay != nil
        reserveMetOrNone = state.reserveStatus != .notMet
    }
}

/// One value per lot for the inventory list, with a number that goes up each time the values
/// change. The list caches its results on that number instead of comparing every lot.
struct ListValues<Value: Equatable>: Equatable {
    private(set) var byID: [String: Value] = [:]
    private(set) var revision = 0

    /// The next version holding `values`, or nil when nothing changed and `force` is false.
    func replaced(with values: [String: Value], force: Bool = false) -> ListValues? {
        guard force || values != byID else { return nil }
        return ListValues(byID: values, revision: revision + 1)
    }
}
