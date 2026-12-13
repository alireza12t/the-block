import AuctionKit
import SwiftUI

/// One step: the amount, the quick chips, the rules in words, and the confirm button.
/// No typed amount, so the buyer can't send a bid the rules would refuse.
struct BidSheet: View {
    let vehicle: Vehicle
    let flow: BidFlow
    /// Closes the sheet from the detail screen once the bid is placed.
    let onPlaced: () -> Void

    @Environment(AuctionStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AccessibilityFocusState private var failureFocused: Bool

    var body: some View {
        let state = flow.heldState ?? store.state(forVehicleID: vehicle.id)
        let limits = state.flatMap(BidAmounts.limits(for:))
        let amount = limits.map { BidAmounts.clamp(flow.selectedAmount ?? $0.minimum, to: $0) }
        let sending = store.inFlight[vehicle.id]
        let isSending = flow.sheetIsBusy(vehicleID: vehicle.id, store: store)
        // While a request is out the lot may already have changed under the sheet. Say nothing until it lands.
        let reason = isSending ? nil : state.flatMap { BidCopy.bidUnavailableReason(state: $0, isOnline: store.isOnline) }

        BidSheetScaffold(
            title: "Place a bid",
            subtitle: "\(vehicle.nameWithTrim) · Lot \(vehicle.lot)",
            isSending: isSending
        ) {
            if let state {
                if let limits, let amount {
                    BidAmountStepper(amount: amount, limits: limits, flow: flow)
                        .disabled(isSending || reason != nil)
                    BidChips(amount: amount, limits: limits, flow: flow)
                        .disabled(isSending || reason != nil)
                    Text(BidCopy.rangeExplanation(for: limits, state: state))
                        .font(.subheadline)
                        .foregroundStyle(BlockColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                summary(state)
                Text(BidCopy.bindingNote)
                    .font(.subheadline)
                    .foregroundStyle(BlockColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } footer: {
            footer(amount: amount, reason: reason, isSending: isSending, sendingRequest: sending)
        }
        .onAppear { flow.sheetAppeared() }
        .onDisappear { flow.sheetDisappeared() }
        .onChange(of: flow.failure) { _, failure in
            if failure != nil { failureFocused = true }
        }
        .sensoryFeedback(.error, trigger: flow.failure?.id)
        .sensoryFeedback(trigger: flow.confirmation) { _, new in new == nil ? nil : .success }
    }

    // MARK: Pieces

    private func summary(_ state: LotState) -> some View {
        let title = DetailCopy.TitleKind(vehicle.titleStatus)
        let notes = vehicle.damageNotes.count
        return BidSummaryCard {
            BidSummaryRow(label: DetailCopy.priceLabel(for: state)) {
                Text("\(AuctionFormat.price(state.currentBid ?? state.startingBid)) · \(state.bidCount == 0 ? "No bids yet" : DetailCopy.plural(state.bidCount, "bid"))")
                    .bold().foregroundStyle(BlockColor.ink)
            }
            BidSummaryRow(label: "Time left") { BidTimeLeftValue(state: state) }
            BidSummaryRow(label: "Reserve") {
                Text(DetailCopy.reserve(state.reserveStatus, ended: false).headline).bold().foregroundStyle(BlockColor.ink)
            }
            BidSummaryRow(label: "Condition") {
                Text("\(title.headline) · Grade \(AuctionFormat.gradeNumber(vehicle.conditionGrade)) · \(notes == 0 ? "No damage notes" : DetailCopy.plural(notes, "damage note"))")
                    .bold().foregroundStyle(BlockColor.ink)
            }
        }
    }

    @ViewBuilder
    private func footer(amount: Int?, reason: String?, isSending: Bool, sendingRequest: BidRequest?) -> some View {
        let retry = amount.map { flow.failure?.canRetry == true && flow.failure?.request == .bid(amount: $0) } ?? false
        VStack(spacing: 10) {
            if let failure = flow.failure, !isSending {
                BidFailureBlock(message: failure.message)
                    .accessibilityFocused($failureFocused)
                    .accessibilityIdentifier("bid.failure")
            }
            if let reason {
                BidReasonLine(text: reason).accessibilityIdentifier("bid.reason")
            }
            BidConfirmRow(
                confirmTitle: retry ? "Try again" : (amount.map { BidCopy.confirmBid($0) } ?? "Place bid"),
                sendingTitle: BidCopy.sendingTitle(for: flow.submitted ?? sendingRequest, fallback: BidCopy.sendingBid),
                isSending: isSending,
                canConfirm: amount != nil && reason == nil,
                confirmSymbol: retry ? "arrow.clockwise" : nil,
                confirmIdentifier: "bid.confirm",
                confirmation: flow.confirmation,
                failureID: flow.failure?.id,
                onConfirm: { if let amount { send(.bid(amount: amount)) } },
                onCancel: { dismiss() }
            )
        }
    }

    private func send(_ request: BidRequest) {
        guard !flow.isSubmitting else { return }
        AccessibilityNotification.Announcement("Placing bid").post()
        Task {
            if await flow.submit(request, vehicleID: vehicle.id, store: store) { onPlaced() }
        }
    }
}

/// Minus, the amount, plus. The amount is one adjustable element for VoiceOver: swipe up or down.
private struct BidAmountStepper: View {
    let amount: Int
    let limits: BidLimits
    let flow: BidFlow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { lower; amountText; raise }
            // At the largest text sizes the number gets the whole row.
            VStack(spacing: 12) {
                amountText
                HStack(spacing: 24) { lower; raise }
            }
        }
    }

    private var lower: some View {
        StepButton(symbol: "minus", label: "Lower bid by \(AuctionFormat.price(BidAmounts.step))", identifier: "bid.lower", isEnabled: BidAmounts.canLower(amount, in: limits)) {
            flow.select(BidAmounts.lowered(amount, in: limits))
        }
    }

    private var raise: some View {
        StepButton(symbol: "plus", label: "Raise bid by \(AuctionFormat.price(BidAmounts.step))", identifier: "bid.raise", isEnabled: BidAmounts.canRaise(amount, in: limits)) {
            flow.select(BidAmounts.raised(amount, by: BidAmounts.step, in: limits))
        }
    }

    private var amountText: some View {
        VStack(spacing: 2) {
            Text("Your bid")
                .font(.footnote)
                .foregroundStyle(BlockColor.ink2)
                .accessibilityIdentifier("bid.amount.caption")
            Text(AuctionFormat.price(amount))
                .font(.largeTitle.bold().monospacedDigit())
                .foregroundStyle(BlockColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier("bid.amount.value")
                .contentTransition(.numericText(value: Double(amount)))
                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: amount)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your bid")
        .accessibilityValue(AuctionFormat.price(amount))
        .accessibilityHint("Swipe up or down to change it by \(AuctionFormat.price(BidAmounts.step)).")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: flow.select(BidAmounts.raised(amount, by: BidAmounts.step, in: limits))
            case .decrement: flow.select(BidAmounts.lowered(amount, in: limits))
            @unknown default: break
            }
        }
        .accessibilityIdentifier("bid.amount")
    }
}

private struct StepButton: View {
    let symbol: String
    let label: String
    let identifier: String
    let isEnabled: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 52

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(isEnabled ? BlockColor.accent : BlockColor.ink2)
                .frame(width: size, height: size)
                .background(BlockColor.surface, in: Circle())
                .overlay { Circle().strokeBorder(isEnabled ? BlockColor.accent : BlockColor.controlBorder, lineWidth: 1.5) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// +$100, +$500, +$1,000: each adds to the amount on screen and stops at the maximum.
private struct BidChips: View {
    let amount: Int
    let limits: BidLimits
    let flow: BidFlow

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { chips }
            VStack(spacing: 8) { chips }
        }
    }

    @ViewBuilder private var chips: some View {
        ForEach(BidAmounts.chips, id: \.self) { delta in
            let enabled = BidAmounts.canRaise(amount, in: limits)
            Button {
                flow.select(BidAmounts.raised(amount, by: delta, in: limits))
            } label: {
                Text("+\(AuctionFormat.price(delta))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(enabled ? BlockColor.ink : BlockColor.ink2)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, 8)
                    .background(BlockColor.surface, in: Capsule())
                    .overlay { Capsule().strokeBorder(BlockColor.controlBorder, lineWidth: 1.5) }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .accessibilityLabel("Add \(AuctionFormat.price(delta)) to your bid")
            .accessibilityInputLabels(["Add \(delta)", "Plus \(delta)"])
            .accessibilityIdentifier("bid.chip.\(delta)")
        }
    }
}
