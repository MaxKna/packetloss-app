import SwiftUI

/// Tab „Heute“: oben, was als Nächstes dran ist, darunter der Tag als verzweigter Git-Graph.
struct TodayView: View {
    @Environment(Engine.self) private var E

    var body: some View {
        let B = E.todayPlan()
        let open = B.flatMap { b in b.tasks.filter { !$0.done && !$0.locked }.map { (branch: b, task: $0) } }
        TabPage {
            header(B, open: open.map { $0.task })
            if let next = open.first { NextUp(branch: next.branch, task: next.task) }
            if !B.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Label2(text: "Dein Tag")
                    GitGraph()
                    budget
                }
            }
            running
            if E.demoMode {
                HStack {
                    Text("Demo · simulierter Tag \(E.day + 1)").font(.ui(.footnote)).foregroundStyle(K.muted)
                    Spacer()
                    MonoLink(text: "Tag vorspulen →") { E.advanceDay() }
                }
            }
        }
    }

    /// Titel und eine Zeile Überblick
    func header(_ B: [TodayBranch], open: [TodayTask]) -> some View {
        let reviews = open.filter { $0.kind == .review }.count, lessons = open.count - reviews
        let allDone = !B.isEmpty && open.isEmpty
        var parts: [String] = []
        if reviews > 0 { parts.append(reviews == 1 ? "1 Wiederholung" : "\(reviews) Wiederholungen") }
        if lessons > 0 { parts.append(lessons == 1 ? "1 Lektion" : "\(lessons) Lektionen") }
        let line = allDone ? "Alles erledigt. Bis morgen!"
            : !parts.isEmpty ? parts.joined(separator: " und ") + " offen"
            : E.nextDueIn.map { "Nichts fällig. Nächste Wiederholung in \(Fmt.days($0))." }
                ?? "Starte einen Abschnitt im Tab Kurse."
        return VStack(alignment: .leading, spacing: 6) {
            Text("Heute").font(.ui(.largeTitle, .semibold)).tracking(-0.5)
            Text(line).font(.ui(.body)).foregroundStyle(K.ink2)
        }
    }

    /// Tagesbudget für neue Atome, dezent
    var budget: some View {
        let n = E.newToday
        return Text(E.demoMode ? "Neu heute: \(n) · Demo-Modus" : "Neu heute: \(n) von \(E.newBudget)")
            .font(.ui(.footnote)).foregroundStyle(K.muted)
            .accessibilityLabel(E.demoMode ? "Neu heute: \(n), Demo-Modus" : "Neu heute: \(n) von \(E.newBudget)")
    }

    /// Laufende Abschnitte nur als kurze Links in den Tab „Kurse“.
    @ViewBuilder var running: some View {
        let act = E.activeSections
        if !act.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Label2(text: "Laufende Abschnitte")
                Flow(spacing: 8) {
                    ForEach(act, id: \.self) { sid in
                        let P = E.homePathFor(sid)
                        Button {
                            E.coursesPath = [.path(P.id), .section(sid)]
                            E.tab = .courses
                        } label: {
                            HStack(spacing: 8) {
                                Circle().fill(K.path(P.color)).frame(width: 8, height: 8)
                                Text(E.C.section(sid).name).font(.ui(.callout, .medium))
                            }
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(K.surface, in: Capsule())
                            .overlay(Capsule().stroke(K.line2))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(K.ink)
                    }
                }
            }
        }
    }
}

extension Engine {
    /// Startet eine offene Aufgabe des Tages: Lektion oder die Wiederholungen ihres Lernpfads
    func startToday(_ t: TodayTask, in b: TodayBranch) {
        if t.kind == .lesson { startSection(.lesson, section: t.sec ?? "bigo", lesson: t.i) }
        else { startSession(.review, pathId: b.path.id) }
    }
}

/// Die eine Hauptaktion der Startseite: die nächste offene Aufgabe
struct NextUp: View {
    @Environment(Engine.self) private var E
    let branch: TodayBranch
    let task: TodayTask

    var body: some View {
        let c = K.path(branch.path.color)
        let reviews = branch.tasks.filter { $0.kind == .review && !$0.done }.count
        let (title, meta, action): (String, String, String) = {
            if task.kind == .review {
                return (reviews == 1 ? "1 Wiederholung" : "\(reviews) Wiederholungen",
                        "\(branch.path.name) · etwa \(max(1, (reviews * 20 + 30) / 60)) min",
                        "Wiederholen")
            }
            let s = E.C.section(task.sec ?? ""), i = task.i ?? 0
            let L = s.lessons[safe: i]
            return (L?.t ?? s.name, "\(s.name) · Lektion \(i + 1) · \(L?.min ?? 0) min", "Lektion starten")
        }()
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Als Nächstes").font(.ui(.footnote, .semibold)).foregroundStyle(c)
                Text(title).font(.ui(.title, .semibold)).tracking(-0.3).foregroundStyle(K.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(meta).font(.ui(.callout)).foregroundStyle(K.muted)
                if let note = task.note {
                    Text(note.sentenceCased).font(.ui(.footnote)).foregroundStyle(K.muted)
                }
            }
            Button(action) { Haptic.tap(); E.startToday(task, in: branch) }
                .kButton(.path(c))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(c.opacity(0.35)))
    }
}

struct GitGraph: View {
    @Environment(Engine.self) private var E

    enum Row: Hashable {
        case start, end
        case task(Int, TodayTask)
        case merge(Int)
        /// Weitere offene Wiederholungen eines Branches, zusammengefasst
        case more(Int, Int)
    }
    /// So viele offene Wiederholungen je Branch zeigt der Graph einzeln
    static let maxReviews = 3

    static let LW: CGFloat = 20, X0: CGFloat = 10
    /// Zeilenhöhe wächst mit der Schriftgröße
    @ScaledMetric(relativeTo: .body) private var H: CGFloat = 62

    var body: some View {
        let B = E.todayPlan()
        var rows: [Row] = [.start]
        for (bi, b) in B.enumerated() {
            // Erledigtes und Lektionen einzeln, offene Wiederholungen nur die ersten paar
            let openReviews = b.tasks.filter { $0.kind == .review && !$0.done }
            let hidden = max(0, openReviews.count - Self.maxReviews)
            var shown = 0
            for t in b.tasks {
                if t.kind == .review && !t.done {
                    shown += 1
                    if shown > Self.maxReviews { continue }
                    rows.append(.task(bi, t))
                    if shown == Self.maxReviews && hidden > 0 { rows.append(.more(bi, hidden)) }
                } else {
                    rows.append(.task(bi, t))
                }
            }
            rows.append(.merge(bi))
        }
        rows.append(.end)
        let openTotal = B.reduce(0) { $0 + $1.open }
        let allDone = !B.isEmpty && openTotal == 0
        let gw = Self.X0 * 2 + CGFloat(B.count) * Self.LW + 6
        let firstOpen = rows.firstIndex { if case let .task(_, t) = $0 { return !t.done && !t.locked }; return false }

        return HStack(alignment: .top, spacing: 0) {
            canvas(rows: rows, B: B, allDone: allDone, firstOpen: firstOpen)
                .frame(width: gw, height: CGFloat(rows.count) * H)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { ri, r in
                    rowView(r, ri: ri, B: B, openTotal: openTotal, allDone: allDone, firstOpen: firstOpen)
                        .frame(height: H)
                }
            }
        }
    }

    // MARK: Zeichnung

    func canvas(rows: [Row], B: [TodayBranch], allDone: Bool, firstOpen: Int?) -> some View {
        Canvas { ctx, _ in
            let H = self.H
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
                case let .more(bi, _):
                    let c = K.path(B[bi].path.color), cx = x(bi + 1)
                    for k in -1...1 {
                        ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.5, y: cy + CGFloat(k) * 6 - 1.5, width: 3, height: 3)), with: .color(c))
                    }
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
                 meta: B.isEmpty ? "Nichts zu tun" : "\(B.count) \(B.count > 1 ? "Branches" : "Branch") · \(openTotal) offen")
        case .end:
            if allDone {
                line(title: Text("Tag \(E.day + 1) abgeschlossen"),
                     meta: "Alles gemerged" + (E.state.lastStreakDay == E.day ? " · Streak \(E.state.streak) Tage" : ""),
                     status: Text("✓").foregroundStyle(K.ok))
            } else if B.isEmpty {
                line(title: Text("Nichts fällig"),
                     meta: E.nextDueIn.map { "Nächste Wiederholung in \(Fmt.days($0))" } ?? "Starte einen Abschnitt im Tab Kurse")
            } else {
                line(title: Text("HEAD").font(.code(.callout)), meta: "Noch \(openTotal) \(openTotal > 1 ? "Commits" : "Commit") bis zum Merge")
            }
        case let .merge(bi):
            let b = B[bi], c = K.path(b.path.color)
            line(title: (Text("merge ") + Text(refText(b.path.short.lowercased(), c)) + Text(" → main")).font(.code(.callout)),
                 meta: b.done ? "Zusammengeführt" : "Wartet auf \(b.open) \(b.open > 1 ? "Commits" : "Commit")",
                 status: b.done ? Text("✓").foregroundStyle(K.ok) : nil, dim: b.done)
        case let .more(bi, n):
            let b = B[bi]
            Button {
                Haptic.tap()
                E.startSession(.review, pathId: b.path.id)
            } label: {
                line(title: Text(n == 1 ? "1 weitere Wiederholung" : "\(n) weitere Wiederholungen"),
                     meta: "Kommen alle mit „Wiederholen“ dran",
                     status: Text(Image(systemName: "chevron.right")).foregroundStyle(K.muted), dim: true)
            }
            .buttonStyle(.plain)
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
                    E.startToday(t, in: b)
                } label: {
                    line(title: Text(title), meta: meta, status: Text(Image(systemName: "chevron.right")).foregroundStyle(ri == firstOpen ? c : K.muted))
                }
                .buttonStyle(.plain)
            }
        }
    }

    func describe(_ t: TodayTask) -> (String, String) {
        let C = E.C
        if t.kind == .review, let a = t.atom {
            let atom = C.atom(a)
            return (atom.title, "Wiederholung · \(C.section(atom.topic).name)")
        }
        let s = C.section(t.sec ?? ""), i = t.i ?? 0, L = s.lessons[safe: i] ?? Lesson(t: nil, k: "", min: 0)
        let note = t.note?.sentenceCased
        return (L.t ?? "In Arbeit",
                t.locked ? "Lektion \(i + 1) · \(note ?? "")"
                : "Lektion \(i + 1) · \(s.name) · " + (note ?? "\(L.min) min"))
    }

    func refText(_ s: String, _ c: Color) -> AttributedString {
        var a = AttributedString(" \(s) ")
        a.font = .code(.footnote, .semibold); a.foregroundColor = c
        a.backgroundColor = c.opacity(0.1)
        return a
    }

    func line(title: Text, meta: String, status: Text? = nil, dim: Bool = false, faint: Bool = false) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                title.font(.ui(.body, .medium)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(faint || dim ? K.muted : K.ink)
                Text(meta).font(.ui(.footnote)).foregroundStyle(K.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let status { status.font(.ui(.callout, .semibold)) }
        }
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
