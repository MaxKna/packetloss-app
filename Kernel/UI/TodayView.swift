import SwiftUI

/// Tab „Heute“: nur, was heute zu tun ist, als verzweigter Git-Graph.
struct TodayView: View {
    @Environment(Engine.self) private var E

    var body: some View {
        TabPage {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "heute · git log --graph")
                GitGraph()
                budget
            }
            running
            HStack {
                Text("demo · simulierter ").font(.mono(11.5)).foregroundStyle(K.faint)
                + Text("tag \(E.day + 1)").font(.mono(11.5, .medium)).foregroundStyle(K.muted)
                Spacer()
                MonoLink(text: "tag vorspulen →") { E.advanceDay() }
            }
        }
    }

    /// Tagesbudget für neue Atome, dezent
    var budget: some View {
        let n = E.newToday
        return (Text("neu heute ").font(.mono(11.5)).foregroundStyle(K.faint)
            + Text(E.demoMode ? "\(n)" : "\(n)/\(E.newBudget)").font(.mono(11.5, .medium)).foregroundStyle(K.muted)
            + Text(E.demoMode ? " · demo" : "").font(.mono(11.5)).foregroundStyle(K.faint))
            .accessibilityLabel(E.demoMode ? "Neu heute: \(n), Demo-Modus" : "Neu heute: \(n) von \(E.newBudget)")
    }

    /// Laufende Abschnitte nur als kurze Links in den Tab „Kurse“.
    @ViewBuilder var running: some View {
        let act = E.activeSections
        if !act.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "laufend")
                Flow(spacing: 8) {
                    ForEach(act, id: \.self) { sid in
                        let P = E.homePathFor(sid)
                        Button {
                            E.coursesPath = [.path(P.id), .section(sid)]
                            E.tab = .courses
                        } label: {
                            HStack(spacing: 6) {
                                Circle().fill(K.path(P.color)).frame(width: 6, height: 6)
                                Text("\(E.C.section(sid).name) →").font(.mono(12.5))
                            }
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(K.surface, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(K.line2))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(K.ink)
                    }
                }
            }
        }
    }
}

struct GitGraph: View {
    @Environment(Engine.self) private var E

    enum Row: Hashable {
        case start, end
        case task(Int, TodayTask)
        case merge(Int)
    }

    static let H: CGFloat = 52, LW: CGFloat = 18, X0: CGFloat = 10

    var body: some View {
        let B = E.todayPlan()
        var rows: [Row] = [.start]
        for (bi, b) in B.enumerated() {
            for t in b.tasks { rows.append(.task(bi, t)) }
            rows.append(.merge(bi))
        }
        rows.append(.end)
        let openTotal = B.reduce(0) { $0 + $1.open }
        let allDone = !B.isEmpty && openTotal == 0
        let gw = Self.X0 * 2 + CGFloat(B.count) * Self.LW + 6
        let firstOpen = rows.firstIndex { if case let .task(_, t) = $0 { return !t.done && !t.locked }; return false }

        return HStack(alignment: .top, spacing: 0) {
            canvas(rows: rows, B: B, allDone: allDone, firstOpen: firstOpen)
                .frame(width: gw, height: CGFloat(rows.count) * Self.H)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { ri, r in
                    rowView(r, ri: ri, B: B, openTotal: openTotal, allDone: allDone, firstOpen: firstOpen)
                        .frame(height: Self.H)
                }
            }
        }
    }

    // MARK: Zeichnung

    func canvas(rows: [Row], B: [TodayBranch], allDone: Bool, firstOpen: Int?) -> some View {
        Canvas { ctx, _ in
            let H = Self.H
            func x(_ l: Int) -> CGFloat { Self.X0 + CGFloat(l) * Self.LW }
            func y(_ r: Int) -> CGFloat { CGFloat(r) * H + H / 2 }
            func dot(_ cx: CGFloat, _ cy: CGFloat, _ c: Color, fill: Bool, r: CGFloat = 4.5, dash: Bool = false) {
                let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(fill ? c : K.bg))
                ctx.stroke(Path(ellipseIn: rect), with: .color(c), style: StrokeStyle(lineWidth: 2, dash: dash ? [2, 2] : []))
            }
            // main
            var main = Path(); main.move(to: CGPoint(x: x(0), y: y(0))); main.addLine(to: CGPoint(x: x(0), y: y(rows.count - 1)))
            ctx.stroke(main, with: .color(K.line2), lineWidth: 2)
            // Branches
            for (bi, b) in B.enumerated() {
                let xb = x(bi + 1), y0 = y(0)
                let mr = rows.firstIndex(of: .merge(bi))!
                let ym = y(mr)
                var p = Path()
                p.move(to: CGPoint(x: x(0), y: y0))
                p.addCurve(to: CGPoint(x: xb, y: y0 + H * 0.6), control1: CGPoint(x: x(0), y: y0 + H * 0.45), control2: CGPoint(x: xb, y: y0 + H * 0.15))
                p.addLine(to: CGPoint(x: xb, y: ym - H * 0.6))
                p.addCurve(to: CGPoint(x: x(0), y: ym), control1: CGPoint(x: xb, y: ym - H * 0.15), control2: CGPoint(x: x(0), y: ym - H * 0.45))
                ctx.stroke(p, with: .color(K.path(b.path.color).opacity(b.done ? 1 : 0.55)), lineWidth: 2)
            }
            for (ri, r) in rows.enumerated() {
                let cy = y(ri)
                switch r {
                case .start: dot(x(0), cy, K.ink, fill: true, r: 5)
                case .end: dot(x(0), cy, K.ink, fill: allDone, r: 5, dash: !allDone && !B.isEmpty)
                case let .merge(bi):
                    if B[bi].done {
                        dot(x(0), cy, K.ink, fill: false, r: 6)
                        ctx.fill(Path(ellipseIn: CGRect(x: x(0) - 2.5, y: cy - 2.5, width: 5, height: 5)), with: .color(K.ink))
                    } else { dot(x(0), cy, K.faint, fill: false, r: 6, dash: true) }
                case let .task(bi, t):
                    let c = K.path(B[bi].path.color), cx = x(bi + 1)
                    if ri == firstOpen {
                        ctx.fill(Path(ellipseIn: CGRect(x: cx - 9, y: cy - 9, width: 18, height: 18)), with: .color(c.opacity(0.18)))
                    }
                    if t.locked { dot(cx, cy, K.faint, fill: false, dash: true) } else { dot(cx, cy, c, fill: t.done) }
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Zeilen

    @ViewBuilder
    func rowView(_ r: Row, ri: Int, B: [TodayBranch], openTotal: Int, allDone: Bool, firstOpen: Int?) -> some View {
        switch r {
        case .start:
            line(title: Text(refText("main", K.ink)) + Text(" Tag \(E.day + 1)"),
                 meta: B.isEmpty ? "nichts zu tun" : "\(B.count) branch\(B.count > 1 ? "es" : "") · \(openTotal) offen")
        case .end:
            if allDone {
                line(title: Text("Tag \(E.day + 1) abgeschlossen"),
                     meta: "alles gemerged" + (E.state.lastStreakDay == E.day ? " · streak \(E.state.streak) d" : ""),
                     status: Text("✓").foregroundStyle(K.ok))
            } else if B.isEmpty {
                line(title: Text("Nichts fällig"),
                     meta: E.nextDueIn.map { "nächste wiederholung in \(Fmt.days($0))" } ?? "starte einen abschnitt im tab kurse")
            } else {
                line(title: Text("HEAD").font(.mono(13)), meta: "noch \(openTotal) commit\(openTotal > 1 ? "s" : "") bis zum merge")
            }
        case let .merge(bi):
            let b = B[bi], c = K.path(b.path.color)
            line(title: (Text("merge ") + Text(refText(b.path.short.lowercased(), c)) + Text(" → main")).font(.mono(13)),
                 meta: b.done ? "zusammengeführt" : "wartet auf \(b.open) commit\(b.open > 1 ? "s" : "")",
                 status: b.done ? Text("✓").foregroundStyle(K.ok) : nil, dim: b.done)
        case let .task(bi, t):
            let b = B[bi], c = K.path(b.path.color)
            let (title, meta) = describe(t)
            if t.done || t.locked {
                line(title: Text(title), meta: meta,
                     status: t.done ? (t.ok == false ? Text("✗").foregroundStyle(K.bad) : Text("✓").foregroundStyle(K.ok)) : nil,
                     dim: t.done, faint: t.locked)
            } else {
                Button {
                    Haptic.tap()
                    if t.kind == .lesson { E.startSection(.lesson, section: t.sec ?? "bigo", lesson: t.i) }
                    else { E.startSession(.review, pathId: b.path.id) }
                } label: {
                    line(title: Text(title), meta: meta, status: Text(ri == firstOpen ? "weiter →" : "→").foregroundStyle(c))
                }
                .buttonStyle(.plain)
            }
        }
    }

    func describe(_ t: TodayTask) -> (String, String) {
        let C = E.C
        if t.kind == .review, let a = t.atom {
            let atom = C.atom(a)
            return (atom.title, "wiederholung · \(C.section(atom.topic).name.lowercased()) · ~20 s")
        }
        let s = C.section(t.sec ?? ""), L = s.lessons[safe: t.i ?? 0] ?? Lesson(t: nil, k: "", min: 0)
        return ("\(Fmt.pad((t.i ?? 0) + 1)) · \(L.t ?? "In Arbeit")",
                t.locked ? "lektion · \(t.note ?? "")"
                : "lektion · \(s.name.lowercased()) · " + (t.note ?? "\(L.min) min"))
    }

    func refText(_ s: String, _ c: Color) -> AttributedString {
        var a = AttributedString(" \(s) ")
        a.font = .mono(11.5, .semibold); a.foregroundColor = c
        a.backgroundColor = c.opacity(0.1)
        return a
    }

    func line(title: Text, meta: String, status: Text? = nil, dim: Bool = false, faint: Bool = false) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                title.font(.sans(14.5, .medium)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(faint ? K.faint : dim ? K.muted : K.ink)
                Text(meta).font(.mono(11.5)).foregroundStyle(K.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let status { status.font(.mono(12)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
