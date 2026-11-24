import SwiftUI

/// Linien-Illustrationen in der Pfadfarbe (aus `illo()` im Prototyp), Viewbox 120×80.
struct Illo: View {
    let kind: String
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / 120, size.height / 80)
            ctx.translateBy(x: (size.width - 120 * s) / 2, y: (size.height - 80 * s) / 2)
            ctx.scaleBy(x: s, y: s)
            let st = StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
            func stroke(_ p: Path, _ o: Double = 1) { ctx.stroke(p, with: .color(color.opacity(o)), style: st) }
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, fill: Bool = false, bg: Bool = false) {
                let p = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
                if fill { ctx.fill(p, with: .color(color)) } else if bg { ctx.fill(p, with: .color(K.surface)) }
                stroke(p)
            }
            func dot(_ x: CGFloat, _ y: CGFloat, fill: Bool) {
                let p = Path(ellipseIn: CGRect(x: x - 7, y: y - 7, width: 14, height: 14))
                ctx.fill(p, with: .color(fill ? color : K.surface)); stroke(p)
            }
            func line(_ pts: [(CGFloat, CGFloat)], _ o: Double = 1) {
                var p = Path(); p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
                pts.dropFirst().forEach { p.addLine(to: CGPoint(x: $0.0, y: $0.1)) }
                stroke(p, o)
            }
            switch kind {
            case "curve":
                line([(12, 70), (110, 70)], 0.45); line([(12, 70), (12, 8)], 0.45)
                var a = Path(); a.move(to: CGPoint(x: 14, y: 66)); a.addCurve(to: CGPoint(x: 106, y: 10), control1: CGPoint(x: 50, y: 64), control2: CGPoint(x: 80, y: 46)); stroke(a)
                var b = Path(); b.move(to: CGPoint(x: 14, y: 66)); b.addCurve(to: CGPoint(x: 106, y: 54), control1: CGPoint(x: 50, y: 63), control2: CGPoint(x: 80, y: 60)); stroke(b, 0.55)
                ctx.fill(Path(ellipseIn: CGRect(x: 101, y: 5, width: 10, height: 10)), with: .color(color))
            case "row":
                for i in 0..<5 { rect(7 + CGFloat(i) * 22, 24, 18, 30, 3, fill: i == 2) }
            case "buckets":
                for i in 0..<4 { rect(10 + CGFloat(i) * 26, 46, 20, 24, 3) }
                rect(62, 12, 20, 16, 3, fill: true); line([(72, 28), (72, 40)])
            case "tree":
                line([(60, 14), (32, 40)], 0.6); line([(60, 14), (88, 40)], 0.6); line([(32, 40), (18, 66)], 0.6)
                line([(32, 40), (46, 66)], 0.6); line([(88, 40), (102, 66)], 0.6)
                for (i, p) in [(60, 14), (32, 40), (88, 40), (18, 66), (46, 66), (102, 66)].enumerated() { dot(CGFloat(p.0), CGFloat(p.1), fill: i == 0) }
            case "bars":
                for (i, h) in [14, 24, 34, 44, 54, 64].enumerated() { rect(12 + CGFloat(i) * 17, 72 - CGFloat(h), 11, CGFloat(h), 2, fill: i == 5) }
            case "graph":
                let N: [(CGFloat, CGFloat)] = [(18, 20), (58, 12), (100, 24), (32, 62), (74, 50), (104, 68)]
                for (a, b) in [(0, 1), (1, 2), (0, 3), (1, 4), (3, 4), (4, 5), (2, 4)] { line([N[a], N[b]], 0.6) }
                for (i, p) in N.enumerated() { dot(p.0, p.1, fill: i == 4) }
            case "grid":
                for r in 0..<3 { for c in 0..<4 { rect(14 + CGFloat(c) * 24, 10 + CGFloat(r) * 22, 20, 16, 2, fill: (r + c) % 3 == 0) } }
            case "arrows":
                rect(8, 16, 28, 48, 4); rect(84, 16, 28, 48, 4, fill: true)
                line([(44, 32), (74, 32)]); line([(66, 25), (74, 32), (66, 39)])
                line([(76, 50), (46, 50)], 0.6); line([(54, 43), (46, 50), (54, 57)], 0.6)
            case "braces":
                var l = Path(); l.move(to: CGPoint(x: 44, y: 10)); l.addCurve(to: CGPoint(x: 22, y: 40), control1: CGPoint(x: 30, y: 10), control2: CGPoint(x: 32, y: 36))
                l.addCurve(to: CGPoint(x: 44, y: 70), control1: CGPoint(x: 32, y: 44), control2: CGPoint(x: 30, y: 70)); stroke(l)
                var r = Path(); r.move(to: CGPoint(x: 76, y: 10)); r.addCurve(to: CGPoint(x: 98, y: 40), control1: CGPoint(x: 90, y: 10), control2: CGPoint(x: 88, y: 36))
                r.addCurve(to: CGPoint(x: 76, y: 70), control1: CGPoint(x: 88, y: 44), control2: CGPoint(x: 90, y: 70)); stroke(r)
                ctx.fill(Path(ellipseIn: CGRect(x: 55, y: 35, width: 10, height: 10)), with: .color(color))
            case "lock":
                var a = Path(); a.move(to: CGPoint(x: 46, y: 34)); a.addLine(to: CGPoint(x: 46, y: 24))
                a.addArc(center: CGPoint(x: 60, y: 24), radius: 14, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                a.addLine(to: CGPoint(x: 74, y: 34)); stroke(a)
                rect(34, 34, 52, 38, 6); ctx.fill(Path(ellipseIn: CGRect(x: 56, y: 48, width: 8, height: 8)), with: .color(color))
            case "bolt":
                line([(68, 6), (36, 46), (58, 46), (52, 74), (84, 32), (62, 32), (68, 6)])
            case "stack":
                rect(24, 50, 72, 18, 4); rect(24, 30, 72, 18, 4, bg: true); rect(24, 10, 72, 18, 4, fill: true)
            case "boxes":
                line([(38, 26), (82, 54)], 0.6); line([(38, 26), (38, 54)], 0.6)
                rect(18, 10, 40, 22, 4, fill: true); rect(18, 50, 34, 20, 4, bg: true); rect(66, 44, 40, 26, 4, bg: true)
            case "waves":
                for (i, y) in [20.0, 40.0, 60.0].enumerated() {
                    var p = Path(); p.move(to: CGPoint(x: 8, y: y))
                    var x: CGFloat = 8
                    for _ in 0..<3 { p.addCurve(to: CGPoint(x: x + 36, y: y), control1: CGPoint(x: x + 12, y: y - 12), control2: CGPoint(x: x + 24, y: y + 12)); x += 36 }
                    stroke(p, i == 1 ? 1 : 0.5)
                }
            case "terminal":
                rect(10, 10, 100, 60, 6); line([(28, 30), (40, 40), (28, 50)]); line([(50, 52), (74, 52)])
            case "branch":
                line([(26, 72), (26, 8)])
                var p = Path(); p.move(to: CGPoint(x: 26, y: 52)); p.addCurve(to: CGPoint(x: 66, y: 28), control1: CGPoint(x: 26, y: 38), control2: CGPoint(x: 66, y: 44)); p.addLine(to: CGPoint(x: 66, y: 16)); stroke(p, 0.7)
                for (i, pt) in [(26, 64), (26, 40), (26, 14), (66, 16)].enumerated() { dot(CGFloat(pt.0), CGFloat(pt.1), fill: i == 3) }
            default: break
            }
        }
        .accessibilityHidden(true)
    }
}
