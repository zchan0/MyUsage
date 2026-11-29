#!/usr/bin/env swift

import AppKit
import CoreGraphics
import Foundation

// MARK: - Configuration

private enum AppearanceMode {
    case light
    case dark
}

private enum RenderStyle {
    /// Standard macOS App Icon grid (828×828 continuous squircle centered in 1024×1024 with ambient shadow).
    case macOSAppIcon
    /// Full-bleed continuous squircle for web favicons, navbar marks, and crisp previews.
    case webFullBleed
    /// Full-bleed square canvas for iOS / Safari apple-touch-icon (clipped by OS).
    case appleTouchIcon
    /// Transparent foreground layer on a full 1024×1024 canvas for Apple Icon Composer (.icon).
    case iconComposerForeground
}

private enum DetailLevel {
    /// Full icon detail (128px+): twin AI sparks (✦✧), `>_` code prompt, sculpted dial bevel.
    case full
    /// Compact detail (64px): single centered bold AI spark (✦), bolder arc & `>_` prompt.
    case compact
    /// Micro / Favicon / 28px navbar optical simplification: thickest arc, bold pace marker, single large centered AI spark (✦), no micro clutter.
    case micro
}

private let masterCanvas: CGFloat = 1024
private let bodyCanvas: CGFloat = 828

private let iconsetFiles: [(filename: String, size: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

private let appIconsetFiles = iconsetFiles + [
    ("icon_64x64.png", 64),
    ("icon_1024x1024.png", 1024),
]

private let readmeDarkFiles: [(filename: String, size: Int)] = [
    ("icon_256x256_dark.png", 256),
    ("icon_512x512_dark.png", 512),
]

private let siteIconFiles: [(filename: String, size: Int, style: RenderStyle, mode: AppearanceMode, detail: DetailLevel?)] = [
    // Navbar 28×28 & browser favicons use optically simplified `.micro` geometry so small sizes stay razor-sharp
    ("app-icon.png", 128, .webFullBleed, .light, .micro),
    ("app-icon@2x.png", 256, .webFullBleed, .light, .micro),
    ("app-icon-dark.png", 128, .webFullBleed, .dark, .micro),
    ("app-icon-dark@2x.png", 256, .webFullBleed, .dark, .micro),
    // Hero 60×60 @2x and larger showcases use full rich detail
    ("app-icon-256.png", 256, .webFullBleed, .light, .full),
    ("app-icon-512.png", 512, .webFullBleed, .light, .full),
    ("app-icon-dark-256.png", 256, .webFullBleed, .dark, .full),
    ("app-icon-dark-512.png", 512, .webFullBleed, .dark, .full),
    ("apple-touch-icon.png", 180, .appleTouchIcon, .light, .full),
]

// MARK: - Color & Geometry Helpers

private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

private func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: sRGB, components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

private func makeGradient(_ stops: [(CGColor, CGFloat)]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: stops.map(\.0) as CFArray, locations: stops.map(\.1))!
}

private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
    a + (b - a) * t
}

private func rad(_ deg: CGFloat) -> CGFloat {
    deg * .pi / 180.0
}

private func defaultDetailLevel(for pixelSize: Int) -> DetailLevel {
    if pixelSize <= 32 { return .micro }
    if pixelSize <= 64 { return .compact }
    return .full
}

/// Apple continuous-curvature rounded rectangle (squircle) matching CALayerCornerCurve.continuous.
private func continuousSquirclePath(in rect: CGRect, radius rawRadius: CGFloat) -> CGPath {
    let maxRadius = min(rect.width, rect.height) / (2.0 * 1.528665)
    let r = min(rawRadius, maxRadius)

    let minX = rect.minX
    let maxX = rect.maxX
    let minY = rect.minY
    let maxY = rect.maxY

    let p0: CGFloat = 1.528665 * r
    let p1: CGFloat = 1.088493 * r
    let p2: CGFloat = 0.868407 * r
    let p3: CGFloat = 0.631494 * r
    let p4: CGFloat = 0.074911 * r
    let p5: CGFloat = 0.372824 * r
    let p6: CGFloat = 0.169060 * r

    let path = CGMutablePath()
    path.move(to: CGPoint(x: maxX - p0, y: maxY))

    // Top-right
    path.addCurve(to: CGPoint(x: maxX - p3, y: maxY - p4), control1: CGPoint(x: maxX - p1, y: maxY), control2: CGPoint(x: maxX - p2, y: maxY))
    path.addCurve(to: CGPoint(x: maxX - p4, y: maxY - p3), control1: CGPoint(x: maxX - p5, y: maxY - p6), control2: CGPoint(x: maxX - p6, y: maxY - p5))
    path.addCurve(to: CGPoint(x: maxX, y: maxY - p0), control1: CGPoint(x: maxX, y: maxY - p2), control2: CGPoint(x: maxX, y: maxY - p1))

    // Right -> Bottom-right
    path.addLine(to: CGPoint(x: maxX, y: minY + p0))
    path.addCurve(to: CGPoint(x: maxX - p4, y: minY + p3), control1: CGPoint(x: maxX, y: minY + p1), control2: CGPoint(x: maxX, y: minY + p2))
    path.addCurve(to: CGPoint(x: maxX - p3, y: minY + p4), control1: CGPoint(x: maxX - p6, y: minY + p5), control2: CGPoint(x: maxX - p5, y: minY + p6))
    path.addCurve(to: CGPoint(x: maxX - p0, y: minY), control1: CGPoint(x: maxX - p2, y: minY), control2: CGPoint(x: maxX - p1, y: minY))

    // Bottom -> Bottom-left
    path.addLine(to: CGPoint(x: minX + p0, y: minY))
    path.addCurve(to: CGPoint(x: minX + p3, y: minY + p4), control1: CGPoint(x: minX + p1, y: minY), control2: CGPoint(x: minX + p2, y: minY))
    path.addCurve(to: CGPoint(x: minX + p4, y: minY + p3), control1: CGPoint(x: minX + p5, y: minY + p6), control2: CGPoint(x: minX + p6, y: minY + p5))
    path.addCurve(to: CGPoint(x: minX, y: minY + p0), control1: CGPoint(x: minX, y: minY + p2), control2: CGPoint(x: minX, y: minY + p1))

    // Left -> Top-left
    path.addLine(to: CGPoint(x: minX, y: maxY - p0))
    path.addCurve(to: CGPoint(x: minX + p4, y: maxY - p3), control1: CGPoint(x: minX, y: maxY - p1), control2: CGPoint(x: minX, y: maxY - p2))
    path.addCurve(to: CGPoint(x: minX + p3, y: maxY - p4), control1: CGPoint(x: minX + p6, y: maxY - p5), control2: CGPoint(x: minX + p5, y: maxY - p6))
    path.addCurve(to: CGPoint(x: minX + p0, y: maxY), control1: CGPoint(x: minX + p2, y: maxY), control2: CGPoint(x: minX + p1, y: maxY))

    path.closeSubpath()
    return path
}

private func capsulePath(in rect: CGRect) -> CGPath {
    let radius = min(rect.width, rect.height) / 2.0
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// Crisp 4-point concave AI Sparkle (astroid star) centered at `center`.
private func sparklePath(center: CGPoint, radius r: CGFloat, waist: CGFloat = 0.21) -> CGPath {
    let w = r * waist
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y + r))
    path.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: CGPoint(x: center.x + w, y: center.y + w))
    path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: CGPoint(x: center.x + w, y: center.y - w))
    path.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: CGPoint(x: center.x - w, y: center.y - w))
    path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: CGPoint(x: center.x - w, y: center.y + w))
    path.closeSubpath()
    return path
}

/// Clean high-chroma semantic sweep along the 270° quota gauge:
/// Keeps pure vibrant emerald across the healthy reserve zone (0%–58%),
/// then warms cleanly through bright golden-amber right across the pace tick (62%) into vivid pressure amber!
private func gaugeArcColor(t: CGFloat, mode: AppearanceMode) -> CGColor {
    let stops: [(CGFloat, CGFloat, CGFloat, CGFloat)] = mode == .light
        ? [
            (0.00, 18, 162, 92),   // Deep crisp emerald
            (0.52, 36, 198, 118),  // Pure luminous emerald-mint (no olive muddiness!)
            (0.74, 240, 182, 36),  // Pure warm gold crossing pace
            (1.00, 236, 118, 28),  // Vivid pressure amber-orange
        ]
        : [
            (0.00, 26, 196, 116),  // Luminous emerald
            (0.52, 56, 232, 146),  // Pure radiant mint-emerald
            (0.74, 255, 200, 56),  // Bright warm gold crossing pace
            (1.00, 255, 138, 42),  // Vivid luminous amber-orange
        ]

    let clamped = max(0.0, min(1.0, t))
    for i in 0..<(stops.count - 1) {
        let a = stops[i]
        let b = stops[i + 1]
        if clamped <= b.0 || i == stops.count - 2 {
            let span = max(0.0001, b.0 - a.0)
            let k = max(0.0, min(1.0, (clamped - a.0) / span))
            return rgba(lerp(a.1, b.1, k), lerp(a.2, b.2, k), lerp(a.3, b.3, k), 1.0)
        }
    }
    return rgba(36, 198, 118, 1.0)
}

// MARK: - Core Artwork Drawing (828×828 Body Space)

/// Draws the recognizable AI Coding Quota Gauge foreground:
/// - Sculpted circular frosted-glass dial face (both Light & Dark)
/// - Bold 270° precision capacity gauge (emerald -> gold -> amber, zero faint micro-tick clutter)
/// - Tactile beveled pace marker pill crossing at 62%
/// - Sculpted 4-point AI Spark (`✦✧` at full sizes, bold single centered `✦` at compact/micro sizes)
/// - Crisp developer CLI prompt (`>_`) nestled in the open bottom jaw of the gauge (`>= compact`)
private func drawForegroundArtwork(
    in context: CGContext,
    mode: AppearanceMode,
    shadowScale: CGFloat,
    detail: DetailLevel,
    includeAmbientWash: Bool
) {
    let isMicro = detail == .micro
    let isFull = detail == .full
    let dialCenter = CGPoint(x: 414, y: isMicro ? 418 : 426)

    // 1. Sculpted Circular Frosted Instrument Dial Plate (gives Light mode the same Tahoe depth as Dark mode!)
    let plateRadius: CGFloat = isMicro ? 350 : 344
    let plateRect = CGRect(
        x: dialCenter.x - plateRadius,
        y: dialCenter.y - plateRadius,
        width: plateRadius * 2,
        height: plateRadius * 2
    )
    let platePath = CGPath(ellipseIn: plateRect, transform: nil)

    if !isMicro {
        context.saveGState()
        context.addPath(platePath)
        context.clip()

        let plateGrad = mode == .light
            ? makeGradient([
                (rgba(232, 238, 247, 0.72), 0.0),  // Subtle cool recessed upper-dial tint
                (rgba(247, 249, 253, 0.84), 0.42),
                (rgba(255, 255, 255, 0.94), 1.0),  // Soft luminous lower bounce
            ])
            : makeGradient([
                (rgba(255, 255, 255, 0.058), 0.0),
                (rgba(16, 21, 30, 0.10), 0.50),
                (rgba(0, 0, 0, 0.24), 1.0),
            ])
        context.drawLinearGradient(
            plateGrad,
            start: CGPoint(x: dialCenter.x, y: plateRect.maxY),
            end: CGPoint(x: dialCenter.x, y: plateRect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )

        // Subtle atmospheric emerald + amber washes clipped neatly inside the dial disc
        if includeAmbientWash {
            let greenWash = makeGradient([
                (mode == .light ? rgba(32, 186, 110, 0.11) : rgba(48, 216, 134, 0.22), 0.0),
                (rgba(48, 216, 134, 0.0), 1.0),
            ])
            context.drawRadialGradient(
                greenWash,
                startCenter: CGPoint(x: 245, y: 550),
                startRadius: 0,
                endCenter: CGPoint(x: 245, y: 550),
                endRadius: 310,
                options: []
            )

            let amberWash = makeGradient([
                (mode == .light ? rgba(242, 146, 40, 0.10) : rgba(255, 156, 52, 0.20), 0.0),
                (rgba(255, 156, 52, 0.0), 1.0),
            ])
            context.drawRadialGradient(
                amberWash,
                startCenter: CGPoint(x: 600, y: 440),
                startRadius: 0,
                endCenter: CGPoint(x: 600, y: 440),
                endRadius: 270,
                options: []
            )
        }
        context.restoreGState()

        // Crisp beveled dial rim (cool-slate upper crease + luminous white lower catchlight in Light mode)
        context.saveGState()
        context.addPath(platePath)
        context.setLineWidth(3.0)
        context.replacePathWithStrokedPath()
        context.clip()
        let plateRim = mode == .light
            ? makeGradient([
                (rgba(15, 23, 42, 0.13), 0.0),
                (rgba(15, 23, 42, 0.05), 0.45),
                (rgba(255, 255, 255, 0.96), 1.0),
            ])
            : makeGradient([
                (rgba(255, 255, 255, 0.14), 0.0),
                (rgba(255, 255, 255, 0.06), 0.50),
                (rgba(255, 255, 255, 0.12), 1.0),
            ])
        context.drawLinearGradient(
            plateRim,
            start: CGPoint(x: dialCenter.x, y: plateRect.maxY),
            end: CGPoint(x: dialCenter.x, y: plateRect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        context.restoreGState()
    }

    // 2. Bold 270-degree Precision Quota Gauge Arc (7:30 clockwise over 12:00 to 4:30)
    let arcRadius: CGFloat = isMicro ? 276 : 272
    let arcWidth: CGFloat = switch detail {
    case .full: 84
    case .compact: 90
    case .micro: 108
    }
    let startDeg: CGFloat = 225.0
    let totalSweepDeg: CGFloat = 270.0
    let endDeg: CGFloat = startDeg - totalSweepDeg // -45°

    // 2a. Recessed circular track
    let trackPath = CGMutablePath()
    trackPath.addArc(center: dialCenter, radius: arcRadius, startAngle: rad(startDeg), endAngle: rad(endDeg), clockwise: true)

    context.saveGState()
    context.addPath(trackPath)
    context.setLineCap(.round)
    context.setLineWidth(arcWidth)
    context.setStrokeColor(mode == .light ? rgba(15, 23, 42, 0.115) : rgba(255, 255, 255, 0.12))
    context.strokePath()
    context.restoreGState()

    if !isMicro {
        context.saveGState()
        context.addPath(trackPath)
        context.setLineCap(.round)
        context.setLineWidth(arcWidth)
        context.replacePathWithStrokedPath()
        context.setStrokeColor(mode == .light ? rgba(15, 23, 42, 0.085) : rgba(255, 255, 255, 0.08))
        context.setLineWidth(2.4)
        context.strokePath()
        context.restoreGState()
    }

    // 2b. Active Quota Fill Arc (~76% sweep: pure emerald -> warm gold -> vivid amber)
    let fillFraction: CGFloat = 0.76
    let activeSweepDeg = totalSweepDeg * fillFraction
    let activeEndDeg = startDeg - activeSweepDeg

    let activeArcPath = CGMutablePath()
    activeArcPath.addArc(center: dialCenter, radius: arcRadius, startAngle: rad(startDeg), endAngle: rad(activeEndDeg), clockwise: true)

    // Soft colored elevation glow beneath active arc
    if !isMicro {
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -5 * shadowScale),
            blur: (mode == .light ? 18 : 26) * shadowScale,
            color: mode == .light ? rgba(28, 168, 98, 0.28) : rgba(52, 216, 134, 0.38)
        )
        context.addPath(activeArcPath)
        context.setLineCap(.round)
        context.setLineWidth(arcWidth)
        context.setStrokeColor(mode == .light ? rgba(32, 182, 108, 0.94) : rgba(54, 218, 138, 0.94))
        context.strokePath()
        context.restoreGState()
    }

    // Clip to exact rounded-cap active arc and paint smooth high-chroma angular sweep
    context.saveGState()
    context.addPath(activeArcPath)
    context.setLineCap(.round)
    context.setLineWidth(arcWidth)
    context.replacePathWithStrokedPath()
    context.clip()

    let segments = 150
    let overlapDeg: CGFloat = 1.6
    for i in 0..<segments {
        let t0 = CGFloat(i) / CGFloat(segments)
        let t1 = CGFloat(i + 1) / CGFloat(segments)
        let a0 = rad(startDeg - t0 * activeSweepDeg + (i == 0 ? 14.0 : overlapDeg))
        let a1 = rad(startDeg - t1 * activeSweepDeg - (i == segments - 1 ? 14.0 : overlapDeg))
        let seg = CGMutablePath()
        seg.addArc(center: dialCenter, radius: arcRadius, startAngle: a0, endAngle: a1, clockwise: true)
        context.addPath(seg)
        context.setLineCap(.butt)
        context.setLineWidth(arcWidth + 4)
        context.setStrokeColor(gaugeArcColor(t: (t0 + t1) * 0.5, mode: mode))
        context.strokePath()
    }

    // Subtle Liquid Glass specular dome lighting across the filled arc
    let arcSheen = makeGradient([
        (rgba(255, 255, 255, mode == .light ? 0.30 : 0.26), 0.0),
        (rgba(255, 255, 255, 0.0), 0.44),
        (rgba(0, 0, 0, mode == .light ? 0.08 : 0.16), 1.0),
    ])
    context.drawLinearGradient(
        arcSheen,
        start: CGPoint(x: dialCenter.x, y: dialCenter.y + arcRadius + arcWidth / 2),
        end: CGPoint(x: dialCenter.x, y: dialCenter.y - arcRadius),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    context.restoreGState()

    // Crisp specular edge highlight around active arc
    if !isMicro {
        context.saveGState()
        context.addPath(activeArcPath)
        context.setLineCap(.round)
        context.setLineWidth(arcWidth)
        context.replacePathWithStrokedPath()
        context.setStrokeColor(rgba(255, 255, 255, mode == .light ? 0.38 : 0.28))
        context.setLineWidth(2.6)
        context.strokePath()
        context.restoreGState()
    }

    // 2c. Tactile Beveled Pace Marker Pill cutting cleanly across the arc at 62%
    let paceFrac: CGFloat = 0.62
    let paceAngle = rad(startDeg - paceFrac * totalSweepDeg)
    let tickReach: CGFloat = isMicro ? 0.64 : 0.62
    let tickIn = arcRadius - arcWidth * tickReach
    let tickOut = arcRadius + arcWidth * tickReach
    let ptIn = CGPoint(x: dialCenter.x + cos(paceAngle) * tickIn, y: dialCenter.y + sin(paceAngle) * tickIn)
    let ptOut = CGPoint(x: dialCenter.x + cos(paceAngle) * tickOut, y: dialCenter.y + sin(paceAngle) * tickOut)

    // Clean separation halo
    context.saveGState()
    context.move(to: ptIn)
    context.addLine(to: ptOut)
    context.setLineCap(.round)
    context.setLineWidth(isMicro ? 34 : 26)
    context.setStrokeColor(mode == .light ? rgba(246, 249, 253, 0.96) : rgba(13, 17, 25, 0.90))
    context.strokePath()
    context.restoreGState()

    // Tactile pace pill with soft elevation shadow
    context.saveGState()
    if !isMicro {
        context.setShadow(
            offset: CGSize(width: 0, height: -2 * shadowScale),
            blur: 8 * shadowScale,
            color: mode == .light ? rgba(15, 23, 42, 0.22) : rgba(0, 0, 0, 0.48)
        )
    }
    context.move(to: ptIn)
    context.addLine(to: ptOut)
    context.setLineCap(.round)
    context.setLineWidth(isMicro ? 19 : 14)
    context.setStrokeColor(mode == .light ? rgba(22, 30, 44, 0.95) : rgba(252, 254, 255, 0.98))
    context.strokePath()
    context.restoreGState()

    // 3. Sculpted Centered AI Spark (`✦✧` at full sizes, bold single centered `✦` at compact/micro sizes)
    let mainSparkCenter = CGPoint(
        x: dialCenter.x - (isFull ? 18 : 0),
        y: dialCenter.y + (isMicro ? 0 : 4)
    )
    let mainSparkR: CGFloat = switch detail {
    case .full: 140
    case .compact: 148
    case .micro: 174
    }
    let mainSpark = sparklePath(center: mainSparkCenter, radius: mainSparkR, waist: isMicro ? 0.23 : 0.21)

    let miniSparkCenter = CGPoint(x: dialCenter.x + 92, y: dialCenter.y + 88)
    let miniSparkR: CGFloat = 48
    let miniSpark = sparklePath(center: miniSparkCenter, radius: miniSparkR, waist: 0.23)

    func paintSpark(_ path: CGPath, center: CGPoint, radius: CGFloat, isMini: Bool) {
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -5 * shadowScale),
            blur: (mode == .light ? 14 : 24) * shadowScale,
            color: mode == .light
                ? rgba(15, 32, 46, isMini ? 0.14 : 0.22)
                : rgba(110, 242, 184, isMini ? 0.26 : 0.36)
        )
        context.setFillColor(mode == .light ? rgba(20, 38, 52, 1.0) : rgba(246, 254, 250, 1.0))
        context.addPath(path)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(path)
        context.clip()
        let grad = mode == .light
            ? makeGradient([
                (rgba(20, 34, 48, 1.0), 0.0),
                (rgba(18, 78, 66, 1.0), 0.52),
                (rgba(22, 146, 90, 1.0), 1.0),
            ])
            : makeGradient([
                (rgba(255, 255, 255, 1.0), 0.0),
                (rgba(242, 253, 248, 1.0), 0.56),
                (rgba(196, 248, 222, 1.0), 1.0),
            ])
        context.drawLinearGradient(
            grad,
            start: CGPoint(x: center.x - radius * 0.45, y: center.y + radius),
            end: CGPoint(x: center.x + radius * 0.55, y: center.y - radius),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )

        // Subtle crystalline upper-left facet sheen
        if !isMicro && !isMini {
            let facetPath = CGMutablePath()
            facetPath.move(to: CGPoint(x: center.x, y: center.y + radius))
            facetPath.addLine(to: center)
            facetPath.addLine(to: CGPoint(x: center.x - radius, y: center.y))
            facetPath.closeSubpath()
            context.setFillColor(rgba(255, 255, 255, mode == .light ? 0.18 : 0.22))
            context.addPath(facetPath)
            context.fillPath()
        }
        context.restoreGState()
    }

    paintSpark(mainSpark, center: mainSparkCenter, radius: mainSparkR, isMini: false)
    if isFull {
        paintSpark(miniSpark, center: miniSparkCenter, radius: miniSparkR, isMini: true)
    }

    // 4. Crisp Developer CLI Code Prompt (`>_`) nestled cleanly in the open bottom jaw (`full` & `compact` only)
    if !isMicro {
        let promptY: CGFloat = 174
        let strokeColor = mode == .light ? rgba(26, 36, 52, 0.92) : rgba(226, 236, 250, 0.94)
        let lw: CGFloat = isFull ? 18.5 : 22.0

        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -2 * shadowScale),
            blur: 6 * shadowScale,
            color: mode == .light ? rgba(15, 23, 42, 0.10) : rgba(0, 0, 0, 0.38)
        )
        context.setStrokeColor(strokeColor)
        context.setLineWidth(lw)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        // Chevron `>`
        let cx = dialCenter.x - 35
        context.move(to: CGPoint(x: cx - 23, y: promptY + 26))
        context.addLine(to: CGPoint(x: cx + 11, y: promptY))
        context.addLine(to: CGPoint(x: cx - 23, y: promptY - 26))
        context.strokePath()

        // Underscore cursor `_`
        let ux = dialCenter.x + 8
        context.move(to: CGPoint(x: ux, y: promptY - 26))
        context.addLine(to: CGPoint(x: ux + 52, y: promptY - 26))
        context.strokePath()
        context.restoreGState()
    }
}

// MARK: - Complete Icon Renderer

private func renderIconPNG(
    pixelSize: Int,
    style: RenderStyle,
    mode: AppearanceMode,
    detailOverride: DetailLevel? = nil
) -> Data {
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
    ) else {
        fatalError("Failed to allocate NSBitmapImageRep for size \(pixelSize)")
    }

    guard let context = CGContext(
        data: rep.bitmapData,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: rep.bytesPerRow,
        space: sRGB,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext for size \(pixelSize)")
    }

    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)
    context.interpolationQuality = .high
    context.clear(CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))

    let scaleFactor = CGFloat(pixelSize) / masterCanvas
    context.scaleBy(x: scaleFactor, y: scaleFactor)

    let detail = detailOverride ?? defaultDetailLevel(for: pixelSize)
    let isMicro = detail == .micro

    // Icon Composer foreground-only transparent layer (1024×1024 canvas; macOS Tahoe draws squircle + fill + glass rim)
    if style == .iconComposerForeground {
        let artRect = CGRect(x: 34, y: 34, width: 956, height: 956)
        let bodyScale = artRect.width / bodyCanvas
        context.saveGState()
        context.translateBy(x: artRect.minX, y: artRect.minY)
        context.scaleBy(x: bodyScale, y: bodyScale)
        drawForegroundArtwork(
            in: context,
            mode: mode,
            shadowScale: scaleFactor * bodyScale,
            detail: .full,
            includeAmbientWash: true
        )
        context.restoreGState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            fatalError("Failed to encode foreground PNG")
        }
        return pngData
    }

    // Outer chassis frame
    let outerRect: CGRect
    let outerRadius: CGFloat
    switch style {
    case .macOSAppIcon:
        outerRect = CGRect(x: 98, y: 102, width: 828, height: 828)
        outerRadius = 186
    case .webFullBleed:
        outerRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        outerRadius = 230
    case .appleTouchIcon:
        outerRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        outerRadius = 0
    case .iconComposerForeground:
        fatalError("Handled above")
    }

    let outerPath: CGPath = style == .appleTouchIcon
        ? CGPath(rect: outerRect, transform: nil)
        : continuousSquirclePath(in: outerRect, radius: outerRadius)

    // 1. Ambient macOS icon elevation & contact shadow
    if style == .macOSAppIcon {
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -20 * scaleFactor),
            blur: (isMicro ? 10 : 38) * scaleFactor,
            color: mode == .light
                ? rgba(15, 23, 42, isMicro ? 0.24 : 0.22)
                : rgba(4, 7, 14, isMicro ? 0.40 : 0.48)
        )
        context.setFillColor(mode == .light ? rgba(242, 246, 251, 1.0) : rgba(14, 18, 26, 1.0))
        context.addPath(outerPath)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -4 * scaleFactor),
            blur: 8 * scaleFactor,
            color: mode == .light ? rgba(15, 23, 42, 0.14) : rgba(2, 4, 10, 0.36)
        )
        context.setFillColor(mode == .light ? rgba(242, 246, 251, 1.0) : rgba(14, 18, 26, 1.0))
        context.addPath(outerPath)
        context.fillPath()
        context.restoreGState()
    }

    // Clip to outer chassis and normalize to 828×828 body space
    context.saveGState()
    context.addPath(outerPath)
    context.clip()

    let bodyScale = outerRect.width / bodyCanvas
    context.translateBy(x: outerRect.minX, y: outerRect.minY)
    context.scaleBy(x: bodyScale, y: bodyScale)

    // 2. Chassis Surface Gradient (Dimensional Light Porcelain Glass vs Deep Dark Obsidian Glass)
    if mode == .light {
        let baseGrad = makeGradient([
            (rgba(255, 255, 255, 1.0), 0.0),
            (rgba(241, 245, 251, 1.0), 0.54),
            (rgba(224, 232, 242, 1.0), 1.0),
        ])
        context.drawLinearGradient(
            baseGrad,
            start: CGPoint(x: bodyCanvas / 2, y: bodyCanvas),
            end: CGPoint(x: bodyCanvas / 2, y: 0),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )

        // Subtle overhead Liquid Glass dome sheen in Light mode
        let topSheen = makeGradient([
            (rgba(255, 255, 255, 0.85), 0.0),
            (rgba(255, 255, 255, 0.0), 0.42),
        ])
        context.drawLinearGradient(
            topSheen,
            start: CGPoint(x: bodyCanvas / 2, y: bodyCanvas),
            end: CGPoint(x: bodyCanvas / 2, y: bodyCanvas * 0.45),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    } else {
        let baseGrad = makeGradient([
            (rgba(40, 48, 66, 1.0), 0.0),
            (rgba(21, 26, 38, 1.0), 0.48),
            (rgba(10, 13, 21, 1.0), 1.0),
        ])
        context.drawLinearGradient(
            baseGrad,
            start: CGPoint(x: bodyCanvas * 0.25, y: bodyCanvas),
            end: CGPoint(x: bodyCanvas * 0.75, y: 0),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )

        let domeGrad = makeGradient([
            (rgba(255, 255, 255, 0.13), 0.0),
            (rgba(255, 255, 255, 0.03), 0.34),
            (rgba(255, 255, 255, 0.0), 0.64),
        ])
        context.drawLinearGradient(
            domeGrad,
            start: CGPoint(x: bodyCanvas / 2, y: bodyCanvas),
            end: CGPoint(x: bodyCanvas / 2, y: bodyCanvas * 0.28),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    // 3. Draw recognizable AI Coding Quota Gauge artwork
    drawForegroundArtwork(
        in: context,
        mode: mode,
        shadowScale: scaleFactor * bodyScale,
        detail: detail,
        includeAmbientWash: true
    )

    // 4. Outer Tahoe Liquid Glass Specular Rim (boosted contrast at small sizes so silhouettes stay razor crisp)
    if style != .appleTouchIcon {
        let rimPath = continuousSquirclePath(in: CGRect(x: 0, y: 0, width: bodyCanvas, height: bodyCanvas), radius: 186)

        context.saveGState()
        context.addPath(rimPath)
        context.setLineWidth(isMicro ? 22 : 9.0)
        context.replacePathWithStrokedPath()
        context.clip()

        let rimGrad = mode == .light
            ? makeGradient([
                (rgba(255, 255, 255, 1.0), 0.0),
                (rgba(15, 23, 42, 0.08), 0.45),
                (rgba(15, 23, 42, 0.18), 1.0),
            ])
            : makeGradient([
                (rgba(255, 255, 255, isMicro ? 0.58 : 0.48), 0.0),
                (rgba(218, 236, 255, isMicro ? 0.28 : 0.18), 0.28),
                (rgba(255, 255, 255, isMicro ? 0.18 : 0.09), 0.65),
                (rgba(182, 218, 255, isMicro ? 0.34 : 0.26), 1.0),
            ])
        context.drawLinearGradient(
            rimGrad,
            start: CGPoint(x: bodyCanvas / 2, y: bodyCanvas),
            end: CGPoint(x: bodyCanvas / 2, y: 0),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        context.restoreGState()

        context.saveGState()
        context.addPath(rimPath)
        context.setStrokeColor(mode == .light ? rgba(15, 23, 42, isMicro ? 0.22 : 0.16) : rgba(4, 7, 12, 0.56))
        context.setLineWidth(isMicro ? 10 : 3.2)
        context.strokePath()
        context.restoreGState()
    }

    context.restoreGState()

    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG data for size \(pixelSize)")
    }
    return pngData
}

// MARK: - Open Graph Card Renderer (1200×630 — Light + Dark Showcase)

private func renderOpenGraphCard(lightIconData: Data, darkIconData: Data) -> Data {
    let width = 1200
    let height = 630

    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fatalError("Failed to allocate OG card bitmap")
    }

    guard let context = CGContext(
        data: rep.bitmapData,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: rep.bytesPerRow,
        space: sRGB,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create OG card CGContext")
    }

    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)
    context.interpolationQuality = .high

    let canvas = CGRect(x: 0, y: 0, width: width, height: height)

    let bgGrad = makeGradient([
        (rgba(255, 255, 255, 1.0), 0.0),
        (rgba(246, 248, 252, 1.0), 0.62),
        (rgba(238, 243, 248, 1.0), 1.0),
    ])
    context.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: 0, y: CGFloat(height)),
        end: CGPoint(x: CGFloat(width), y: 0),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    let sageGlow = makeGradient([
        (rgba(44, 188, 114, 0.16), 0.0),
        (rgba(44, 188, 114, 0.0), 1.0),
    ])
    context.drawRadialGradient(
        sageGlow,
        startCenter: CGPoint(x: 245, y: 370),
        startRadius: 0,
        endCenter: CGPoint(x: 245, y: 370),
        endRadius: 340,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    let amberGlow = makeGradient([
        (rgba(238, 148, 52, 0.12), 0.0),
        (rgba(238, 148, 52, 0.0), 1.0),
    ])
    context.drawRadialGradient(
        amberGlow,
        startCenter: CGPoint(x: 340, y: 235),
        startRadius: 0,
        endCenter: CGPoint(x: 340, y: 235),
        endRadius: 260,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    let framePath = continuousSquirclePath(in: canvas.insetBy(dx: 28, dy: 28), radius: 28)
    context.saveGState()
    context.addPath(framePath)
    context.setStrokeColor(rgba(15, 23, 42, 0.09))
    context.setLineWidth(1.5)
    context.strokePath()
    context.restoreGState()

    func cgImage(from data: Data) -> CGImage? {
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    if let darkImg = cgImage(from: darkIconData) {
        context.draw(darkImg, in: CGRect(x: 190, y: 152, width: 224, height: 224))
    }
    if let lightImg = cgImage(from: lightIconData) {
        context.draw(lightImg, in: CGRect(x: 84, y: 232, width: 246, height: 246))
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)

    let textX: CGFloat = 456

    let eyebrowAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 15, weight: .semibold),
        .foregroundColor: NSColor(srgbRed: 28 / 255, green: 132 / 255, blue: 82 / 255, alpha: 1.0),
        .kern: 1.8,
    ]
    NSAttributedString(string: "MACOS 26 · LIQUID GLASS · ZERO DEPENDENCIES", attributes: eyebrowAttrs)
        .draw(at: CGPoint(x: textX, y: 428))

    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 82, weight: .bold),
        .foregroundColor: NSColor(srgbRed: 20 / 255, green: 25 / 255, blue: 34 / 255, alpha: 1.0),
        .kern: -2.2,
    ]
    NSAttributedString(string: "MyUsage", attributes: titleAttrs)
        .draw(at: CGPoint(x: textX - 3, y: 318))

    let subtitleParagraph = NSMutableParagraphStyle()
    subtitleParagraph.lineSpacing = 8
    let subtitleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 27, weight: .regular),
        .foregroundColor: NSColor(srgbRed: 84 / 255, green: 94 / 255, blue: 112 / 255, alpha: 1.0),
        .paragraphStyle: subtitleParagraph,
        .kern: -0.3,
    ]
    NSAttributedString(
        string: "One native menu bar instrument for every AI coding tool — quota runway, local costs, and gateways.",
        attributes: subtitleAttrs
    ).draw(in: CGRect(x: textX, y: 190, width: 670, height: 112))

    let providers = ["Claude Code", "Codex", "Cursor", "Antigravity", "LiteLLM"]
    var pillX = textX
    let pillY: CGFloat = 132
    let pillAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .medium),
        .foregroundColor: NSColor(srgbRed: 40 / 255, green: 50 / 255, blue: 66 / 255, alpha: 0.95),
    ]

    for label in providers {
        let attr = NSAttributedString(string: label, attributes: pillAttrs)
        let textSize = attr.size()
        let padX: CGFloat = 14
        let pillRect = CGRect(x: pillX, y: pillY, width: textSize.width + padX * 2, height: 34)
        let pillPath = capsulePath(in: pillRect)

        context.saveGState()
        context.setFillColor(rgba(255, 255, 255, 0.85))
        context.addPath(pillPath)
        context.fillPath()
        context.setStrokeColor(rgba(15, 23, 42, 0.12))
        context.setLineWidth(1.0)
        context.addPath(pillPath)
        context.strokePath()
        context.restoreGState()

        attr.draw(at: CGPoint(x: pillX + padX, y: pillY + (34 - textSize.height) / 2.0 + 1))
        pillX += pillRect.width + 10
    }

    NSGraphicsContext.restoreGraphicsState()

    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode OG card PNG")
    }
    return pngData
}

// MARK: - Apple Icon Composer (.icon) Bundle Writer

private func writeIconComposerBundle(at iconBundleURL: URL) throws {
    let fm = FileManager.default
    let assetsURL = iconBundleURL.appendingPathComponent("Assets", isDirectory: true)
    if fm.fileExists(atPath: iconBundleURL.path) {
        try fm.removeItem(at: iconBundleURL)
    }
    try fm.createDirectory(at: assetsURL, withIntermediateDirectories: true)

    let lightLayer = renderIconPNG(pixelSize: 1024, style: .iconComposerForeground, mode: .light, detailOverride: .full)
    let darkLayer = renderIconPNG(pixelSize: 1024, style: .iconComposerForeground, mode: .dark, detailOverride: .full)
    try lightLayer.write(to: assetsURL.appendingPathComponent("foreground-light.png"), options: .atomic)
    try darkLayer.write(to: assetsURL.appendingPathComponent("foreground-dark.png"), options: .atomic)

    let iconJSON = """
    {
      "fill-specializations" : [
        {
          "value" : {
            "linear-gradient" : [
              "srgb:1.00000,1.00000,1.00000,1.00000",
              "srgb:0.87843,0.90980,0.94902,1.00000"
            ]
          }
        },
        {
          "appearance" : "dark",
          "value" : {
            "linear-gradient" : [
              "srgb:0.15686,0.18824,0.25882,1.00000",
              "srgb:0.03922,0.05098,0.08235,1.00000"
            ]
          }
        }
      ],
      "groups" : [
        {
          "layers" : [
            {
              "hidden-specializations" : [
                {
                  "value" : false
                },
                {
                  "appearance" : "dark",
                  "value" : true
                }
              ],
              "image-name" : "foreground-light.png",
              "name" : "gauge-light"
            },
            {
              "hidden-specializations" : [
                {
                  "value" : true
                },
                {
                  "appearance" : "dark",
                  "value" : false
                }
              ],
              "image-name" : "foreground-dark.png",
              "name" : "gauge-dark"
            }
          ],
          "shadow" : {
            "kind" : "none",
            "opacity" : 0
          },
          "translucency" : {
            "enabled" : false,
            "value" : 0
          }
        }
      ],
      "supported-platforms" : {
        "squares" : [
          "macOS"
        ]
      }
    }
    """
    try iconJSON.write(to: iconBundleURL.appendingPathComponent("icon.json"), atomically: true, encoding: .utf8)
}

// MARK: - Process Helper

private func run(_ command: String, _ arguments: [String]) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: command)
    task.arguments = arguments
    try task.run()
    task.waitUntilExit()
    if task.terminationStatus != 0 {
        throw NSError(domain: "IconGenerator", code: Int(task.terminationStatus))
    }
}

// MARK: - Main Execution

private let fileManager = FileManager.default
private let rootURL = URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)
private let resourcesURL = rootURL.appendingPathComponent("MyUsage/Resources", isDirectory: true)
private let appIconsetURL = resourcesURL.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
private let iconComposerURL = resourcesURL.appendingPathComponent("AppIcon.icon", isDirectory: true)
private let icnsURL = resourcesURL.appendingPathComponent("AppIcon.icns")
private let siteIconsURL = rootURL.appendingPathComponent("site/public/icons", isDirectory: true)
private let tempIconsetURL = fileManager.temporaryDirectory.appendingPathComponent("MyUsage.iconset", isDirectory: true)
private let tempActoolOutURL = fileManager.temporaryDirectory.appendingPathComponent("MyUsage-actool-out", isDirectory: true)

do {
    if fileManager.fileExists(atPath: tempIconsetURL.path) {
        try fileManager.removeItem(at: tempIconsetURL)
    }
    if fileManager.fileExists(atPath: tempActoolOutURL.path) {
        try fileManager.removeItem(at: tempActoolOutURL)
    }
    try fileManager.createDirectory(at: tempIconsetURL, withIntermediateDirectories: true)
    try fileManager.createDirectory(at: tempActoolOutURL, withIntermediateDirectories: true)
    try fileManager.createDirectory(at: appIconsetURL, withIntermediateDirectories: true)

    // 1. Generate AppIcon.appiconset (Light macOS default + Dark companion previews for README)
    for file in appIconsetFiles {
        let data = renderIconPNG(pixelSize: file.size, style: .macOSAppIcon, mode: .light)
        try data.write(to: appIconsetURL.appendingPathComponent(file.filename), options: .atomic)
    }
    for file in readmeDarkFiles {
        let data = renderIconPNG(pixelSize: file.size, style: .macOSAppIcon, mode: .dark)
        try data.write(to: appIconsetURL.appendingPathComponent(file.filename), options: .atomic)
    }

    // 2. Generate fallback AppIcon.icns (Light appearance, optical sizing per resolution)
    for file in iconsetFiles {
        let data = renderIconPNG(pixelSize: file.size, style: .macOSAppIcon, mode: .light)
        try data.write(to: tempIconsetURL.appendingPathComponent(file.filename), options: .atomic)
    }
    try run("/usr/bin/iconutil", ["-c", "icns", tempIconsetURL.path, "-o", icnsURL.path])
    try fileManager.removeItem(at: tempIconsetURL)

    // 3. Write native macOS 26 Light+Dark Icon Composer bundle (AppIcon.icon) and verify actool compilation
    try writeIconComposerBundle(at: iconComposerURL)
    try run("/usr/bin/xcrun", [
        "actool",
        iconComposerURL.path,
        "--compile", tempActoolOutURL.path,
        "--app-icon", "AppIcon",
        "--platform", "macosx",
        "--minimum-deployment-target", "26.0",
        "--output-partial-info-plist", tempActoolOutURL.appendingPathComponent("partial.plist").path,
    ])
    try fileManager.removeItem(at: tempActoolOutURL)

    // 4. Sync site/public/icons/ (Light + Dark, optical small variants for 28px navbar & favicons) and site/public/og.png
    if fileManager.fileExists(atPath: siteIconsURL.path) {
        for file in siteIconFiles {
            let data = renderIconPNG(pixelSize: file.size, style: file.style, mode: file.mode, detailOverride: file.detail)
            try data.write(to: siteIconsURL.appendingPathComponent(file.filename), options: .atomic)
        }
        let lightOGIcon = renderIconPNG(pixelSize: 512, style: .macOSAppIcon, mode: .light, detailOverride: .full)
        let darkOGIcon = renderIconPNG(pixelSize: 512, style: .macOSAppIcon, mode: .dark, detailOverride: .full)
        let ogData = renderOpenGraphCard(lightIconData: lightOGIcon, darkIconData: darkOGIcon)
        let ogURL = rootURL.appendingPathComponent("site/public/og.png")
        try ogData.write(to: ogURL, options: .atomic)
        print("Updated Light+Dark icons at \(appIconsetURL.path), \(iconComposerURL.path), \(icnsURL.path), \(siteIconsURL.path), and \(ogURL.path)")
    } else {
        print("Updated Light+Dark icons at \(appIconsetURL.path), \(iconComposerURL.path), and \(icnsURL.path)")
    }
} catch {
    fputs("Failed to generate app icon: \(error)\n", stderr)
    exit(1)
}
