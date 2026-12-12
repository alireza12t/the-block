import SwiftUI
import Testing
@testable import TheBlock

#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The token board (docs/mockups/source/Tokens.dc.html), light then dark.
private let tokens: [String: (light: String, dark: String)] = [
    "Background": ("F2F2F7", "000000"), "Surface": ("FFFFFF", "1C1C1E"), "Field": ("E3E3E8", "1C1C1E"),
    "PhotoTile": ("E5E7EB", "2C2C2E"), "Ink": ("111827", "F5F5F7"), "Ink2": ("4B5563", "AEAEB2"),
    "Hairline": ("D1D5DB", "38383A"), "ControlBorder": ("8E8E93", "6E6E73"),
    "Accent": ("0B5FD3", "5AA2FF"), "OnAccent": ("FFFFFF", "000000"),
    "LiveFill": ("14532D", "166534"), "OnLive": ("FFFFFF", "FFFFFF"),
    "EndingSoonFill": ("FBBF24", "FBBF24"), "OnEndingSoon": ("111827", "111827"),
    "UpcomingFill": ("E0E7FF", "27306B"), "OnUpcoming": ("312E81", "DDE3FF"),
    "EndedInk": ("374151", "AEAEB2"), "WarnText": ("92400E", "FBBF24"),
    "WarnFill": ("FFF7ED", "2A1F0A"), "WarnInk": ("7C2D12", "FBBF24"), "WarnLine": ("B45309", "7C5A12"),
    "ErrorInk": ("B91C1C", "F87171"), "ReserveMet": ("15803D", "4ADE80")
]

private func hex(_ name: String, dark: Bool) -> String? {
    let bundle = Bundle.main // the tests run hosted inside the app
    #if canImport(UIKit)
    let traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
    guard let color = UIColor(named: name, in: bundle, compatibleWith: traits) else { return nil }
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
    #else
    guard var color = NSColor(named: name, bundle: bundle) else { return nil }
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
        color = color.usingColorSpace(.sRGB) ?? color
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
    }
    #endif
    return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
}

struct ColorTokenTests {
    @Test func catalogMatchesTheTokenTable() {
        #expect(Set(BlockColor.assetNames) == Set(tokens.keys))
    }

    @Test(arguments: BlockColor.assetNames)
    func lightAndDarkMatchTheTokenBoard(name: String) throws {
        let expected = try #require(tokens[name])
        #expect(hex(name, dark: false) == expected.light, "\(name) light")
        #expect(hex(name, dark: true) == expected.dark, "\(name) dark")
    }
}
