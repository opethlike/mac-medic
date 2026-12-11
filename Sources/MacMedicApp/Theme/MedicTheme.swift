import SwiftUI
import AppKit
import MacMedicCore

enum MedicTheme {
    // Deep Obsidian Midnight & Warm Porcelain Alabaster surface ramp
    static let canvasBG = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.043, green: 0.055, blue: 0.078, alpha: 1.0) // #0B0E14
            : NSColor(red: 0.962, green: 0.958, blue: 0.950, alpha: 1.0)
    })

    static let sidebarBG = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.036, green: 0.046, blue: 0.068, alpha: 1.0) // #090C11
            : NSColor(red: 0.938, green: 0.934, blue: 0.925, alpha: 1.0)
    })

    static let panelBG = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.075, green: 0.098, blue: 0.141, alpha: 1.0) // #131924
            : NSColor(red: 0.996, green: 0.995, blue: 0.992, alpha: 1.0)
    })

    static let panelTopBG = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.082, green: 0.110, blue: 0.157, alpha: 1.0) // #151C28
            : NSColor(red: 1.0, green: 0.999, blue: 0.997, alpha: 1.0)
    })

    static let panelBottomBG = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.067, green: 0.086, blue: 0.125, alpha: 1.0) // #111620
            : NSColor(red: 0.980, green: 0.976, blue: 0.969, alpha: 1.0)
    })

    static let surfaceBG = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.106, green: 0.137, blue: 0.196, alpha: 1.0) // #1B2332
            : NSColor(red: 0.942, green: 0.938, blue: 0.928, alpha: 1.0)
    })

    static let hairline = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1.0, alpha: 0.09)
            : NSColor(white: 0.0, alpha: 0.085)
    })

    static let specularTop = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1.0, alpha: 0.13)
            : NSColor(white: 0.0, alpha: 0.06)
    })

    static let specularBottom = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1.0, alpha: 0.04)
            : NSColor(white: 0.0, alpha: 0.11)
    })

    static let textPrimary = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.955, green: 0.965, blue: 0.985, alpha: 1.0)
            : NSColor(red: 0.090, green: 0.105, blue: 0.135, alpha: 1.0)
    })

    static let textSecondary = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.610, green: 0.660, blue: 0.740, alpha: 1.0)
            : NSColor(red: 0.375, green: 0.415, blue: 0.475, alpha: 1.0)
    })

    // Precision Medical Studio Palette (Bespoke tuned pigments — zero Tailwind defaults)
    static let medicalRed = Color(red: 0.902, green: 0.224, blue: 0.298)  // Swiss Medical Crimson
    static let emerald = Color(red: 0.165, green: 0.780, blue: 0.620)     // Surgical Mint
    static let cyan = Color(red: 0.220, green: 0.620, blue: 0.902)        // Clinical Cobalt
    static let amber = Color(red: 0.925, green: 0.675, blue: 0.235)       // Warm Gold
    static let coral = Color(red: 0.902, green: 0.275, blue: 0.325)       // Vital Coral
    static let slateAccent = Color(red: 0.460, green: 0.530, blue: 0.630) // Anodized Titanium

    // High-contrast keyboard focus ring token (light, dark, and Increased Contrast >= 5.5:1)
    static let focusRing = Color(nsColor: NSColor(name: nil) { appearance in
        switch appearance.bestMatch(from: [
            .accessibilityHighContrastDarkAqua,
            .accessibilityHighContrastAqua,
            .darkAqua,
            .aqua
        ]) {
        case .accessibilityHighContrastDarkAqua:
            return NSColor(red: 0.600, green: 0.880, blue: 1.0, alpha: 1.0)
        case .accessibilityHighContrastAqua:
            return NSColor(red: 0.015, green: 0.235, blue: 0.560, alpha: 1.0)
        case .darkAqua:
            return NSColor(red: 0.360, green: 0.760, blue: 1.0, alpha: 1.0)
        default:
            return NSColor(red: 0.040, green: 0.365, blue: 0.745, alpha: 1.0)
        }
    })

    static func focusRingColor(for colorScheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        switch (colorScheme, contrast) {
        case (.dark, .increased):
            return Color(red: 0.600, green: 0.880, blue: 1.0)
        case (.dark, _):
            return Color(red: 0.360, green: 0.760, blue: 1.0)
        case (_, .increased):
            return Color(red: 0.015, green: 0.235, blue: 0.560)
        default:
            return Color(red: 0.040, green: 0.365, blue: 0.745)
        }
    }

    static func focusRingLineWidth(for contrast: ColorSchemeContrast) -> CGFloat {
        contrast == .increased ? 2.5 : 2.0
    }

    // 3 Concentric Corner Radius Tokens
    static let radiusLG: CGFloat = 16
    static let radiusMD: CGFloat = 10
    static let radiusSM: CGFloat = 6

    static func color(for severity: SeverityLevel) -> Color {
        switch severity {
        case .healthy: return emerald
        case .advisory: return cyan
        case .warning: return amber
        case .critical: return coral
        }
    }

    static func color(for category: FileCategory) -> Color {
        switch category {
        case .applications: return cyan                                              // Clinical Cobalt
        case .developerAndCaches: return amber                                       // Warm Gold
        case .media: return emerald                                                  // Surgical Mint
        case .archivesAndInstallers: return medicalRed                               // Swiss Crimson
        case .documentsAndCode: return Color(red: 0.265, green: 0.560, blue: 0.695)  // Deep Cerulean
        case .containersAndData: return Color(red: 0.435, green: 0.495, blue: 0.745) // Titanium Slate-Indigo
        case .other: return Color(red: 0.380, green: 0.435, blue: 0.515)             // Brushed Graphite
        }
    }

    /// Deep obsidian midnight studio canvas with subtle top-lit radial warmth.
    @ViewBuilder
    static var canvasBackdrop: some View {
        ZStack {
            canvasBG
            RadialGradient(
                colors: [
                    medicalRed.opacity(0.065),
                    Color(red: 0.14, green: 0.20, blue: 0.32).opacity(0.08),
                    Color.clear
                ],
                center: UnitPoint(x: 0.18, y: 0.04),
                startRadius: 20,
                endRadius: 680
            )
            RadialGradient(
                colors: [
                    emerald.opacity(0.045),
                    Color.clear
                ],
                center: UnitPoint(x: 0.88, y: 0.12),
                startRadius: 10,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
    }
}

struct MedicPanelModifier: ViewModifier {
    var padding: CGFloat = 16
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous)
        content
            .padding(padding)
            .background(
                shape.fill(
                    LinearGradient(
                        colors: [MedicTheme.panelTopBG, MedicTheme.panelBottomBG],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [MedicTheme.specularTop, MedicTheme.specularBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            )
            .shadow(
                color: colorScheme == .dark ? Color.black.opacity(0.28) : Color.black.opacity(0.06),
                radius: colorScheme == .dark ? 14 : 8,
                y: colorScheme == .dark ? 6 : 3
            )
    }
}

struct MedicHeroCardModifier: ViewModifier {
    var padding: CGFloat = 22
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: MedicTheme.radiusLG + 4, style: .continuous)
        content
            .padding(padding)
            .background(
                ZStack {
                    shape.fill(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [Color(red: 0.098, green: 0.128, blue: 0.184), Color(red: 0.068, green: 0.088, blue: 0.130)]
                                : [Color.white, Color(red: 0.980, green: 0.975, blue: 0.968)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    // Layered radial Swiss Crimson ambient sheen behind the medical emblem
                    RadialGradient(
                        colors: [
                            MedicTheme.medicalRed.opacity(colorScheme == .dark ? 0.19 : 0.10),
                            MedicTheme.medicalRed.opacity(colorScheme == .dark ? 0.05 : 0.02),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.09, y: 0.45),
                        startRadius: 12,
                        endRadius: 310
                    )
                    // Subtle Surgical Mint balancing glow on far right
                    RadialGradient(
                        colors: [
                            MedicTheme.emerald.opacity(colorScheme == .dark ? 0.11 : 0.06),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.94, y: 0.18),
                        startRadius: 8,
                        endRadius: 280
                    )
                }
                .clipShape(shape)
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.white.opacity(0.18), MedicTheme.medicalRed.opacity(0.18), Color.white.opacity(0.05)]
                            : [Color.black.opacity(0.08), Color.black.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            )
            .shadow(
                color: colorScheme == .dark ? Color.black.opacity(0.40) : Color.black.opacity(0.08),
                radius: colorScheme == .dark ? 22 : 12,
                y: colorScheme == .dark ? 10 : 4
            )
    }
}

extension View {
    func medicPanel(padding: CGFloat = 16) -> some View {
        modifier(MedicPanelModifier(padding: padding))
    }

    func medicHeroCard(padding: CGFloat = 22) -> some View {
        modifier(MedicHeroCardModifier(padding: padding))
    }
}

struct SeverityPill: View {
    let text: String
    let severity: SeverityLevel

    var body: some View {
        let accent = MedicTheme.color(for: severity)
        let shape = Capsule(style: .circular)
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.35))
                    .frame(width: 10, height: 10)
                Circle()
                    .fill(accent)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(shape.fill(accent.opacity(0.14)))
        .clipShape(shape)
        .overlay(shape.strokeBorder(accent.opacity(0.38), lineWidth: 1))
        .fixedSize()
    }
}

struct HealthScoreRing: View {
    let score: Int
    let severity: SeverityLevel
    var size: CGFloat = 92
    var lineWidth: CGFloat = 9

    var body: some View {
        let progress = Double(max(0, min(100, score))) / 100.0
        let accent = MedicTheme.color(for: severity)
        ZStack {
            Circle()
                .stroke(MedicTheme.hairline, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [accent.opacity(0.75), accent]),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360 * max(0.05, progress))
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: accent.opacity(0.35), radius: 6)
            VStack(spacing: 1) {
                Text("\(score)")
                    .font(.system(size: size * 0.31, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textPrimary)
                Text("HEALTH")
                    .font(.system(size: max(8, size * 0.095), weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(MedicTheme.textSecondary)
            }
        }
        .frame(width: size, height: size)
    }
}

struct SparklineChart: View {
    let values: [Double]
    let maxValue: Double
    let strokeColor: Color
    var height: CGFloat = 34

    var body: some View {
        Canvas { ctx, size in
            guard values.count >= 2, maxValue > 0 else { return }
            let stepX = size.width / CGFloat(values.count - 1)

            var points: [CGPoint] = []
            points.reserveCapacity(values.count)
            for (i, raw) in values.enumerated() {
                let norm = max(0, min(1, raw / maxValue))
                let x = CGFloat(i) * stepX
                let y = size.height - (CGFloat(norm) * (size.height - 6)) - 3
                points.append(CGPoint(x: x, y: y))
            }

            var linePath = Path()
            var fillPath = Path()

            linePath.move(to: points[0])
            fillPath.move(to: CGPoint(x: points[0].x, y: size.height))
            fillPath.addLine(to: points[0])

            for i in 1..<points.count {
                let prev = points[i - 1]
                let curr = points[i]
                let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
                linePath.addQuadCurve(to: mid, control: prev)
                fillPath.addQuadCurve(to: mid, control: prev)
            }
            if let last = points.last {
                linePath.addLine(to: last)
                fillPath.addLine(to: last)
                fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
                fillPath.closeSubpath()
            }

            ctx.fill(
                fillPath,
                with: .linearGradient(
                    Gradient(colors: [strokeColor.opacity(0.28), strokeColor.opacity(0.02)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            ctx.stroke(
                linePath,
                with: .color(strokeColor),
                style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round)
            )

            if let last = points.last {
                let halo = CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)
                let dot = CGRect(x: last.x - 2.2, y: last.y - 2.2, width: 4.4, height: 4.4)
                ctx.fill(Path(ellipseIn: halo), with: .color(strokeColor.opacity(0.32)))
                ctx.fill(Path(ellipseIn: dot), with: .color(.white))
            }
        }
        .frame(height: height)
    }
}

private final class AppIconCacheEntry: NSObject {
    let cgImage: CGImage?
    init(cgImage: CGImage?) {
        self.cgImage = cgImage
    }
}

private enum AppIconRasterizer {
    private static let cache = NSCache<NSString, AppIconCacheEntry>()

    static func rasterizedIcon(forBundlePath bundlePath: String, pointSize: CGFloat) -> CGImage? {
        let px = max(32, Int(ceil(pointSize * 2.0)))
        let key = "\(bundlePath)|\(px)" as NSString
        if let hit = cache.object(forKey: key) {
            return hit.cgImage
        }

        var resolved: CGImage? = nil

        // 1. Direct .icns read from the bundle (avoids lazy IconServices XPC returning 0-alpha)
        if let icnsImage = loadDirectBundleICNS(bundlePath: bundlePath),
           let cg = rasterizeNonTransparent(image: icnsImage, pixelSize: px) {
            resolved = cg
        }

        // 2. Fallback to NSWorkspace icon, verified for actual non-zero alpha pixels
        if resolved == nil {
            let wsIcon = NSWorkspace.shared.icon(forFile: bundlePath)
            if let cg = rasterizeNonTransparent(image: wsIcon, pixelSize: px) {
                resolved = cg
            }
        }

        cache.setObject(AppIconCacheEntry(cgImage: resolved), forKey: key)
        return resolved
    }

    private static func loadDirectBundleICNS(bundlePath: String) -> NSImage? {
        let contentsURL = URL(fileURLWithPath: bundlePath, isDirectory: true).appendingPathComponent("Contents")
        let plistURL = contentsURL.appendingPathComponent("Info.plist")
        let resourcesURL = contentsURL.appendingPathComponent("Resources")

        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }

        var candidates: [String] = []
        if let iconFile = plist["CFBundleIconFile"] as? String, !iconFile.isEmpty {
            candidates.append(iconFile)
        }
        if let iconName = plist["CFBundleIconName"] as? String, !iconName.isEmpty {
            candidates.append(iconName)
        }

        for rawName in candidates {
            let fileName = rawName.lowercased().hasSuffix(".icns") ? rawName : "\(rawName).icns"
            let url = resourcesURL.appendingPathComponent(fileName)
            if FileManager.default.fileExists(atPath: url.path), let img = NSImage(contentsOf: url) {
                return img
            }
        }
        return nil
    }

    private static func rasterizeNonTransparent(image: NSImage, pixelSize: Int) -> CGImage? {
        let bytesPerRow = pixelSize * 4
        var buffer = [UInt8](repeating: 0, count: bytesPerRow * pixelSize)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let cgCtx = CGContext(
            data: &buffer,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        cgCtx.interpolationQuality = .high
        let drawRect = NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize)

        NSGraphicsContext.saveGraphicsState()
        let nsCtx = NSGraphicsContext(cgContext: cgCtx, flipped: false)
        NSGraphicsContext.current = nsCtx
        image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        nsCtx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        // Sample an 8x8 interior grid to verify the rasterized icon actually painted non-zero alpha pixels
        let steps = 8
        var hasVisiblePixel = false
        outer: for gy in 1...steps {
            let y = min(pixelSize - 1, (gy * pixelSize) / (steps + 1))
            for gx in 1...steps {
                let x = min(pixelSize - 1, (gx * pixelSize) / (steps + 1))
                let alpha = buffer[(y * pixelSize + x) * 4 + 3]
                if alpha > 12 {
                    hasVisiblePixel = true
                    break outer
                }
            }
        }

        guard hasVisiblePixel else { return nil }
        return cgCtx.makeImage()
    }
}

struct AppIconView: View {
    let path: String
    var fallbackSymbol: String = "terminal"
    var size: CGFloat = 24

    private var appBundlePath: String? {
        if path.hasSuffix(".app"), FileManager.default.fileExists(atPath: path) {
            return path
        }
        if let range = path.range(of: ".app/") {
            let bundle = String(path[..<range.upperBound].dropLast())
            if FileManager.default.fileExists(atPath: bundle) {
                return bundle
            }
        }
        return nil
    }

    private var extractedAppName: String? {
        if path.hasSuffix(".app") {
            let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            return name.isEmpty ? nil : name
        }
        if let range = path.range(of: ".app/") {
            let bundle = String(path[..<range.upperBound].dropLast())
            let name = URL(fileURLWithPath: bundle).deletingPathExtension().lastPathComponent
            return name.isEmpty ? nil : name
        }
        return nil
    }

    var body: some View {
        if let bundle = appBundlePath,
           let cgImage = AppIconRasterizer.rasterizedIcon(forBundlePath: bundle, pointSize: size) {
            Image(decorative: cgImage, scale: 2.0)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .shadow(color: Color.black.opacity(0.24), radius: 3, y: 1.5)
        } else if let appName = extractedAppName {
            monogramAppBadge(for: appName)
        } else {
            let resolvedSymbol = fallbackSymbol == "app.fill" ? "macwindow" : fallbackSymbol
            let corner = max(MedicTheme.radiusSM, size * 0.24)
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [MedicTheme.surfaceBG, MedicTheme.panelBottomBG],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(MedicTheme.specularTop, lineWidth: 1)
                    )
                Image(systemName: resolvedSymbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(MedicTheme.textSecondary)
            }
            .frame(width: size, height: size)
        }
    }

    private func monogramAppBadge(for appName: String) -> some View {
        let corner = max(MedicTheme.radiusSM, size * 0.25)
        let pair = Self.studioGradient(for: appName)
        let monogram = Self.monogramText(for: appName)
        let fontSize = monogram.count >= 2 ? size * 0.39 : size * 0.48

        return ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [pair.top, pair.bottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RadialGradient(
                colors: [Color.white.opacity(0.26), Color.clear],
                center: UnitPoint(x: 0.28, y: 0.16),
                startRadius: 0,
                endRadius: size * 0.75
            )
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))

            Text(monogram)
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: Color.black.opacity(0.28), radius: 1.5, y: 1)

            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.38), Color.white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        }
        .frame(width: size, height: size)
        .shadow(color: pair.bottom.opacity(0.32), radius: 3, y: 1.5)
    }

    private static func monogramText(for name: String) -> String {
        let words = name
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { !$0.isEmpty }
        if words.count >= 2 {
            let first = words[0].prefix(1).uppercased()
            let second = words[1].prefix(1).uppercased()
            return first + second
        }
        if let single = words.first {
            if single.count >= 2 {
                let first = single.prefix(1).uppercased()
                let rest = single.dropFirst()
                let second = rest.prefix(1).lowercased()
                return first + second
            }
            return single.uppercased()
        }
        return "A"
    }

    private static func studioGradient(for name: String) -> (top: Color, bottom: Color) {
        let palettes: [(top: Color, bottom: Color)] = [
            (Color(red: 0.24, green: 0.64, blue: 0.94), Color(red: 0.12, green: 0.39, blue: 0.72)), // Clinical Cobalt
            (Color(red: 0.19, green: 0.79, blue: 0.63), Color(red: 0.09, green: 0.52, blue: 0.42)), // Surgical Mint
            (Color(red: 0.91, green: 0.28, blue: 0.35), Color(red: 0.64, green: 0.13, blue: 0.21)), // Swiss Crimson
            (Color(red: 0.92, green: 0.66, blue: 0.25), Color(red: 0.71, green: 0.42, blue: 0.11)), // Warm Gold
            (Color(red: 0.45, green: 0.52, blue: 0.86), Color(red: 0.26, green: 0.31, blue: 0.62)), // Titanium Indigo
            (Color(red: 0.22, green: 0.67, blue: 0.76), Color(red: 0.11, green: 0.43, blue: 0.53))  // Cerulean Teal
        ]
        var hash: UInt64 = 5381
        for byte in name.lowercased().utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return palettes[Int(hash % UInt64(palettes.count))]
    }
}
