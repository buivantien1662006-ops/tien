// Swift 5.9+ | HTML2Video Build Tool | macOS 14+ AppKit + CoreGraphics | iOS AppIcon Generator
import Foundation
import AppKit
import CoreGraphics

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift gen_icon.swift <output_dir>\n", stderr)
    exit(1)
}

let outDir = CommandLine.arguments[1]

func renderIcon(size: Int, outputPath: String) throws {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }

    let s = CGFloat(size)
    let fullRect = CGRect(x: 0, y: 0, width: s, height: s)

    // Deep cyber-indigo gradient background
    let bgColors = [
        CGColor(red: 0.07, green: 0.08, blue: 0.18, alpha: 1.0),
        CGColor(red: 0.16, green: 0.09, blue: 0.36, alpha: 1.0),
        CGColor(red: 0.05, green: 0.22, blue: 0.38, alpha: 1.0)
    ] as CFArray
    let locations: [CGFloat] = [0.0, 0.55, 1.0]
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: locations) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: 0, y: s),
            end: CGPoint(x: s, y: 0),
            options: []
        )
    } else {
        ctx.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.22, alpha: 1.0))
        ctx.fill(fullRect)
    }

    // Inner glass frame
    let inset = s * 0.13
    let cardRect = fullRect.insetBy(dx: inset, dy: inset)
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: s * 0.16, cornerHeight: s * 0.16, transform: nil)
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.09))
    ctx.fillPath()

    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(red: 0.34, green: 0.78, blue: 1.0, alpha: 0.55))
    ctx.setLineWidth(max(2.0, s * 0.025))
    ctx.strokePath()

    // Glowing cyan/coral Play triangle in center
    let cx = s * 0.52
    let cy = s * 0.54
    let r = s * 0.22
    let playPath = CGMutablePath()
    playPath.move(to: CGPoint(x: cx - r * 0.65, y: cy + r * 0.85))
    playPath.addLine(to: CGPoint(x: cx - r * 0.65, y: cy - r * 0.85))
    playPath.addLine(to: CGPoint(x: cx + r * 0.95, y: cy))
    playPath.closeSubpath()

    ctx.saveGState()
    ctx.addPath(playPath)
    ctx.clip()
    let playColors = [
        CGColor(red: 0.0, green: 0.90, blue: 0.98, alpha: 1.0),
        CGColor(red: 0.38, green: 0.45, blue: 1.0, alpha: 1.0)
    ] as CFArray
    if let playGrad = CGGradient(colorsSpace: colorSpace, colors: playColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            playGrad,
            start: CGPoint(x: cx - r, y: cy + r),
            end: CGPoint(x: cx + r, y: cy - r),
            options: []
        )
    }
    ctx.restoreGState()

    // "</>" brackets at bottom
    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let text = "HTML → MP4" as NSString
    let fontSize = max(9.0, s * 0.105)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.boldSystemFont(ofSize: fontSize),
        .foregroundColor: NSColor(calibratedRed: 0.88, green: 0.96, blue: 1.0, alpha: 0.95)
    ]
    let textSize = text.size(withAttributes: attrs)
    let textPoint = CGPoint(x: (s - textSize.width) * 0.5, y: s * 0.17)
    text.draw(at: textPoint, withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()

    guard let cgImage = ctx.makeImage() else {
        throw NSError(domain: "IconGen", code: 2)
    }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    try pngData.write(to: URL(fileURLWithPath: outputPath))
}

let targets: [(Int, String)] = [
    (120, "AppIcon60x60@2x.png"),
    (180, "AppIcon60x60@3x.png"),
    (152, "AppIcon76x76@2x~ipad.png"),
    (167, "AppIcon83.5x83.5@2x~ipad.png")
]

for (px, name) in targets {
    try renderIcon(size: px, outputPath: "\(outDir)/\(name)")
}
print("Generated \(targets.count) app icons in \(outDir)")
