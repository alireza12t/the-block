import AuctionKit
import SwiftUI

/// Status, time left, price, reserve, Buy now price and where the buyer stands. Solid, never glass.
struct DetailAuctionCard: View {
    let vehicle: Vehicle
    let state: LotState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            statusRow
            if let standing = DetailCopy.endedStanding(for: state, title: vehicle.nameWithTrim) {
                StandingBlock(standing: standing)
            }
            price
            if let standing = DetailCopy.liveStanding(for: state) {
                StandingBlock(standing: standing)
            }
            let title = DetailCopy.TitleKind(vehicle.titleStatus)
            if title.isWarning { DetailTitleWarning(kind: title) }
            ReserveBlock(line: DetailCopy.reserve(state.reserveStatus, ended: state.outcome != nil), status: state.reserveStatus)
            buyNowRow
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BlockColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Auction")
    }

    // MARK: Pieces

    private var statusRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                StatusBadge(kind: badgeKind)
                Spacer(minLength: 8)
                clock
            }
            VStack(alignment: .leading, spacing: 6) {
                StatusBadge(kind: badgeKind)
                clock
            }
        }
    }

    @ViewBuilder private var clock: some View {
        switch state.phase {
        case .live(let endsAt, _): DetailCountdown(prefix: "Ends in", target: endsAt, showsRing: true)
        case .upcoming(let startsAt): DetailCountdown(prefix: "Opens in", target: startsAt)
        case .ended: EmptyView()
        }
    }

    private var badgeKind: StatusKind {
        switch state.phase {
        case .live(_, let endingSoon): endingSoon ? .endingSoon : .live
        case .upcoming: .upcoming
        case .ended(let outcome):
            switch outcome {
            case .won: .won
            case .wonByBuyNow: .bought
            default: .ended
            }
        }
    }

    private var price: some View {
        HStack(alignment: .top, spacing: 12) {
            priceText
            Spacer(minLength: 0)
            if state.reserveStatus != .noReserve {
                PriceReserveLock(status: state.reserveStatus)
            }
        }
    }

    private var priceText: some View {
        VStack(alignment: .leading, spacing: 2) {
            RollingPrice(
                label: DetailCopy.priceLabel(for: state),
                amount: state.currentBid ?? state.startingBid,
                labelFont: .footnote,
                priceFont: .largeTitle.bold(),
                spacing: 2,
                minimumScaleFactor: 0.7
            )
            Text(DetailCopy.bidSummary(for: state))
                .font(.subheadline)
                .foregroundStyle(BlockColor.ink2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(priceSpoken)
    }

    private var priceSpoken: String {
        let amount = AuctionFormat.price(state.currentBid ?? state.startingBid)
        return "\(DetailCopy.priceLabel(for: state)) \(amount). \(DetailCopy.bidSummary(for: state))"
    }

    @ViewBuilder private var buyNowRow: some View {
        if state.outcome == nil, let buyNow = state.buyNowPriceInPlay {
            Divider()
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("Buy now price").foregroundStyle(BlockColor.ink2)
                        Spacer(minLength: 8)
                        Text(AuctionFormat.price(buyNow)).bold().foregroundStyle(BlockColor.ink)
                    }
                    VStack(alignment: .leading) {
                        Text("Buy now price").foregroundStyle(BlockColor.ink2)
                        Text(AuctionFormat.price(buyNow)).bold().foregroundStyle(BlockColor.ink)
                    }
                }
                .font(.subheadline)
                if case .upcoming = state.phase {
                    Text("Available once bidding opens.")
                        .font(.footnote)
                        .foregroundStyle(BlockColor.ink2)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// "Ends in 12m 40s". The only view in the detail screen that reads the once-a-second clock.
/// A live lot's countdown tightens as it runs out: a ring in the last five minutes, a bezel of
/// ticks in the last minute. It never flashes.
struct DetailCountdown: View {
    let prefix: String
    let target: Date
    var showsRing = false
    @Environment(AuctionStore.self) private var store
    @ScaledMetric(relativeTo: .headline) private var ringSize: CGFloat = 26

    var body: some View {
        let now = store.now
        let left = target.timeIntervalSince(now)
        HStack(spacing: 8) {
            if showsRing, CountdownUrgency.of(remaining: left) != .calm {
                CountdownRing(remaining: left).frame(width: ringSize, height: ringSize)
            }
            Text("\(prefix) \(DetailCopy.remaining(until: target, now: now))")
                .font(.headline.monospacedDigit())
                .foregroundStyle(BlockColor.ink)
                .accessibilityLabel("\(prefix) \(CountdownUrgency.spoken(until: target, now: now))")
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier("detail.countdown")
        }
    }
}

/// "You're winning", "You've been outbid", and the ended results. An icon and words, never color alone.
private struct StandingBlock: View {
    let standing: DetailCopy.Standing

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(standing.headline).font(.headline).foregroundStyle(headlineColor)
                if let detail = standing.detail {
                    Text(detail).font(.subheadline).foregroundStyle(detailColor)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { outline }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch standing.tone {
        case .winning: "checkmark.circle.fill"
        case .outbid: "exclamationmark.triangle.fill"
        case .ended: "flag.fill"
        case .neutral: "info.circle"
        }
    }

    private var tint: Color {
        switch standing.tone {
        case .winning: BlockColor.accent
        case .outbid: BlockColor.warnText
        case .ended: BlockColor.endedInk
        case .neutral: BlockColor.ink2
        }
    }

    private var headlineColor: Color { standing.tone == .outbid ? BlockColor.warnInk : (standing.tone == .winning ? BlockColor.accent : BlockColor.ink) }
    private var detailColor: Color { standing.tone == .outbid ? BlockColor.warnInk : BlockColor.ink2 }
    private var background: Color { standing.tone == .outbid ? BlockColor.warnFill : BlockColor.background }

    @ViewBuilder private var outline: some View {
        if standing.tone == .outbid {
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BlockColor.warnLine, lineWidth: 1.5)
        }
    }
}

/// The reserve lock beside the price, where it is on screen without scrolling (the reserve line sits
/// below the fold on a phone). When the reserve is met the shackle lifts with Magic Replace (iOS and
/// macOS 26, down and up before), the screen's one moment for it. It waits a beat so it doesn't land
/// on top of the price roll and the outbid banner's wiggle. With Reduce Motion it swaps at once.
/// Hidden from VoiceOver: the reserve line below says the same in words, and a met reserve is announced.
private struct PriceReserveLock: View {
    let status: ReserveStatus
    @State private var shown: ReserveStatus?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let current = shown ?? status
        VStack(spacing: 2) {
            Image(systemName: ReserveLock.symbol(for: current))
                .font(.title)
                .foregroundStyle(current == .met ? BlockColor.reserveMet : BlockColor.ink2)
                .symbolGradient()
                .contentTransition(lockTransition)
                .frame(minWidth: 36, minHeight: 36)
            Text(current == .met ? "Reserve met" : "Not met")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(current == .met ? BlockColor.reserveMet : BlockColor.ink2)
                .contentTransition(reduceMotion ? .identity : .opacity)
        }
        .padding(.top, 4)
        .accessibilityHidden(true)
        .task(id: status) {
            guard shown != nil, shown != status else { shown = status; return }
            if status == .met, !reduceMotion { try? await Task.sleep(for: .milliseconds(1500)) }
            if Task.isCancelled { return }
            withAnimation(reduceMotion ? nil : Motion.emphasis) { shown = status }
        }
    }

    private var lockTransition: ContentTransition {
        if reduceMotion { return .identity }
        if #available(iOS 26, macOS 26, *) { return .symbolEffect(.replace.magic(fallback: .downUp)) }
        return .symbolEffect(.replace.downUp)
    }
}

/// The reserve in words, with a lock. The lock that opens on the moment is the one beside the price;
/// this one and the words simply swap.
private struct ReserveBlock: View {
    let line: DetailCopy.ReserveLine
    let status: ReserveStatus

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ReserveLock.symbol(for: status))
                .font(.title3)
                .foregroundStyle(status == .met ? BlockColor.reserveMet : BlockColor.ink2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.headline).font(.subheadline.bold()).foregroundStyle(BlockColor.ink)
                Text(line.detail).font(.subheadline).foregroundStyle(BlockColor.ink2)
            }
            .contentTransition(reduceMotion ? .identity : .opacity)
            Spacer(minLength: 0)
        }
        .animation(reduceMotion ? nil : (status == .met ? Motion.emphasis : nil), value: status)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BlockColor.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("detail.reserve")
    }


}
