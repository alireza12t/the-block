import SwiftUI

/// Color tokens from the token board (docs/mockups/source/Tokens.dc.html). Each one is a named color in
/// Assets.xcassets with Any and Dark values, so the system switches them with the appearance.
enum BlockColor {
    static let background = Color("Background")
    static let surface = Color("Surface")
    static let field = Color("Field")
    static let photoTile = Color("PhotoTile")
    static let ink = Color("Ink")
    static let ink2 = Color("Ink2")
    static let hairline = Color("Hairline")
    /// 3:1 against the surface, for chip outlines and other control edges.
    static let controlBorder = Color("ControlBorder")
    /// Links, primary buttons and the filled Winning badge.
    static let accent = Color("Accent")
    static let onAccent = Color("OnAccent")
    static let liveFill = Color("LiveFill")
    static let onLive = Color("OnLive")
    static let endingSoonFill = Color("EndingSoonFill")
    static let onEndingSoon = Color("OnEndingSoon")
    static let upcomingFill = Color("UpcomingFill")
    static let onUpcoming = Color("OnUpcoming")
    static let endedInk = Color("EndedInk")
    /// Inline warning text such as "Salvage title".
    static let warnText = Color("WarnText")
    static let warnFill = Color("WarnFill")
    static let warnInk = Color("WarnInk")
    static let warnLine = Color("WarnLine")
    static let errorInk = Color("ErrorInk")
    static let reserveMet = Color("ReserveMet")

    /// Every asset name, so a test can check the catalog and the token table stay in step.
    static let assetNames = [
        "Background", "Surface", "Field", "PhotoTile", "Ink", "Ink2", "Hairline", "ControlBorder",
        "Accent", "OnAccent", "LiveFill", "OnLive", "EndingSoonFill", "OnEndingSoon", "UpcomingFill",
        "OnUpcoming", "EndedInk", "WarnText", "WarnFill", "WarnInk", "WarnLine", "ErrorInk", "ReserveMet"
    ]
}
