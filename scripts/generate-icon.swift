#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Renders a refined geometric branching "Vein" circle-square macOS icon at high resolution
// and writes a complete macOS .iconset directory + 512px PNG preview.

let args = CommandLine.arguments
let outIconset = args.count > 1 ? args[1] : "dist/Vein.iconset"
let previewPng = args.count > 2 ? args[2] : "dist/vein-icon-preview.png"

func squirclePath(in rect: CGRect, radius: CGFloat) -> CGPath {
    // Superellipse-inspired continuous macOS squircle approximation using cubic Beziers
    let path = CGMutablePath()
    let x = rect.minX
    let y = rect.minY
    let w = rect.width
    let h = rect.height
    let r = min(radius, min(w, h) * 0.45)
    let k: CGFloat = r * 0.14 // continuous corner smoothing factor

    path.move(to: CGPoint(x: x + r, y: y))
    path.addLine(to: CGPoint(x: x + w - r, y: y))
    path.addCurve(
        to: CGPoint(x: x + w, y: y + r),
        control1: CGPoint(x: x + w - k, y: y),
        control2: CGPoint(x: x + w, y: y + k)
    )
    path.addLine(to: CGPoint(x: x + w, y: y + h - r))
    path.addCurve(
        to: CGPoint(x: x + w - r, y: y + h),
        control1: CGPoint(x: x + w, y: y + h - k),
        control2: CGPoint(x: x + w - k, y: y + h)
    )
    path.addLine(to: CGPoint(x: x + r, y: y + h))
    path.addCurve(
        to: CGPoint(x: x, y: y + h - r),
        control1: CGPoint(x: x + k, y: y + h),
        control2: CGPoint(x: x, y: y + h - k)
    )
    path.addLine(to: CGPoint(x: x, y: y + r))
    path.addCurve(
        to: CGPoint(x: x + r, y: y),
        control1: CGPoint(x: x, y: y + k),
        control2: CGPoint(x: x + k, y: y)
    )
    path.closeSubpath()
    return path
}

func renderVeinIcon(pixelSize: Int) -> NSImage {
    let size = CGFloat(pixelSize)
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        img.unlockFocus()
        return img
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let cs = CGColorSpaceCreateDeviceRGB()

    // Standard macOS icon inset margin (~9.5% padding so Dock icons align visually)
    let pad = size * 0.088
    let cardRect = CGRect(x: pad, y: pad, width: size - pad * 2.0, height: size - pad * 2.0)
    let cornerRadius = cardRect.width * 0.228
    let cardPath = squirclePath(in: cardRect, radius: cornerRadius)

    // Soft ambient drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.018),
        blur: size * 0.036,
        color: CGColor(colorSpace: cs, components: [0.0, 0.02, 0.04, 0.48])
    )
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.06, 0.08, 0.11, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle for internal layers
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    // 1. Deep obsidian-graphite metallic vertical gradient
    let bgColors = [
        CGColor(colorSpace: cs, components: [0.045, 0.062, 0.095, 1.0])!, // bottom deep slate
        CGColor(colorSpace: cs, components: [0.082, 0.112, 0.160, 1.0])!, // mid obsidian
        CGColor(colorSpace: cs, components: [0.125, 0.168, 0.225, 1.0])!  // top cool graphite
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: size * 0.5, y: cardRect.minY),
            end: CGPoint(x: size * 0.5, y: cardRect.maxY),
            options: []
        )
    }

    // 2. Luminous radial Vein teal glow behind the branching core
    let glowColors = [
        CGColor(colorSpace: cs, components: [0.16, 0.85, 0.76, 0.30])!,
        CGColor(colorSpace: cs, components: [0.09, 0.62, 0.58, 0.10])!,
        CGColor(colorSpace: cs, components: [0.04, 0.10, 0.14, 0.0])!
    ] as CFArray
    if let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 0.48, 1.0]) {
        let center = CGPoint(x: size * 0.5, y: size * 0.52)
        ctx.drawRadialGradient(
            glowGrad,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: cardRect.width * 0.52,
            options: [.drawsBeforeStartLocation]
        )
    }

    // 3. Subtle top Liquid Glass dome sheen
    let sheenColors = [
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.16])!,
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.02])!,
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.0])!
    ] as CFArray
    if let sheenGrad = CGGradient(colorsSpace: cs, colors: sheenColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: size * 0.5, y: cardRect.maxY),
            end: CGPoint(x: size * 0.5, y: cardRect.midY),
            options: []
        )
    }

    // 4. Precision concentric geometric circle ("circle-square" emblem)
    let cx = size * 0.5
    let cy = size * 0.5
    let outerRingR = cardRect.width * 0.335
    let innerRingR = cardRect.width * 0.255

    ctx.saveGState()
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.45, 0.92, 0.86, 0.22])!)
    ctx.setLineWidth(max(1.0, size * 0.011))
    ctx.strokeEllipse(in: CGRect(x: cx - outerRingR, y: cy - outerRingR, width: outerRingR * 2, height: outerRingR * 2))

    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.95, 0.98, 1.0, 0.08])!)
    ctx.setLineWidth(max(0.8, size * 0.005))
    ctx.strokeEllipse(in: CGRect(x: cx - innerRingR, y: cy - innerRingR, width: innerRingR * 2, height: innerRingR * 2))
    ctx.restoreGState()

    // 5. Geometric Branching "Vein" Glyph (sleek, Apple-grade symmetry + precision offshoots)
    let rootPt     = CGPoint(x: cx,                          y: cy - cardRect.height * 0.265)
    let trunkSplit = CGPoint(x: cx,                          y: cy - cardRect.height * 0.085)
    let leftMid    = CGPoint(x: cx - cardRect.width * 0.115, y: cy + cardRect.height * 0.060)
    let leftTop    = CGPoint(x: cx - cardRect.width * 0.205, y: cy + cardRect.height * 0.225)
    let leftInner  = CGPoint(x: cx - cardRect.width * 0.042, y: cy + cardRect.height * 0.195)
    let rightMid   = CGPoint(x: cx + cardRect.width * 0.115, y: cy + cardRect.height * 0.060)
    let rightTop   = CGPoint(x: cx + cardRect.width * 0.205, y: cy + cardRect.height * 0.225)
    let rightTwig  = CGPoint(x: cx + cardRect.width * 0.240, y: cy + cardRect.height * 0.045)

    let strokeW = max(1.4, cardRect.width * 0.046)
    let subStrokeW = max(1.1, cardRect.width * 0.036)

    // Render branching paths inside an isolated transparency layer so we get a clean,
    // artifact-free vertical emerald-to-cyan gradient across every segment with soft glow.
    ctx.saveGState()
    ctx.setShadow(
        offset: .zero,
        blur: size * 0.030,
        color: CGColor(colorSpace: cs, components: [0.18, 0.88, 0.78, 0.55])
    )
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)

    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 1.0])!)

    // Primary trunk + V-branches
    ctx.setLineWidth(strokeW)
    ctx.beginPath()
    ctx.move(to: rootPt)
    ctx.addLine(to: trunkSplit)
    ctx.strokePath()

    ctx.beginPath()
    ctx.move(to: trunkSplit)
    ctx.addQuadCurve(to: leftMid, control: CGPoint(x: cx - cardRect.width * 0.06, y: cy - cardRect.height * 0.015))
    ctx.addLine(to: leftTop)
    ctx.strokePath()

    ctx.beginPath()
    ctx.move(to: trunkSplit)
    ctx.addQuadCurve(to: rightMid, control: CGPoint(x: cx + cardRect.width * 0.06, y: cy - cardRect.height * 0.015))
    ctx.addLine(to: rightTop)
    ctx.strokePath()

    // Precision secondary offshoots
    ctx.setLineWidth(subStrokeW)
    ctx.beginPath()
    ctx.move(to: leftMid)
    ctx.addQuadCurve(to: leftInner, control: CGPoint(x: cx - cardRect.width * 0.075, y: cy + cardRect.height * 0.13))
    ctx.strokePath()

    ctx.beginPath()
    ctx.move(to: rightMid)
    ctx.addQuadCurve(to: rightTwig, control: CGPoint(x: cx + cardRect.width * 0.18, y: cy + cardRect.height * 0.055))
    ctx.strokePath()

    // Apply vibrant emerald -> Vein teal -> luminous mint gradient cleanly via sourceIn
    ctx.setBlendMode(.sourceIn)
    let veinColors = [
        CGColor(colorSpace: cs, components: [0.05, 0.62, 0.59, 1.0])!, // deep emerald-teal root
        CGColor(colorSpace: cs, components: [0.18, 0.84, 0.76, 1.0])!, // vibrant Vein teal
        CGColor(colorSpace: cs, components: [0.72, 0.99, 0.95, 1.0])!  // crisp luminous cyan-mint tips
    ] as CFArray
    if let veinGrad = CGGradient(colorsSpace: cs, colors: veinColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            veinGrad,
            start: CGPoint(x: cx, y: rootPt.y - strokeW),
            end: CGPoint(x: cx, y: leftTop.y + strokeW),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // Crisp precision terminal rings
    let primaryTerminals = [rootPt, leftTop, rightTop]
    let secondaryTerminals = [leftInner, rightTwig]
    let nodeR = max(1.4, cardRect.width * 0.036)
    let coreR = nodeR * 0.52
    for pt in primaryTerminals {
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.66, 0.99, 0.94, 1.0])!)
        ctx.fillEllipse(in: CGRect(x: pt.x - nodeR, y: pt.y - nodeR, width: nodeR * 2, height: nodeR * 2))
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.05, 0.13, 0.16, 0.96])!)
        ctx.fillEllipse(in: CGRect(x: pt.x - coreR, y: pt.y - coreR, width: coreR * 2, height: coreR * 2))
    }
    let subNodeR = max(1.1, cardRect.width * 0.029)
    let subCoreR = subNodeR * 0.50
    for pt in secondaryTerminals {
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.58, 0.97, 0.92, 1.0])!)
        ctx.fillEllipse(in: CGRect(x: pt.x - subNodeR, y: pt.y - subNodeR, width: subNodeR * 2, height: subNodeR * 2))
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.05, 0.13, 0.16, 0.96])!)
        ctx.fillEllipse(in: CGRect(x: pt.x - subCoreR, y: pt.y - subCoreR, width: subCoreR * 2, height: subCoreR * 2))
    }

    // Center luminous nexus dot at the V-fork
    let nexusR = max(1.4, cardRect.width * 0.024)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.94, 1.0, 0.99, 0.96])!)
    ctx.fillEllipse(in: CGRect(x: trunkSplit.x - nexusR, y: trunkSplit.y - nexusR, width: nexusR * 2, height: nexusR * 2))

    // 6. Crisp Liquid Glass inner rim bevel
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.75, 0.96, 0.94, 0.28])!)
    ctx.setLineWidth(max(1.0, size * 0.009))
    ctx.addPath(cardPath)
    ctx.strokePath()

    ctx.restoreGState() // end squircle clip

    img.unlockFocus()
    return img
}

func savePNG(_ image: NSImage, to path: String) throws {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "VeinIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try data.write(to: URL(fileURLWithPath: path))
}

let fm = FileManager.default
try? fm.removeItem(atPath: outIconset)
try fm.createDirectory(atPath: outIconset, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in sizes {
    let img = renderVeinIcon(pixelSize: px)
    try savePNG(img, to: "\(outIconset)/\(filename)")
    if px == 512 && filename == "icon_512x512.png" {
        try savePNG(img, to: previewPng)
    }
}

print("Generated \(outIconset) and \(previewPng)")
