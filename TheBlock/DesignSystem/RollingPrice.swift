import AuctionKit
import SwiftUI

/// "+$500 · just now": what a price change was, for the few seconds after it.
/// Only a rise gets a tag. A live bid can only go up, so a lower price means a reset or a new list.
struct PriceTag: Equatable {
    let delta: Int

    /// Nil on the first look (no old price), when nothing changed, and when the price went down.
    static func between(_ old: Int?, _ new: Int) -> PriceTag? {
        guard let old, new > old else { return nil }
        return PriceTag(delta: new - old)
    }

    func text(locale: Locale = .current) -> String {
        "+\(AuctionFormat.price(delta, locale: locale)) · just now"
    }
}

/// A price label and the price under it. When the price goes up, only the digits that changed roll
/// up, like an odometer, and a quiet "+$500 · just now" tag sits at the end of the label line for
/// three seconds. With Reduce Motion the price crossfades instead and the tag still shows.
///
/// The tag only shows where the label line has room for it, so the block never grows taller and a
/// list never moves. VoiceOver reads the caller's label, which always has the final price.
struct RollingPrice: View {
    let label: String
    let amount: Int
    var labelFont: Font = .subheadline
    var priceFont: Font = .title2.weight(.bold)
    var spacing: CGFloat = 0
    var minimumScaleFactor: CGFloat = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tag: PriceTag?
    /// Goes up with every new tag, so two rises of the same size still restart the three seconds.
    @State private var tagSerial = 0

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            labelLine
            RollingPriceText(amount: amount, font: priceFont, minimumScaleFactor: minimumScaleFactor)
        }
        .onChange(of: amount) { old, new in
            withAnimation(Motion.quick) { tag = PriceTag.between(old, new) }
            tagSerial += 1
        }
        .task(id: tagSerial) {
            guard tag != nil else { return }
            try? await Task.sleep(for: Motion.tagLifetime)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : Motion.quick) { tag = nil }
        }
    }

    @ViewBuilder private var labelLine: some View {
        let text = Text(label).font(labelFont).foregroundStyle(BlockColor.ink2)
        if let tag {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    text.fixedSize()
                    Text(tag.text())
                        .font(labelFont.weight(.semibold))
                        .foregroundStyle(BlockColor.accent)
                        .fixedSize()
                        .transition(.opacity)
                        .accessibilityIdentifier("price.tag")
                }
                text
            }
        } else {
            text
        }
    }
}

/// Just the number, for places that lay out their own label.
struct RollingPriceText: View {
    let amount: Int
    var font: Font = .title2.weight(.bold)
    var minimumScaleFactor: CGFloat = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(AuctionFormat.price(amount))
            .font(font.monospacedDigit())
            .foregroundStyle(BlockColor.ink)
            .minimumScaleFactor(minimumScaleFactor)
            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(amount)))
            .animation(reduceMotion ? Motion.quick : .snappy(duration: 0.3), value: amount)
    }
}

#Preview {
    @Previewable @State var amount = 34_000
    VStack(alignment: .leading, spacing: 20) {
        RollingPrice(label: "Current bid", amount: amount)
        Button("Bid") { amount += 500 }
    }
    .padding()
}
