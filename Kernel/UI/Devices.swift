import SwiftUI

/// Geräte-Piktogramme für Netzwerk-Lektionen (Frontansicht, Viewbox 120×80, Strichstärke wie `Illo`).
/// Bewusst schematisch, aber mit den Merkmalen, an denen man das Gerät im Rack erkennt:
/// Switch = viele Ports mit LEDs, Patchfeld = nummerierte Ports ohne LEDs, Router = wenige Ports und WAN-Port, …
/// Unbekannte Namen zeichnen ein Fragezeichen, damit neue Inhalte ältere Apps nicht brechen.
struct DeviceGlyph: View {
    let kind: String
    var color: Color = K.ink
    var accent: Color = K.accent

    static let known: Set<String> = [
        "internet", "router", "switch", "patchpanel", "ap", "modem", "firewall", "pc", "laptop", "printer",
        "server", "nas", "phone", "konnektor", "terminal", "rj45", "fiber", "usv", "rack", "cable",
        "ct", "mrt", "xray", "card", "workstation", "node",
    ]

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / 120, size.height / 80)
            ctx.translateBy(x: (size.width - 120 * s) / 2, y: (size.height - 80 * s) / 2)
            ctx.scaleBy(x: s, y: s)
            let lw: CGFloat = 3
            let st = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
            func stroke(_ p: Path, _ c: Color? = nil) { ctx.stroke(p, with: .color(c ?? color), style: st) }
            func fill(_ p: Path, _ c: Color) { ctx.fill(p, with: .color(c)) }
            func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 4) -> Path {
                Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
            }
            func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: Color) {
                fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), c)
            }
            func line(_ pts: [(CGFloat, CGFloat)], _ c: Color? = nil) {
                var p = Path(); p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
                pts.dropFirst().forEach { p.addLine(to: CGPoint(x: $0.0, y: $0.1)) }
                stroke(p, c)
            }
            /// Ein RJ45-Port von vorn
            func port(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat = 8, _ h: CGFloat = 7) {
                var p = Path()
                p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + w, y: y))
                p.addLine(to: CGPoint(x: x + w, y: y + h - 2)); p.addLine(to: CGPoint(x: x + w * 0.7, y: y + h - 2))
                p.addLine(to: CGPoint(x: x + w * 0.7, y: y + h)); p.addLine(to: CGPoint(x: x + w * 0.3, y: y + h))
                p.addLine(to: CGPoint(x: x + w * 0.3, y: y + h - 2)); p.addLine(to: CGPoint(x: x, y: y + h - 2))
                p.closeSubpath()
                ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            }

            switch kind {
            case "internet":
                var p = Path()
                p.move(to: CGPoint(x: 30, y: 60))
                p.addCurve(to: CGPoint(x: 36, y: 36), control1: CGPoint(x: 14, y: 60), control2: CGPoint(x: 16, y: 38))
                p.addCurve(to: CGPoint(x: 66, y: 22), control1: CGPoint(x: 38, y: 20), control2: CGPoint(x: 58, y: 14))
                p.addCurve(to: CGPoint(x: 90, y: 36), control1: CGPoint(x: 76, y: 16), control2: CGPoint(x: 90, y: 24))
                p.addCurve(to: CGPoint(x: 92, y: 60), control1: CGPoint(x: 106, y: 38), control2: CGPoint(x: 108, y: 60))
                p.closeSubpath()
                stroke(p)
            case "router":
                // flaches Gerät, Antennen, wenige LAN-Ports und ein abgesetzter WAN-Port
                stroke(rr(14, 34, 92, 30))
                line([(30, 34), (24, 12)]); line([(90, 34), (96, 12)])
                for i in 0..<4 { port(22 + CGFloat(i) * 12, 44) }
                port(84, 44); dot(86, 58, 1.8, accent)
                for i in 0..<3 { dot(24 + CGFloat(i) * 8, 58, 1.8, K.ok) }
            case "switch":
                // 1 HE, viele Ports in zwei Reihen, LEDs über den Ports
                stroke(rr(6, 24, 108, 34, 3))
                for r in 0..<2 { for i in 0..<8 {
                    let x = 14 + CGFloat(i) * 11.5, y = 32 + CGFloat(r) * 12
                    port(x, y)
                } }
                for i in 0..<8 { dot(18 + CGFloat(i) * 11.5, 28, 1.3, i % 3 == 0 ? K.warn : K.ok) }
            case "patchpanel":
                // 1 HE, nummerierte Ports, keine LEDs, Beschriftungsfeld
                stroke(rr(6, 24, 108, 34, 3))
                for i in 0..<8 { port(14 + CGFloat(i) * 11.5, 38) }
                for i in 0..<8 {
                    let t = Text("\(i + 1)").font(.system(size: 6, weight: .medium, design: .monospaced)).foregroundColor(color)
                    ctx.draw(t, at: CGPoint(x: 18 + CGFloat(i) * 11.5, y: 31))
                }
                line([(12, 52), (108, 52)], color.opacity(0.4))
            case "ap":
                // Access Point: flache Scheibe für die Decke, Funkwellen, eine Status-LED
                stroke(Path(ellipseIn: CGRect(x: 22, y: 40, width: 76, height: 26)))
                dot(60, 53, 2.2, K.ok)
                for (i, r) in [14.0, 24.0].enumerated() {
                    var p = Path()
                    p.addArc(center: CGPoint(x: 60, y: 38), radius: r, startAngle: .degrees(225), endAngle: .degrees(315), clockwise: false)
                    ctx.stroke(p, with: .color(accent.opacity(i == 0 ? 1 : 0.6)), style: st)
                }
            case "modem":
                stroke(rr(36, 14, 48, 56, 6))
                for i in 0..<4 { dot(48 + CGFloat(i) * 8, 26, 1.8, i < 3 ? K.ok : K.faint) }
                line([(46, 44), (74, 44)], color.opacity(0.5)); line([(46, 52), (74, 52)], color.opacity(0.5))
                line([(60, 70), (60, 78)])
            case "firewall":
                stroke(rr(14, 30, 92, 34, 3))
                for r in 0..<3 { for i in 0..<5 {
                    let off: CGFloat = r % 2 == 0 ? 0 : 9
                    stroke(rr(18 + CGFloat(i) * 18 + off - (r % 2 == 0 ? 0 : 9), 33 + CGFloat(r) * 10, 16, 8, 1), color.opacity(0.6))
                } }
                dot(60, 20, 6, accent)
            case "pc":
                stroke(rr(18, 10, 84, 50, 4))
                line([(60, 60), (60, 70)]); line([(42, 72), (78, 72)])
            case "laptop":
                stroke(rr(26, 14, 68, 42, 3))
                line([(14, 64), (106, 64)]); line([(26, 56), (14, 64)]); line([(94, 56), (106, 64)])
            case "printer":
                stroke(rr(34, 8, 52, 18, 2))
                stroke(rr(16, 26, 88, 32, 4))
                stroke(rr(34, 48, 52, 24, 2))
                dot(92, 36, 2, K.ok)
            case "server":
                for r in 0..<3 {
                    let y = 12 + CGFloat(r) * 20
                    stroke(rr(20, y, 80, 16, 3))
                    dot(30, y + 8, 2, K.ok)
                    line([(62, y + 8), (92, y + 8)], color.opacity(0.5))
                }
            case "nas":
                stroke(rr(34, 8, 52, 64, 5))
                for r in 0..<4 { stroke(rr(40, 14 + CGFloat(r) * 12, 40, 9, 2), color.opacity(0.7)) }
                dot(60, 66, 2, K.ok)
            case "phone":
                stroke(rr(22, 30, 76, 40, 6))
                var h = Path()
                h.move(to: CGPoint(x: 28, y: 30)); h.addLine(to: CGPoint(x: 28, y: 18))
                h.addQuadCurve(to: CGPoint(x: 92, y: 18), control: CGPoint(x: 60, y: 6))
                h.addLine(to: CGPoint(x: 92, y: 30))
                stroke(h)
                for r in 0..<2 { for i in 0..<3 { dot(48 + CGFloat(i) * 12, 44 + CGFloat(r) * 12, 2.4, color) } }
            case "konnektor":
                // TI-Konnektor: kompaktes Gehäuse, Schild mit Schloss, zwei Netzwerkports
                stroke(rr(16, 22, 88, 40, 5))
                var shield = Path()
                shield.move(to: CGPoint(x: 38, y: 30)); shield.addLine(to: CGPoint(x: 50, y: 26)); shield.addLine(to: CGPoint(x: 62, y: 30))
                shield.addLine(to: CGPoint(x: 62, y: 40)); shield.addQuadCurve(to: CGPoint(x: 50, y: 54), control: CGPoint(x: 62, y: 50))
                shield.addQuadCurve(to: CGPoint(x: 38, y: 40), control: CGPoint(x: 38, y: 50)); shield.closeSubpath()
                fill(shield, accent.opacity(0.15)); stroke(shield, accent)
                port(72, 32); port(86, 32)
                dot(76, 50, 1.8, K.ok); dot(84, 50, 1.8, K.ok)
            case "terminal":
                // Kartenterminal: Tastenfeld, Display, Kartenschlitz oben
                stroke(rr(36, 10, 48, 62, 6))
                stroke(rr(42, 16, 36, 14, 2))
                for r in 0..<3 { for i in 0..<3 { dot(50 + CGFloat(i) * 10, 40 + CGFloat(r) * 9, 2.2, color) } }
                line([(46, 6), (74, 6)], accent)
                stroke(rr(50, 0, 20, 10, 1), accent)
            case "rj45":
                // Stecker von der Seite: Körper, Rastnase, Kontakte, Kabel
                stroke(rr(30, 26, 44, 28, 3))
                line([(74, 30), (98, 30), (98, 50), (74, 50)])
                line([(30, 26), (20, 18), (14, 18)], accent)
                for i in 0..<8 { line([(36 + CGFloat(i) * 4.6, 32), (36 + CGFloat(i) * 4.6, 40)], accent) }
                line([(98, 40), (116, 40)])
            case "fiber":
                // LC-Duplex-Stecker: zwei schlanke Ferrulen, Kabel
                for (i, c) in [K.warn, accent].enumerated() {
                    let y = 26 + CGFloat(i) * 18
                    stroke(rr(36, y, 34, 12, 2))
                    line([(70, y + 6), (80, y + 6)])
                    fill(rr(26, y + 3, 10, 6, 1), c)
                    line([(80, y + 6), (110, y + 6)], c)
                }
            case "usv":
                // USV: Tower, Display, Steckdosen-Symbol, Blitz
                stroke(rr(36, 8, 48, 66, 5))
                stroke(rr(42, 14, 36, 14, 2))
                var b = Path()
                b.move(to: CGPoint(x: 64, y: 36)); b.addLine(to: CGPoint(x: 54, y: 50)); b.addLine(to: CGPoint(x: 62, y: 50))
                b.addLine(to: CGPoint(x: 56, y: 64)); b.addLine(to: CGPoint(x: 68, y: 48)); b.addLine(to: CGPoint(x: 60, y: 48)); b.closeSubpath()
                fill(b, K.warn)
            case "rack":
                stroke(rr(30, 4, 60, 72, 3))
                for r in 0..<5 {
                    let y = 10 + CGFloat(r) * 12
                    stroke(rr(36, y, 48, 9, 1), color.opacity(r == 4 ? 0.3 : 0.8))
                    if r < 4 { dot(42, y + 4.5, 1.4, K.ok) }
                }
            case "ct", "mrt":
                // Gantry (Ring) mit Patientenliege; MRT als tieferer Tunnel mit Gehäuse
                if kind == "mrt" {
                    stroke(rr(30, 6, 60, 54, 10))
                    stroke(Path(ellipseIn: CGRect(x: 45, y: 18, width: 30, height: 30)))
                } else {
                    stroke(Path(ellipseIn: CGRect(x: 32, y: 6, width: 56, height: 56)))
                    stroke(Path(ellipseIn: CGRect(x: 46, y: 20, width: 28, height: 28)))
                }
                fill(rr(10, 32, 70, 7, 2), accent.opacity(0.25)); stroke(rr(10, 32, 70, 7, 2), accent)
                line([(24, 39), (24, 70)]); line([(14, 70), (34, 70)])
                line([(60, 62), (60, 74)]); line([(44, 74), (76, 74)])
            case "xray":
                // Röntgen: Röhre am Stativ über einem Detektortisch
                line([(20, 74), (20, 8)]); line([(20, 8), (62, 8)])
                stroke(rr(54, 8, 18, 14, 3))
                var cone = Path()
                cone.move(to: CGPoint(x: 58, y: 22)); cone.addLine(to: CGPoint(x: 46, y: 48))
                cone.move(to: CGPoint(x: 68, y: 22)); cone.addLine(to: CGPoint(x: 80, y: 48))
                ctx.stroke(cone, with: .color(accent.opacity(0.7)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [3, 3]))
                fill(rr(34, 48, 58, 8, 2), accent.opacity(0.25)); stroke(rr(34, 48, 58, 8, 2), accent)
                line([(44, 56), (44, 74)]); line([(82, 56), (82, 74)])
            case "card":
                // Chipkarte (SMC-B, HBA, eGK): Karte mit Kontaktfeld
                stroke(rr(18, 16, 84, 50, 6))
                fill(rr(28, 30, 18, 14, 2), K.warn.opacity(0.8))
                line([(28, 37), (46, 37)], color.opacity(0.5)); line([(37, 30), (37, 44)], color.opacity(0.5))
                line([(56, 30), (92, 30)], color.opacity(0.6)); line([(56, 40), (84, 40)], color.opacity(0.6))
                line([(28, 56), (70, 56)], color.opacity(0.4))
            case "workstation":
                // Befundplatz: zwei Monitore
                stroke(rr(8, 12, 50, 36, 3)); stroke(rr(62, 12, 50, 36, 3))
                line([(33, 48), (33, 58)]); line([(87, 48), (87, 58)]); line([(20, 60), (100, 60)])
                stroke(rr(16, 18, 38, 24, 1), accent.opacity(0.5)); stroke(rr(66, 18, 38, 24, 1), accent.opacity(0.5))
            case "cable":
                var p = Path()
                p.move(to: CGPoint(x: 10, y: 56)); p.addCurve(to: CGPoint(x: 110, y: 24), control1: CGPoint(x: 50, y: 70), control2: CGPoint(x: 70, y: 10))
                stroke(p, accent)
            case "node":
                // Neutraler Knoten für Graphen und Aufrufbäume
                let c = Path(ellipseIn: CGRect(x: 36, y: 16, width: 48, height: 48))
                fill(c, accent.opacity(0.12)); stroke(c, accent); dot(60, 40, 5, color)
            default:
                let t = Text("?").font(.system(size: 34, weight: .medium, design: .monospaced)).foregroundColor(color)
                ctx.draw(t, at: CGPoint(x: 60, y: 40))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    ScrollView {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
            ForEach(DeviceGlyph.known.sorted(), id: \.self) { k in
                VStack { DeviceGlyph(kind: k).frame(height: 70); Text(k).font(.caption) }
            }
        }
        .padding()
    }
}
