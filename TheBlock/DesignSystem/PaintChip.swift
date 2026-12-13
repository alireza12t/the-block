import SwiftUI

/// The listed exterior colour as a paint chip, for the photo slot before the photo arrives. The list
/// already says something true (the colour) while photos load. Names are matched by keyword, so
/// "Rapid Red" and "Red" share a chip. An unknown name gets the neutral tile.
struct PaintChip: Equatable {
    /// sRGB, 0 to 1.
    let red: Double
    let green: Double
    let blue: Double

    /// Most specific first: "Dark Blue" must not match plain blue, "Burgundy" is its own red.
    private static let families: [(keywords: [String], chip: PaintChip)] = [
        (["burgundy", "maroon", "wine"], PaintChip(hex: 0x6E2433)),
        (["dark blue", "midnight", "navy"], PaintChip(hex: 0x233A66)),
        (["dark green", "forest"], PaintChip(hex: 0x2E4A36)),
        (["champagne", "beige", "tan"], PaintChip(hex: 0xD9C9A6)),
        (["bronze", "brown", "copper"], PaintChip(hex: 0x8C6A45)),
        (["orange"], PaintChip(hex: 0xD9822B)),
        (["red"], PaintChip(hex: 0xB4373A)),
        (["blue"], PaintChip(hex: 0x3D6AB0)),
        (["green"], PaintChip(hex: 0x4F7A55)),
        (["white"], PaintChip(hex: 0xF1F2F4)),
        (["silver"], PaintChip(hex: 0xC5CAD0)),
        (["grey", "gray", "graphite", "granite"], PaintChip(hex: 0x7D838B)),
        (["black"], PaintChip(hex: 0x26282C)),
    ]

    /// The chip for a listed colour name, or nil when the name says nothing we know.
    static func named(_ name: String) -> PaintChip? {
        let lowered = name.lowercased()
        return families.first { family in family.keywords.contains { lowered.contains($0) } }?.chip
    }

    init(hex: Int) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }

    /// WCAG relative luminance.
    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// The car outline drawn on the chip: dark ink on light paint, light on dark, always 3:1 or more.
    var outline: PaintChip {
        let dark = PaintChip(hex: 0x374151)
        let light = PaintChip(hex: 0xF3F4F6)
        return PaintChip.contrast(dark, self) >= PaintChip.contrast(light, self) ? dark : light
    }

    /// Words over a photo slot ("Photo unavailable") sit on their own solid card, never on the paint:
    /// mid tones like Grey or Orange can't reach 4.5:1 with any ink.
    static let labelFill = PaintChip(hex: 0xF9FAFB)
    static let labelInk = PaintChip(hex: 0x111827)

    static func contrast(_ a: PaintChip, _ b: PaintChip) -> Double {
        let (high, low) = (max(a.luminance, b.luminance), min(a.luminance, b.luminance))
        return (high + 0.05) / (low + 0.05)
    }
}
