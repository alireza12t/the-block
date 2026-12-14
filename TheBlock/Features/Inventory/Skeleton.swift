import SwiftUI

/// What the first load shows, and when. Pure, so tests can check the timing.
enum SkeletonTiming {
    /// Nothing for the first 300 ms, so a fast load never flashes a skeleton.
    static let quietPeriod: Duration = .milliseconds(300)
    /// After this a plain line says the network is slow.
    static let slowAfter: Duration = .seconds(3)
    /// The sweep stops by itself after this, even if the load is still going (moving content
    /// that runs longer than five seconds needs a way to stop it).
    static let sweepLimit: TimeInterval = 5
    /// Rows start their sweep this far apart.
    static let rowStagger: TimeInterval = 0.12
    /// Real rows fade in this far apart, top to bottom, for the first few.
    static let fadeStagger: TimeInterval = 0.04
    static let fadedRows = 8

    /// Where the headlight is across a row, from 0 to 1, or nil when it is between passes or has stopped.
    static func sweepPhase(elapsed: TimeInterval, row: Int) -> Double? {
        let local = elapsed - Double(row) * rowStagger
        guard local >= 0, elapsed < sweepLimit else { return nil }
        let cycle = Motion.ambientDuration
        let phase = local.truncatingRemainder(dividingBy: cycle) / cycle
        // The light crosses in the first two thirds of each cycle, then rests.
        return phase < 2.0 / 3.0 ? phase * 1.5 : nil
    }

    /// How long a loaded row waits before it fades in.
    static func fadeDelay(row: Int) -> TimeInterval? {
        row < fadedRows ? Double(row) * fadeStagger : nil
    }
}

/// The first load: blank for a moment, then rows with exactly the real row's shape, a car outline in
/// the photo slot, and a soft light that sweeps across like headlights, each row a beat after the one
/// above. After three seconds a line says the network is slow. With Reduce Motion it is still.
/// VoiceOver hears one "Loading auctions".
struct InventorySkeleton: View {
    let layout: RowLayout
    let photoSize: CGSize?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @State private var isSlow = false
    @State private var sweepDone = false
    @State private var start = Date()

    var body: some View {
        // One clock for all six rows, and it stops when the sweep does.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isSweeping)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            List {
                ForEach(0..<6, id: \.self) { row in
                    SkeletonRow(layout: layout, photoSize: photoSize)
                        .modifier(Headlight(phase: isSweeping ? SkeletonTiming.sweepPhase(elapsed: elapsed, row: row) : nil))
                        .listRowInsets(layout.rowInsets)
                        .listRowBackground(BlockColor.surface)
                        .listRowSeparatorTint(BlockColor.hairline)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
        }
        // The whole list, row backgrounds and separators included, stays hidden for the quiet period.
        .opacity(isShown ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading auctions")
        // Floats over the rows, so nothing moves when it shows.
        .overlay(alignment: .bottom) {
            if isSlow {
                Label("Still loading. The network is slow right now.", systemImage: "tortoise")
                    .font(.subheadline)
                    .foregroundStyle(BlockColor.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(BlockColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BlockColor.hairline) }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                    .transition(.opacity)
                    .accessibilityIdentifier("inventory.slowNetwork")
            }
        }
        .background(BlockColor.background)
        .animation(Motion.standard, value: isShown)
        .animation(Motion.standard, value: isSlow)
        .task {
            try? await Task.sleep(for: SkeletonTiming.quietPeriod)
            guard !Task.isCancelled else { return }
            start = Date()
            isShown = true
            try? await Task.sleep(for: SkeletonTiming.slowAfter - SkeletonTiming.quietPeriod)
            guard !Task.isCancelled else { return }
            isSlow = true
            AccessibilityNotification.Announcement("Still loading. The network is slow right now.").post()
            try? await Task.sleep(for: .seconds(SkeletonTiming.sweepLimit) - SkeletonTiming.slowAfter)
            guard !Task.isCancelled else { return }
            sweepDone = true
        }
    }

    private var isSweeping: Bool { isShown && !sweepDone && !reduceMotion }
}

/// A light band that crosses the row's blocks at `phase` (0 to 1), or nothing when nil. Only the
/// blocks light up, never the gaps.
private struct Headlight: ViewModifier {
    let phase: Double?

    func body(content: Content) -> some View {
        content.overlay {
            if let phase {
                GeometryReader { proxy in
                    let band = proxy.size.width * 0.45
                    LinearGradient(
                        colors: [.white.opacity(0), .white.opacity(0.55), .white.opacity(0)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: band)
                    .rotationEffect(.degrees(14))
                    .offset(x: -band + (proxy.size.width + band) * phase)
                }
                .mask(content)
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
            }
        }
    }
}

/// A stand-in for a row while the first load runs: the same blocks in the same places as the real
/// row, sized by the text styles the row uses, so nothing jumps when the cars land.
struct SkeletonRow: View {
    let layout: RowLayout
    let photoSize: CGSize?

    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .caption) private var badge: CGFloat = 18
    @ScaledMetric(relativeTo: .headline) private var headline: CGFloat = 17
    /// Body text lines are drawn a little shorter than the 17 pt font, like the cap height of the real text.
    @ScaledMetric(relativeTo: .body) private var bodyLine: CGFloat = 15
    @ScaledMetric(relativeTo: .subheadline) private var subheadline: CGFloat = 13
    @ScaledMetric(relativeTo: .title2) private var price: CGFloat = 22

    var body: some View {
        Group {
            switch layout {
            case .compact: compact
            case .comfortable: comfortable
            case .stacked: stacked
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    private var comfortable: some View {
        VStack(alignment: .leading, spacing: 8) {
            photo(photoSize)
            HStack {
                bar(width: 120, height: badge)
                Spacer(minLength: 8)
                bar(width: 56, height: subheadline)
            }
            bar(fraction: 0.7, height: headline)
            bar(fraction: 0.55, height: bodyLine)
            bar(fraction: 0.6, height: bodyLine)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    bar(width: 80, height: subheadline)
                    bar(width: 110, height: price)
                }
                Spacer(minLength: 8)
                bar(width: 60, height: subheadline)
            }
            bar(fraction: 0.4, height: bodyLine)
        }
    }

    private var compact: some View {
        HStack(alignment: .top, spacing: 12) {
            photo(CGSize(width: 72, height: 54))
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    bar(fraction: 0.5, height: subheadline)
                    Spacer(minLength: 4)
                    bar(width: 60, height: subheadline)
                }
                bar(fraction: 0.55, height: subheadline * 0.9)
                bar(width: 120, height: badge)
                bar(fraction: 0.45, height: subheadline * 0.9)
            }
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 8) {
            bar(width: 160, height: badge)
            bar(fraction: 0.9, height: headline)
            bar(fraction: 0.6, height: bodyLine)
            bar(fraction: 0.5, height: bodyLine)
            bar(fraction: 0.7, height: price)
        }
    }

    @ViewBuilder private func photo(_ size: CGSize?) -> some View {
        if let size {
            PhotoPlaceholder(isLoading: true)
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay { outline(RoundedRectangle(cornerRadius: 8, style: .continuous)) }
        }
    }

    /// A grey block as tall as a line of text: a fixed width, or a share of the list's width.
    @ViewBuilder private func bar(width: CGFloat = 80, fraction: CGFloat? = nil, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        let block = shape.fill(BlockColor.photoTile).overlay { outline(shape) }
        if let fraction {
            block
                .frame(height: height)
                .containerRelativeFrame(.horizontal, alignment: .leading) { length, _ in length * fraction * 0.9 }
        } else {
            block.frame(width: width, height: height)
        }
    }

    /// Increase Contrast gives every block a 1 pt edge.
    @ViewBuilder private func outline(_ shape: some Shape) -> some View {
        if contrast == .increased { shape.stroke(BlockColor.controlBorder, lineWidth: 1) }
    }
}

/// Fades a freshly loaded row in, a beat after the one above it. Only the first few rows, and only
/// rows that appear within a moment of the first load landing (`AuctionStore.firstLoadedAt`, set in the
/// same update as the rows), so it doesn't depend on which of `onAppear` and `onChange` runs first.
/// It never adds or removes a view, so the row keeps its state when the fade is over.
struct LoadedRowFade: ViewModifier {
    let row: Int
    let loadedAt: Date?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDone = false

    /// A row appearing later than this after the load (a scroll) is just there.
    static let window: TimeInterval = 1

    func body(content: Content) -> some View {
        let delay = SkeletonTiming.fadeDelay(row: row)
        let isFresh = loadedAt.map { Date().timeIntervalSince($0) < Self.window } ?? false
        content
            .opacity(isFresh && !isDone && delay != nil ? 0 : 1)
            .onAppear {
                guard isFresh, let delay else { return }
                withAnimation(reduceMotion ? Motion.quick : Motion.standard.delay(delay)) { isDone = true }
            }
    }
}
