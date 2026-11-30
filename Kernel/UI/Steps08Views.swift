import SwiftUI
import UIKit

// Lektionsschritte ab 0.8.0: buckets, terminal, packet, sim.
// Logik in Model/Steps08.swift; Fuß mit „Prüfen“, „Lösung zeigen“ und „Weiter“ in SessionView (foot08).

// MARK: buckets – in Kategorien sortieren

/// Schritt „buckets“: Element im Vorrat antippen (ausgewählt), dann einen Eimer antippen.
/// Ein Element im Eimer antippen legt es zurück in den Vorrat.
struct BucketsStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color
    @Environment(\.horizontalSizeClass) private var hsize
    @Environment(DragDrop.self) private var dnd

    private var buckets: [LessonStep.Bucket] { step.buckets ?? [] }
    private func item(_ id: String) -> LessonStep.BucketItem? { step.bucketItems?.first { $0.id == id } }

    var body: some View {
        let B = S.bucketS
        StepHeader(tag: "Entdecken · Kategorien", step: step, color: color)
        Text((B.solved ? "Alles richtig einsortiert" : B.sel != nil ? "Tippe den passenden Eimer an" : "Tippe ein Element an, dann einen Eimer, oder zieh es hinein").sentenceCased)
            .font(.ui(.footnote)).foregroundStyle(K.muted)
        // Zwei Eimer nebeneinander, drei oder vier auf schmalen Bildschirmen untereinander
        if buckets.count <= 2 || hsize == .regular {
            HStack(alignment: .top, spacing: 10) {
                ForEach(buckets, id: \.id) { b in bucketBox(b) }
            }
        } else {
            VStack(spacing: 10) {
                ForEach(buckets, id: \.id) { b in bucketBox(b) }
            }
        }
        // Beim Ziehen bleibt der Vorrat als Ziel sichtbar, auch wenn er leer ist
        if !B.pool.isEmpty || dnd.dragging {
            VStack(alignment: .leading, spacing: 8) {
                Text("Vorrat").font(.ui(.footnote)).foregroundStyle(K.muted)
                if B.pool.isEmpty {
                    Text("Hier ablegen, um ein Element zurückzulegen").font(.ui(.footnote)).foregroundStyle(K.muted)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                // Zwei Spalten: lange Texte brechen um, statt über den Rand zu laufen
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 8) {
                    ForEach(B.pool, id: \.self) { id in
                        if let it = item(id) { tile(it) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .dropTarget("pool", corner: 10, color: color) { src in
                let id = String(src.dropFirst(5))
                return src.hasPrefix("item:") && !S.bucketS.solved && S.bucketS.placed[id] != nil && !S.bucketS.locked.contains(id)
            }
        }
        if !B.wrong.isEmpty && !B.solved {
            let total = (step.bucketItems ?? []).count
            let lines = B.wrong.compactMap { item($0) }.map { "✗ \($0.text): \(BucketsState.why($0))" }
            MissPanel(text: (["\(total - B.wrong.count) von \(total) liegen richtig. Die falschen sind zurück im Vorrat."] + lines)
                .joined(separator: "\n"))
        }
        if B.revealed {
            let whys = (step.bucketItems ?? []).filter { $0.why != nil }
            if !whys.isEmpty {
                OkPanel {
                    ForEach(whys, id: \.id) { it in
                        Text("\(it.text): \(it.why ?? "")").font(.ui(.body)).foregroundStyle(K.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        if let note = step.note { Note(text: note) }
    }

    func bucketBox(_ b: LessonStep.Bucket) -> some View {
        let B = S.bucketS
        let inside = B.items(in: b.id, step)
        let target = B.sel != nil && !B.solved
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                guard dnd.tapAllowed else { return }
                Haptic.tap()
                withAnimation(.easeOut(duration: 0.15)) { S.bucketS.tapBucket(b.id) }
            } label: {
                HStack {
                    Text(b.label).font(.ui(.body, .semibold)).foregroundStyle(K.ink)
                    Spacer(minLength: 4)
                    if target { Image(systemName: "tray.and.arrow.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(color) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!target)
            .accessibilityLabel("Eimer \(b.label)")
            .accessibilityValue(inside.isEmpty ? "Leer" : "\(inside.count) Elemente")
            .accessibilityHint(target ? "Legt das ausgewählte Element hinein" : "Erst ein Element im Vorrat auswählen")
            Hairline()
            if inside.isEmpty {
                Text((target ? "Hier ablegen" : "Leer").sentenceCased).font(.ui(.footnote)).foregroundStyle(K.muted)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            } else {
                VStack(spacing: 6) {
                    ForEach(inside, id: \.id) { it in tile(it) }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(target ? color : K.line2, style: StrokeStyle(lineWidth: target ? 2 : 1, dash: target ? [5, 3] : []))
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        // Die ganze Fläche nimmt das ausgewählte Element an; Kacheln darin bleiben eigene Knöpfe
        .onTapGesture {
            guard target, dnd.tapAllowed else { return }
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.15)) { S.bucketS.tapBucket(b.id) }
        }
        .dropTarget("bucket:\(b.id)", corner: 12, color: color) { src in
            let id = String(src.dropFirst(5))
            return src.hasPrefix("item:") && !S.bucketS.solved && S.bucketS.placed[id] != b.id && !S.bucketS.locked.contains(id)
        }
        .accessibilityElement(children: .contain)
    }

    func tile(_ it: LessonStep.BucketItem) -> some View {
        let B = S.bucketS
        let selected = B.sel == it.id
        let right = B.locked.contains(it.id)
        let wrong = B.wrong.contains(it.id)
        let inBucket = B.placed[it.id] != nil
        return Button {
            guard dnd.tapAllowed else { return }
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.15)) { S.bucketS.tapItem(it.id) }
        } label: {
            HStack(spacing: 6) {
                Text(it.text).font(.ui(.body)).foregroundStyle(K.ink).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if right { Mark(ok: true) }
                if wrong { Mark(ok: false) }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .background(right ? K.okSoft : wrong ? K.badSoft : selected ? color.opacity(0.14) : K.bg, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(right ? K.ok : wrong ? K.bad : selected ? color : K.line2, lineWidth: right || wrong || selected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(B.solved || right)
        .accessibilityLabel(it.text)
        .accessibilityValue([right ? "richtig" : wrong ? "falsch, \(BucketsState.why(it))" : "",
                             selected ? "ausgewählt" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint(right ? "" : inBucket ? "Legt es zurück in den Vorrat" : "Auswählen, danach einen Eimer antippen")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .dragSource("item:\(it.id)", label: it.text, enabled: !B.solved && !right) { target in
            if target == "pool" { S.bucketS.dropToPool(it.id) }
            else if target.hasPrefix("bucket:") { S.bucketS.dropItem(it.id, on: String(target.dropFirst(7))) }
        }
    }
}

// MARK: terminal – Mini-Terminal

/// Farben des Terminals: auch im hellen Modus dunkel
enum TermColor {
    static let bg = Color(uiColor: UIColor(hex: 0x0E1116))
    static let line = Color(uiColor: UIColor(hex: 0x262B34))
    static let ink = Color(uiColor: UIColor(hex: 0xE7E9EE))
    static let muted = Color(uiColor: UIColor(hex: 0x8C93A1))
    static let prompt = Color(uiColor: UIColor(hex: 0x4BBE7E))
    static let bad = Color(uiColor: UIColor(hex: 0xF0676E))
}

/// Dunkles Terminalfeld: Monospace, waagerecht scrollbar statt Umbruch; `lang` als Etikett oben rechts
struct TerminalPanel<Content: View>: View {
    let lang: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(TermColor.line).frame(width: 7, height: 7) }
                Spacer()
                if let lang, !lang.isEmpty {
                    Text(lang).font(.code(.footnote, .medium)).foregroundStyle(TermColor.muted)
                        .accessibilityLabel("Sprache \(lang)")
                }
            }
            .padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) { content }
                    .padding(.horizontal, 12).padding(.bottom, 12).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TermColor.bg, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(TermColor.line))
        .environment(\.colorScheme, .dark)
    }
}

/// Ausgabe eines Befehls, Zeile für Zeile ohne Umbruch
struct TermOutput: View {
    let text: String
    var color = TermColor.ink
    var body: some View {
        ForEach(Array(Steps07.lines(text).enumerated()), id: \.offset) { _, l in
            Text(l.isEmpty ? " " : l).font(.code(.footnote)).foregroundStyle(color).fixedSize()
        }
    }
}

/// Schritt „terminal“: Befehl antippen = ausführen. Der richtige wandert mit Ausgabe in den Verlauf,
/// ein falscher zeigt seine Ausgabe in einem Kasten darunter und wird ausgegraut.
struct TerminalStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    private var prompt: String { (step.prompt?.isEmpty == false ? step.prompt : nil) ?? "$" }
    private var turns: [LessonStep.Turn] { step.turns ?? [] }

    var body: some View {
        let T = S.termS
        let done = T.done(step)
        StepHeader(tag: "Entdecken · Terminal", step: step, color: color)
        if let intro = step.intro {
            Text(Inline.render(intro)).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
        }
        TerminalPanel(lang: step.lang) {
            ForEach(Array(T.history(step).enumerated()), id: \.offset) { _, h in
                VStack(alignment: .leading, spacing: 2) {
                    (Text(prompt + " ").foregroundStyle(TermColor.prompt) + Text(h.option.cmd).foregroundStyle(TermColor.ink))
                        .font(.code(.footnote, .medium)).fixedSize()
                    TermOutput(text: h.option.out)
                    if let a = h.turn.after {
                        Text("# " + a).font(.code(.footnote)).foregroundStyle(TermColor.muted).fixedSize()
                    }
                }
                .padding(.bottom, 6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(historyLabel(h.option, after: h.turn.after))
            }
            if !done {
                HStack(spacing: 0) {
                    Text(prompt + " ").font(.code(.footnote, .medium)).foregroundStyle(TermColor.prompt)
                    Rectangle().fill(TermColor.ink.opacity(0.7)).frame(width: 7, height: 14)
                }
                .accessibilityLabel("Eingabe wartet")
            }
        }
        if let t = turns[safe: T.turn] {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Aufgabe").font(.ui(.footnote)).foregroundStyle(color)
                    Spacer()
                    if turns.count > 1 {
                        Text("\(T.turn + 1)/\(turns.count)").font(.code(.footnote)).foregroundStyle(K.muted).monospacedDigit()
                            .accessibilityLabel("Aufgabe \(T.turn + 1) von \(turns.count)")
                    }
                }
                Text(Inline.render(t.task)).font(.ui(.headline, .semibold)).fixedSize(horizontal: false, vertical: true)
                Text("Tippe einen Befehl an, um ihn auszuführen").font(.ui(.footnote)).foregroundStyle(K.muted)
                VStack(spacing: 8) {
                    ForEach(T.order[safe: T.turn] ?? [], id: \.self) { cmd in option(cmd) }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
            if let w = T.wrongOption(step) { wrongBox(w) }
        }
        if let note = step.note { Note(text: note) }
    }

    private func historyLabel(_ o: LessonStep.TermOption, after: String?) -> String {
        var s = "Befehl \(o.cmd). Ausgabe: \(o.out.isEmpty ? "keine" : o.out)"
        if let after { s += ". Kommentar: \(after)" }
        return s
    }

    func option(_ cmd: String) -> some View {
        let tried = S.termS.tried.contains(cmd)
        return Button {
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.15)) { S.termS.run(cmd, step) }
            Haptic.result(S.termS.lastWrong != cmd)
        } label: {
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    (Text(prompt + " ").foregroundStyle(K.muted) + Text(cmd).foregroundStyle(tried ? K.muted : K.ink))
                        .font(.code(.callout)).strikethrough(tried, color: K.faint).fixedSize()
                }
                if tried { Mark(ok: false) }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tried ? K.sunk : K.surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tried ? K.line : K.line2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(tried)
        .accessibilityLabel("Befehl \(cmd)")
        .accessibilityValue(tried ? "schon probiert, hilft nicht weiter" : "")
        .accessibilityHint(tried ? "" : "Führt den Befehl aus")
    }

    /// Kasten unter den Optionen: Ausgabe des falschen Befehls, ✗ und `why`
    func wrongBox(_ o: LessonStep.TermOption) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Mark(ok: false)
                Text("Nicht der beste Befehl hier").font(.ui(.body, .semibold)).foregroundStyle(K.ink)
            }
            TerminalPanel(lang: nil) {
                (Text(prompt + " ").foregroundStyle(TermColor.prompt) + Text(o.cmd).foregroundStyle(TermColor.ink))
                    .font(.code(.footnote, .medium)).fixedSize()
                if o.out.isEmpty {
                    Text("(keine Ausgabe)").font(.code(.footnote)).foregroundStyle(TermColor.muted).fixedSize()
                } else {
                    TermOutput(text: o.out)
                }
            }
            FbText(TerminalState.why(o))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.badSoft, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Falsch: \(o.cmd). Ausgabe: \(o.out.isEmpty ? "keine" : o.out). \(TerminalState.why(o))")
    }
}

// MARK: packet – Paket zerlegen

/// Schritt „packet“: Kopf eines Pakets als Raster; zu jeder Frage das passende Feld antippen.
struct PacketStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    private let rowH: CGFloat = 46
    private var layout: PacketLayout? { PacketLayout(step) }
    private var asks: [LessonStep.PacketAsk] { step.asks ?? [] }
    private func field(_ id: String) -> LessonStep.PacketField? { step.fields?.first { $0.id == id } }

    var body: some View {
        let P = S.packetS
        let done = P.done(step)
        StepHeader(tag: "Entdecken · Paket zerlegen", step: step, color: color)
        if let a = asks[safe: P.ask] {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Frage").font(.ui(.footnote)).foregroundStyle(color)
                    Spacer()
                    if asks.count > 1 {
                        Text("\(P.ask + 1)/\(asks.count)").font(.code(.footnote)).foregroundStyle(K.muted).monospacedDigit()
                            .accessibilityLabel("Frage \(P.ask + 1) von \(asks.count)")
                    }
                }
                Text(Inline.render(a.q)).font(.ui(.headline, .semibold)).fixedSize(horizontal: false, vertical: true)
                Text("Tippe das passende Feld an").font(.ui(.footnote)).foregroundStyle(K.muted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
        } else {
            Text("Alle Fragen beantwortet · tippe ein Feld an, um mehr zu sehen").font(.ui(.footnote)).foregroundStyle(K.muted)
        }
        if let layout { grid(layout) }
        if let m = P.missText(step), !done {
            MissPanel(text: "✗ " + m)
        } else if P.miss == nil, let r = P.lastRight, let a = asks[safe: r], P.inspect == nil {
            OkPanel {
                Text("✓ \(field(a.answer)?.label ?? a.answer)").font(.code(.callout, .semibold)).foregroundStyle(K.ok)
                if let why = a.why { FbText(why) }
            }
        }
        if done, let id = P.inspect, let f = field(id) {
            VStack(alignment: .leading, spacing: 6) {
                Text(f.label).font(.ui(.body, .semibold)).foregroundStyle(K.ink)
                if let v = f.value { Text(v).font(.code(.callout)).foregroundStyle(K.ink2) }
                Text("\(f.span) \(step.unit ?? "Spalten")").font(.code(.footnote)).foregroundStyle(K.muted)
                if let n = f.note { FbText(n) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(color))
            .accessibilityElement(children: .combine)
        }
        if let note = step.note { Note(text: note) }
    }

    /// Höhe des Rasters: eine Zeile je Rasterzeile, mehrzeilige Felder entsprechend höher
    private func height(_ l: PacketLayout) -> CGFloat {
        l.lines.reduce(0) { h, line in
            switch line {
            case .row: return h + rowH
            case let .block(_, rows): return h + rowH * CGFloat(Swift.min(rows, 2))
            }
        }
    }

    func grid(_ l: PacketLayout) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let name = step.name {
                Text(name).font(.code(.callout, .semibold)).foregroundStyle(K.ink)
            }
            GeometryReader { g in
                let colW = g.size.width / CGFloat(l.width)
                VStack(alignment: .leading, spacing: 0) {
                    if let unit = step.unit, !unit.isEmpty { ruler(l.width, colW: colW, unit: unit) }
                    ForEach(Array(l.lines.enumerated()), id: \.offset) { _, line in
                        switch line {
                        case let .row(cells):
                            HStack(spacing: 0) {
                                ForEach(cells, id: \.field) { c in
                                    cell(c.field, width: colW * CGFloat(c.span), height: rowH)
                                }
                            }
                        case let .block(id, rows):
                            // Mehrzeilige Felder höchstens zwei Zeilen hoch, damit lange Adressen nicht das Raster sprengen
                            cell(id, width: colW * CGFloat(l.width), height: rowH * CGFloat(Swift.min(rows, 2)))
                        }
                    }
                }
            }
            .frame(height: height(l) + (step.unit?.isEmpty == false ? 18 : 0))
        }
        .padding(10)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
    }

    /// Lineal 0…width−1; bei mehr als 16 Spalten nur jede 4. Zahl
    func ruler(_ width: Int, colW: CGFloat, unit: String) -> some View {
        let every = width > 16 ? 4 : 1
        return ZStack(alignment: .topLeading) {
            ForEach(Array(stride(from: 0, to: width, by: every)), id: \.self) { i in
                Text("\(i)").font(.code(.footnote)).foregroundStyle(K.muted).monospacedDigit()
                    .frame(width: colW * CGFloat(every), alignment: .leading)
                    .offset(x: colW * CGFloat(i) + 2)
            }
        }
        .frame(height: 18, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Skala von 0 bis \(width - 1) \(unit)")
    }

    func cell(_ id: String, width: CGFloat, height: CGFloat) -> some View {
        let P = S.packetS
        let f = field(id)
        let label = f?.label ?? id
        let shown = P.labelShown(id, step)
        let right = P.found.contains(id)
        let wrong = P.miss == id && !P.done(step)
        let inspected = P.inspect == id && P.done(step)
        // Grob: passt der Name in die Breite? Sonst Kürzel (bis 4 Zeichen)
        let fits = CGFloat(label.count) * 6.6 + 14 <= width
        let title = shown ? (fits ? label : PacketLayout.short(label)) : ""
        let unit = step.unit ?? ""
        return Button {
            Haptic.tap()
            let wasAsk = P.ask
            withAnimation(.easeOut(duration: 0.15)) { S.packetS.tap(id, step) }
            if !P.done(step) { Haptic.result(S.packetS.ask > wasAsk) }
        } label: {
            VStack(spacing: 1) {
                HStack(spacing: 3) {
                    if !title.isEmpty {
                        Text(title).font(.ui(.footnote, .medium)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    if right { Mark(ok: true) }
                    if wrong { Mark(ok: false) }
                }
                if let v = f?.value {
                    Text(v).font(.code(.footnote)).foregroundStyle(K.ink2).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .padding(.horizontal, 2)
            .frame(width: width, height: height)
            .background(right ? K.okSoft : wrong ? K.badSoft : inspected ? color.opacity(0.14) : K.bg)
            .overlay(Rectangle().strokeBorder(right ? K.ok : wrong ? K.bad : inspected ? color : K.line2, lineWidth: right || wrong || inspected ? 2 : 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shown ? "Feld \(label)" : "Feld")
        .accessibilityValue([f?.value.map { "Wert \($0)" } ?? "",
                             f.map { "\($0.span) \(unit.isEmpty ? "Spalten" : unit)" } ?? "",
                             right ? "richtig" : wrong ? "falsch" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(inspected ? .isSelected : [])
    }
}

// MARK: sim – Simulation

/// Schritt „sim“: Regler mit Rasten, Messwerte (mit `max` als Balken) und eine Frage dazu.
struct SimStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var values: [String] { step.control?.values ?? [] }
    private func valueText(_ i: Int) -> String {
        let v = values[safe: i] ?? ""
        guard let u = step.control?.unit, !u.isEmpty else { return v }
        return "\(v) \(u)"
    }

    var body: some View {
        let M = S.simS
        StepHeader(tag: "Entdecken · Simulation", step: step, color: color)
        VStack(alignment: .leading, spacing: 14) {
            control
            Hairline()
            ForEach(step.metrics ?? [], id: \.id) { m in metric(m) }
            if let t = M.snapshot(step)?.text {
                Text(Inline.render(t)).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
                    .id("text-\(M.idx)")
                    .transition(.opacity)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: M.idx)
        if let a = step.simAsk { askPanel(a) }
        if let note = step.note { Note(text: note) }
    }

    var control: some View {
        let M = S.simS
        let n = values.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(step.control?.label ?? "").font(.ui(.body)).foregroundStyle(K.muted)
                Spacer()
                Text(values[safe: M.idx] ?? "").font(.mono(24, .medium)).foregroundStyle(K.ink).monospacedDigit()
                if let u = step.control?.unit { Text(u).font(.ui(.body)).foregroundStyle(K.muted) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(step.control?.label ?? ""): \(valueText(M.idx))")
            HStack(spacing: 10) {
                nudge("minus", "Weniger", up: false)
                Slider(value: Binding(get: { Double(S.simS.idx) },
                                      set: { v in S.simS.set(Int(v.rounded()), step) }),
                       in: 0...Double(Swift.max(n - 1, 1)), step: 1)
                    .tint(color)
                    .accessibilityLabel(step.control?.label ?? "Regler")
                    .accessibilityValue(valueText(M.idx))
                nudge("plus", "Mehr", up: true)
            }
            // Rasten: bei bis zu 6 Werten alle beschriftet, sonst nur erster und letzter
            HStack(spacing: 0) {
                if n <= 6 {
                    ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                        Text(v).font(.code(.footnote, i == M.idx ? .semibold : .regular))
                            .foregroundStyle(i == M.idx ? K.ink : K.muted)
                        if i < n - 1 { Spacer(minLength: 4) }
                    }
                } else {
                    Text(values.first ?? "").font(.code(.footnote)).foregroundStyle(K.muted)
                    Spacer()
                    Text(values.last ?? "").font(.code(.footnote)).foregroundStyle(K.muted)
                }
            }
            .padding(.horizontal, 46)
            .accessibilityHidden(true)
        }
    }

    func nudge(_ icon: String, _ label: String, up: Bool) -> some View {
        let i = S.simS.idx
        let enabled = up ? i < values.count - 1 : i > 0
        return Button {
            Haptic.tap()
            S.simS.set(i + (up ? 1 : -1), step)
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

    func metric(_ m: LessonStep.SimMetric) -> some View {
        let v = S.simS.snapshot(step)?.values[m.id]
        let text = SimState.format(v, m)
        let frac = SimState.fraction(v, m)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(m.label).font(.ui(.body)).foregroundStyle(K.ink2)
                Spacer()
                Text(text).font(.code(.callout, .medium)).foregroundStyle(K.ink).monospacedDigit()
                    .contentTransition(.numericText())
            }
            if let frac {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(K.sunk)
                        Capsule().fill(color).frame(width: Swift.max(g.size.width * CGFloat(frac), frac > 0 ? 4 : 0))
                    }
                }
                .frame(height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(m.label)
        .accessibilityValue(frac.map { "\(text), \(Int(($0 * 100).rounded())) Prozent vom Höchstwert" } ?? text)
    }

    @ViewBuilder func askPanel(_ a: LessonStep.SimAsk) -> some View {
        let M = S.simS
        VStack(alignment: .leading, spacing: 10) {
            Text("Frage").font(.ui(.footnote)).foregroundStyle(color)
            Text(Inline.render(a.q)).font(.ui(.headline, .semibold)).fixedSize(horizontal: false, vertical: true)
            if let opts = a.options {
                Flow(spacing: 8) {
                    ForEach(opts, id: \.self) { o in
                        ChoicePill(text: o, right: M.solved && o == a.answer, wrong: M.wrong.contains(o), mono: false) {
                            S.simS.choose(o)
                        }
                        .overlay(Capsule().strokeBorder(M.pick == o && !M.solved ? K.ink : .clear, lineWidth: 2).allowsHitTesting(false))
                        .disabled(M.solved || M.wrong.contains(o))
                        .accessibilityAddTraits(M.pick == o ? .isSelected : [])
                    }
                }
            } else if !M.solved {
                Text("Stell den Regler auf die richtige Stelle und tipp „Prüfen“.").font(.ui(.body)).foregroundStyle(K.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
        if M.missed && !M.solved {
            MissPanel(text: "✗ Noch nicht – probier den Regler aus.")
        }
        if M.solved {
            OkPanel {
                Text(a.pick != nil ? "✓ richtig" : "✓ \(a.answer ?? "")").font(.code(.callout, .semibold)).foregroundStyle(K.ok)
                if let why = a.why { FbText(why) }
            }
        }
    }
}
