#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public extension Color {
    /// `Color(hex: 0xC8431F)` in sRGB.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Design tokens from the canvas.
public enum StillsColor {
    public static let ground = Color(hex: 0xFAF9F6)
    public static let surface = Color.white
    public static let border = Color(hex: 0xE4DED4)
    public static let divider = Color(hex: 0xEFEAE2)
    public static let ink = Color(hex: 0x1A1714)
    public static let secondaryText = Color(hex: 0x6F675E)
    public static let bodySecondary = Color(hex: 0x4E473F)
    public static let accent = Color(hex: 0xC8431F)
    public static let accentText = Color(hex: 0xB23A1A)
    public static let accentTint = Color(hex: 0xFBE7E1)
    public static let green = Color(hex: 0x2E6A4F)
    public static let greenText = Color(hex: 0x1F4D38)
    public static let greenBackground = Color(hex: 0xE9F2EC)
    public static let warningBackground = Color(hex: 0xFFF3D6)
    public static let warningRow = Color(hex: 0xFFF8E8)
    public static let warningBorder = Color(hex: 0xF0D9A6)
    public static let warningBadge = Color(hex: 0xF6E2B3)
    public static let warningText = Color(hex: 0x6B4200)
    public static let chip = Color(hex: 0xEFEAE2)
    public static let panel = Color(hex: 0xF1EDE6)
    public static let fieldBorder = Color(hex: 0xCFC7BB)
    public static let photoOverlay = Color(red: 20 / 255, green: 16 / 255, blue: 12 / 255, opacity: 0.72)
    public static let pendingText = Color(hex: 0x6F675E)

    // Cook mode (dark)
    public static let cookBackground = Color(hex: 0x141110)
    public static let cookText = Color(hex: 0xF5F0E8)
    public static let cookControl = Color(hex: 0x2A2421)
    public static let cookMuted = Color(hex: 0xA89F94)
    public static let cookChipText = Color(hex: 0xE8DFD3)
    public static let cookBorder = Color(hex: 0x4A403A)
    public static let cookSegmentOff = Color(hex: 0x3A332F)
}

public enum StillsFont {
    /// Bold, slightly tight headings (the canvas uses a grotesque; we use the system font).
    public static func heading(_ style: Font.TextStyle) -> Font {
        .system(style, weight: .bold)
    }
}

public extension View {
    /// Heading look: bold with slightly tight tracking.
    func stillsHeading(_ style: Font.TextStyle = .title2) -> some View {
        self.font(StillsFont.heading(style)).tracking(-0.3).foregroundStyle(StillsColor.ink)
    }
}

/// Shared defaults.
public enum StillsDefaults {
    /// "Attach the next video I save" is on until the person turns it off.
    public static let attachNextSavedVideo = true
}
#endif
