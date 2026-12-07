#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Pure CoreGraphics Retina icon generator for Vice Coast — by Atelier Astra
// 1986 Outrun sunset disc with retro horizontal slices, turquoise ocean glow, palm silhouette & neon rim

let outDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : FileManager.default.currentDirectoryPath + "/build/AppIcon.iconset"

let fm = FileManager.default
try? fm.removeItem(atPath: outDir)
try fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func renderIcon(size: Int) -> CGImage {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let rect = CGRect(x: 0, y: 0, width: s, height: s)
    let cardRect = rect.insetBy(dx: s * 0.08, dy: s * 0.08)
    let cr = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cr, cornerHeight: cr, transform: nil)

    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    // Twilight Vice sky gradient (deep indigo -> flamingo magenta -> warm sunset)
    let skyGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.06, green: 0.07, blue: 0.16, alpha: 1),
            CGColor(red: 0.28, green: 0.12, blue: 0.34, alpha: 1),
            CGColor(red: 0.96, green: 0.38, blue: 0.58, alpha: 1),
            CGColor(red: 0.06, green: 0.12, blue: 0.20, alpha: 1)
        ] as CFArray,
        locations: [0.0, 0.45, 0.62, 1.0]
    )!
    ctx.drawLinearGradient(skyGrad, start: CGPoint(x: 0, y: s), end: CGPoint(x: 0, y: 0), options: [])

    // 80s Outrun Sun disc with horizontal scan slices
    let sunCenter = CGPoint(x: s * 0.5, y: s * 0.55)
    let sunR = s * 0.26
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: sunCenter.x - sunR, y: sunCenter.y - sunR, width: sunR * 2, height: sunR * 2))
    ctx.clip()
    let sunGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.0, green: 0.88, blue: 0.42, alpha: 1),
            CGColor(red: 1.0, green: 0.62, blue: 0.34, alpha: 1),
            CGColor(red: 1.0, green: 0.28, blue: 0.56, alpha: 1)
        ] as CFArray,
        locations: [0.0, 0.5, 1.0]
    )!
    ctx.drawLinearGradient(sunGrad, start: CGPoint(x: 0, y: sunCenter.y + sunR), end: CGPoint(x: 0, y: sunCenter.y - sunR), options: [])

    // Horizontal synthwave slices across lower half of sun
    ctx.setFillColor(CGColor(red: 0.14, green: 0.08, blue: 0.24, alpha: 1))
    for i in 0..<5 {
        let sliceY = sunCenter.y - sunR * 0.12 - CGFloat(i) * s * 0.044
        let sliceH = s * (0.012 + CGFloat(i) * 0.004)
        ctx.fill(CGRect(x: 0, y: sliceY, width: s, height: sliceH))
    }
    ctx.restoreGState()

    // Turquoise Ocean Strip & Perspective Grid Horizon
    let horizonY = s * 0.38
    let oceanGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.25, green: 0.95, blue: 1.0, alpha: 0.95),
            CGColor(red: 0.06, green: 0.28, blue: 0.40, alpha: 1),
            CGColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 1)
        ] as CFArray,
        locations: [0.0, 0.32, 1.0]
    )!
    ctx.saveGState()
    ctx.clip(to: CGRect(x: 0, y: 0, width: s, height: horizonY))
    ctx.drawLinearGradient(oceanGrad, start: CGPoint(x: 0, y: horizonY), end: CGPoint(x: 0, y: 0), options: [])

    // Cyan horizon neon line + perspective road lines
    ctx.setStrokeColor(CGColor(red: 0.25, green: 0.95, blue: 1.0, alpha: 0.85))
    ctx.setLineWidth(max(1.2, s * 0.012))
    ctx.move(to: CGPoint(x: 0, y: horizonY))
    ctx.addLine(to: CGPoint(x: s, y: horizonY))
    ctx.strokePath()

    ctx.setStrokeColor(CGColor(red: 1.0, green: 0.70, blue: 0.36, alpha: 0.75))
    ctx.setLineWidth(max(1.0, s * 0.010))
    for lane in [-0.36, -0.14, 0.14, 0.36] {
        ctx.move(to: CGPoint(x: s * 0.5 + CGFloat(lane) * s * 0.16, y: horizonY))
        ctx.addLine(to: CGPoint(x: s * 0.5 + CGFloat(lane) * s * 1.15, y: 0))
        ctx.strokePath()
    }
    ctx.restoreGState()

    // Iconic dark palm tree silhouette on left shore
    ctx.setStrokeColor(CGColor(red: 0.04, green: 0.05, blue: 0.10, alpha: 0.95))
    ctx.setLineWidth(max(2.0, s * 0.034))
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: s * 0.24, y: s * 0.24))
    ctx.addQuadCurve(to: CGPoint(x: s * 0.30, y: s * 0.62), control: CGPoint(x: s * 0.21, y: s * 0.45))
    ctx.strokePath()

    ctx.setLineWidth(max(1.5, s * 0.022))
    let crown = CGPoint(x: s * 0.30, y: s * 0.62)
    let fronds: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (-0.14, 0.08, -0.07, 0.11),
        (-0.13, -0.06, -0.07, 0.01),
        (0.15, 0.09, 0.08, 0.12),
        (0.17, -0.03, 0.09, 0.04),
        (0.03, 0.15, 0.02, 0.09)
    ]
    for (dx, dy, cx, cy) in fronds {
        ctx.move(to: crown)
        ctx.addQuadCurve(to: CGPoint(x: crown.x + dx * s, y: crown.y + dy * s), control: CGPoint(x: crown.x + cx * s, y: crown.y + cy * s))
        ctx.strokePath()
    }

    ctx.restoreGState()

    // Holo cyan outer specular rim
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(red: 0.25, green: 0.95, blue: 1.0, alpha: 0.42))
    ctx.setLineWidth(max(1.0, s * 0.010))
    ctx.strokePath()

    return ctx.makeImage()!
}

let specs: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")
]

for (px, name) in specs {
    let img = renderIcon(size: px)
    let rep = NSBitmapImageRep(cgImage: img)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: outDir).appendingPathComponent(name))
}
print("Generated Vice Coast iconset in \(outDir)")
