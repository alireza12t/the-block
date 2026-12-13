import AuctionKit
import Foundation
import Observation

/// Owns one lot's bid and Buy now attempt, so it outlives the sheet: the request, the amount the
/// buyer picked, the inline failure, and the banner left on the detail screen. The detail screen
/// holds it, and the sheets are views over it.
///
/// Whether a request is on its way comes from `store.inFlight`, which also survives the sheet.
@MainActor @Observable
final class BidFlow {
    /// What the open sheet shows after a request that came back without placing anything.
    struct Failure: Equatable, Identifiable {
        let id = UUID()
        let message: String
        let request: BidRequest
        /// Show "Try again" for the same request.
        let canRetry: Bool
    }

    /// The amount the buyer chose, or nil for "the minimum". Always run it through `BidAmounts.clamp`.
    private(set) var selectedAmount: Int?
    private(set) var failure: Failure?
    private(set) var banner: BidResultBanner?
    /// True from the moment a request is sent until the sheet has been told the outcome.
    private(set) var isSubmitting = false
    /// The request this flow is sending, so the button can keep saying the amount until the outcome is shown.
    private(set) var submitted: BidRequest?
    /// The result the confirm button shows for a moment before the sheet closes ("You're winning at $34,500").
    /// The button is the status: the outcome appears where the buyer's thumb already is.
    private(set) var confirmation: String?
    /// The lot as it was when the request was sent, kept until the sheet is gone. A bid that lands
    /// changes the lot under the sheet (you now lead, the range is gone), and the sheet must not
    /// redraw itself while it closes.
    private(set) var heldState: LotState?
    @ObservationIgnored private var isSheetOpen = false
    @ObservationIgnored private var keepsStateOnNextAppearance = false
    /// How long "Placing bid…" stays on screen at least, so a fast reply doesn't flash the spinner for a few frames.
    @ObservationIgnored private let minimumSendingTime: Duration
    /// How long the button shows the result before the sheet closes. Zero closes at once.
    @ObservationIgnored private let successHoldTime: Duration
    /// How the hold waits. Real time in the app; tests pass their own so they don't race the clock.
    @ObservationIgnored private let pause: @MainActor (Duration) async -> Void

    nonisolated static let defaultSendingTime: Duration = .milliseconds(600)
    nonisolated static let defaultSuccessHoldTime: Duration = .milliseconds(900)

    init(
        minimumSendingTime: Duration = BidFlow.defaultSendingTime,
        successHoldTime: Duration = BidFlow.defaultSuccessHoldTime,
        pause: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.minimumSendingTime = minimumSendingTime
        self.successHoldTime = successHoldTime
        self.pause = pause
    }

    // MARK: Sheet lifecycle

    /// The screen under an open sheet is being rebuilt (a phone turning between tabs and split view),
    /// so the sheet will appear again. Its amount and failure message are kept, not reset.
    func keepSheetStateForReappearance() {
        keepsStateOnNextAppearance = true
    }

    func sheetAppeared() {
        isSheetOpen = true
        if keepsStateOnNextAppearance {
            keepsStateOnNextAppearance = false
            return
        }
        guard !isSubmitting else { return }
        selectedAmount = nil
        failure = nil
        confirmation = nil
    }

    func sheetDisappeared() {
        isSheetOpen = false
        heldState = nil
        confirmation = nil
    }

    // MARK: The amount

    func select(_ amount: Int) {
        selectedAmount = amount
        failure = nil
    }

    // MARK: The banner

    func dismissBanner() {
        banner = nil
    }

    /// Drops "You're winning" once the lot says otherwise.
    func reconcile(with state: LotState) {
        if let banner, banner.isStale(for: state) { self.banner = nil }
    }

    // MARK: Sending

    /// True while a request for this lot is on its way, whether this flow sent it or it is still
    /// out after the sheet that sent it went away (`store.inFlight`).
    func isSending(vehicleID: String, store: AuctionStore) -> Bool {
        isSubmitting || store.inFlight[vehicleID] != nil
    }

    /// What the sheets show as busy: sending, and also closing after a placed request, so the sheet
    /// keeps its spinner instead of redrawing with the new lot while it slides away. The detail bar
    /// uses `isSending`, since it stays on screen after the sheet is gone.
    func sheetIsBusy(vehicleID: String, store: AuctionStore) -> Bool {
        isSending(vehicleID: vehicleID, store: store) || heldState != nil
    }

    /// Sends the request and settles what the screens show. Returns true when the sheet should close.
    /// Never throws, and keeps going if the caller is cancelled (the store's request does too).
    func submit(_ request: BidRequest, vehicleID: String, store: AuctionStore) async -> Bool {
        guard !isSubmitting else { return false }
        isSubmitting = true
        submitted = request
        heldState = store.state(forVehicleID: vehicleID)
        failure = nil
        confirmation = nil
        defer {
            isSubmitting = false
            submitted = nil
        }

        let started = ContinuousClock.now
        let outcome: BidOutcome
        switch request {
        case .bid(let amount): outcome = await store.placeBid(vehicleID: vehicleID, amount: amount)
        case .buyNow: outcome = await store.buyNow(vehicleID: vehicleID)
        }
        let elapsed = ContinuousClock.now - started
        if elapsed < minimumSendingTime { await pause(minimumSendingTime - elapsed) }

        switch outcome {
        case .placed(let receipt):
            selectedAmount = nil
            let reserveWasMet = heldState.map { $0.reserveStatus != .notMet }
            var result = BidCopy.successBanner(for: receipt, request: request, reserveWasMet: reserveWasMet)
            // The lot may have ended while the spinner was held: then there is no win to show.
            let stillTrue = store.state(forVehicleID: vehicleID).map { !result.isStale(for: $0) } ?? true
            if isSheetOpen, stillTrue, successHoldTime > .zero {
                confirmation = BidCopy.confirmedTitle(for: request, banner: result)
                result.shownInSheet = true
                await pause(successHoldTime)
            }
            banner = result
            if let state = store.state(forVehicleID: vehicleID) { reconcile(with: state) }
            return finish(closing: true)
        case .failed(let error):
            let plan = BidFailurePlan.make(for: error, request: request, lot: store.state(forVehicleID: vehicleID))
            switch plan.action {
            case .tryAgain:
                failure = Failure(message: plan.message, request: request, canRetry: true)
            case .stay:
                // Back to the new minimum.
                selectedAmount = nil
                failure = Failure(message: plan.message, request: request, canRetry: false)
            case .close:
                banner = BidCopy.problemBanner(plan.message)
                return finish(closing: true)
            }
            // Nobody is looking at the sheet any more, so put it where they will see it.
            if !isSheetOpen {
                banner = BidCopy.problemBanner(plan.message)
                failure = nil
                return finish(closing: true)
            }
            return finish(closing: false)
        }
    }

    /// Lets go of the held lot unless the sheet is about to close, which clears it once it is gone.
    private func finish(closing: Bool) -> Bool {
        if !closing || !isSheetOpen { heldState = nil }
        return closing
    }
}
