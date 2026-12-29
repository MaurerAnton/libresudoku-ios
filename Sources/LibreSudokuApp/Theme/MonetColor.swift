// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit

public struct AppColorScheme {
    public let primary: Color
    public let onPrimary: Color
    public let primaryContainer: Color
    public let onPrimaryContainer: Color
    public let secondary: Color
    public let onSecondary: Color
    public let secondaryContainer: Color
    public let onSecondaryContainer: Color
    public let surface: Color
    public let onSurface: Color
    public let surfaceVariant: Color
    public let onSurfaceVariant: Color
    public let background: Color
    public let onBackground: Color
    public let outline: Color
    public let outlineVariant: Color
    public let error: Color
    public let errorContainer: Color
    public let onError: Color
    public let isDark: Bool
    public let isAmoled: Bool
}

public struct AppThemeColors {
    public let scheme: AppColorScheme

    public var foregroundColor: Color { scheme.primary }
    public var notesColor: Color { scheme.onSurfaceVariant.blend(with: scheme.secondary, fraction: 0.4) }
    public var altForegroundColor: Color { scheme.isDark ? scheme.onSurface : scheme.onSurface.opacity(0.85) }
    public var errorColor: Color { Color(red: 230/255.0, green: 67/255.0, blue: 83/255.0).blend(with: scheme.primary, fraction: 0.2) }
    public var highlightColor: Color { scheme.secondary }
    public var thickLineColor: Color { scheme.onSurfaceVariant.opacity(0.55) }
    public var thinLineColor: Color { scheme.onSurfaceVariant.opacity(0.25) }
}

public extension Color {
    func blend(with other: Color, fraction: Double = 0.2) -> Color {
        let a = UIColor(self).rgba
        let b = UIColor(other).rgba
        let f = max(0, min(1, fraction))
        let r = a.r + (b.r - a.r) * f
        let g = a.g + (b.g - a.g) * f
        let bl = a.b + (b.b - a.b) * f
        let al = a.a + (b.a - a.a) * f
        return Color(red: Double(r), green: Double(g), blue: Double(bl), opacity: Double(al))
    }

    init(argb: Int32) {
        let u = UInt32(bitPattern: argb)
        let a = Double((u >> 24) & 0xff) / 255.0
        let r = Double((u >> 16) & 0xff) / 255.0
        let g = Double((u >> 8) & 0xff) / 255.0
        let b = Double(u & 0xff) / 255.0
        self.init(red: r, green: g, blue: b, opacity: a == 0 ? 1.0 : a)
    }

    var argbInt32: Int32 {
        let rgba = UIColor(self).rgba
        let a = UInt32(max(0, min(255, Int(rgba.a * 255.0))))
        let r = UInt32(max(0, min(255, Int(rgba.r * 255.0))))
        let g = UInt32(max(0, min(255, Int(rgba.g * 255.0))))
        let b = UInt32(max(0, min(255, Int(rgba.b * 255.0))))
        return Int32(bitPattern: (a << 24) | (r << 16) | (g << 8) | b)
    }

    var hexString: String {
        let rgba = UIColor(self).rgba
        return String(
            format: "#%02X%02X%02X",
            Int(rgba.r * 255.0),
            Int(rgba.g * 255.0),
            Int(rgba.b * 255.0)
        )
    }
}

public extension UIColor {
    var rgba: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b, a)
    }
}

public struct ThemePresets {
    public struct Preset: Identifiable {
        public let id: String
        public let name: String
        public let color: Color?
        public let isDynamic: Bool

        public init(id: String, name: String, color: Color?, isDynamic: Bool = false) {
            self.id = id
            self.name = name
            self.color = color
            self.isDynamic = isDynamic
        }
    }

    public static let presets: [Preset] = [
        Preset(id: "dynamic", name: "Dynamic", color: nil, isDynamic: true),
        Preset(id: "green", name: "Green", color: Color(red: 0.18, green: 0.68, blue: 0.35)),
        Preset(id: "blue", name: "Blue", color: Color(red: 0.18, green: 0.48, blue: 0.86)),
        Preset(id: "peach", name: "Peach", color: Color(red: 0.95, green: 0.56, blue: 0.42)),
        Preset(id: "yellow", name: "Yellow", color: Color(red: 0.90, green: 0.76, blue: 0.18)),
        Preset(id: "lavender", name: "Lavender", color: Color(red: 0.58, green: 0.48, blue: 0.88)),
        Preset(id: "orange", name: "Orange", color: Color(red: 0.92, green: 0.52, blue: 0.14)),
        Preset(id: "cyan", name: "Cyan", color: Color(red: 0.12, green: 0.70, blue: 0.75)),
        Preset(id: "mono", name: "Black and white", color: Color(white: 0.45)),
    ]
}

public enum MonetPaletteGenerator {
    private static func toHsv(_ color: Color) -> (h: Double, s: Double, v: Double) {
        let c = UIColor(color).rgba
        let maxV = max(c.r, c.g, c.b)
        let minV = min(c.r, c.g, c.b)
        let delta = maxV - minV
        var h: Double = 0
        if delta > 0 {
            if maxV == c.r {
                h = fmod((Double(c.g - c.b) / Double(delta)), 6.0)
            } else if maxV == c.g {
                h = Double(c.b - c.r) / Double(delta) + 2.0
            } else {
                h = Double(c.r - c.g) / Double(delta) + 4.0
            }
            h *= 60.0
            if h < 0 { h += 360.0 }
        }
        let s = maxV == 0 ? 0.0 : Double(delta / maxV)
        return (h, s, Double(maxV))
    }

    private static func fromHsv(h: Double, s: Double, v: Double) -> Color {
        let hh = ((h.truncatingRemainder(dividingBy: 360.0)) + 360.0).truncatingRemainder(dividingBy: 360.0)
        let c = v * s
        let x = c * (1.0 - abs((hh / 60.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = v - c
        let r1, g1, b1: Double
        switch hh {
        case 0..<60: (r1, g1, b1) = (c, x, 0)
        case 60..<120: (r1, g1, b1) = (x, c, 0)
        case 120..<180: (r1, g1, b1) = (0, c, x)
        case 180..<240: (r1, g1, b1) = (0, x, c)
        case 240..<300: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        return Color(red: r1 + m, green: g1 + m, blue: b1 + m)
    }

    public static func scheme(
        seed: Color,
        isDark: Bool,
        amoled: Bool,
        paletteStyle: Int
    ) -> AppColorScheme {
        let hsv = toHsv(seed)
        let style = PaletteStyle(rawValue: paletteStyle) ?? .tonalSpot

        // Adjust hue/primary chroma per Monet style
        let (primaryHue, primarySat, primaryVal): (Double, Double, Double)
        switch style {
        case .tonalSpot:
            primaryHue = hsv.h
            primarySat = isDark ? 0.52 : 0.58
            primaryVal = isDark ? 0.84 : 0.52
        case .neutral:
            primaryHue = hsv.h
            primarySat = isDark ? 0.16 : 0.18
            primaryVal = isDark ? 0.80 : 0.45
        case .vibrant:
            primaryHue = hsv.h
            primarySat = isDark ? 0.76 : 0.82
            primaryVal = isDark ? 0.88 : 0.58
        case .expressive:
            primaryHue = hsv.h + 35.0
            primarySat = isDark ? 0.62 : 0.68
            primaryVal = isDark ? 0.86 : 0.56
        case .rainbow:
            primaryHue = hsv.h
            primarySat = isDark ? 0.72 : 0.78
            primaryVal = isDark ? 0.86 : 0.55
        case .fruitSalad:
            primaryHue = hsv.h + 140.0
            primarySat = isDark ? 0.58 : 0.64
            primaryVal = isDark ? 0.84 : 0.52
        case .monochrome:
            primaryHue = hsv.h
            primarySat = isDark ? 0.04 : 0.04
            primaryVal = isDark ? 0.88 : 0.38
        case .fidelity:
            primaryHue = hsv.h
            primarySat = max(0.45, min(0.85, hsv.s))
            primaryVal = isDark ? 0.82 : max(0.42, min(0.72, hsv.v))
        case .content:
            primaryHue = hsv.h
            primarySat = max(0.30, hsv.s * 0.85)
            primaryVal = isDark ? 0.82 : 0.50
        }

        let primary = fromHsv(h: primaryHue, s: primarySat, v: primaryVal)
        let secondary = fromHsv(h: primaryHue + (style == .rainbow ? 60.0 : 18.0), s: primarySat * 0.82, v: isDark ? 0.78 : 0.48)

        let surface: Color
        let onSurface: Color
        let surfaceVariant: Color
        let onSurfaceVariant: Color
        if isDark {
            let darkVal = Double(bitPattern: UIColor(primary).rgba.r) // fallback unused
            _ = darkVal
            surface = amoled ? Color.black : fromHsv(h: primaryHue, s: min(0.18, primarySat * 0.25), v: 0.13)
            onSurface = fromHsv(h: primaryHue, s: 0.06, v: 0.93)
            surfaceVariant = amoled ? fromHsv(h: primaryHue, s: 0.10, v: 0.08) : fromHsv(h: primaryHue, s: 0.14, v: 0.22)
            onSurfaceVariant = fromHsv(h: primaryHue, s: 0.10, v: 0.78)
        } else {
            surface = fromHsv(h: primaryHue, s: min(0.08, primarySat * 0.12), v: 0.99)
            onSurface = fromHsv(h: primaryHue, s: 0.10, v: 0.12)
            surfaceVariant = fromHsv(h: primaryHue, s: min(0.14, primarySat * 0.20), v: 0.90)
            onSurfaceVariant = fromHsv(h: primaryHue, s: 0.12, v: 0.32)
        }

        let onPrimary: Color = isDark ? fromHsv(h: primaryHue, s: primarySat * 0.7, v: 0.16) : .white
        let primaryContainer = isDark
            ? fromHsv(h: primaryHue, s: primarySat * 0.72, v: 0.32)
            : fromHsv(h: primaryHue, s: primarySat * 0.55, v: 0.88)
        let onPrimaryContainer = isDark
            ? fromHsv(h: primaryHue, s: 0.25, v: 0.94)
            : fromHsv(h: primaryHue, s: primarySat * 0.85, v: 0.18)
        let secondaryContainer = isDark
            ? fromHsv(h: primaryHue + 18, s: primarySat * 0.55, v: 0.28)
            : fromHsv(h: primaryHue + 18, s: primarySat * 0.42, v: 0.88)
        let onSecondaryContainer = isDark
            ? fromHsv(h: primaryHue + 18, s: 0.22, v: 0.94)
            : fromHsv(h: primaryHue + 18, s: primarySat * 0.80, v: 0.18)
        let outline = isDark
            ? fromHsv(h: primaryHue, s: 0.12, v: 0.55)
            : fromHsv(h: primaryHue, s: 0.12, v: 0.62)
        let outlineVariant = isDark
            ? fromHsv(h: primaryHue, s: 0.14, v: 0.28)
            : fromHsv(h: primaryHue, s: 0.14, v: 0.80)

        return AppColorScheme(
            primary: primary,
            onPrimary: onPrimary,
            primaryContainer: primaryContainer,
            onPrimaryContainer: onPrimaryContainer,
            secondary: secondary,
            onSecondary: onPrimary,
            secondaryContainer: secondaryContainer,
            onSecondaryContainer: onSecondaryContainer,
            surface: surface,
            onSurface: onSurface,
            surfaceVariant: surfaceVariant,
            onSurfaceVariant: onSurfaceVariant,
            background: surface,
            onBackground: onSurface,
            outline: outline,
            outlineVariant: outlineVariant,
            error: Color(red: 230/255.0, green: 67/255.0, blue: 83/255.0),
            errorContainer: Color(red: 0.95, green: 0.82, blue: 0.83),
            onError: .white,
            isDark: isDark,
            isAmoled: amoled
        )
    }
}

private struct AppThemeKey: EnvironmentKey {
    static let defaultValue = AppThemeColors(
        scheme: MonetPaletteGenerator.scheme(
            seed: Color(red: 0.18, green: 0.68, blue: 0.35),
            isDark: false,
            amoled: false,
            paletteStyle: 0
        )
    )
}

public extension EnvironmentValues {
    var appTheme: AppThemeColors {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}
