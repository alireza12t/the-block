import AuctionKit
import SwiftUI

/// The Buy now confirm: the price, what it does, and a title warning when there is one.
struct BuyNowSheet: View {
    let vehicle: Vehicle
    let flow: BidFlow
    /// Closes the sheet from the detail screen once the purchase is made.
    let onPlaced: () -> Void

    @Environment(AuctionStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AccessibilityFocusState private var failureFocused: Bool

    var body: some View {
        let state = flow.heldState ?? store.state(forVehicleID: vehicle.id)
        let price = state?.buyNowPriceInPlay
        let sending = store.inFlight[vehicle.id]
        let isSending = flow.sheetIsBusy(vehicleID: vehicle.id, store: store)
        let reason = isSending ? nil : state.flatMap { BidCopy.buyNowUnavailableReason(state: $0, isOnline: store.isOnline) }
        let title = DetailCopy.TitleKind(vehicle.titleStatus)

        BidSheetScaffold(
            title: price.map { "Buy it now for \(AuctionFormat.price($0))?" } ?? "Buy now",
            subtitle: "\(vehicle.nameWithTrim) · Lot \(vehicle.lot)",
            isSending: isSending
        ) {
            if let state {
                if let price {
                    Text(BidCopy.buyNowNote(price: price))
                        .font(.body)
                        .foregroundStyle(BlockColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if title.isWarning { DetailTitleWarning(kind: title) }
                BidSummaryCard {
                    BidSummaryRow(label: "Price") {
                        Text(AuctionFormat.price(state.buyNowPrice ?? 0)).font(.title3.bold()).foregroundStyle(BlockColor.ink)
                    }
                    BidSummaryRow(label: DetailCopy.priceLabel(for: state)) {
                        Text(AuctionFormat.price(state.currentBid ?? state.startingBid)).bold().foregroundStyle(BlockColor.ink)
                    }
                    BidSummaryRow(label: "Time left") { BidTimeLeftValue(state: state) }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } footer: {
            VStack(spacing: 10) {
                if let failure = flow.failure, !isSending {
                    BidFailureBlock(message: failure.message)
                        .accessibilityFocused($failureFocused)
                        .accessibilityIdentifier("bid.failure")
                }
                if let reason { BidReasonLine(text: reason).accessibilityIdentifier("bid.reason") }
                BidConfirmRow(
                    confirmTitle: retry(price) ? "Try again" : (price.map { BidCopy.confirmBuyNow($0) } ?? "Buy now"),
                    sendingTitle: BidCopy.sendingTitle(for: flow.submitted ?? sending, fallback: BidCopy.sendingBuyNow),
                    isSending: isSending,
                    canConfirm: price != nil && reason == nil,
                    confirmSymbol: retry(price) ? "arrow.clockwise" : nil,
                    confirmIdentifier: "buynow.confirm",
                    confirmation: flow.confirmation,
                    failureID: flow.failure?.id,
                    onConfirm: send,
                    onCancel: { dismiss() }
                )
            }
        }
        .onAppear { flow.sheetAppeared() }
        .onDisappear { flow.sheetDisappeared() }
        .onChange(of: flow.failure) { _, failure in
            if failure != nil { failureFocused = true }
        }
        .sensoryFeedback(.error, trigger: flow.failure?.id)
        .sensoryFeedback(trigger: flow.confirmation) { _, new in new == nil ? nil : .success }
    }

    private func retry(_ price: Int?) -> Bool {
        guard let failure = flow.failure, failure.canRetry, failure.request == .buyNow else { return false }
        return price != nil
    }

    private func send() {
        guard !flow.isSubmitting else { return }
        AccessibilityNotification.Announcement("Buying").post()
        Task {
            if await flow.submit(.buyNow, vehicleID: vehicle.id, store: store) { onPlaced() }
        }
    }
}
