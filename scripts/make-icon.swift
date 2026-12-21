import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift scripts/make-icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16", 16),
    ("icon_16x16@2x", 32),
    ("icon_32x32", 32),
    ("icon_32x32@2x", 64),
    ("icon_128x128", 128),
    ("icon_128x128@2x", 256),
    ("icon_256x256", 256),
    ("icon_256x256@2x", 512),
    ("icon_512x512", 512),
    ("icon_512x512@2x", 1024),
]

func roundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func renderIcon(pixels: Int) -> Data? {
    let s = CGFloat(pixels)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // 1. macOS squircle canvas with subtle drop shadow (HIG proportions: ~824/1024 inner tile)
    let inset = s * 0.097
    let tileRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = tileRect.width * 0.224
    let tilePath = roundedRectPath(tileRect, radius: corner)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.042,
        color: CGColor(colorSpace: colorSpace, components: [0.02, 0.04, 0.12, 0.38])!
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.07, 0.10, 0.22, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Clip to squircle for rich layered architectural backdrop
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Deep slate-indigo vertical gradient
    let bgColors = [
        CGColor(colorSpace: colorSpace, components: [0.11, 0.16, 0.34, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.06, 0.09, 0.21, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.04, 0.06, 0.14, 1.0])!,
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: s * 0.5, y: tileRect.maxY),
            end: CGPoint(x: s * 0.5, y: tileRect.minY),
            options: []
        )
    }

    // Subtle ambient luminous radial glow behind the portal arch
    let glowColors = [
        CGColor(colorSpace: colorSpace, components: [0.20, 0.78, 0.72, 0.34])!,
        CGColor(colorSpace: colorSpace, components: [0.25, 0.45, 0.92, 0.14])!,
        CGColor(colorSpace: colorSpace, components: [0.06, 0.09, 0.21, 0.0])!,
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
        let center = CGPoint(x: s * 0.5, y: s * 0.48)
        ctx.drawRadialGradient(
            glow,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: tileRect.width * 0.56,
            options: []
        )
    }

    // Top specular glass highlight arc
    let shineColors = [
        CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.16])!,
        CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.0])!,
    ] as CFArray
    if let shine = CGGradient(colorsSpace: colorSpace, colors: shineColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            shine,
            start: CGPoint(x: s * 0.5, y: tileRect.maxY),
            end: CGPoint(x: s * 0.5, y: tileRect.minY + tileRect.height * 0.58),
            options: []
        )
    }

    // 3. Central luminous portal doorway (vibrant emerald-teal to cyan gateway)
    let doorwayW = tileRect.width * 0.30
    let doorwayH = tileRect.height * 0.39
    let doorwayX = s * 0.5 - doorwayW * 0.5
    let doorwayY = tileRect.minY + tileRect.height * 0.215
    let archRadius = doorwayW * 0.5

    let portalPath = CGMutablePath()
    portalPath.move(to: CGPoint(x: doorwayX, y: doorwayY))
    portalPath.addLine(to: CGPoint(x: doorwayX, y: doorwayY + doorwayH - archRadius))
    portalPath.addArc(
        center: CGPoint(x: s * 0.5, y: doorwayY + doorwayH - archRadius),
        radius: archRadius,
        startAngle: .pi,
        endAngle: 0,
        clockwise: true
    )
    portalPath.addLine(to: CGPoint(x: doorwayX + doorwayW, y: doorwayY))
    portalPath.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: 0),
        blur: s * 0.035,
        color: CGColor(colorSpace: colorSpace, components: [0.18, 0.86, 0.76, 0.55])!
    )
    ctx.addPath(portalPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.16, 0.80, 0.72, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(portalPath)
    ctx.clip()
    let portalColors = [
        CGColor(colorSpace: colorSpace, components: [0.46, 0.96, 0.86, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.15, 0.76, 0.73, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.10, 0.46, 0.68, 1.0])!,
    ] as CFArray
    if let portalGrad = CGGradient(colorsSpace: colorSpace, colors: portalColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            portalGrad,
            start: CGPoint(x: s * 0.5, y: doorwayY + doorwayH),
            end: CGPoint(x: s * 0.5, y: doorwayY),
            options: []
        )
    }
    ctx.restoreGState()

    // 4. Crisp architectural Portico structure (Pearl White -> Cool Silver)
    let archPath = CGMutablePath()

    // Base plinth (clean stepped platform)
    let plinthW = tileRect.width * 0.66
    let plinthH = tileRect.height * 0.072
    let plinthRect = CGRect(
        x: s * 0.5 - plinthW * 0.5,
        y: tileRect.minY + tileRect.height * 0.165,
        width: plinthW,
        height: plinthH
    )
    archPath.addPath(roundedRectPath(plinthRect, radius: plinthH * 0.42))

    // Left & Right classical-modern pillars flanking the luminous portal
    let pillarW = tileRect.width * 0.108
    let pillarH = tileRect.height * 0.365
    let pillarY = plinthRect.maxY + tileRect.height * 0.015
    let pillarOffset = tileRect.width * 0.242
    let leftPillar = CGRect(x: s * 0.5 - pillarOffset - pillarW * 0.5, y: pillarY, width: pillarW, height: pillarH)
    let rightPillar = CGRect(x: s * 0.5 + pillarOffset - pillarW * 0.5, y: pillarY, width: pillarW, height: pillarH)
    archPath.addPath(roundedRectPath(leftPillar, radius: pillarW * 0.28))
    archPath.addPath(roundedRectPath(rightPillar, radius: pillarW * 0.28))

    // Top entablature / lintel beam
    let lintelW = tileRect.width * 0.68
    let lintelH = tileRect.height * 0.088
    let lintelY = leftPillar.maxY + tileRect.height * 0.016
    let lintelRect = CGRect(x: s * 0.5 - lintelW * 0.5, y: lintelY, width: lintelW, height: lintelH)
    archPath.addPath(roundedRectPath(lintelRect, radius: lintelH * 0.42))

    // Crown pediment cap (subtle tapered architectural roof bar)
    let crownW = tileRect.width * 0.46
    let crownH = tileRect.height * 0.062
    let crownY = lintelRect.maxY + tileRect.height * 0.018
    let crownRect = CGRect(x: s * 0.5 - crownW * 0.5, y: crownY, width: crownW, height: crownH)
    archPath.addPath(roundedRectPath(crownRect, radius: crownH * 0.48))

    // Soft drop shadow behind architectural structure
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.012),
        blur: s * 0.028,
        color: CGColor(colorSpace: colorSpace, components: [0.01, 0.02, 0.08, 0.45])!
    )
    ctx.addPath(archPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.96, 0.97, 1.0, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Metallic pearl gradient fill on architectural structure
    ctx.saveGState()
    ctx.addPath(archPath)
    ctx.clip()
    let metalColors = [
        CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.89, 0.92, 0.98, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.78, 0.84, 0.94, 1.0])!,
    ] as CFArray
    if let metalGrad = CGGradient(colorsSpace: colorSpace, colors: metalColors, locations: [0.0, 0.6, 1.0]) {
        ctx.drawLinearGradient(
            metalGrad,
            start: CGPoint(x: s * 0.5, y: crownRect.maxY),
            end: CGPoint(x: s * 0.5, y: plinthRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // 5. Crisp inner rim highlight around squircle
    ctx.addPath(tilePath)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.18])!)
    ctx.setLineWidth(max(1.0, s * 0.004))
    ctx.strokePath()

    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])
}

for (name, pixels) in sizes {
    guard let png = renderIcon(pixels: pixels) else {
        fputs("Failed to render \(name)\n", stderr)
        exit(1)
    }
    try png.write(to: output.appendingPathComponent("\(name).png"))
}
