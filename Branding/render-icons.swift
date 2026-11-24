// Rendert die App-Icons (1024×1024 PNG) für hell, dunkel und getönt.
// Aufruf: swift Branding/render-icons.swift <ausgabeordner>
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255, blue: CGFloat(h & 0xFF) / 255, alpha: a)
}

func render(bg: CGColor?, dot: CGColor, ring: CGColor, to path: String) {
    let S = 1024
    let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if let bg { ctx.setFillColor(bg); ctx.fill(CGRect(x: 0, y: 0, width: S, height: S)) }
    let cy: CGFloat = 512
    ctx.setFillColor(dot)
    for cx: CGFloat in [218, 414, 806] {
        ctx.fillEllipse(in: CGRect(x: cx - 84, y: cy - 84, width: 168, height: 168))
    }
    // verlorenes Bit: gestrichelter Ring, 6 Segmente, oben zentriert
    ctx.setStrokeColor(ring)
    ctx.setLineWidth(30)
    ctx.setLineCap(.butt)
    let r: CGFloat = 69, seg = 2 * CGFloat.pi / 6, dashFrac: CGFloat = 0.62
    for i in 0..<6 {
        let mid = CGFloat.pi / 2 + CGFloat(i) * seg
        let half = seg * dashFrac / 2
        ctx.addArc(center: CGPoint(x: 610, y: cy), radius: r, startAngle: mid - half, endAngle: mid + half, clockwise: false)
        ctx.strokePath()
    }
    let img = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
render(bg: rgb(0xF6F7F9), dot: rgb(0x0F1115), ring: rgb(0x4F5BD5), to: "\(out)/AppIcon-light.png")
render(bg: nil, dot: rgb(0xE7E9EE), ring: rgb(0x8B95F2), to: "\(out)/AppIcon-dark.png")
render(bg: nil, dot: rgb(0xFFFFFF), ring: rgb(0xFFFFFF, 0.55), to: "\(out)/AppIcon-tinted.png")
print("ok")
