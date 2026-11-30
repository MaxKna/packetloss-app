import SwiftUI
import Charts

/// Tab „Gedächtnis“: Überblick in Zahlen, Aktivität, Konzepte je Abschnitt (eingeklappt).
struct MemoryView: View {
    @Environment(Engine.self) private var E
    @State private var showHow = false

    var body: some View {
        let groups = E.C.sectionOrder.filter { E.state.courses[$0] != nil && !E.C.atomsOf($0).isEmpty }
        let due = E.dueAtoms().count
        let safe = E.mem.values.filter { E.stage($0) >= 5 }.count
        TabPage {
            Text("Gedächtnis").font(.ui(.largeTitle, .semibold)).tracking(-0.5)
            HStack(spacing: 10) {
                Stat(value: due, label: "Fällig heute", color: due > 0 ? K.bad : K.ink)
                Stat(value: E.mem.count, label: "In Wiederholung")
                Stat(value: safe, label: "Sicher gelernt", color: safe > 0 ? K.ok : K.ink)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Label2(text: "Aktivität")
                    Spacer()
                    Text("Letzte 12 Wochen").font(.ui(.footnote)).foregroundStyle(K.muted)
                }
                Heatmap()
            }
            if !groups.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label2(text: "Konzepte")
                    ForEach(groups, id: \.self) { sid in SectionAtoms(sid: sid) }
                }
            }
            DisclosureGroup(isExpanded: $showHow) {
                VStack(alignment: .leading, spacing: 14) {
                    ForgettingCurve().frame(height: 160)
                    Flow(spacing: 14) {
                        legend(K.accent, "Mit Wiederholung")
                        legend(K.bad, "Ohne")
                        HStack(spacing: 6) {
                            Rectangle().fill(.clear).frame(width: 14, height: 1)
                                .overlay(Rectangle().stroke(K.line2, style: StrokeStyle(lineWidth: 1, dash: [2, 2])))
                            Text("Schwelle 90 %")
                        }
                    }
                    .font(.ui(.footnote)).foregroundStyle(K.muted)
                    Text("Der Balken zeigt, wie sicher du ein Konzept gerade noch weißt. Fällt das unter 90 %, kommt es wieder dran. Jede richtige Antwort verlängert den Abstand etwa um das 2,5-Fache, von einem Tag bis zu sechs Monaten. Ab drei Wochen Abstand gilt ein Konzept als sicher gelernt.")
                        .font(.ui(.callout)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 12)
            } label: {
                Text("Wie funktioniert das?").font(.ui(.body, .medium)).foregroundStyle(K.ink)
                    .frame(minHeight: 44, alignment: .leading)
            }
            .tint(K.muted)
            if E.C.sources.contains(where: \.isSample) {
                Note(text: "Beispielinhalt: Die App zeigt gerade nur ein kleines Beispielpaket. Dein Fortschritt wird auf dem Gerät gespeichert.")
            }
        }
    }

    func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { Rectangle().fill(c).frame(width: 14, height: 2); Text(t) }
    }
}

/// Große Zahl mit Beschriftung
struct Stat: View {
    let value: Int
    let label: String
    var color: Color = K.ink
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)").font(.ui(.largeTitle, .semibold)).foregroundStyle(color).monospacedDigit()
            Text(label).font(.ui(.footnote)).foregroundStyle(K.muted).lineLimit(2).minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(K.line))
        .accessibilityElement(children: .combine)
    }
}

/// Konzepte eines Abschnitts, eingeklappt mit Anzahl und fälligen
struct SectionAtoms: View {
    @Environment(Engine.self) private var E
    let sid: String
    @State private var open = false

    var body: some View {
        let atoms = E.C.atomsOf(sid)
        let due = atoms.filter(E.isDue).count
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup(isExpanded: $open) {
                VStack(spacing: 0) {
                    ForEach(atoms, id: \.self) { aid in AtomRow(aid: aid) }
                }
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(E.C.section(sid).name).font(.ui(.body, .medium)).foregroundStyle(K.ink)
                        Text(atoms.count == 1 ? "1 Konzept" : "\(atoms.count) Konzepte").font(.ui(.footnote)).foregroundStyle(K.muted)
                    }
                    Spacer(minLength: 8)
                    if due > 0 { DueBadge(text: "\(due) fällig") }
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(E.C.section(sid).name), \(atoms.count) Konzepte" + (due > 0 ? ", \(due) fällig" : ""))
            }
            .tint(K.muted)
            .padding(.vertical, 4)
            Hairline()
        }
    }
}

struct DueBadge: View {
    let text: String
    var body: some View {
        Text(text).font(.ui(.footnote, .semibold)).foregroundStyle(K.bad)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(K.badSoft, in: Capsule())
    }
}

/// Ein Konzept: Titel, Fälligkeit, Erinnerungsbalken. Antippen zeigt Stufe und Übungen.
struct AtomRow: View {
    @Environment(Engine.self) private var E
    let aid: String
    @State private var details = false
    var body: some View {
        let a = E.C.atom(aid)
        if let m = E.mem[aid] {
            let r = E.R(aid) ?? 0, dn = E.dueIn(aid)
            Button { withAnimation(.easeOut(duration: 0.15)) { details.toggle() } } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(a.title).font(.ui(.body)).foregroundStyle(K.ink).multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        if dn <= 0 { DueBadge(text: "Fällig") }
                        else { Text(dn == 1 ? "in 1 Tag" : "in \(dn) Tagen").font(.ui(.footnote)).foregroundStyle(K.muted) }
                    }
                    RBar(r: r)
                    if details {
                        Text("Erinnerung \(Int((r * 100).rounded())) % · Stufe \(E.stage(m)) von 6 · \(m.reps)× geübt")
                            .font(.ui(.footnote)).foregroundStyle(K.muted)
                    }
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(a.title), \(dn <= 0 ? "fällig" : "fällig in \(dn) Tagen"), Erinnerung \(Int((r * 100).rounded())) Prozent, Stufe \(E.stage(m)) von 6, \(m.reps) mal geübt")
        } else {
            HStack {
                Text(a.title).font(.ui(.body)).foregroundStyle(K.muted)
                Spacer()
                Text("Noch nicht gelernt").font(.ui(.footnote)).foregroundStyle(K.muted)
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
        // Kleine Kästchen statt seitenbreiter Fläche
        .frame(maxWidth: 12 * 20 + 11 * 3, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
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
                AxisValueLabel { Text("\(Int(((v.as(Double.self) ?? 0) * 100).rounded()))%").font(.code(.footnote)).foregroundStyle(K.muted) }
            }
        }
        .chartXAxis {
            AxisMarks(values: [0, 10, 20, 30]) { v in
                AxisValueLabel { Text((v.as(Double.self) ?? 0) == 30 ? "30 d" : "\(Int(v.as(Double.self) ?? 0))").font(.code(.footnote)).foregroundStyle(K.muted) }
            }
        }
        .accessibilityLabel("Vergessenskurve mit und ohne Wiederholung über 30 Tage")
    }
}
