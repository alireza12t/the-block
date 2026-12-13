import SwiftUI

/// The app's motion tokens: the board's four (quick, standard, emphasis, ambient) and three with a
/// fixed job (the price roll, the photo fade, the countdown's one second step). Every animation in the
/// motion work uses one of them, and every one has a Reduce Motion answer that keeps the information. Haptics are not motion: they stay on with Reduce Motion, and
/// they are only for the buyer's own bid outcome and reserve met on a car they bid on.
enum Motion {
    /// 150 ms. Toggles, crossfades, and what Reduce Motion swaps to.
    static let quick = Animation.snappy(duration: 0.15)
    /// 250 ms. Rows, banners, the updates pill, skeleton to card.
    static let standard = Animation.smooth(duration: 0.25)
    /// One per screen: the bid result, the reserve lock, the photo zoom.
    static let emphasis = Animation.spring(duration: 0.45, bounce: 0.2)
    /// The skeleton sweep, and nothing else. It stops when the list has loaded.
    static let ambientDuration: Double = 1.4
    /// A price's digits rolling to the new amount. A touch longer than quick so the roll reads.
    static let roll = Animation.snappy(duration: 0.3)
    /// A photo from the network appearing over its paint chip.
    static let photoFade = Animation.easeOut(duration: 0.2)
    /// A countdown ring draining: linear over the second between two ticks, so it never jumps.
    static let clockStep = Animation.linear(duration: 1)

    /// How long a "+$500 · just now" tag or a row's changed tint stays.
    static let tagLifetime: Duration = .seconds(3)
    static let tintLifetime: Duration = .seconds(2)

    /// The animation to use, or the quick crossfade when Reduce Motion is on.
    static func choose(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? quick : animation
    }

    /// Runs `body` with `animation`, or with the quick crossfade under Reduce Motion.
    static func perform(_ animation: Animation, reduceMotion: Bool, _ body: () -> Void) {
        withAnimation(choose(animation, reduceMotion: reduceMotion), body)
    }
}

extension View {
    /// A transition that slides from `edge` and fades, or only fades with Reduce Motion on.
    func slideIn(from edge: Edge, reduceMotion: Bool) -> some View {
        transition(reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity))
    }
}
