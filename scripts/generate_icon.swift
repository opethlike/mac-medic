#!/usr/bin/env swift
import Foundation
import AppKit
import CoreGraphics

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output-icns-path> [optional-preview-png-path]\n", stderr)
    exit(1)
}

let outputICNSPath = CommandLine.arguments[1]
let previewPNGPath = CommandLine.arguments.count >= 3 ? CommandLine.arguments[2] : nil

func drawIcon(pixelSize: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: pixelSize, height: pixelSize)

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setShouldAntialias(true)
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high

    let s = CGFloat(pixelSize)
    let inset = s * 0.082
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = cardRect.width * 0.228
    let cs = CGColorSpaceCreateDeviceRGB()

    let squircle = CGPath(roundedRect: cardRect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // 1. Subtle studio ground shadow beneath the anodized shield (for large previews)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.045,
        color: CGColor(colorSpace: cs, components: [0.02, 0.01, 0.02, 0.42])!
    )
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.68, 0.09, 0.17, 1.0])!)
    ctx.addPath(squircle)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Clip inside the continuous macOS squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Sculpted Anodized Swiss Medical Crimson body gradient (top-left bright crimson -> deep ruby base)
    let crimsonColors = [
        CGColor(colorSpace: cs, components: [0.955, 0.270, 0.345, 1.0])!,
        CGColor(colorSpace: cs, components: [0.870, 0.165, 0.252, 1.0])!,
        CGColor(colorSpace: cs, components: [0.685, 0.088, 0.168, 1.0])!,
        CGColor(colorSpace: cs, components: [0.520, 0.055, 0.125, 1.0])!
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: crimsonColors, locations: [0.0, 0.42, 0.80, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: s * 0.24, y: s * 0.94),
            end: CGPoint(x: s * 0.78, y: s * 0.06),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    // Warm studio dome specular light from top-left (startRadius: 0 so zero inner hole)
    let domeColors = [
        CGColor(colorSpace: cs, components: [1.0, 0.88, 0.90, 0.28])!,
        CGColor(colorSpace: cs, components: [1.0, 0.65, 0.70, 0.09])!,
        CGColor(colorSpace: cs, components: [1.0, 0.50, 0.55, 0.0])!
    ] as CFArray
    if let radial = CGGradient(colorsSpace: cs, colors: domeColors, locations: [0.0, 0.48, 1.0]) {
        ctx.drawRadialGradient(
            radial,
            startCenter: CGPoint(x: s * 0.38, y: s * 0.82),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.44, y: s * 0.72),
            endRadius: s * 0.56,
            options: [.drawsBeforeStartLocation]
        )
    }

    // Subtle deep bottom-edge rim vignette for anodized depth
    let bottomVignette = [
        CGColor(colorSpace: cs, components: [0.16, 0.01, 0.04, 0.0])!,
        CGColor(colorSpace: cs, components: [0.16, 0.01, 0.04, 0.30])!
    ] as CFArray
    if let vig = CGGradient(colorsSpace: cs, colors: bottomVignette, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            vig,
            start: CGPoint(x: s * 0.5, y: s * 0.32),
            end: CGPoint(x: s * 0.5, y: s * 0.06),
            options: []
        )
    }

    // Subtle inner surgical shield contour ring
    let innerInset = inset + cardRect.width * 0.062
    let innerRect = CGRect(x: innerInset, y: innerInset, width: s - innerInset * 2, height: s - innerInset * 2)
    let innerCorner = innerRect.width * 0.21
    let innerPath = CGPath(roundedRect: innerRect, cornerWidth: innerCorner, cornerHeight: innerCorner, transform: nil)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.11])!)
    ctx.setLineWidth(max(1.0, s * 0.006))
    ctx.addPath(innerPath)
    ctx.strokePath()

    // Thin engraved ECG heartbeat pulse waveform sweeping cleanly inside the inner shield contour
    if pixelSize >= 32 {
        let ecg = CGMutablePath()
        let midY = s * 0.50
        ecg.move(to: CGPoint(x: innerRect.minX + s * 0.025, y: midY))
        ecg.addLine(to: CGPoint(x: s * 0.195, y: midY))
        ecg.addLine(to: CGPoint(x: s * 0.228, y: midY + s * 0.056))
        ecg.addLine(to: CGPoint(x: s * 0.258, y: midY - s * 0.044))
        ecg.addLine(to: CGPoint(x: s * 0.285, y: midY))
        ecg.addLine(to: CGPoint(x: s * 0.715, y: midY))
        ecg.addLine(to: CGPoint(x: s * 0.742, y: midY + s * 0.068))
        ecg.addLine(to: CGPoint(x: s * 0.774, y: midY - s * 0.072))
        ecg.addLine(to: CGPoint(x: s * 0.804, y: midY + s * 0.028))
        ecg.addLine(to: CGPoint(x: s * 0.828, y: midY))
        ecg.addLine(to: CGPoint(x: innerRect.maxX - s * 0.025, y: midY))

        // Subtle dark engraving groove slightly below
        ctx.saveGState()
        ctx.translateBy(x: 0, y: -max(0.8, s * 0.004))
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.30, 0.02, 0.06, 0.34])!)
        ctx.setLineWidth(max(1.2, s * 0.014))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(ecg)
        ctx.strokePath()
        ctx.restoreGState()

        // Luminous engraved hairline
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 0.92, 0.93, 0.28])!)
        ctx.setLineWidth(max(1.0, s * 0.012))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(ecg)
        ctx.strokePath()
    }

    // 3. LARGE, bold, dimensional pure-white Swiss Medical Cross (+)
    let center = CGPoint(x: s * 0.5, y: s * 0.5)
    let crossLen = s * 0.515
    let crossThick = s * 0.180
    let crossCorner = crossThick * 0.21

    let hBar = CGRect(x: center.x - crossLen * 0.5, y: center.y - crossThick * 0.5, width: crossLen, height: crossThick)
    let vBar = CGRect(x: center.x - crossThick * 0.5, y: center.y - crossLen * 0.5, width: crossThick, height: crossLen)
    let hPath = CGPath(roundedRect: hBar, cornerWidth: crossCorner, cornerHeight: crossCorner, transform: nil)
    let vPath = CGPath(roundedRect: vBar, cornerWidth: crossCorner, cornerHeight: crossCorner, transform: nil)

    // Cast unified dimensional drop shadow around the entire cross silhouette via transparency layer
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.022),
        blur: s * 0.048,
        color: CGColor(colorSpace: cs, components: [0.26, 0.015, 0.055, 0.56])!
    )
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)

    // Draw unified opaque white cross
    ctx.setFillColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 1.0])!)
    ctx.addPath(hPath)
    ctx.fillPath()
    ctx.addPath(vPath)
    ctx.fillPath()

    // Apply subtle pearl-ceramic vertical dimensionality inside the cross using sourceAtop
    ctx.setBlendMode(.sourceAtop)
    let pearlColors = [
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 1.0])!,
        CGColor(colorSpace: cs, components: [0.975, 0.982, 0.992, 1.0])!,
        CGColor(colorSpace: cs, components: [0.895, 0.915, 0.942, 1.0])!
    ] as CFArray
    if let pearlGrad = CGGradient(colorsSpace: cs, colors: pearlColors, locations: [0.0, 0.58, 1.0]) {
        ctx.drawLinearGradient(
            pearlGrad,
            start: CGPoint(x: center.x, y: center.y + crossLen * 0.5),
            end: CGPoint(x: center.x, y: center.y - crossLen * 0.5),
            options: []
        )
    }

    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // 4. Precision top-lit specular bevel stroke along the squircle rim
    ctx.saveGState()
    ctx.setLineWidth(max(1.2, s * 0.022))
    ctx.addPath(squircle)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let bevelColors = [
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.52])!,
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.14])!,
        CGColor(colorSpace: cs, components: [0.0, 0.0, 0.0, 0.24])!
    ] as CFArray
    if let bevelGrad = CGGradient(colorsSpace: cs, colors: bevelColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawLinearGradient(
            bevelGrad,
            start: CGPoint(x: s * 0.5, y: cardRect.maxY),
            end: CGPoint(x: s * 0.5, y: cardRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    ctx.restoreGState() // End squircle clip

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let chunks: [(tag: String, px: Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("ic12", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic13", 256),
    ("ic09", 512),
    ("ic14", 512),
    ("ic10", 1024)
]

var pngCache: [Int: Data] = [:]
var body = Data()

for entry in chunks {
    let png: Data
    if let cached = pngCache[entry.px] {
        png = cached
    } else {
        guard let rendered = drawIcon(pixelSize: entry.px) else {
            fputs("Failed to render \(entry.px)px icon\n", stderr)
            exit(1)
        }
        pngCache[entry.px] = rendered
        png = rendered
    }

    body.append(entry.tag.data(using: .ascii)!)
    var chunkLen = UInt32(8 + png.count).bigEndian
    withUnsafeBytes(of: &chunkLen) { body.append(contentsOf: $0) }
    body.append(png)
}

var icnsData = Data("icns".utf8)
var totalLen = UInt32(8 + body.count).bigEndian
withUnsafeBytes(of: &totalLen) { icnsData.append(contentsOf: $0) }
icnsData.append(body)

let outputURL = URL(fileURLWithPath: outputICNSPath)
try icnsData.write(to: outputURL, options: .atomic)

guard let loaded = NSImage(contentsOfFile: outputICNSPath), loaded.representations.count == 10 else {
    fputs("ICNS validation failed: unexpected representation count\n", stderr)
    exit(1)
}

if let previewPNGPath, let png512 = pngCache[512] {
    let previewURL = URL(fileURLWithPath: previewPNGPath)
    try? FileManager.default.createDirectory(at: previewURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? png512.write(to: previewURL, options: .atomic)
}

print("Generated verified 10-rep AppIcon.icns (\(icnsData.count) bytes) at \(outputICNSPath)")
