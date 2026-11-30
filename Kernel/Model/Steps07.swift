import Foundation

// Lektionsschritte ab App 0.7.0: fill, bugline, stepper, gitgraph, sequence, estimate.
// Erkunden-Schritte wie sort/match: nicht bewertet, beliebig viele Versuche, „Weiter“ erst, wenn gelöst.
// Nach `revealAfter` falschen „Prüfen“ gibt es „Lösung zeigen“.
// Die strenge Prüfung macht tools/validate-content.js; `playable` prüft nur, was Darstellung und Logik brauchen.
// Ein Schritt, der das nicht erfüllt, wird übersprungen wie ein unbekannter Typ.

enum Steps07 {
    static let types: Set<String> = ["fill", "bugline", "stepper", "gitgraph", "sequence", "estimate"]
    /// Ab so vielen falschen „Prüfen“ in einem Schritt (bei `stepper`: im selben Frame) erscheint „Lösung zeigen“
    static let revealAfter = 2

    /// Code in Zeilen; ein abschließender Zeilenumbruch erzeugt keine leere Zeile
    static func lines(_ code: String?) -> [String] {
        guard let code, !code.isEmpty else { return [] }
        var out = code.components(separatedBy: "\n")
        if out.count > 1, out.last == "" { out.removeLast() }
        return out
    }

    private static func unique(_ xs: [String]) -> Bool { Set(xs).count == xs.count }

    /// Gemischt, nie in der Ausgangsreihenfolge (ab zwei Einträgen)
    static func shuffledAway<T: Equatable>(_ xs: [T]) -> [T] {
        guard xs.count >= 2 else { return xs }
        for _ in 0..<50 {
            let p = xs.shuffled()
            if p != xs { return p }
        }
        return Array(xs.dropFirst()) + [xs[0]]
    }

    /// Kann die App den Schritt darstellen?
    static func playable(_ p: LessonStep) -> Bool {
        switch p.type {
        case "fill": return fillPlayable(p)
        case "bugline":
            let n = lines(p.code).count
            guard n >= 2, let a = p.bugLine else { return false }
            return a >= 1 && a <= n
        case "stepper": return stepperPlayable(p)
        case "gitgraph": return gitgraphPlayable(p)
        case "sequence": return sequencePlayable(p)
        case "estimate": return EstimateState.playable(p)
        default: return false
        }
    }

    private static func fillPlayable(_ p: LessonStep) -> Bool {
        let n = lines(p.code).count
        guard n >= 1, let blanks = p.blanks, !blanks.isEmpty, let tiles = p.tiles, unique(tiles) else { return false }
        let inCode = FillState.blankIds(FillState.parse(p.code ?? ""))
        let ids = blanks.map(\.id)
        // Jede Lücke genau einmal im Code, `blanks` deckt genau diese ab, jede Antwort liegt als Kachel bereit
        return unique(inCode) && unique(ids) && Set(inCode) == Set(ids) && blanks.allSatisfy { tiles.contains($0.answer) }
    }

    private static func stepperPlayable(_ p: LessonStep) -> Bool {
        guard let vars = p.vars, !vars.isEmpty, unique(vars), let frames = p.frames, frames.count >= 2 else { return false }
        let n = lines(p.code).count
        var asks = 0
        for f in frames {
            guard Set(f.values.keys) == Set(vars) else { return false }
            if n > 0 {
                guard let line = f.line, line >= 1, line <= n else { return false }
            }
            if let a = f.ask {
                guard vars.contains(a.variable), a.options.count >= 2, unique(a.options),
                      a.options.contains(a.answer), f.values[a.variable] == a.answer else { return false }
                asks += 1
            }
        }
        return asks >= 1
    }

    /// Commits mit eindeutigen IDs, Eltern stehen vorher, Branches und HEAD zeigen auf Vorhandenes
    static func graphValid(_ g: LessonStep.Graph) -> Bool {
        guard !g.commits.isEmpty else { return false }
        var seen = Set<String>()
        for c in g.commits {
            guard !c.id.isEmpty, !seen.contains(c.id), c.parents.count <= 2, c.parents.allSatisfy({ seen.contains($0) }) else { return false }
            seen.insert(c.id)
        }
        guard g.refs.values.allSatisfy({ seen.contains($0) }) else { return false }
        return g.refs[g.head] != nil || seen.contains(g.head)
    }

    private static func gitgraphPlayable(_ p: LessonStep) -> Bool {
        guard let before = p.before, graphValid(before), let cmds = p.commands, !cmds.isEmpty else { return false }
        if let opts = p.graphOptions {
            guard opts.count >= 2, unique(opts.map(\.id)), let a = p.graphAnswer, opts.contains(where: { $0.id == a }) else { return false }
            return opts.allSatisfy { graphValid($0.graph) }
        }
        guard let after = p.after else { return false }
        return graphValid(after)
    }

    private static func sequencePlayable(_ p: LessonStep) -> Bool {
        guard let actors = p.actors, actors.count >= 2, unique(actors.map(\.id)),
              let msgs = p.messages, msgs.count >= 2, unique(msgs.map(\.id)) else { return false }
        let ids = Set(actors.map(\.id))
        guard msgs.allSatisfy({ ids.contains($0.from) && ids.contains($0.to) && $0.from != $0.to }) else { return false }
        let fixed = p.fixed ?? []
        let mids = Set(msgs.map(\.id))
        return unique(fixed) && fixed.allSatisfy { mids.contains($0) } && fixed.count < msgs.count
    }
}

// MARK: fill – Code-Lücke

/// Teil einer Code-Zeile bei `fill`: Text oder Lücke
enum FillPart: Hashable {
    case text(String)
    case blank(String)
}

struct FillState: Hashable {
    /// Lücken-IDs in der Reihenfolge im Code
    var order: [String] = []
    /// Eingesetzte Kachel je Lücke
    var values: [String: String] = [:]
    /// Ausgewählte Lücke: Hier landet die nächste Kachel
    var sel: String?
    /// Ergebnis des letzten „Prüfen“ je Lücke; verschwindet, sobald die Lücke neu gefüllt wird
    var marks: [String: Bool] = [:]
    /// Lücken, die beim letzten „Prüfen“ falsch waren (für ihre Hinweise)
    var wrong: [String] = []
    var misses = 0
    var solved = false
    var revealed = false

    init() {}
    init(_ p: LessonStep) {
        order = Self.blankIds(Self.parse(p.code ?? ""))
        sel = order.first
    }

    /// Zerlegt den Code in Zeilen aus Text und Lücken `{{id}}`
    static func parse(_ code: String) -> [[FillPart]] {
        Steps07.lines(code).map { (line: String) -> [FillPart] in
            var parts: [FillPart] = []
            var rest = Substring(line)
            while let r = rest.range(of: "\\{\\{[a-z0-9]+\\}\\}", options: .regularExpression) {
                if r.lowerBound > rest.startIndex { parts.append(.text(String(rest[rest.startIndex..<r.lowerBound]))) }
                let token = rest[r]
                parts.append(.blank(String(token.dropFirst(2).dropLast(2))))
                rest = rest[r.upperBound...]
            }
            if !rest.isEmpty || parts.isEmpty { parts.append(.text(String(rest))) }
            return parts
        }
    }

    static func blankIds(_ lines: [[FillPart]]) -> [String] {
        lines.flatMap { $0 }.compactMap { (part: FillPart) -> String? in
            if case let .blank(id) = part { return id }
            return nil
        }
    }

    var complete: Bool { !order.isEmpty && order.allSatisfy { values[$0] != nil } }
    var canReveal: Bool { !solved && misses >= Steps07.revealAfter }

    /// Kachel antippen: füllt die ausgewählte Lücke, die Auswahl springt zur nächsten leeren
    mutating func tapTile(_ text: String) {
        guard !solved else { return }
        guard let id = sel ?? order.first(where: { values[$0] == nil }) else { return }
        values[id] = text
        marks[id] = nil
        sel = nextEmpty(after: id)
    }

    /// Lücke antippen: auswählen; eine ausgewählte, gefüllte Lücke wird geleert
    mutating func tapBlank(_ id: String) {
        // Richtig geprüfte Lücken bleiben stehen und sind gesperrt
        guard !solved, order.contains(id), marks[id] != true else { return }
        if sel == id, values[id] != nil {
            values[id] = nil
            marks[id] = nil
        } else {
            sel = id
        }
    }

    /// Nächste leere Lücke nach `id`, danach von vorn
    func nextEmpty(after id: String) -> String? {
        guard let i = order.firstIndex(of: id) else { return order.first { values[$0] == nil } }
        let rotated = Array(order[(i + 1)...]) + Array(order[...i])
        return rotated.first { values[$0] == nil }
    }

    /// Richtige Lücken bleiben (✓), falsche werden markiert (✗) und geleert
    mutating func check(_ p: LessonStep) {
        guard complete, !solved else { return }
        let answers = Dictionary((p.blanks ?? []).map { ($0.id, $0.answer) }, uniquingKeysWith: { a, _ in a })
        var m: [String: Bool] = [:]
        for id in order { m[id] = values[id] == answers[id] }
        marks = m
        wrong = order.filter { m[$0] == false }
        for id in wrong { values[id] = nil }
        if wrong.isEmpty {
            solved = true; sel = nil
        } else {
            misses += 1
            sel = wrong.first
        }
    }

    /// Hinweise der zuletzt falschen Lücken
    func hints(_ p: LessonStep) -> [String] {
        let blanks = p.blanks ?? []
        return wrong.compactMap { id in blanks.first { $0.id == id }?.hint }
    }

    mutating func reveal(_ p: LessonStep) {
        for b in p.blanks ?? [] { values[b.id] = b.answer; marks[b.id] = true }
        wrong = []; sel = nil; solved = true; revealed = true
    }
}

// MARK: bugline – Fehlerzeile finden

struct BuglineState: Hashable {
    /// Ausgewählte Zeile (1-basiert)
    var sel: Int?
    /// Zeilen, die schon falsch geprüft wurden
    var wrong: Set<Int> = []
    /// Zuletzt falsch geprüfte Zeile (für den Hinweis)
    var lastWrong: Int?
    var misses = 0
    var solved = false
    var revealed = false

    init() {}

    var canReveal: Bool { !solved && misses >= Steps07.revealAfter }

    mutating func tap(_ line: Int) {
        guard !solved else { return }
        sel = sel == line ? nil : line
    }

    mutating func check(_ p: LessonStep) {
        guard let s = sel, !solved else { return }
        if s == p.bugLine {
            solved = true; lastWrong = nil
        } else {
            wrong.insert(s); lastWrong = s; misses += 1; sel = nil
        }
    }

    /// Hinweis zur zuletzt falschen Zeile
    func hint(_ p: LessonStep) -> String? {
        guard let n = lastWrong else { return nil }
        return p.notes?[String(n)] ?? "Diese Zeile ist in Ordnung."
    }

    mutating func reveal(_ p: LessonStep) {
        sel = p.bugLine; lastWrong = nil; solved = true; revealed = true
    }
}

// MARK: stepper – Schritt für Schritt

struct StepperState: Hashable {
    var frame = 0
    /// Frames, deren Frage beantwortet ist
    var answered: Set<Int> = []
    /// Falsch gewählte Option im aktuellen Frame
    var missPick: String?
    /// Fehlversuche im aktuellen Frame
    var misses = 0

    init() {}

    static func ask(_ p: LessonStep, _ f: Int) -> LessonStep.FrameAsk? { p.frames?[safe: f]?.ask }

    /// Frage des aktuellen Frames beantwortet (oder keine da)
    func frameClear(_ p: LessonStep) -> Bool { Self.ask(p, frame) == nil || answered.contains(frame) }
    var isFirst: Bool { frame == 0 }
    func isLast(_ p: LessonStep) -> Bool { frame >= (p.frames ?? []).count - 1 }
    /// Letzter Frame erreicht und beantwortet
    func done(_ p: LessonStep) -> Bool { isLast(p) && frameClear(p) }
    func canReveal(_ p: LessonStep) -> Bool { !frameClear(p) && misses >= Steps07.revealAfter }

    /// Angezeigter Wert: „?“, solange die Frage nach dieser Variablen offen ist
    func shown(_ p: LessonStep, _ v: String) -> String {
        guard let f = p.frames?[safe: frame] else { return "" }
        if let a = f.ask, a.variable == v, !answered.contains(frame) { return "?" }
        return f.values[v] ?? "–"
    }

    /// Wert hat sich gegenüber dem vorigen Frame geändert (ab dem zweiten Frame; der gefragte Wert nie)
    func changed(_ p: LessonStep, _ v: String) -> Bool {
        guard frame > 0, let fs = p.frames, let cur = fs[safe: frame], let prev = fs[safe: frame - 1] else { return false }
        if cur.ask?.variable == v { return false }
        return cur.values[v] != prev.values[v]
    }

    mutating func pick(_ option: String, _ p: LessonStep) {
        guard let a = Self.ask(p, frame), !answered.contains(frame) else { return }
        if option == a.answer {
            answered.insert(frame); missPick = nil
        } else {
            missPick = option; misses += 1
        }
    }

    mutating func next(_ p: LessonStep) {
        guard frameClear(p), !isLast(p) else { return }
        frame += 1; missPick = nil; misses = 0
    }

    mutating func back() {
        guard frame > 0 else { return }
        frame -= 1; missPick = nil; misses = 0
    }

    /// Setzt nur den Wert des aktuellen Frames
    mutating func reveal(_ p: LessonStep) {
        guard Self.ask(p, frame) != nil else { return }
        answered.insert(frame); missPick = nil
    }
}

// MARK: gitgraph – Git-Graph

/// Lage der Commits: x = Position in `commits`, y = Spur (in Reihenfolge des ersten Auftretens)
struct GitLayout: Hashable {
    let lanes: [String]
    let col: [String: Int]
    let row: [String: Int]

    init(_ g: LessonStep.Graph) {
        var lanes: [String] = []
        var col: [String: Int] = [:], row: [String: Int] = [:]
        for (i, c) in g.commits.enumerated() {
            if !lanes.contains(c.lane) { lanes.append(c.lane) }
            col[c.id] = i
            row[c.id] = lanes.firstIndex(of: c.lane) ?? 0
        }
        self.lanes = lanes; self.col = col; self.row = row
    }

    /// Branches je Commit, nach Namen sortiert
    static func refs(_ g: LessonStep.Graph) -> [String: [String]] {
        var out: [String: [String]] = [:]
        for (name, id) in g.refs.sorted(by: { $0.key < $1.key }) { out[id, default: []].append(name) }
        return out
    }

    /// Commit, auf dem HEAD steht; `detached`, wenn HEAD direkt auf einen Commit zeigt
    static func head(_ g: LessonStep.Graph) -> (commit: String?, branch: String?) {
        if let id = g.refs[g.head] { return (id, g.head) }
        return (g.commits.contains { $0.id == g.head } ? g.head : nil, nil)
    }

    /// Text für VoiceOver: Spuren, Commits mit Eltern, Branches und HEAD
    static func describe(_ g: LessonStep.Graph) -> String {
        var parts: [String] = []
        for c in g.commits {
            var s = "Commit \(c.id) auf \(c.lane)"
            if let m = c.msg { s += ", \(m)" }
            if !c.parents.isEmpty { s += ", Eltern \(c.parents.joined(separator: " und "))" }
            parts.append(s)
        }
        for (name, id) in g.refs.sorted(by: { $0.key < $1.key }) { parts.append("Branch \(name) zeigt auf \(id)") }
        let h = head(g)
        if let b = h.branch { parts.append("HEAD auf \(b)") } else if let c = h.commit { parts.append("HEAD direkt auf \(c)") }
        return parts.joined(separator: ". ")
    }
}

struct GitgraphState: Hashable {
    /// Gewählte Option (Vorhersage)
    var pick: String?
    /// Schon falsch geprüfte Optionen
    var wrong: Set<String> = []
    var lastWrong: String?
    var misses = 0
    var solved = false
    var revealed = false
    /// Ohne Optionen: „Ausführen“ gedrückt
    var executed = false
    /// Angezeigte Reihenfolge der Optionen (gemischt)
    var order: [String] = []

    init() {}
    init(_ p: LessonStep, shuffle: Bool = true) {
        let ids = (p.graphOptions ?? []).map(\.id)
        order = shuffle ? Steps07.shuffledAway(ids) : ids
    }

    var canReveal: Bool { !solved && misses >= Steps07.revealAfter }

    mutating func choose(_ id: String) {
        guard !solved else { return }
        pick = pick == id ? nil : id
    }

    mutating func check(_ p: LessonStep) {
        guard let s = pick, !solved else { return }
        if s == p.graphAnswer {
            solved = true; lastWrong = nil
        } else {
            wrong.insert(s); lastWrong = s; misses += 1; pick = nil
        }
    }

    mutating func execute() { executed = true; solved = true }

    mutating func reveal(_ p: LessonStep) {
        pick = p.graphAnswer; lastWrong = nil; solved = true; revealed = true
    }
}

// MARK: sequence – Ablaufdiagramm

struct SequenceState: Hashable {
    /// Plätze von oben nach unten: Nachrichten-ID oder leer
    var slots: [String?] = []
    /// Fixe Nachrichten stehen von Anfang an an ihrer Stelle und lassen sich nicht bewegen
    var fixed: Set<String> = []
    /// Vorrat der übrigen Nachrichten
    var pool: [String] = []
    /// Nach falschem „Prüfen“: so viele stimmen von oben (0: schon die erste nicht)
    var correctPrefix: Int?
    var misses = 0
    var solved = false
    var revealed = false

    init() {}
    init(_ p: LessonStep, shuffle: Bool = true) {
        let ids = (p.messages ?? []).map(\.id)
        let fx = Set((p.fixed ?? []).filter { ids.contains($0) })
        fixed = fx
        slots = ids.map { fx.contains($0) ? $0 : nil }
        let rest = ids.filter { !fx.contains($0) }
        pool = shuffle ? Steps07.shuffledAway(rest) : rest
    }

    var complete: Bool { !slots.isEmpty && slots.allSatisfy { $0 != nil } }
    var canReveal: Bool { !solved && misses >= Steps07.revealAfter }

    /// Kachel antippen: auf den nächsten freien Platz
    mutating func place(_ id: String) {
        guard !solved, let k = pool.firstIndex(of: id), let free = slots.firstIndex(where: { $0 == nil }) else { return }
        pool.remove(at: k)
        slots[free] = id
        correctPrefix = nil
    }

    /// Platzierte, nicht fixe Nachricht antippen: zurück in den Vorrat, die nachfolgenden rücken auf
    mutating func remove(at i: Int) {
        guard !solved, let id = slots[safe: i] ?? nil, !fixed.contains(id) else { return }
        var movable = slots.compactMap { $0 }.filter { !fixed.contains($0) }
        movable.removeAll { $0 == id }
        refill(movable)
        pool.append(id)
        correctPrefix = nil
    }

    /// Nicht fixe Plätze der Reihe nach mit `movable` belegen, Rest leer
    private mutating func refill(_ movable: [String]) {
        var it = movable.makeIterator()
        for j in slots.indices {
            if let s = slots[j], fixed.contains(s) { continue }
            slots[j] = it.next()
        }
    }

    /// Ab der ersten falschen Position gehen alle nicht fixen Nachrichten zurück in den Vorrat
    mutating func check(_ p: LessonStep) {
        guard complete, !solved else { return }
        let ids = (p.messages ?? []).map(\.id)
        guard let firstWrong = slots.indices.first(where: { slots[$0] != ids[safe: $0] }) else {
            solved = true; correctPrefix = nil
            return
        }
        var back: [String] = []
        for j in firstWrong..<slots.count {
            if let s = slots[j], !fixed.contains(s) { back.append(s); slots[j] = nil }
        }
        pool += back
        correctPrefix = firstWrong
        misses += 1
    }

    /// Hinweis nach falschem „Prüfen“
    var missText: String? {
        guard let n = correctPrefix else { return nil }
        return n == 0 ? "Schon die erste stimmt nicht." : "Bis Nachricht \(n) stimmt es."
    }

    mutating func reveal(_ p: LessonStep) {
        slots = (p.messages ?? []).map(\.id)
        pool = []; correctPrefix = nil; solved = true; revealed = true
    }
}

// MARK: estimate – Schätzen

struct EstimateState: Hashable {
    enum Result: Hashable { case low, high }

    var value: Double = 0
    /// Nach falschem „Prüfen“: zu hoch oder zu niedrig
    var result: Result?
    /// Zuletzt falsch geprüfter Wert: Erneutes Prüfen ohne Verschieben zählt nicht als Fehlversuch
    var checkedValue: Double?
    var misses = 0
    var solved = false
    var revealed = false

    init() {}
    init(_ p: LessonStep) {
        value = Self.startValue(p)
    }

    var canReveal: Bool { !solved && misses >= Steps07.revealAfter }

    static func isLog(_ p: LessonStep) -> Bool { p.scale == "log" }
    static func lower(_ p: LessonStep) -> Double { p.estMin ?? 0 }
    static func upper(_ p: LessonStep) -> Double { p.estMax ?? 1 }
    static func decimals(_ p: LessonStep) -> Int { Swift.min(Swift.max(p.decimals ?? 0, 0), 2) }
    static func step(_ p: LessonStep) -> Double { (p.estStep ?? 0) > 0 ? p.estStep! : 1 }

    static func playable(_ p: LessonStep) -> Bool {
        guard let lo = p.estMin, let hi = p.estMax, let a = p.estAnswer, lo < a, a < hi else { return false }
        if let s = p.scale, s != "lin" && s != "log" { return false }
        if isLog(p) && lo <= 0 { return false }
        if let s = p.estStep, s <= 0 { return false }
        if let d = p.decimals, d < 0 || d > 2 { return false }
        guard let t = p.tolerance else { return false }
        switch (t.abs, t.factor) {
        case let (d?, nil): guard d >= 0 else { return false }
        case let (nil, f?): guard f > 1 else { return false }
        default: return false
        }
        // Die eingerastete Antwort muss erreichbar sein und im Fenster liegen
        return within(snap(a, p), p)
    }

    /// Auf `decimals` Nachkommastellen runden
    static func round(_ v: Double, _ decimals: Int) -> Double {
        let f = pow(10, Double(decimals))
        return (v * f).rounded() / f
    }

    /// Auf 2 gültige Ziffern runden (1 234 → 1 200)
    static func sig2(_ v: Double) -> Double {
        guard v > 0, v.isFinite else { return v }
        let e = floor(log10(v) + 1e-12)
        let f = pow(10, e - 1)
        return (v / f).rounded() * f
    }

    /// Rasten: `lin` auf Vielfache von `step`, `log` auf 2 gültige Ziffern; nie außerhalb min/max
    static func snap(_ v: Double, _ p: LessonStep) -> Double {
        let lo = lower(p), hi = upper(p)
        // lin: min + k·step; log: 2 gültige Ziffern, danach `decimals`
        var x = isLog(p) ? sig2(v) : lo + ((v - lo) / step(p)).rounded() * step(p)
        x = round(x, decimals(p))
        return Swift.min(Swift.max(x, lo), hi)
    }

    /// Stelle auf dem Reglerweg (0…1), bei `log` logarithmisch
    static func fraction(_ v: Double, _ p: LessonStep) -> Double {
        let lo = lower(p), hi = upper(p)
        guard hi > lo else { return 0 }
        let t = isLog(p) ? (log(v) - log(lo)) / (log(hi) - log(lo)) : (v - lo) / (hi - lo)
        return Swift.min(Swift.max(t, 0), 1)
    }

    /// Wert an einer Stelle des Reglerwegs, eingerastet
    static func value(atFraction t: Double, _ p: LessonStep) -> Double {
        let lo = lower(p), hi = upper(p), u = Swift.min(Swift.max(t, 0), 1)
        let raw = isLog(p) ? exp(log(lo) + u * (log(hi) - log(lo))) : lo + u * (hi - lo)
        return snap(raw, p)
    }

    /// Startwert: `start`, sonst die Mitte des Reglerwegs
    static func startValue(_ p: LessonStep) -> Double {
        if let s = p.estStart { return snap(s, p) }
        return value(atFraction: 0.5, p)
    }

    /// Ein Rastschritt nach oben oder unten (Knöpfe −/+)
    static func nudge(_ v: Double, up: Bool, _ p: LessonStep) -> Double {
        if !isLog(p) { return snap(v + (up ? step(p) : -step(p)), p) }
        guard v > 0 else { return snap(lower(p), p) }
        var e = floor(log10(v) + 1e-12)
        // Von 100 abwärts geht es in Einerschritten weiter (99), nicht in Zehnern
        if !up && Swift.abs(v - pow(10, e)) < pow(10, e) * 1e-9 { e -= 1 }
        let inc = Swift.max(pow(10, e - 1), pow(10, -Double(decimals(p))))
        return snap(v + (up ? inc : -inc), p)
    }

    /// Liegt `v` im Toleranzfenster um `answer`?
    static func within(_ v: Double, _ p: LessonStep) -> Bool {
        guard let a = p.estAnswer else { return false }
        let eps = 1e-9 * Swift.max(1, Swift.abs(a))
        if let d = p.tolerance?.abs { return Swift.abs(v - a) <= d + eps }
        if let f = p.tolerance?.factor, f > 0 { return v >= a / f - eps && v <= a * f + eps }
        return Swift.abs(v - a) <= eps
    }

    mutating func set(_ v: Double, _ p: LessonStep) {
        guard !solved else { return }
        let n = Self.snap(v, p)
        guard n != value else { return }
        value = n; result = nil
    }

    mutating func check(_ p: LessonStep) {
        guard !solved else { return }
        if Self.within(value, p) {
            solved = true; result = nil; checkedValue = nil
        } else {
            result = value > (p.estAnswer ?? 0) ? .high : .low
            if checkedValue != value { misses += 1 }
            checkedValue = value
        }
    }

    mutating func reveal(_ p: LessonStep) {
        value = p.estAnswer ?? value
        result = nil; solved = true; revealed = true
    }

    /// Zahl mit deutscher Zifferngruppierung und `decimals` Nachkommastellen
    static func format(_ v: Double, _ p: LessonStep) -> String { Fmt.num(v, decimals(p)) }
}
