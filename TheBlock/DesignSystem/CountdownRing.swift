import AuctionKit
import SwiftUI

/// How close a live auction is to its end, as a form instead of a flashing colour: plain text while
/// there is time, a smooth ring in the last five minutes, and a bezel of 60 ticks in the last minute.
/// Pure, so tests can check every step.
enum CountdownUrgency: Equatable {
    case calm
    case endingSoon
    case finalMinute

    /// The ring's span: the "Ending soon" window.
    static let ringSpan = AuctionWindow.endingSoonThreshold

    static func of(remaining: TimeInterval) -> CountdownUrgency {
        if remaining >= ringSpan { return .calm }
        return remaining >= 60 ? .endingSoon : .finalMinute
    }

    /// How much of the ring is left, from 1 (five minutes) to 0.
    static func ringFraction(remaining: TimeInterval) -> Double {
        min(max(remaining / ringSpan, 0), 1)
    }

    /// Ticks still on the bezel: one drops each second, from 60 down to 0.
    static func ticksLeft(remaining: TimeInterval) -> Int {
        min(max(Int(remaining.rounded(.up)), 0), 60)
    }

    /// The time for VoiceOver. In the last minute it moves in steps of ten seconds, so a label that is
    /// read again doesn't change every tick. Above a minute it names minutes, as before.
    static func spoken(until end: Date, now: Date) -> String {
        let left = end.timeIntervalSince(now)
        guard left < 60 else { return DetailCopy.spokenRemaining(until: end, now: now) }
        let seconds = max(0, Int(left))
        guard seconds >= 10 else { return "less than 10 seconds" }
        return "\(seconds / 10 * 10) seconds"
    }
}

/// The ring beside a countdown. Hidden from VoiceOver: the text next to it carries the time.
/// With Reduce Motion it steps once a second with no easing.
struct CountdownRing: View {
    let remaining: TimeInterval
    /// Rows show the smooth ring only; the tick bezel is for the detail screen, where there is room.
    var showsTicks = true
    var lineWidth: CGFloat = 3

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let urgency = CountdownUrgency.of(remaining: remaining)
        ZStack {
            if urgency == .finalMinute && showsTicks {
                TickBezel(ticksLeft: CountdownUrgency.ticksLeft(remaining: remaining), lineWidth: lineWidth)
            } else if urgency != .calm {
                Circle().stroke(BlockColor.hairline, lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: CountdownUrgency.ringFraction(remaining: remaining))
                    .stroke(BlockColor.warnText, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    // Linear over the second until the next tick, so the ring drains smoothly.
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: remaining)
            }
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// 60 short marks around a circle. The ones still left are amber, the spent ones faint.
private struct TickBezel: View {
    let ticksLeft: Int
    let lineWidth: CGFloat

    var body: some View {
        // One drawing, not 60 views, since it redraws every second.
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let length = max(radius * 0.28, lineWidth * 1.5)
            for index in 0..<60 {
                let angle = Double(index) / 60 * 2 * .pi - .pi / 2
                let outer = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                let inner = CGPoint(x: center.x + cos(angle) * (radius - length), y: center.y + sin(angle) * (radius - length))
                var path = Path()
                path.move(to: inner)
                path.addLine(to: outer)
                let isLeft = index < ticksLeft
                context.stroke(path, with: .color(isLeft ? BlockColor.warnText : BlockColor.hairline), style: StrokeStyle(lineWidth: max(1, lineWidth * 0.6), lineCap: .round))
            }
        }
    }
}

#Preview {
    HStack(spacing: 20) {
        CountdownRing(remaining: 240).frame(width: 28, height: 28)
        CountdownRing(remaining: 48).frame(width: 28, height: 28)
        CountdownRing(remaining: 48, showsTicks: false).frame(width: 16, height: 16)
    }
    .padding()
}
