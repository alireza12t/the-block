import SwiftUI

extension View {
    /// Liquid Glass on iOS and macOS 26 and later, a regular material before. For bars that hold
    /// buttons only, never status text or prices. Reduce Transparency is handled by the system.
    func glassBar<S: Shape>(in shape: S = Capsule()) -> some View {
        modifier(GlassBar(shape: shape))
    }

    /// SF Symbols Draw On when the symbol appears, and again each time `trigger` changes (iOS and
    /// macOS 26 and later). A plain symbol before that, and with Reduce Motion on. `delay` waits for
    /// the view around it (a banner sliding in under a closing sheet) to settle first, so the stroke
    /// is drawn where the eye can follow it. Use only symbols with draw data, such as
    /// `checkmark.circle`: a filled or unannotated symbol just fades in.
    func symbolDraw(isEnabled: Bool = true, trigger: AnyHashable? = nil, delay: Duration = .milliseconds(450)) -> some View {
        modifier(SymbolDraw(isEnabled: isEnabled, trigger: trigger, delay: delay))
    }

    /// The SF Symbols gradient fill on iOS and macOS 26 and later: a soft light to dark wash of the
    /// symbol's own color. Flat color before. It doesn't move, so Reduce Motion leaves it as is.
    func symbolGradient() -> some View {
        modifier(SymbolGradient())
    }
}

extension View {
    /// A short call for attention when the symbol appears (once the banner around it has slid in) and
    /// again each time `value` changes: a wiggle on iOS and macOS 26, a bounce before. Still with
    /// Reduce Motion on.
    func symbolAttention<V: Equatable>(value: V) -> some View {
        modifier(SymbolAttention(value: value))
    }

    /// The radio waves fill in one by one, over and over, while `isActive`: the "on air" look of a
    /// live broadcast. Same on every OS version (Variable Color, iOS 17). Paused while scrolled out of
    /// view, still with Reduce Motion on.
    func symbolLive(isActive: Bool = true) -> some View {
        modifier(SymbolLive(isActive: isActive))
    }

    /// A slow breath while `isActive`, so a placeholder reads as "loading" and not as a finished
    /// picture. Breathe on iOS and macOS 26, a pulse before. Paused while scrolled out of view, still
    /// with Reduce Motion on, and still once the load has failed.
    func symbolLoading(isActive: Bool) -> some View {
        modifier(SymbolLoading(isActive: isActive))
    }
}

private struct SymbolAttention<V: Equatable>: ViewModifier {
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            AttentionContent(content: content, value: value)
        }
    }
}

private struct AttentionContent<Content: View, V: Equatable>: View {
    let content: Content
    let value: V
    @State private var nudges = 0

    var body: some View {
        Group {
            if #available(iOS 26, macOS 26, *) {
                // The whole triangle rocks. By layer only the "!" would move, and on the filled
                // triangle that is a cut-out, so nothing showed.
                content.symbolEffect(.wiggle.wholeSymbol, options: .repeat(.periodic(2, delay: 0.15)), value: nudges)
            } else {
                content.symbolEffect(.bounce.wholeSymbol, options: .repeat(.periodic(2, delay: 0.15)), value: nudges)
            }
        }
        .onChange(of: value) { nudges += 1 }
        // Once the banner has slid in, so the wiggle isn't lost in the slide.
        .task {
            try? await Task.sleep(for: .milliseconds(700))
            nudges += 1
        }
    }
}

private struct SymbolLive: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var onScreen = true

    func body(content: Content) -> some View {
        content
            .symbolEffect(
                .variableColor.iterative.dimInactiveLayers.nonReversing,
                options: .speed(0.6),
                isActive: isActive && !reduceMotion && onScreen
            )
            .onScrollVisibilityChange(threshold: 0.1) { onScreen = $0 }
    }
}

private struct SymbolLoading: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var onScreen = true

    func body(content: Content) -> some View {
        let active = isActive && !reduceMotion && onScreen
        Group {
            if #available(iOS 26, macOS 26, *) {
                content.symbolEffect(.breathe.pulse.wholeSymbol, options: .speed(0.7), isActive: active)
            } else {
                content.symbolEffect(.pulse.wholeSymbol, options: .speed(0.7), isActive: active)
            }
        }
        .onScrollVisibilityChange(threshold: 0.1) { onScreen = $0 }
    }
}

private struct SymbolGradient: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content.symbolColorRenderingMode(.gradient)
        } else {
            content
        }
    }
}

private struct GlassBar<S: Shape>: ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}

private struct SymbolDraw: ViewModifier {
    let isEnabled: Bool
    let trigger: AnyHashable?
    let delay: Duration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *), isEnabled, !reduceMotion {
            // A new identity for each trigger value, so the symbol draws on again.
            DrawOnContent(content: content, delay: delay).id(trigger)
        } else {
            content
        }
    }
}

/// Starts drawn off and draws on once the view has settled. Flipping the state in `onAppear` can
/// land before the symbol is ever on screen, and then there is nothing to see.
@available(iOS 26, macOS 26, *)
private struct DrawOnContent<Content: View>: View {
    let content: Content
    let delay: Duration
    @State private var drawn = false

    var body: some View {
        // The symbol is inserted with the Draw On transition, by layer: the ring first, then the
        // tick. The hidden copy keeps the space, so nothing moves when the drawn one arrives.
        ZStack {
            content.hidden()
            if drawn {
                content.transition(.symbolEffect(.drawOn.byLayer, options: .speed(0.6)))
            }
        }
        .task {
            try? await Task.sleep(for: delay)
            withAnimation { drawn = true }
        }
    }
}
