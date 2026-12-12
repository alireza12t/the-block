import SwiftUI

extension View {
    /// Liquid Glass on iOS and macOS 26 and later, a regular material before. For bars that hold
    /// buttons only, never status text or prices. Reduce Transparency is handled by the system.
    func glassBar<S: Shape>(in shape: S = Capsule()) -> some View {
        modifier(GlassBar(shape: shape))
    }

    /// SF Symbols Draw On when the symbol appears (iOS and macOS 26 and later). A plain symbol before
    /// that, and with Reduce Motion on.
    func symbolDraw(isEnabled: Bool = true) -> some View {
        modifier(SymbolDraw(isEnabled: isEnabled))
    }
}

extension View {
    /// One bounce each time `value` changes. Still with Reduce Motion on.
    func symbolBounce<V: Equatable>(value: V) -> some View {
        modifier(SymbolBounce(value: value))
    }

    /// A slow pulse while `isActive`. Still with Reduce Motion on.
    func symbolPulse(isActive: Bool = true) -> some View {
        modifier(SymbolPulse(isActive: isActive))
    }
}

private struct SymbolBounce<V: Equatable>: ViewModifier {
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion { content } else { content.symbolEffect(.bounce, value: value) }
    }
}

private struct SymbolPulse: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.symbolEffect(.pulse, isActive: isActive && !reduceMotion)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *), isEnabled, !reduceMotion {
            DrawOnContent(content: content)
        } else {
            content
        }
    }
}

@available(iOS 26, macOS 26, *)
private struct DrawOnContent<Content: View>: View {
    let content: Content
    @State private var drawn = false

    var body: some View {
        content
            .symbolEffect(.drawOn, isActive: !drawn)
            .onAppear { drawn = true }
    }
}
