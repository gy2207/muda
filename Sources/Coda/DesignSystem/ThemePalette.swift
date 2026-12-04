import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The app's colours for one theme choice.
///
/// `Theme`'s tokens read these through `ThemeStore`, so a view that uses a
/// token inside its body registers an observation dependency and repaints when
/// the choice changes — no call site has to thread a colour through.
struct ThemePalette: Equatable {
    /// No colour chosen: the system's own accent and surfaces.
    static let system = ThemePalette(themeHex: "", accentHex: "", derivesAccent: true)

    /// Stored as sRGB hex; empty means "follow the system".
    let themeHex: String
    let accentHex: String
    /// Whether the accent is generated from the theme colour instead of the
    /// separately chosen one.
    let derivesAccent: Bool
    /// The appearance the app renders in, chosen so text stays legible on the
    /// colour. `nil` follows the system.
    let scheme: ColorScheme?
    let accent: Color
    /// Foreground for solid accent fills.
    let onAccent: Color
    /// Page, card and placeholder surfaces; `nil` keeps the system colours.
    let pageBackground: Color?
    let surface: Color?
    let cover: Color?

    init(themeHex: String, accentHex: String, derivesAccent: Bool) {
        self.themeHex = themeHex
        self.accentHex = accentHex
        self.derivesAccent = derivesAccent
        let chosenAccent = SRGB(hex: accentHex)
        let base = SRGB(hex: themeHex)

        if let base {
            // Whichever of black or white text reads better on the colour
            // decides the appearance, so every semantic text colour stays legible.
            let usesDarkText = base.luminance > Self.readableLuminance
            scheme = usesDarkText ? .light : .dark
            pageBackground = (usesDarkText ? base.mixed(with: .white, 0.30) : base.mixed(with: .black, 0.40)).color
            surface = (usesDarkText ? base.mixed(with: .white, 0.62) : base.mixed(with: .black, 0.22)).color
            cover = (usesDarkText ? base.mixed(with: .black, 0.10) : base.mixed(with: .white, 0.12)).color
        } else {
            scheme = nil
            pageBackground = nil
            surface = nil
            cover = nil
        }

        let resolved: SRGB?
        if derivesAccent, let base {
            resolved = Self.generatedAccent(
                from: base,
                usesDarkText: base.luminance > Self.readableLuminance
            )
        } else {
            resolved = chosenAccent
        }
        if let resolved {
            accent = resolved.color
            onAccent = Self.foreground(on: resolved)
        } else {
            accent = Self.systemAccent
            onAccent = Self.systemOnAccent
        }
    }

    /// The accent that belongs to a theme colour: the same hue, pushed to
    /// enough saturation and to the value that keeps it readable on the
    /// theme's surfaces. A near-grey theme stays grey rather than gaining a
    /// colour nobody asked for.
    private static func generatedAccent(from base: SRGB, usesDarkText: Bool) -> SRGB {
        SRGB(
            hue: base.hue,
            saturation: base.saturation < 0.1 ? base.saturation : max(base.saturation, 0.6),
            value: usesDarkText ? 0.45 : 0.85
        )
    }

    private static func foreground(on color: SRGB) -> Color {
        color.luminance > Self.accentForegroundLuminance ? .black : .white
    }

    /// Relative luminance where white and black text have equal contrast.
    private static let readableLuminance = 0.18

    /// Glyphs on a solid accent read better in white until the accent itself
    /// gets light, so this sits above the equal-contrast point: a saturated
    /// mid-tone accent keeps its white play icon and selection text.
    private static let accentForegroundLuminance = 0.30

    static var systemAccent: Color {
        #if os(macOS)
        Color(nsColor: .controlAccentColor)
        #else
        Color.accentColor
        #endif
    }

    private static var systemOnAccent: Color {
        #if os(macOS)
        Color(nsColor: .alternateSelectedControlTextColor)
        #else
        Color.white
        #endif
    }
}

/// The chrome's translucent surface: the system's liquid glass where it
/// exists, or a plain material blur.
enum CodaGlassStyle: String, CaseIterable, Identifiable {
    case liquid
    case frosted

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .liquid: return String(localized: "液态玻璃")
        case .frosted: return String(localized: "毛玻璃")
        }
    }
}

/// Theme choices the whole interface reads from. `SettingsManager` owns the
/// stored values and mirrors them here.
@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    var palette: ThemePalette = .system
    var glassStyle: CodaGlassStyle = .liquid
    /// How solid the window's background surfaces are. Text and controls stay
    /// fully opaque at every value.
    var windowOpacity: Double = 1
    /// The system's "reduce transparency" setting, which wins over
    /// `windowOpacity`: the window stays solid.
    var reduceTransparency: Bool = false

    private init() {}
}

/// A named swatch offered in the colour rows.
struct ColorPreset: Identifiable, Hashable {
    let name: String
    let hex: String
    var id: String { hex }

    /// The accent the app starts with: one warm red used sparingly, for the
    /// play button, selection and badges.
    static let defaultAccent = ColorPreset(name: "网易云红", hex: "FC3C49")

    /// Theme colours span light and dark so the automatic text colour has
    /// something to adapt to.
    static let theme: [ColorPreset] = [
        .init(name: "雾蓝", hex: "BFD4EA"),
        .init(name: "薄荷", hex: "BFE3D0"),
        .init(name: "暖杏", hex: "F0D9BF"),
        .init(name: "樱粉", hex: "F2C9D2"),
        .init(name: "淡紫", hex: "D2C9EC"),
        .init(name: "墨蓝", hex: "1F2A44"),
        .init(name: "深林", hex: "1E3A2F"),
        .init(name: "炭灰", hex: "2A2C2E"),
    ]

    /// Accents for when one is chosen rather than generated: saturated enough
    /// to read as an accent at icon size on both appearances.
    static let accent: [ColorPreset] = [
        defaultAccent,
        .init(name: "蓝", hex: "0A84FF"),
        .init(name: "靛", hex: "5E5CE6"),
        .init(name: "紫", hex: "BF5AF2"),
        .init(name: "粉", hex: "FF375F"),
        .init(name: "橙", hex: "FF9F0A"),
        .init(name: "绿", hex: "30D158"),
    ]
}

/// sRGB components, so the palette can mix and measure a colour without going
/// through a platform colour space.
struct SRGB: Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    static let white = SRGB(red: 1, green: 1, blue: 1, alpha: 1)
    static let black = SRGB(red: 0, green: 0, blue: 0, alpha: 1)

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init?(hex: String) {
        var digits = hex
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.count == 6, let value = UInt64(digits, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    init?(_ color: Color) {
        #if os(macOS)
        guard let converted = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        self.init(
            red: Double(converted.redComponent),
            green: Double(converted.greenComponent),
            blue: Double(converted.blueComponent),
            alpha: Double(converted.alphaComponent)
        )
        #else
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        self.init(red: Double(red), green: Double(green), blue: Double(blue), alpha: Double(alpha))
        #endif
    }

    /// WCAG relative luminance.
    var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Hue in degrees, 0…360.
    var hue: Double {
        let maxChannel = max(red, green, blue)
        let minChannel = min(red, green, blue)
        let spread = maxChannel - minChannel
        guard spread > 0 else { return 0 }
        let offset: Double
        if maxChannel == red {
            offset = (green - blue) / spread
        } else if maxChannel == green {
            offset = 2 + (blue - red) / spread
        } else {
            offset = 4 + (red - green) / spread
        }
        let degrees = offset * 60
        return degrees < 0 ? degrees + 360 : degrees
    }

    /// Saturation in HSV terms, 0…1.
    var saturation: Double {
        let maxChannel = max(red, green, blue)
        guard maxChannel > 0 else { return 0 }
        return (maxChannel - min(red, green, blue)) / maxChannel
    }

    init(hue: Double, saturation: Double, value: Double) {
        let position = hue / 60
        let sector = floor(position).truncatingRemainder(dividingBy: 6)
        let fraction = position - floor(position)
        let low = value * (1 - saturation)
        let falling = value * (1 - saturation * fraction)
        let rising = value * (1 - saturation * (1 - fraction))
        switch sector {
        case 0: self.init(red: value, green: rising, blue: low)
        case 1: self.init(red: falling, green: value, blue: low)
        case 2: self.init(red: low, green: value, blue: rising)
        case 3: self.init(red: low, green: falling, blue: value)
        case 4: self.init(red: rising, green: low, blue: value)
        default: self.init(red: value, green: low, blue: falling)
        }
    }

    func mixed(with other: SRGB, _ amount: Double) -> SRGB {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * amount }
        return SRGB(
            red: mix(red, other.red),
            green: mix(green, other.green),
            blue: mix(blue, other.blue),
            alpha: mix(alpha, other.alpha)
        )
    }

    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    var hex: String {
        let channel = { (component: Double) in Int((component * 255).rounded()) }
        return String(format: "%02X%02X%02X", channel(red), channel(green), channel(blue))
    }
}
