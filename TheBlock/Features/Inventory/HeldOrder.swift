import AuctionKit
import SwiftUI

/// The inventory's row order, held still while the buyer is reading. Live changes (a lot ending, a
/// lot opening, a price sort moving) wait behind a count instead of moving rows under a finger. Prices
/// on screen still change in place, since each row reads its own lot; only order and membership wait.
///
/// A change the buyer made (search, filters, sort, segment) shows at once. So does anything that
/// arrives while the list is idle at the top. Pure, so tests can drive it.
struct HeldOrder<Token: Equatable> {
    /// The order on screen.
    private(set) var shown: [String] = []
    /// What `shown` was made for. A different token means the buyer changed the query.
    private(set) var token: Token?
    /// How many rows would move, join or leave if the waiting order were applied.
    private(set) var pending = 0

    /// The order to show for `latest`. Holds the current order unless the query changed, the list
    /// can take the change now, or nothing is on screen yet.
    mutating func resolve(latest: [String], token: Token, canApply: Bool) -> [String] {
        if self.token != token || canApply || shown.isEmpty {
            shown = latest
            self.token = token
            pending = 0
            return latest
        }
        pending = Self.changeCount(from: shown, to: latest)
        return shown
    }

    /// Takes the waiting order. Returns the rows that moved or joined, for a brief highlight.
    mutating func apply(_ latest: [String]) -> Set<String> {
        let changed = Self.movedOrNew(from: shown, to: latest)
        shown = latest
        pending = 0
        return changed
    }

    /// Rows that joined, rows that left, and rows that changed place among the rest. A row that only
    /// shifts because another joined above it doesn't count.
    static func changeCount(from old: [String], to new: [String]) -> Int {
        guard old != new else { return 0 }
        let oldSet = Set(old), newSet = Set(new)
        let joined = new.filter { !oldSet.contains($0) }.count
        let left = old.filter { !newSet.contains($0) }.count
        return joined + left + moved(from: old, to: new).count
    }

    static func movedOrNew(from old: [String], to new: [String]) -> Set<String> {
        let oldSet = Set(old)
        return moved(from: old, to: new).union(new.filter { !oldSet.contains($0) })
    }

    /// Rows in both lists that are out of their old relative order: everything outside the longest
    /// run that kept its order.
    private static func moved(from old: [String], to new: [String]) -> Set<String> {
        let oldIndex = Dictionary(old.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let common = new.filter { oldIndex[$0] != nil }
        let positions = common.map { oldIndex[$0]! }
        let kept = Set(longestIncreasingRun(positions).map { common[$0] })
        return Set(common).subtracting(kept)
    }

    /// Indexes into `values` of one longest strictly increasing subsequence. O(n log n).
    private static func longestIncreasingRun(_ values: [Int]) -> [Int] {
        var tails: [Int] = []
        var previous = Array(repeating: -1, count: values.count)
        for (index, value) in values.enumerated() {
            var low = 0, high = tails.count
            while low < high {
                let mid = (low + high) / 2
                if values[tails[mid]] < value { low = mid + 1 } else { high = mid }
            }
            if low > 0 { previous[index] = tails[low - 1] }
            if low == tails.count { tails.append(index) } else { tails[low] = index }
        }
        var run: [Int] = []
        var cursor = tails.last ?? -1
        while cursor >= 0 {
            run.append(cursor)
            cursor = previous[cursor]
        }
        return run.reversed()
    }
}

/// Holds a `HeldOrder` for the inventory. A plain class the list updates from inside `body`, like
/// `InventoryResultsCache`: it isn't observable, so writing to it never triggers another redraw.
@MainActor
final class HeldOrderBox {
    var order = HeldOrder<InventoryQuery>()
}

/// "3 updates · Show", floating over the top of the list. A real button with the count in its label.
/// Glass on iOS and macOS 26, a material before (both turn solid with Reduce Transparency). With
/// Increase Contrast it is a solid surface with a 1 pt edge.
struct UpdatesPill: View {
    let count: Int
    let show: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Button(action: show) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up").accessibilityHidden(true)
                Text(count == 1 ? "1 update · Show" : "\(count) updates · Show")
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BlockColor.accent)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .modifier(PillBackground(isSolid: contrast == .increased))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .accessibilityLabel(count == 1 ? "1 update waiting. Show it" : "\(count) updates waiting. Show them")
        .accessibilityIdentifier("inventory.updates")
    }
}

private struct PillBackground: ViewModifier {
    let isSolid: Bool

    func body(content: Content) -> some View {
        if isSolid {
            content
                .background(BlockColor.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(BlockColor.controlBorder, lineWidth: 1) }
        } else {
            content.glassBar()
        }
    }
}
