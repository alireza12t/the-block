import AuctionKit
import SwiftUI

/// The filter sheet from the Filters board: body style chips, then three switches that show how
/// many cars in the current segment each one would leave.
struct FilterSheet: View {
    @Binding var query: InventoryQuery
    let bodyStyles: [String]
    /// How many cars in this segment match with the given filter turned on, other filters kept.
    let countWith: (InventoryQuery) -> Int
    let resultCount: Int

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    bodyStyleSection
                    titleAndBuyingSection
                }
                .padding(16)
            }
            .background(BlockColor.background)
            .navigationTitle("Filters")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { reset() }
                        .disabled(query.activeFilterCount == 0)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close filters", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { dismiss() } label: {
                    Text("Show results")
                        .font(.headline)
                        // Dark text on the light dark-mode blue, like the other filled buttons (QA Q2-06).
                        .foregroundStyle(BlockColor.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(BlockColor.accent)
                .padding(16)
                .background(BlockColor.background)
                .accessibilityValue("\(resultCount) \(resultCount == 1 ? "vehicle" : "vehicles")")
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 440)
        #else
        .presentationDetents([.large])
        #endif
    }

    // MARK: Sections

    private var bodyStyleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Body style")
            FlowLayout(spacing: 8) {
                ForEach(bodyStyles, id: \.self) { style in
                    let isOn = query.bodyStyles.contains(style)
                    Button { toggle(style) } label: {
                        Label(Self.display(style), systemImage: "checkmark")
                            .labelStyle(ChipLabelStyle(showsIcon: isOn))
                            .foregroundStyle(isOn ? BlockColor.accent : BlockColor.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(isOn ? BlockColor.accent.opacity(0.12) : BlockColor.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(isOn ? BlockColor.accent : BlockColor.controlBorder, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    private var titleAndBuyingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Title and buying")
            VStack(spacing: 0) {
                switchRow("Clean title only", isOn: $query.cleanTitleOnly, keyPath: \.cleanTitleOnly)
                Divider()
                switchRow("Buy now available", isOn: $query.hasBuyNow, keyPath: \.hasBuyNow)
                Divider()
                switchRow("Reserve met or no reserve", isOn: $query.reserveMetOrNone, keyPath: \.reserveMetOrNone)
            }
            .padding(.horizontal, 14)
            .background(BlockColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("Auction status is the Live / Upcoming / Ended switch on the list.")
                .font(.footnote)
                .foregroundStyle(BlockColor.ink2)
        }
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>, keyPath: WritableKeyPath<InventoryQuery, Bool>) -> some View {
        var turnedOn = query
        turnedOn[keyPath: keyPath] = true
        let count = countWith(turnedOn)
        return Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).foregroundStyle(BlockColor.ink)
                Text("\(count) in this list")
                    .font(.footnote)
                    .foregroundStyle(BlockColor.ink2)
            }
        }
        .frame(minHeight: 50)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(BlockColor.ink2)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Actions

    private func toggle(_ style: String) {
        if query.bodyStyles.contains(style) { query.bodyStyles.remove(style) } else { query.bodyStyles.insert(style) }
    }

    private func reset() {
        query.bodyStyles = []
        query.cleanTitleOnly = false
        query.hasBuyNow = false
        query.reserveMetOrNone = false
    }

    /// "SUV" stays as it is; "sedan" becomes "Sedan".
    static func display(_ style: String) -> String {
        style == style.uppercased() ? style : style.capitalized
    }
}

private struct ChipLabelStyle: LabelStyle {
    let showsIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            if showsIcon { configuration.icon }
            configuration.title
        }
        .font(.callout.weight(.medium))
    }
}

/// Wraps its children onto new lines, like the chips on the board.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(in: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(in: bounds.width, subviews: subviews)
        for (subview, origin) in zip(subviews, result.origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(in width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowHeight), origins)
    }
}
