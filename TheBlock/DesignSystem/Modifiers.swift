import SwiftUI

extension View {
    /// Liquid Glass on iOS and macOS 26 and later, a regular material before. For bars that hold
    /// buttons only, never status text or prices. Reduce Transparency is handled by the system.
    func glassBar<S: Shape>(in shape: S = Capsule()) -> some View {
        modifier(GlassBar(shape: shape))
    }

    /// SF Symbols Draw On when the symbol appears, and again each time `trigger` changes (iOS and
    /// macOS 26 and later). A plain symbol before that, and with Reduce Motion on.
    func symbolDraw(isEnabled: Bool = true, trigger: AnyHashable? = nil) -> some View {
        modifier(SymbolDraw(isEnabled: isEnabled, trigger: trigger))
    }

    /// The SF Symbols gradient fill on iOS and macOS 26 and later: a soft light to dark wash of the
    /// symbol's own color. Flat color before. It doesn't move, so Reduce Motion leaves it as is.
    func symbolGradient() -> some View {
        modifier(SymbolGradient())
    }
}

extension View {
    /// A short call for attention. On iOS and macOS 26 a wiggle once when the symbol appears and again
    /// each time `value` changes. Before that, a bounce each time `value` changes. Still with Reduce Motion on.
    func symbolAttention<V: Equatable>(value: V) -> some View {
        modifier(SymbolAttention(value: value))
    }

    /// A slow, quiet breath while `isActive` on iOS and macOS 26, paused while scrolled out of view.
    /// A pulse before. Still with Reduce Motion on.
    func symbolLive(isActive: Bool = true) -> some View {
        modifier(SymbolLive(isActive: isActive))
    }
}

private struct SymbolAttention<V: Equatable>: ViewModifier {
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else if #available(iOS 26, macOS 26, *) {
            WiggleContent(content: content, value: value)
        } else {
            content.symbolEffect(.bounce, value: value)
        }
    }
}

@available(iOS 26, macOS 26, *)
private struct WiggleContent<Content: View, V: Equatable>: View {
    let content: Content
    let value: V
    @State private var wiggles = 0

    var body: some View {
        content
            .symbolEffect(.wiggle.byLayer, options: .repeat(3), value: wiggles)
            .onChange(of: value) { wiggles += 1 }
            // Once the banner has slid in, so the wiggle isn't lost in the slide.
            .task {
                try? await Task.sleep(for: .milliseconds(700))
                wiggles += 1
            }
    }
}

private struct SymbolLive: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            BreathingContent(content: content, isActive: isActive && !reduceMotion)
        } else {
            content.symbolEffect(.pulse, isActive: isActive && !reduceMotion)
        }
    }
}

@available(iOS 26, macOS 26, *)
private struct BreathingContent<Content: View>: View {
    let content: Content
    let isActive: Bool
    @State private var onScreen = true

    var body: some View {
        content
            .symbolEffect(.breathe.pulse, isActive: isActive && onScreen)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *), isEnabled, !reduceMotion {
            // A new identity for each trigger value, so the symbol draws on again.
            DrawOnContent(content: content).id(trigger)
        } else {
            content
        }
    }
}

/// Starts drawn off and draws on once the first frame is up. Flipping the state in `onAppear` can
/// land before the symbol is ever on screen, and then there is nothing to see.
@available(iOS 26, macOS 26, *)
private struct DrawOnContent<Content: View>: View {
    let content: Content
    @State private var drawn = false

    var body: some View {
        // The symbol is inserted with the Draw On transition, so it always draws in, once the
        // view around it (a sheet button or banner that is itself springing in) has settled.
        // The hidden copy keeps the space, so nothing moves when the drawn one arrives.
        ZStack {
            content.hidden()
            if drawn {
                content.transition(.symbolEffect(.drawOn.byLayer, options: .speed(0.5)))
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation { drawn = true }
        }
    }
}
