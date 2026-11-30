import SwiftUI

// Lektionsschritte ab 0.7.0: fill, bugline, stepper, gitgraph, sequence, estimate.
// Logik in Model/Steps07.swift; Fuß mit „Prüfen“, „Lösung zeigen“ und „Weiter“ in SessionView.

// MARK: Code-Darstellung

/// Code mit Zeilennummern: Monospace, Einrückung erhalten, waagerecht scrollbar statt Umbruch.
/// `lang` erscheint als kleines Etikett oben rechts. Der Inhalt bekommt die sichtbare Breite,
/// damit hervorgehobene Zeilen über die ganze Breite reichen.
struct CodeFrame<Content: View>: View {
    let lang: String?
    let content: (CGFloat) -> Content
    @State private var width: CGFloat = 0

    init(lang: String?, @ViewBuilder content: @escaping (CGFloat) -> Content) {
        self.lang = lang
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let lang, !lang.isEmpty {
                HStack {
                    Spacer()
                    Text(lang).font(.code(.footnote, .medium)).foregroundStyle(K.muted)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(K.surface, in: RoundedRectangle(cornerRadius: 4))
                        .accessibilityLabel("Sprache \(lang)")
                }
                .padding(.horizontal, 8).padding(.top, 8)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                content(width)
                    .padding(.vertical, 8)
            }
            .background(
                GeometryReader { g in
                    Color.clear
                        .onAppear { width = g.size.width }
                        .onChange(of: g.size.width) { _, w in width = w }
                }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.codeBg, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(K.line))
    }
}

/// Zeilennummer links neben einer Code-Zeile
struct LineNumber: View {
    let n: Int
    var color: Color = K.muted
    var body: some View {
        Text("\(n)").font(.code(.footnote)).foregroundStyle(color).monospacedDigit()
            .frame(minWidth: 22, alignment: .trailing)
            .padding(.trailing, 12)
    }
}

/// Eine Code-Zeile als Text; leere Zeilen behalten ihre Höhe
struct CodeText: View {
    let text: String
    var body: some View {
        Text(text.isEmpty ? " " : text).font(.code(.callout)).foregroundStyle(K.ink).fixedSize()
    }
}

/// Kleines ✓ oder ✗, damit Zustände nicht nur an der Farbe hängen
struct Mark: View {
    let ok: Bool
    var body: some View {
        Text(ok ? "✓" : "✗").font(.code(.callout, .semibold)).foregroundStyle(ok ? K.ok : K.bad)
            .accessibilityHidden(true)
    }
}

/// Grünes Feld nach dem Lösen, etwa mit der genauen Antwort
struct OkPanel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.okSoft, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Wählbare Pille (stepper-Optionen)
struct ChoicePill: View {
    let text: String
    var right = false
    var wrong = false
    var mono = true
    let action: () -> Void

    var body: some View {
        Button {
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.15)) { action() }
        } label: {
            HStack(spacing: 6) {
                Text(text).font(mono ? .code(.callout) : .ui(.body)).foregroundStyle(K.ink)
                if right { Mark(ok: true) }
                if wrong { Mark(ok: false) }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(right ? K.okSoft : wrong ? K.badSoft : K.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(right ? K.ok : wrong ? K.bad : K.line2, lineWidth: right || wrong ? 2 : 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .accessibilityValue(right ? "richtig" : wrong ? "falsch" : "")
    }
}

// MARK: fill – Code-Lücke

/// Schritt „fill“: Kachel antippen füllt die ausgewählte Lücke; gefüllte Lücke antippen wählt sie aus,
/// nochmal antippen leert sie.
struct FillStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color
    @Environment(DragDrop.self) private var dnd

    private var lines: [[FillPart]] { FillState.parse(step.code ?? "") }

    var body: some View {
        let F = S.fillS
        StepHeader(tag: "Entdecken · Code-Lücke", step: step, color: color)
        Text((F.solved ? "Alle Lücken stimmen" : "Tippe eine Kachel für die markierte Lücke oder zieh sie auf eine Lücke").sentenceCased)
            .font(.ui(.footnote)).foregroundStyle(K.muted)
        CodeFrame(lang: step.lang) { w in
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(lines.enumerated()), id: \.offset) { i, parts in
                    HStack(alignment: .center, spacing: 0) {
                        LineNumber(n: i + 1)
                        ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                            switch part {
                            case let .text(t): CodeText(text: t)
                            case let .blank(id): blank(id)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(minWidth: w, alignment: .leading)
                }
            }
        }
        let hints = F.hints(step)
        if !F.wrong.isEmpty && !F.solved {
            let n = F.order.count - F.wrong.count
            MissPanel(text: (["\(n) von \(F.order.count) Lücken stimmen. Die falschen sind geleert."] + hints).joined(separator: "\n"))
        }
        Flow(spacing: 8) {
            ForEach(step.tiles ?? [], id: \.self) { t in
                Button {
                    guard dnd.tapAllowed else { return }
                    Haptic.tap()
                    withAnimation(.easeOut(duration: 0.12)) { S.fillS.tapTile(t) }
                } label: {
                    Text(t).font(.code(.callout)).foregroundStyle(K.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(K.surface, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(K.line2))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(F.solved)
                .accessibilityLabel("Kachel \(t)")
                .accessibilityHint("Setzt sie in die ausgewählte Lücke")
                // Kacheln bleiben mehrfach nutzbar: Ziehen setzt eine Kopie in die Lücke
                .dragSource("tile:\(t)", label: t, mono: true, enabled: !F.solved) { target in
                    S.fillS.dropTile(t, on: String(target.dropFirst(6)))
                }
            }
        }
        if let note = step.note { Note(text: note) }
    }

    func blank(_ id: String) -> some View {
        let F = S.fillS
        let value = F.values[id]
        let mark = F.marks[id]
        let selected = F.sel == id && !F.solved
        let right = mark == true && value != nil
        let wrong = mark == false && value == nil
        let k = (F.order.firstIndex(of: id) ?? 0) + 1
        return Button {
            guard dnd.tapAllowed else { return }
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.12)) { S.fillS.tapBlank(id) }
        } label: {
            HStack(spacing: 4) {
                Text(value ?? " ").font(.code(.callout, .medium)).foregroundStyle(K.ink).fixedSize()
                if right { Mark(ok: true) }
                if wrong { Mark(ok: false) }
            }
            .padding(.horizontal, 6).padding(.vertical, 2)
            .frame(minWidth: 44, minHeight: 26)
            .background(right ? K.okSoft : wrong ? K.badSoft : selected ? color.opacity(0.14) : K.surface,
                        in: RoundedRectangle(cornerRadius: 5))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(right ? K.ok : wrong ? K.bad : selected ? color : K.line2,
                                  style: StrokeStyle(lineWidth: selected || right || wrong ? 2 : 1, dash: value == nil && !selected && !wrong ? [3, 3] : []))
            )
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(F.solved || right)
        .dropTarget("blank:\(id)", corner: 5, color: color) { src in
            src.hasPrefix("tile:") && !S.fillS.solved && S.fillS.marks[id] != true
        }
        .accessibilityLabel("Lücke \(k)")
        .accessibilityValue([value ?? "Leer", right ? "richtig" : wrong ? "falsch" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: bugline – Fehlerzeile finden

/// Schritt „bugline“: die fehlerhafte Zeile antippen und prüfen.
struct BuglineStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    var body: some View {
        let B = S.bugS
        let lines = Steps07.lines(step.code)
        StepHeader(tag: "Entdecken · Fehler finden", step: step, color: color)
        Text((B.solved ? "Fehler gefunden" : "Tippe die fehlerhafte Zeile an").sentenceCased)
            .font(.ui(.footnote)).foregroundStyle(K.muted)
        CodeFrame(lang: step.lang) { w in
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                    row(i + 1, line, width: w)
                }
            }
        }
        if !B.solved, let hint = B.hint(step), let n = B.lastWrong {
            MissPanel(text: "Zeile \(n): \(hint)")
        }
        if B.solved, let fix = step.fix {
            VStack(alignment: .leading, spacing: 6) {
                Text("So stimmt es:").font(.ui(.body, .semibold))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        if let n = step.bugLine { LineNumber(n: n, color: K.ok) }
                        CodeText(text: fix)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 10)
                }
                .background(K.codeBg, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(K.ok))
            }
            .accessibilityElement(children: .combine)
        }
        if let note = step.note { Note(text: note) }
    }

    func row(_ n: Int, _ line: String, width: CGFloat) -> some View {
        let B = S.bugS
        let selected = B.sel == n && !B.solved
        let right = B.solved && step.bugLine == n
        let wrong = !B.solved && B.wrong.contains(n)
        return Button {
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.12)) { S.bugS.tap(n) }
        } label: {
            HStack(spacing: 0) {
                LineNumber(n: n, color: right ? K.ok : wrong ? K.bad : selected ? K.ink : K.muted)
                CodeText(text: line)
                Spacer(minLength: 16)
                if right { Mark(ok: true) }
                if wrong { Mark(ok: false) }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(minWidth: width, alignment: .leading)
            .background(right ? K.okSoft : wrong ? K.badSoft : selected ? color.opacity(0.14) : Color.clear)
            .overlay(alignment: .leading) {
                if selected || right || wrong { Rectangle().fill(right ? K.ok : wrong ? K.bad : color).frame(width: 3) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(B.solved)
        .accessibilityLabel("Zeile \(n): \(line.trimmingCharacters(in: .whitespaces))")
        .accessibilityValue(right ? "fehlerhafte Zeile, gefunden" : wrong ? "in Ordnung" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: stepper – Schritt für Schritt

/// Schritt „stepper“: Code Zeile für Zeile durchgehen, Variablen-Tabelle, an Fragen den Wert wählen.
/// „Zurück“ und „Nächster Schritt“ stehen im Fuß.
struct StepperStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    private var frames: [LessonStep.Frame] { step.frames ?? [] }
    private var hasStack: Bool { frames.contains { $0.stack != nil } }

    var body: some View {
        let T = S.stepS
        let f = frames[safe: T.frame]
        let lines = Steps07.lines(step.code)
        StepHeader(tag: "Entdecken · Schritt für Schritt", step: step, color: color)
        HStack {
            Text(T.frameClear(step) ? "Geh weiter mit „Nächster Schritt“." : "Welcher Wert kommt heraus?").font(.ui(.footnote)).foregroundStyle(K.muted)
            Spacer()
            Text("Schritt \(T.frame + 1)/\(frames.count)").font(.ui(.footnote)).foregroundStyle(K.muted).monospacedDigit()
        }
        if !lines.isEmpty {
            CodeFrame(lang: step.lang) { w in
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        let here = f?.line == i + 1
                        HStack(spacing: 0) {
                            LineNumber(n: i + 1, color: here ? color : K.muted)
                            CodeText(text: line)
                            Spacer(minLength: 16)
                            if here { Image(systemName: "arrow.left").font(.system(size: 11, weight: .semibold)).foregroundStyle(color) }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .frame(minWidth: w, alignment: .leading)
                        .background(here ? color.opacity(0.14) : Color.clear)
                        .overlay(alignment: .leading) { if here { Rectangle().fill(color).frame(width: 3) } }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Zeile \(i + 1): \(line.trimmingCharacters(in: .whitespaces))")
                        .accessibilityValue(here ? "aktuelle Zeile" : "")
                    }
                }
            }
        }
        HStack(alignment: .top, spacing: 10) {
            table
            if hasStack { stack(f?.stack ?? []) }
        }
        if let text = f?.text {
            Text(Inline.render(text)).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
        }
        if let a = f?.ask { askPanel(a) }
        if let note = step.note { Note(text: note) }
    }

    var table: some View {
        let T = S.stepS
        return VStack(spacing: 0) {
            HStack {
                Text("Variable").frame(maxWidth: .infinity, alignment: .leading)
                Text("Wert").frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.code(.footnote)).foregroundStyle(K.muted)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .accessibilityHidden(true)
            ForEach(step.vars ?? [], id: \.self) { v in
                let shown = T.shown(step, v)
                let changed = T.changed(step, v)
                Hairline()
                HStack {
                    Text(v).font(.code(.callout)).foregroundStyle(K.ink2).frame(maxWidth: .infinity, alignment: .leading)
                    Text(shown).font(.code(.callout, changed || shown == "?" ? .semibold : .regular))
                        .foregroundStyle(shown == "?" ? color : K.ink)
                        .contentTransition(.numericText())
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(changed ? color.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 4))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(v)
                .accessibilityValue(shown == "?" ? "gesucht" : changed ? "\(shown), geändert" : shown)
            }
        }
        .background(K.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(K.line))
        .frame(maxWidth: .infinity)
    }

    /// Aufrufstapel, oberstes oben
    func stack(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Stapel").font(.ui(.footnote)).foregroundStyle(K.muted)
            if items.isEmpty {
                Text("Leer").font(.ui(.footnote)).foregroundStyle(K.muted)
            }
            ForEach(Array(items.enumerated().reversed()), id: \.offset) { k, it in
                Text(it).font(.code(.footnote, k == items.count - 1 ? .semibold : .regular)).foregroundStyle(K.ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(k == items.count - 1 ? color.opacity(0.14) : K.sunk, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(10)
        .frame(width: 120, alignment: .topLeading)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(K.line))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(items.isEmpty ? "Stapel leer" : "Stapel, oben \(items.last ?? ""): \(items.reversed().joined(separator: ", "))")
    }

    @ViewBuilder func askPanel(_ a: LessonStep.FrameAsk) -> some View {
        let T = S.stepS
        let done = T.answered.contains(T.frame)
        VStack(alignment: .leading, spacing: 10) {
            Text("Frage").font(.ui(.footnote)).foregroundStyle(color)
            Text("Welchen Wert hat \(a.variable) jetzt?").font(.ui(.headline, .semibold)).fixedSize(horizontal: false, vertical: true)
            Flow(spacing: 8) {
                ForEach(a.options, id: \.self) { o in
                    ChoicePill(text: o, right: done && o == a.answer, wrong: !done && T.missPick == o) {
                        S.stepS.pick(o, step)
                        Haptic.result(S.stepS.answered.contains(S.stepS.frame))
                    }
                    .disabled(done)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
        if !done && T.missPick != nil {
            MissPanel(text: "Noch nicht – rechne die Zeile nach.")
        }
        if T.canReveal(step) {
            Button("Lösung zeigen") {
                Haptic.tap()
                withAnimation(.easeOut(duration: 0.15)) { S.reveal() }
            }
            .kButton(.outline, small: true, full: false)
        }
        if done {
            OkPanel {
                Text("✓ \(a.variable) = \(a.answer)").font(.code(.callout, .semibold)).foregroundStyle(K.ok)
                if let why = a.why { FbText(why) }
            }
        }
    }
}

// MARK: gitgraph – Git-Graph

/// Zeichnet einen Git-Graphen: x = Position in `commits`, y = Spur. Kreise mit ID, Kanten zum Elter
/// (zwischen Spuren als Kurve), Branch-Etiketten als Pillen, der Branch von HEAD als „HEAD → name“.
struct GitGraphView: View {
    let graph: LessonStep.Graph
    let color: Color
    var compact = false

    private var layout: GitLayout { GitLayout(graph) }
    private var labelW: CGFloat { compact ? 0 : 58 }
    private var rowH: CGFloat { compact ? 52 : 74 }
    private var topPad: CGFloat { compact ? 22 : 28 }
    var height: CGFloat { topPad + CGFloat(max(layout.lanes.count, 1)) * rowH }

    func laneColor(_ row: Int) -> Color {
        let palette: [Color] = [color, K.warn, K.path("web"), K.path("db"), K.path("tools")]
        return palette[row % palette.count]
    }

    var body: some View {
        Canvas { ctx, size in
            let L = layout
            let n = max(graph.commits.count, 1)
            let colW = min(compact ? 48 : 64, max(26, (size.width - labelW - 16) / CGFloat(n)))
            let r = min(compact ? 10 : 13, colW * 0.36)
            func pt(_ id: String) -> CGPoint? {
                guard let c = L.col[id], let row = L.row[id] else { return nil }
                return CGPoint(x: labelW + 8 + colW * (CGFloat(c) + 0.5), y: topPad + rowH * (CGFloat(row) + 0.5))
            }
            // Spuren-Namen links
            if !compact {
                for (k, lane) in L.lanes.enumerated() {
                    let t = ctx.resolve(Text(lane).font(.diagram(11.5, .medium)).foregroundColor(laneColor(k)))
                    ctx.draw(t, at: CGPoint(x: 6, y: topPad + rowH * (CGFloat(k) + 0.5)), anchor: .leading)
                }
            }
            // Kanten zum Elter
            for c in graph.commits {
                guard let to = pt(c.id) else { continue }
                for parent in c.parents {
                    guard let from = pt(parent) else { continue }
                    var p = Path()
                    p.move(to: from)
                    if abs(from.y - to.y) < 0.5 {
                        p.addLine(to: to)
                    } else {
                        let mx = (from.x + to.x) / 2
                        p.addCurve(to: to, control1: CGPoint(x: mx, y: from.y), control2: CGPoint(x: mx, y: to.y))
                    }
                    ctx.stroke(p, with: .color(laneColor(L.row[c.id] ?? 0).opacity(0.8)), style: StrokeStyle(lineWidth: compact ? 1.6 : 2, lineCap: .round))
                }
            }
            // Commits
            let head = GitLayout.head(graph)
            for c in graph.commits {
                guard let p = pt(c.id) else { continue }
                let lc = laneColor(L.row[c.id] ?? 0)
                let circle = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.fill(circle, with: .color(head.commit == c.id ? lc.opacity(0.2) : K.surface))
                ctx.stroke(circle, with: .color(lc), lineWidth: head.commit == c.id ? 2.5 : 1.8)
                let id = ctx.resolve(Text(c.id).font(.diagram(compact ? 9.5 : 11, .semibold)).foregroundColor(K.ink))
                ctx.draw(id, at: p, anchor: .center)
                if let m = c.msg, !compact {
                    let t = ctx.resolve(Text(m).font(.diagram(10.5)).foregroundColor(K.muted))
                    ctx.draw(t, at: CGPoint(x: p.x, y: p.y + r + 3), anchor: .top)
                }
            }
            // Branch-Etiketten über dem Commit, nebeneinander
            let refs = GitLayout.refs(graph)
            for (id, names) in refs {
                guard let p = pt(id) else { continue }
                var labels: [(String, Bool)] = names.map { ($0 == head.branch ? "HEAD → \($0)" : $0, $0 == head.branch) }
                if head.branch == nil && head.commit == id { labels.insert(("HEAD", true), at: 0) }
                let fs: CGFloat = compact ? 9.5 : 11
                let resolved = labels.map { l in
                    ctx.resolve(Text(l.0).font(.diagram(fs, l.1 ? .semibold : .medium)).foregroundColor(l.1 ? K.bg : K.ink))
                }
                let sizes = resolved.map { $0.measure(in: CGSize(width: 200, height: 30)) }
                let total = sizes.reduce(0) { $0 + $1.width + 8 } + CGFloat(max(sizes.count - 1, 0)) * 3
                var x = p.x - total / 2
                let y = p.y - r - 4
                for (k, t) in resolved.enumerated() {
                    let sz = sizes[k]
                    let box = CGRect(x: x, y: y - sz.height - 3, width: sz.width + 8, height: sz.height + 3)
                    let pill = Path(roundedRect: box, cornerRadius: box.height / 2)
                    if labels[k].1 {
                        ctx.fill(pill, with: .color(K.ink))
                    } else {
                        ctx.fill(pill, with: .color(K.surface))
                        ctx.stroke(pill, with: .color(laneColor(L.row[id] ?? 0)), lineWidth: 1)
                    }
                    ctx.draw(t, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
                    x += box.width + 3
                }
            }
            // HEAD direkt auf einem Commit ohne Branch
            if head.branch == nil, let id = head.commit, refs[id] == nil, let p = pt(id) {
                let t = ctx.resolve(Text("HEAD").font(.diagram(compact ? 9 : 10.5, .semibold)).foregroundColor(K.bg))
                let sz = t.measure(in: CGSize(width: 200, height: 30))
                let box = CGRect(x: p.x - sz.width / 2 - 4, y: p.y - r - 7 - sz.height, width: sz.width + 8, height: sz.height + 3)
                ctx.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(K.ink))
                ctx.draw(t, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GitLayout.describe(graph))
    }
}

/// Befehle als Monospace-Block mit „$ “ davor
struct CommandBlock: View {
    let commands: [String]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(commands.enumerated()), id: \.offset) { _, c in
                    Text("$ ").font(.code(.callout)).foregroundStyle(K.muted) + Text(c).font(.code(.callout)).foregroundStyle(K.ink)
                }
            }
            .fixedSize()
            .padding(.horizontal, 14).padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.codeBg, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(K.line))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Befehle: \(commands.joined(separator: ", "))")
    }
}

/// Schritt „gitgraph“: mit `options` eine Vorhersage (Karte wählen, prüfen), sonst „Ausführen“ zeigt `after`.
struct GitgraphStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    var body: some View {
        let G = S.gitS
        let options = step.graphOptions ?? []
        StepHeader(tag: "Entdecken · Git-Graph", step: step, color: color)
        Text(options.isEmpty ? (G.executed ? "Nachher" : "Vorher") : "Vorher").font(.ui(.footnote, .medium)).foregroundStyle(K.muted)
        Group {
            if let after = step.after, options.isEmpty, G.executed {
                GitGraphView(graph: after, color: color).id("after")
            } else if let before = step.before {
                GitGraphView(graph: before, color: color).id("before")
            }
        }
        .padding(.vertical, 8)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
        .transition(.opacity)
        CommandBlock(commands: step.commands ?? [])
        if !options.isEmpty {
            Text((G.solved ? "Richtig vorhergesagt" : "Welcher Graph entsteht? Wähle eine Karte.").sentenceCased).font(.ui(.footnote)).foregroundStyle(K.muted)
            VStack(spacing: 10) {
                ForEach(Array(G.order.enumerated()), id: \.element) { k, id in
                    if let o = options.first(where: { $0.id == id }) { card(k, o) }
                }
            }
        }
        if let note = step.note { Note(text: note) }
    }

    func card(_ k: Int, _ o: LessonStep.GraphOption) -> some View {
        let G = S.gitS
        let selected = G.pick == o.id && !G.solved
        let right = G.solved && o.id == step.graphAnswer
        let wrong = G.wrong.contains(o.id)
        let letter = ["A", "B", "C", "D", "E", "F"][safe: k] ?? "\(k + 1)"
        let value: String = right ? "richtig" : wrong ? "falsch" + (o.why.map { ". " + $0 } ?? "") : ""
        return Button {
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.12)) { S.gitS.choose(o.id) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Option \(letter)").font(.ui(.footnote, .medium)).foregroundStyle(K.muted)
                    Spacer()
                    if right { Mark(ok: true) }
                    if wrong { Mark(ok: false) }
                }
                GitGraphView(graph: o.graph, color: color, compact: true)
                if wrong, let why = o.why {
                    Text(Inline.render(why)).font(.ui(.callout)).foregroundStyle(K.ink2)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(right ? K.okSoft : wrong ? K.badSoft : K.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(right ? K.ok : wrong ? K.bad : selected ? K.ink : K.line2, lineWidth: right || wrong || selected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(G.solved || wrong)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Option \(letter): \(GitLayout.describe(o.graph))")
        .accessibilityValue(value)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

// MARK: sequence – Ablaufdiagramm

/// Schritt „sequence“: Nachrichten aus dem Vorrat der Reihe nach auf die Plätze legen.
struct SequenceStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color
    @Environment(DragDrop.self) private var dnd

    private var actors: [LessonStep.Actor] { step.actors ?? [] }
    private var messages: [LessonStep.Message] { step.messages ?? [] }
    private func message(_ id: String?) -> LessonStep.Message? { messages.first { $0.id == id } }
    private func label(_ actor: String) -> String { actors.first { $0.id == actor }?.label ?? actor }
    private func actorX(_ id: String, _ w: CGFloat) -> CGFloat {
        let i = actors.firstIndex { $0.id == id } ?? 0
        return w * (CGFloat(i) + 0.5) / CGFloat(max(actors.count, 1))
    }

    var body: some View {
        let Q = S.seqS
        StepHeader(tag: "Entdecken · Ablaufdiagramm", step: step, color: color)
        Text((Q.solved ? "Richtige Reihenfolge" : "Tippe die Nachrichten der Reihe nach an oder zieh sie auf einen Platz").sentenceCased)
            .font(.ui(.footnote)).foregroundStyle(K.muted)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(actors, id: \.id) { a in
                    Text(a.label).font(.ui(.callout, .semibold)).foregroundStyle(K.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 6).padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background(K.sunk, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(K.line2))
                }
            }
            .padding(.horizontal, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Beteiligte: \(actors.map(\.label).joined(separator: ", "))")
            ForEach(Array(Q.slots.enumerated()), id: \.offset) { i, id in
                slot(i, id)
                    .dropTarget("slot:\(i)", corner: 8, color: color) { src in slotAccepts(i, src) }
            }
            lifelines.frame(height: 14)
        }
        .padding(.vertical, 10)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
        if let miss = Q.missText, !Q.solved { MissPanel(text: miss + " Die übrigen liegen wieder im Vorrat.") }
        // Beim Ziehen bleibt der Vorrat als Ziel sichtbar, auch wenn er leer ist
        if !Q.pool.isEmpty || dnd.dragging {
            VStack(alignment: .leading, spacing: 8) {
                Text("Vorrat").font(.ui(.footnote)).foregroundStyle(K.muted)
                if Q.pool.isEmpty {
                    Text("Hier ablegen, um eine Nachricht zurückzulegen").font(.ui(.footnote)).foregroundStyle(K.muted)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                Flow(spacing: 8) {
                    ForEach(Q.pool, id: \.self) { id in
                        if let m = message(id) { tile(m) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .dropTarget("pool", corner: 10, color: color) { src in
                guard let id = Self.messageId(src) else { return false }
                return !S.seqS.solved && S.seqS.slots.contains(id) && !S.seqS.fixed.contains(id)
            }
        }
        if let note = step.note { Note(text: note) }
    }

    static func messageId(_ src: String) -> String? { src.hasPrefix("msg:") ? String(src.dropFirst(4)) : nil }

    /// Platz `i` nimmt eine gezogene Nachricht an: nicht fix, nicht gelöst, nicht die Nachricht selbst
    func slotAccepts(_ i: Int, _ src: String) -> Bool {
        let Q = S.seqS
        guard let id = Self.messageId(src), !Q.solved, let s = Q.slots[safe: i] else { return false }
        if let s, Q.fixed.contains(s) || s == id { return false }
        return true
    }

    /// Ablage einer Nachricht: auf einen Platz oder zurück in den Vorrat
    func dropMessage(_ id: String, on target: String) {
        if target == "pool" { S.seqS.dropToPool(id) }
        else if let k = Int(target.dropFirst(5)) { S.seqS.drop(id, onSlot: k) }
    }

    /// Senkrechte Lebenslinien
    var lifelines: some View {
        Canvas { ctx, size in
            for a in actors {
                let x = actorX(a.id, size.width - 16) + 8
                var p = Path(); p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(p, with: .color(K.line2), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder func slot(_ i: Int, _ id: String?) -> some View {
        let Q = S.seqS
        let isFixed = id.map { Q.fixed.contains($0) } ?? false
        let wrongFrom = Q.correctPrefix.map { i >= $0 } ?? false
        if let m = message(id) {
            Button {
                guard dnd.tapAllowed else { return }
                Haptic.tap()
                withAnimation(.easeOut(duration: 0.15)) { S.seqS.remove(at: i) }
            } label: {
                arrowRow(i, m, fixed: isFixed)
            }
            .buttonStyle(.plain)
            .disabled(Q.solved || isFixed)
            .dragSource("msg:\(m.id)", label: m.text, enabled: !Q.solved && !isFixed) { target in dropMessage(m.id, on: target) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Nachricht \(i + 1): \(m.text), \(label(m.from)) an \(label(m.to))")
            .accessibilityValue(isFixed ? "fest" : Q.solved ? "richtig" : "")
            .accessibilityHint(isFixed || Q.solved ? "" : "Legt sie zurück in den Vorrat")
        } else {
            ZStack {
                lifelines
                HStack(spacing: 8) {
                    Text("\(i + 1)").font(.code(.footnote, .medium)).foregroundStyle(wrongFrom ? K.bad : K.muted).monospacedDigit()
                    Text("Freier Platz").font(.ui(.footnote)).foregroundStyle(K.muted)
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(K.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(wrongFrom ? K.bad : K.line2, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .padding(.horizontal, 10).padding(.vertical, 6)
            }
            .frame(height: 54)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Platz \(i + 1), frei")
        }
    }

    /// Waagerechter Pfeil von `from` nach `to`, Text darüber, Nummer links
    func arrowRow(_ i: Int, _ m: LessonStep.Message, fixed: Bool) -> some View {
        let solved = S.seqS.solved
        let tint: Color = solved ? K.ok : fixed ? K.muted : color
        return GeometryReader { g in
            let w = g.size.width - 16
            let xf = actorX(m.from, w) + 8, xt = actorX(m.to, w) + 8
            let y = g.size.height * 0.72
            ZStack(alignment: .topLeading) {
                lifelines
                Canvas { ctx, _ in
                    var p = Path(); p.move(to: CGPoint(x: xf, y: y)); p.addLine(to: CGPoint(x: xt, y: y))
                    ctx.stroke(p, with: .color(tint), lineWidth: 2)
                    let dir: CGFloat = xt >= xf ? 1 : -1
                    var head = Path()
                    head.move(to: CGPoint(x: xt, y: y))
                    head.addLine(to: CGPoint(x: xt - dir * 9, y: y - 5))
                    head.addLine(to: CGPoint(x: xt - dir * 9, y: y + 5))
                    head.closeSubpath()
                    ctx.fill(head, with: .color(tint))
                }
                Text(m.text).font(.ui(.callout, .medium)).foregroundStyle(K.ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: max(abs(xt - xf) - 8, min(180, g.size.width - 40)))
                    .position(x: min(max((xf + xt) / 2, 90), g.size.width - 90), y: y - 15)
                HStack(spacing: 3) {
                    Text("\(i + 1)").font(.code(.footnote, .semibold)).foregroundStyle(tint).monospacedDigit()
                    if fixed { Image(systemName: "lock.fill").font(.system(size: 8)).foregroundStyle(K.faint) }
                    if solved { Mark(ok: true) }
                }
                .padding(.leading, 6).padding(.top, 4)
            }
        }
        .frame(height: 54)
        .contentShape(Rectangle())
    }

    func tile(_ m: LessonStep.Message) -> some View {
        Button {
            guard dnd.tapAllowed else { return }
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.15)) { S.seqS.place(m.id) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(m.text).font(.ui(.body)).foregroundStyle(K.ink).multilineTextAlignment(.leading)
                Text("\(label(m.from)) → \(label(m.to))").font(.code(.footnote)).foregroundStyle(K.muted)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(K.surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(K.line2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(m.text), \(label(m.from)) an \(label(m.to))")
        .accessibilityHint("Legt die Nachricht auf den nächsten freien Platz")
        .accessibilityAddTraits(.isButton)
        .dragSource("msg:\(m.id)", label: m.text, enabled: !S.seqS.solved) { target in dropMessage(m.id, on: target) }
    }
}

// MARK: estimate – Schätzen

/// Schritt „estimate“: Wert mit Regler und −/+ einstellen, prüfen: im Fenster richtig, sonst zu hoch oder zu niedrig.
struct EstimateStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    private func text(_ v: Double) -> String {
        let n = EstimateState.format(v, step)
        guard let u = step.unit, !u.isEmpty else { return n }
        return "\(n) \(u)"
    }

    var body: some View {
        let E = S.estS
        StepHeader(tag: "Entdecken · Schätzen", step: step, color: color)
        if let p = step.prompt {
            Text(p).font(.ui(.headline, .semibold)).fixedSize(horizontal: false, vertical: true)
        }
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(EstimateState.format(E.value, step)).font(.mono(30, .medium)).monospacedDigit()
                    .foregroundStyle(E.solved ? K.ok : K.ink)
                    .contentTransition(.numericText())
                if let u = step.unit { Text(u).font(.ui(.body)).foregroundStyle(K.muted) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Dein Wert: \(text(E.value))")
            HStack(spacing: 10) {
                nudge("minus", "Weniger", up: false)
                Slider(value: Binding(get: { EstimateState.fraction(S.estS.value, step) },
                                      set: { S.estS.set(EstimateState.value(atFraction: $0, step), step) }),
                       in: 0...1)
                    .tint(color)
                    .disabled(E.solved)
                    .accessibilityLabel(step.prompt ?? "Schätzwert")
                    .accessibilityValue(text(E.value))
                    .accessibilityAdjustableAction { dir in
                        switch dir {
                        case .increment: S.estS.set(EstimateState.nudge(S.estS.value, up: true, step), step)
                        case .decrement: S.estS.set(EstimateState.nudge(S.estS.value, up: false, step), step)
                        @unknown default: break
                        }
                    }
                nudge("plus", "Mehr", up: true)
            }
            HStack {
                Text(text(EstimateState.lower(step)))
                Spacer()
                if EstimateState.isLog(step) { Text("Logarithmisch") }
                Spacer()
                Text(text(EstimateState.upper(step)))
            }
            .font(.code(.footnote)).foregroundStyle(K.muted)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Von \(text(EstimateState.lower(step))) bis \(text(EstimateState.upper(step)))")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
        if E.solved, let a = step.estAnswer {
            OkPanel {
                Text("✓ Genau: \(text(a))").font(.code(.callout, .semibold)).foregroundStyle(K.ok)
            }
        } else if let r = E.result {
            MissPanel(text: r == .high ? "Zu hoch" : "Zu niedrig")
        }
        if let note = step.note { Note(text: note) }
    }

    func nudge(_ icon: String, _ label: String, up: Bool) -> some View {
        let v = S.estS.value
        let enabled = !S.estS.solved && (up ? v < EstimateState.upper(step) : v > EstimateState.lower(step))
        return Button {
            Haptic.tap()
            withAnimation(.snappy) { S.estS.set(EstimateState.nudge(S.estS.value, up: up, step), step) }
        } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(enabled ? K.ink : K.faint)
                .frame(width: 36, height: 32)
                .background(K.sunk, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}
