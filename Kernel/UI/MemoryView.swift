import SwiftUI
import Charts

/// Tab „Gedächtnis“: Aktivitätsraster, Vergessenskurve, R/Stufe/Fälligkeit pro Atom.
struct MemoryView: View {
    @Environment(Engine.self) private var E

    var body: some View {
        let groups = E.C.sectionOrder.filter { E.state.courses[$0] != nil && !E.C.atomsOf($0).isEmpty }
        TabPage {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(text: "\(E.mem.count) konzepte in der wiederholung")
                Text("Gedächtnis").font(.sans(26, .semibold)).tracking(-0.5)
            }
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "aktivität · 12 wochen")
                Heatmap()
            }
            Panel {
                ForgettingCurve().frame(height: 150)
                HStack(spacing: 14) {
                    legend(K.accent, "mit wiederholung")
                    legend(K.bad, "ohne")
                    HStack(spacing: 6) {
                        Rectangle().fill(.clear).frame(width: 14, height: 1)
                            .overlay(Rectangle().stroke(K.line2, style: StrokeStyle(lineWidth: 1, dash: [2, 2])))
                        Text("schwelle 90%")
                    }
                }
                .font(.mono(11.5)).foregroundStyle(K.muted)
                Note(text: "R ist die geschätzte Chance, dass du ein Konzept gerade noch weißt. Fällt R auf 90 %, kommt es wieder dran. Jede richtige Antwort verlängert den Abstand etwa um den Faktor 2,5. Die Stufen 1 bis 6 stehen für 1 Tag bis 6 Monate. Wer Stufe 6 besteht, hat das Konzept im Langzeitgedächtnis.")
            }
            ForEach(groups, id: \.self) { sid in
                VStack(alignment: .leading, spacing: 0) {
                    Label2(text: E.C.section(sid).name.lowercased() + (sid == "bigo" ? " · lektion 01" : ""))
                    ForEach(E.C.atomsOf(sid), id: \.self) { aid in
                        AtomRow(aid: aid)
                        Hairline()
                    }
                }
            }
            if E.C.sections["hash"] != nil { Note(text: "Beispieldaten: Hash Maps und HTTP sind als fertig vorbelegt, damit Wiederholungen sichtbar sind. Dein Fortschritt wird mit SwiftData auf dem Gerät gespeichert.") }
        }
    }

    func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { Rectangle().fill(c).frame(width: 14, height: 2); Text(t) }
    }
}

struct AtomRow: View {
    @Environment(Engine.self) private var E
    let aid: String
    var body: some View {
        let a = E.C.atom(aid)
        if let m = E.mem[aid] {
            let r = E.R(aid) ?? 0, dn = E.dueIn(aid)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(a.title).font(.sans(14.5, .medium))
                    Spacer(minLength: 12)
                    Text(dn <= 0 ? "fällig" : "in \(dn) d").font(.mono(12)).foregroundStyle(dn <= 0 ? K.bad : K.muted)
                }
                RBar(r: r)
                HStack(spacing: 16) {
                    Text("R \(Int((r * 100).rounded()))%")
                    Text("stufe \(E.stage(m))/6")
                    Text("\(m.reps)× geübt")
                }
                .font(.mono(11.5)).foregroundStyle(K.faint)
            }
            .padding(.vertical, 12)
        } else {
            HStack {
                Text(a.title).font(.sans(14.5, .medium)).foregroundStyle(K.muted)
                Spacer()
                Text("ungelernt").font(.mono(12)).foregroundStyle(K.muted)
            }
            .padding(.vertical, 12)
        }
    }
}

/// 12 Wochen × 7 Tage, Spalten = Wochen
struct Heatmap: View {
    @Environment(Engine.self) private var E
    var body: some View {
        let on = Set(E.state.streakHistory), today = E.day
        let cols = Array(repeating: GridItem(.flexible(), spacing: 3), count: 12)
        // Index → Tag: spaltenweise (wie grid-auto-flow: column)
        LazyVGrid(columns: cols, spacing: 3) {
            ForEach(0..<84, id: \.self) { k in
                let row = k / 12, col = k % 12
                let d = today - 83 + col * 7 + row
                RoundedRectangle(cornerRadius: 2)
                    .fill(on.contains(d) ? K.ok : K.sunk)
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(on.contains(d) ? K.ok : K.line))
                    .overlay(d == today ? RoundedRectangle(cornerRadius: 3).stroke(K.ink).padding(-2) : nil)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Lerntage der letzten 12 Wochen: \(on.filter { $0 > today - 84 }.count)")
    }
}

/// Vergessenskurve mit und ohne Wiederholung über 30 Tage (Swift Charts)
struct ForgettingCurve: View {
    struct Pt: Identifiable { let id = UUID(); let d: Double; let r: Double; let series: String; let seg: Int }

    static let data: [Pt] = {
        let rev: [Double] = [0, 2, 7, 18], sv: [Double] = [2, 5, 12.5, 31]
        var pts: [Pt] = []
        var d = 0.0
        while d <= 30.0001 {
            var k = 0
            while k + 1 < rev.count && rev[k + 1] <= d { k += 1 }
            pts.append(Pt(d: d, r: pow(0.9, (d - rev[k]) / sv[k]), series: "mit", seg: k))
            // Segmentende vor der nächsten Wiederholung
            if k + 1 < rev.count && abs(d + 0.25 - rev[k + 1]) < 0.01 {
                pts.append(Pt(d: rev[k + 1], r: pow(0.9, (rev[k + 1] - rev[k]) / sv[k]), series: "mit", seg: k))
            }
            pts.append(Pt(d: d, r: pow(0.9, d / 2), series: "ohne", seg: -1))
            d += 0.25
        }
        return pts
    }()

    var body: some View {
        Chart {
            RuleMark(y: .value("Schwelle", 0.9))
                .foregroundStyle(K.line2).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            ForEach(Self.data.filter { $0.series == "ohne" }) { p in
                LineMark(x: .value("Tag", p.d), y: .value("R", p.r), series: .value("s", "ohne"))
                    .foregroundStyle(K.bad.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 1.5))
            }
            ForEach(Self.data.filter { $0.series == "mit" }) { p in
                LineMark(x: .value("Tag", p.d), y: .value("R", p.r), series: .value("s", "mit"))
                    .foregroundStyle(K.accent).lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
            ForEach([2.0, 7, 18], id: \.self) { d in
                PointMark(x: .value("Tag", d), y: .value("R", 1.0)).foregroundStyle(K.accent).symbolSize(20)
            }
        }
        .chartYScale(domain: 0...1)
        .chartXScale(domain: 0...30)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 0.5, 0.9, 1]) { v in
                AxisGridLine().foregroundStyle(K.line)
                AxisValueLabel { Text("\(Int(((v.as(Double.self) ?? 0) * 100).rounded()))%").font(.mono(10)).foregroundStyle(K.faint) }
            }
        }
        .chartXAxis {
            AxisMarks(values: [0, 10, 20, 30]) { v in
                AxisValueLabel { Text((v.as(Double.self) ?? 0) == 30 ? "30 d" : "\(Int(v.as(Double.self) ?? 0))").font(.mono(10)).foregroundStyle(K.faint) }
            }
        }
        .accessibilityLabel("Vergessenskurve mit und ohne Wiederholung über 30 Tage")
    }
}
