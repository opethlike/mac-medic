import Foundation

/// Canonical sRGB color value (0.0...1.0 per channel) shared by `MacMedicApp`
/// and `MacMedicVerify` so WCAG 2.2 contrast checks verify the exact pigments
/// rendered in the UI.
public struct MedicSRGB: Equatable, Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// Pure white (`#FFFFFF`).
    public static let white = MedicSRGB(red: 1.0, green: 1.0, blue: 1.0)

    /// WCAG 2.2 relative luminance (https://www.w3.org/TR/WCAG22/#dfn-relative-luminance).
    public var relativeLuminance: Double {
        let r = Self.linearize(red)
        let g = Self.linearize(green)
        let b = Self.linearize(blue)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// Alpha-composites this color (at `opacity`) over an opaque background color in sRGB.
    public func composited(over background: MedicSRGB, opacity: Double? = nil) -> MedicSRGB {
        let a = max(0.0, min(1.0, opacity ?? alpha))
        return MedicSRGB(
            red: red * a + background.red * (1.0 - a),
            green: green * a + background.green * (1.0 - a),
            blue: blue * a + background.blue * (1.0 - a),
            alpha: 1.0
        )
    }

    /// WCAG 2.2 contrast ratio `(L1 + 0.05) / (L2 + 0.05)` in `1.0...21.0`.
    public func contrastRatio(against other: MedicSRGB) -> Double {
        let l1 = relativeLuminance
        let l2 = other.relativeLuminance
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func linearize(_ channel: Double) -> Double {
        let c = max(0.0, min(1.0, channel))
        return c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
    }
}

/// Appearance-adaptive Dark/Light sRGB color pair.
public struct AdaptiveColorPair: Equatable, Hashable, Sendable {
    public let dark: MedicSRGB
    public let light: MedicSRGB

    public init(dark: MedicSRGB, light: MedicSRGB) {
        self.dark = dark
        self.light = light
    }
}

/// Single source of truth for Mac Medic's WCAG 2.2 verified sRGB color tokens.
public enum MedicPalette {
    // MARK: - Core Surface & Text Ramp (reference values matching MedicTheme)

    public static let panelBG = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.075, green: 0.098, blue: 0.141),  // #131924
        light: MedicSRGB(red: 0.996, green: 0.995, blue: 0.992)  // #FEFDFD
    )

    public static let surfaceBG = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.106, green: 0.137, blue: 0.196),  // #1B2332
        light: MedicSRGB(red: 0.942, green: 0.938, blue: 0.928)  // #F0EFED
    )

    public static let textPrimary = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.955, green: 0.965, blue: 0.985),
        light: MedicSRGB(red: 0.090, green: 0.105, blue: 0.135)
    )

    public static let textSecondary = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.610, green: 0.660, blue: 0.740),
        light: MedicSRGB(red: 0.375, green: 0.415, blue: 0.475)
    )

    // MARK: - Adaptive Precision Medical Studio Accents (WCAG 2.2 AA >= 4.5:1)

    /// Swiss Medical Crimson — Dark #F65766, Light #C22032
    public static let medicalRed = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.965, green: 0.340, blue: 0.400),
        light: MedicSRGB(red: 0.760, green: 0.125, blue: 0.195)
    )

    /// Surgical Mint — Dark #2AC79E, Light #08755B
    public static let emerald = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.165, green: 0.780, blue: 0.620),
        light: MedicSRGB(red: 0.030, green: 0.460, blue: 0.355)
    )

    /// Clinical Cobalt — Dark #389EE6, Light #0E62A3
    public static let cyan = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.220, green: 0.620, blue: 0.902),
        light: MedicSRGB(red: 0.055, green: 0.385, blue: 0.640)
    )

    /// Warm Gold — Dark #ECAC3C, Light #8F5B04
    public static let amber = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.925, green: 0.675, blue: 0.235),
        light: MedicSRGB(red: 0.560, green: 0.355, blue: 0.015)
    )

    /// Vital Coral — Dark #F25965, Light #C22533
    public static let coral = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.950, green: 0.350, blue: 0.395),
        light: MedicSRGB(red: 0.760, green: 0.145, blue: 0.200)
    )

    /// Anodized Titanium — Dark #8294AD, Light #4F6077
    public static let slateAccent = AdaptiveColorPair(
        dark: MedicSRGB(red: 0.510, green: 0.580, blue: 0.680),
        light: MedicSRGB(red: 0.310, green: 0.375, blue: 0.465)
    )

    /// All six adaptive accents for exhaustive contrast verification.
    public static let allAccents: [(name: String, pair: AdaptiveColorPair)] = [
        ("medicalRed", medicalRed),
        ("emerald", emerald),
        ("cyan", cyan),
        ("amber", amber),
        ("coral", coral),
        ("slateAccent", slateAccent)
    ]

    // MARK: - Verified Action Button & Checkmark Stops

    /// `.primary` button & checked `MedicCheckButton` top stop at rest (`#08775C`, 5.55:1 vs white).
    public static let primaryRestTop = MedicSRGB(red: 0.030, green: 0.465, blue: 0.360)
    /// `.primary` button & checked `MedicCheckButton` bottom stop at rest (`#05604A`, 7.60:1 vs white).
    public static let primaryRestBottom = MedicSRGB(red: 0.020, green: 0.375, blue: 0.290)
    /// `.primary` button & checked `MedicCheckButton` top stop on hover (`#0B7E62`, 5.01:1 vs white).
    public static let primaryHoverTop = MedicSRGB(red: 0.045, green: 0.495, blue: 0.385)
    /// `.primary` button & checked `MedicCheckButton` bottom stop on hover (`#08664F`, 6.95:1 vs white).
    public static let primaryHoverBottom = MedicSRGB(red: 0.030, green: 0.400, blue: 0.310)

    /// `.medicalCrimson` button top stop at rest (`#C32034`, 5.87:1 vs white).
    public static let crimsonRestTop = MedicSRGB(red: 0.765, green: 0.125, blue: 0.205)
    /// `.medicalCrimson` button bottom stop at rest (`#9F1628`, 8.00:1 vs white).
    public static let crimsonRestBottom = MedicSRGB(red: 0.625, green: 0.085, blue: 0.155)
    /// `.medicalCrimson` button top stop on hover (`#CD2539`, 5.35:1 vs white).
    public static let crimsonHoverTop = MedicSRGB(red: 0.805, green: 0.145, blue: 0.225)
    /// `.medicalCrimson` button bottom stop on hover (`#AA1B2D`, 7.26:1 vs white).
    public static let crimsonHoverBottom = MedicSRGB(red: 0.665, green: 0.105, blue: 0.175)

    /// `.destructive` button foreground — Dark `#FFA6AD`, Light `#A81825`.
    public static let destructiveForeground = AdaptiveColorPair(
        dark: MedicSRGB(red: 1.000, green: 0.650, blue: 0.680),
        light: MedicSRGB(red: 0.660, green: 0.095, blue: 0.145)
    )

    // MARK: - Battery Overlay Scrim

    /// Dark obsidian capsule scrim (`#111621`, 18.03:1 vs white).
    public static let batteryScrimBG = MedicSRGB(red: 0.068, green: 0.088, blue: 0.130)
}
