// Renders the OpenSARP app icon (light, dark, tinted) at 1024×1024.
// Usage: xcrun swiftc tools/make-icon.swift -o /tmp/make-icon && (cd "OpenSARP/Assets.xcassets/AppIcon.appiconset" && /tmp/make-icon)

import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Foundation

enum Variant { case light, dark, tinted }
let N: CGFloat = 1024
/// Size of the life ring and search pattern relative to the original design (1 = ring 39 % of the icon).
let k: CGFloat = 1.45

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func render(_ v: Variant, to path: String) {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: Int(N), height: Int(N), bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!   // opaque: App Store icons may not have alpha
    ctx.translateBy(x: 0, y: N); ctx.scaleBy(x: 1, y: -1)   // top-left origin
    let white: (CGFloat) -> CGColor = { a in CGColor(srgbRed: 1, green: 1, blue: 1, alpha: a) }

    // Sea background
    let bg: [CGColor] = switch v {
    case .light: [rgb(0x0B2545), rgb(0x13497A), rgb(0x1E6FA8)]
    case .dark: [rgb(0x050B16), rgb(0x0A1A2E), rgb(0x10304C)]
    case .tinted: [rgb(0x000000), rgb(0x000000)]
    }
    let grad = CGGradient(colorsSpace: cs, colors: bg as CFArray, locations: bg.count == 3 ? [0, 0.55, 1] : [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: N * 0.4, y: N), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    let c = CGPoint(x: N / 2, y: N / 2)

    // Expanding-square search track around the datum.
    let track = CGMutablePath()
    let s: CGFloat = 92 * k
    // After 10 legs the square spans x −2…3 and y −3…2 legs: shift half a leg to centre it.
    var p = CGPoint(x: c.x - s / 2, y: c.y + s / 2)
    track.move(to: p)
    let dirs: [(CGFloat, CGFloat)] = [(0, -1), (1, 0), (0, 1), (-1, 0)]
    for leg in 0..<10 {
        let len = s * CGFloat(leg / 2 + 1)
        let d = dirs[leg % 4]
        p = CGPoint(x: p.x + d.0 * len, y: p.y + d.1 * len)
        track.addLine(to: p)
    }
    ctx.addPath(track)
    ctx.setLineWidth(22 * k)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(v == .tinted ? white(0.35) : rgb(0x8FD3FF, v == .dark ? 0.55 : 0.7))
    ctx.setLineDash(phase: 0, lengths: [44 * k, 26 * k])
    ctx.strokePath()
    ctx.setLineDash(phase: 0, lengths: [])

    // Life ring: four orange/white sectors.
    let outer: CGFloat = 200 * k, inner: CGFloat = 115 * k
    let orange = v == .tinted ? white(1) : rgb(v == .dark ? 0xF26B21 : 0xFF6A13)
    let ringWhite = v == .tinted ? white(0.55) : white(v == .dark ? 0.9 : 1)
    for i in 0..<8 {
        let a0 = CGFloat(i) * .pi / 4 - .pi / 8, a1 = a0 + .pi / 4
        let seg = CGMutablePath()
        seg.addArc(center: c, radius: outer, startAngle: a0, endAngle: a1, clockwise: false)
        seg.addArc(center: c, radius: inner, startAngle: a1, endAngle: a0, clockwise: true)
        seg.closeSubpath()
        ctx.addPath(seg)
        ctx.setFillColor(i % 2 == 0 ? orange : ringWhite)
        ctx.fillPath()
    }
    // Rope accents
    ctx.setStrokeColor(v == .tinted ? white(0.25) : rgb(0x0B2545, 0.35))
    ctx.setLineWidth(6 * k)
    ctx.addEllipse(in: CGRect(x: c.x - outer, y: c.y - outer, width: 2 * outer, height: 2 * outer))
    ctx.addEllipse(in: CGRect(x: c.x - inner, y: c.y - inner, width: 2 * inner, height: 2 * inner))
    ctx.strokePath()

    // Clear water inside the ring so the datum mark reads cleanly.
    ctx.setFillColor(v == .tinted ? rgb(0x000000) : (v == .dark ? rgb(0x0A1A2E) : rgb(0x13497A)))
    ctx.fillEllipse(in: CGRect(x: c.x - inner + 3, y: c.y - inner + 3, width: 2 * inner - 6, height: 2 * inner - 6))

    // Datum crosshair in the centre.
    ctx.setStrokeColor(v == .tinted ? white(1) : white(0.95))
    ctx.setLineWidth(16 * k)
    let arm = 58 * k
    ctx.move(to: CGPoint(x: c.x - arm, y: c.y)); ctx.addLine(to: CGPoint(x: c.x + arm, y: c.y))
    ctx.move(to: CGPoint(x: c.x, y: c.y - arm)); ctx.addLine(to: CGPoint(x: c.x, y: c.y + arm))
    ctx.strokePath()

    let img = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}

render(.light, to: "AppIcon.png")
render(.dark, to: "AppIcon-dark.png")
render(.tinted, to: "AppIcon-tinted.png")
print("Wrote AppIcon.png, AppIcon-dark.png, AppIcon-tinted.png")
