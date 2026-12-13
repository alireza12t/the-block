import AuctionKit
import SwiftUI

/// The three row shapes. Comfortable and Compact follow the browsing view; at accessibility text
/// sizes both become the stacked one.
enum RowLayout: Equatable {
    case comfortable, compact, stacked

    static func resolve(_ browsing: BrowsingView, dynamicType: DynamicTypeSize) -> RowLayout {
        if dynamicType.isAccessibilitySize { return .stacked }
        return browsing == .compact ? .compact : .comfortable
    }

    /// The size a row's photo is drawn at. Prefetching uses the same value, so both hit one cache entry.
    func photoSize(listWidth: CGFloat) -> CGSize? {
        switch self {
        case .comfortable:
            guard listWidth > 0 else { return nil }
            let width = max(220, (listWidth - 32).rounded(.down))
            return CGSize(width: width, height: (width * 9 / 16).rounded())
        case .compact:
            return CGSize(width: 72, height: 54)
        case .stacked:
            return nil
        }
    }

    /// Lets a UI test tell which row style is on screen.
    var accessibilityID: String {
        switch self {
        case .comfortable: "lotRow.comfortable"
        case .compact: "lotRow.compact"
        case .stacked: "lotRow.stacked"
        }
    }

    var rowInsets: EdgeInsets {
        switch self {
        case .comfortable, .stacked: EdgeInsets(top: 12, leading: 16, bottom: 14, trailing: 16)
        case .compact: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)
        }
    }
}

struct LotRow: View {
    let content: LotRowContent
    let layout: RowLayout
    let photoSize: CGSize?
    var reloadToken = 0

    var body: some View {
        Group {
            switch layout {
            case .comfortable: ComfortableRow(content: content, photoSize: photoSize, reloadToken: reloadToken)
            case .compact: CompactRow(content: content, photoSize: photoSize ?? CGSize(width: 72, height: 54), reloadToken: reloadToken)
            case .stacked: StackedRow(content: content)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .modifier(LotRowAccessibility(content: content))
        .accessibilityIdentifier(layout.accessibilityID)
    }
}

// MARK: Pieces shared by the rows

private struct BadgeRow: View {
    let content: LotRowContent

    var body: some View {
        // Side by side when they fit. In a narrow row the buyer badge drops under the countdown
        // instead of one of them wrapping its words.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { badges }
            VStack(alignment: .leading, spacing: 4) { badges }
        }
    }

    @ViewBuilder private var badges: some View {
        CountdownBadge(state: content.state)
        if let buyer = content.state.buyerStatus { StatusBadge(kind: buyer) }
    }
}

/// A small symbol and a line of text that wraps under the text, not under the symbol.
private struct IconLine: View {
    let text: String
    let symbol: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).imageScale(.small)
            Text(text)
        }
    }
}

private struct ReserveLine: View {
    let text: String
    let content: LotRowContent

    var body: some View {
        IconLine(text: text, symbol: content.reserveSymbol)
            .foregroundStyle(content.state.reserveStatus == .met ? BlockColor.reserveMet : BlockColor.ink2)
    }
}

private struct TitleWarning: View {
    let text: String

    var body: some View {
        IconLine(text: text, symbol: "exclamationmark.triangle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BlockColor.warnText)
    }
}

// MARK: Comfortable

struct ComfortableRow: View {
    let content: LotRowContent
    /// Nil until the list has been measured: a plain tile holds the space until then.
    let photoSize: CGSize?
    let reloadToken: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let photoSize {
                VehiclePhoto(url: content.vehicle.imageURLs.first, size: photoSize, reloadToken: reloadToken)
            } else {
                PhotoPlaceholder()
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            HStack {
                BadgeRow(content: content)
                Spacer(minLength: 8)
                Text("Lot \(content.vehicle.lot)")
                    .font(.footnote)
                    .foregroundStyle(BlockColor.ink2)
            }
            Text(content.title)
                .font(.headline)
                .foregroundStyle(BlockColor.ink)
            Text("\(content.kilometres) · \(content.place)")
                .foregroundStyle(BlockColor.ink2)
            Text([content.condition, content.damageNotes].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(BlockColor.ink2)
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(content.priceLabel)
                        .font(.subheadline)
                        .foregroundStyle(BlockColor.ink2)
                    Text(content.price)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(BlockColor.ink)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(content.bids)
                    if let buyNow = content.buyNow { Text(buyNow) }
                }
                .font(.subheadline)
                .foregroundStyle(BlockColor.ink2)
            }
            ReserveLine(text: content.reserve, content: content)
            if let warning = content.titleWarning { TitleWarning(text: warning) }
        }
        .font(.body)
    }
}

// MARK: Compact

struct CompactRow: View {
    let content: LotRowContent
    let photoSize: CGSize
    let reloadToken: Int

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VehiclePhoto(url: content.vehicle.imageURLs.first, size: photoSize, reloadToken: reloadToken)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(content.shortTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BlockColor.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text(content.price)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(BlockColor.ink)
                }
                Text(content.compactDetails)
                    .font(.footnote)
                    .foregroundStyle(BlockColor.ink2)
                BadgeRow(content: content)
                    .padding(.vertical, 1)
                ReserveLine(text: content.compactReserveAndBids, content: content)
                    .font(.footnote)
                if let warning = content.titleWarning {
                    TitleWarning(text: warning).font(.footnote.weight(.semibold))
                }
            }
        }
    }
}

// MARK: Stacked (accessibility sizes)

struct StackedRow: View {
    let content: LotRowContent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BadgeRow(content: content)
            Text(content.title)
                .font(.headline)
                .foregroundStyle(BlockColor.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(content.kilometres)
                Text(content.place)
                Text(content.condition)
                if let notes = content.damageNotes { Text(notes) }
            }
            .foregroundStyle(BlockColor.ink2)
            VStack(alignment: .leading, spacing: 0) {
                Text(content.priceLabel)
                    .font(.subheadline)
                    .foregroundStyle(BlockColor.ink2)
                Text(content.price)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(BlockColor.ink)
            }
            Text(content.bids)
                .foregroundStyle(BlockColor.ink2)
            ReserveLine(text: content.reserve, content: content)
            if let warning = content.titleWarning { TitleWarning(text: warning) }
        }
        .font(.body)
    }
}

// MARK: Loading

/// A grey stand-in for a row while the first load runs. Still, so it needs no Reduce Motion check.
struct SkeletonRow: View {
    let layout: RowLayout
    let photoSize: CGSize?

    var body: some View {
        Group {
            if layout == .compact {
                HStack(alignment: .top, spacing: 12) {
                    block(width: 72, height: 54)
                    lines(widths: [0.8, 0.55, 0.4])
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    if let photoSize { block(width: photoSize.width, height: photoSize.height) }
                    lines(widths: [0.35, 0.7, 0.5, 0.3])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func block(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(BlockColor.photoTile)
            .frame(width: width, height: height)
    }

    private func lines(widths: [CGFloat]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(widths.enumerated()), id: \.offset) { _, fraction in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(BlockColor.photoTile)
                    .frame(height: 14)
                    .containerRelativeFrame(.horizontal) { width, _ in width * fraction * 0.9 }
            }
        }
    }
}
