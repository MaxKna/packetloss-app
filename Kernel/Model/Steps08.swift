import Foundation

// Lektionsschritte ab App 0.8.0: buckets, terminal, packet, sim.
// Erkunden-Schritte wie die ab 0.7.0: nicht bewertet, beliebig viele Versuche, „Weiter“ erst, wenn gelöst.
// Nach `revealAfter` Fehlversuchen (bei terminal und packet: je Teilaufgabe) gibt es „Lösung zeigen“.
// Die strenge Prüfung macht tools/validate-content.js; `playable` prüft, was Darstellung und Logik brauchen.
// Ein Schritt, der das nicht erfüllt, wird übersprungen wie ein unbekannter Typ.

enum Steps08 {
    static let types: Set<String> = ["buckets", "terminal", "packet", "sim"]
    /// Ab so vielen Fehlversuchen erscheint „Lösung zeigen“
    static let revealAfter = Steps07.revealAfter

    private static func unique(_ xs: [String]) -> Bool { Set(xs).count == xs.count }

    /// Kann die App den Schritt darstellen?
    static func playable(_ p: LessonStep) -> Bool {
        switch p.type {
        case "buckets": return bucketsPlayable(p)
        case "terminal": return terminalPlayable(p)
        case "packet": return PacketLayout(p) != nil && packetAsksValid(p)
        case "sim": return simPlayable(p)
        default: return false
        }
    }

    private static func bucketsPlayable(_ p: LessonStep) -> Bool {
        guard let bs = p.buckets, (2...4).contains(bs.count), unique(bs.map(\.id)),
              let items = p.bucketItems, (4...10).contains(items.count), unique(items.map(\.id)) else { return false }
        let ids = Set(bs.map(\.id))
        return items.allSatisfy { ids.contains($0.bucket) }
    }

    private static func terminalPlayable(_ p: LessonStep) -> Bool {
        guard let turns = p.turns, (1...5).contains(turns.count) else { return false }
        return turns.allSatisfy { t in
            (2...4).contains(t.options.count) && unique(t.options.map(\.cmd)) && t.options.filter(\.ok).count == 1
        }
    }

    private static func packetAsksValid(_ p: LessonStep) -> Bool {
        guard let asks = p.asks, (1...6).contains(asks.count) else { return false }
        let ids = Set((p.fields ?? []).map(\.id))
        return asks.allSatisfy { ids.contains($0.answer) }
    }

    private static func simPlayable(_ p: LessonStep) -> Bool {
        guard let c = p.control, (2...12).contains(c.values.count), unique(c.values),
              let ms = p.metrics, (1...4).contains(ms.count), unique(ms.map(\.id)),
              let states = p.states, states.count == c.values.count,
              let a = p.simAsk else { return false }
        if let s = c.start, !c.values.indices.contains(s) { return false }
        let ids = Set(ms.map(\.id))
        for m in ms { if let mx = m.max, !(mx > 0) { return false } }
        for st in states {
            guard Set(st.values.keys) == ids else { return false }
            // Balken brauchen Zahlen
            for m in ms where m.max != nil { guard st.values[m.id]?.number != nil else { return false } }
        }
        switch (a.options, a.pick) {
        case let (opts?, nil):
            guard (2...4).contains(opts.count), unique(opts), let ans = a.answer, opts.contains(ans) else { return false }
            return true
        case let (nil, pick?):
            let set = Set(pick)
            return !pick.isEmpty && set.isSubset(of: Set(c.values)) && set.count < c.values.count
        default:
            return false
        }
    }
}

// MARK: buckets – in Kategorien sortieren

struct BucketsState: Hashable {
    /// Eimer je einsortiertem Element
    var placed: [String: String] = [:]
    /// Vorrat: noch nicht einsortierte Elemente in Anzeige-Reihenfolge
    var pool: [String] = []
    /// Ausgewähltes Element im Vorrat: Der nächste angetippte Eimer bekommt es
    var sel: String?
    /// Richtig geprüfte Elemente bleiben gesperrt liegen
    var locked: Set<String> = []
    /// Beim letzten „Prüfen“ falsche Elemente (✗ und `why`), bis zur nächsten Bewegung
    var wrong: [String] = []
    var misses = 0
    var solved = false
    var revealed = false

    init() {}
    init(_ p: LessonStep, shuffle: Bool = true) {
        let ids = (p.bucketItems ?? []).map(\.id)
        pool = shuffle ? Steps07.shuffledAway(ids) : ids
    }

    /// Alles einsortiert
    var complete: Bool { pool.isEmpty && !placed.isEmpty }
    var canReveal: Bool { !solved && misses >= Steps08.revealAfter }

    /// Elemente in einem Eimer, in der Reihenfolge des Inhalts
    func items(in bucket: String, _ p: LessonStep) -> [LessonStep.BucketItem] {
        (p.bucketItems ?? []).filter { placed[$0.id] == bucket }
    }

    /// Element antippen: im Vorrat auswählen (nochmal: abwählen); im Eimer zurück in den Vorrat
    mutating func tapItem(_ id: String) {
        guard !solved, !locked.contains(id) else { return }
        if pool.contains(id) {
            sel = sel == id ? nil : id
        } else if placed[id] != nil {
            placed[id] = nil
            pool.append(id)
            sel = nil
            wrong = []
        }
    }

    /// Eimer antippen: das ausgewählte Element hineinlegen
    mutating func tapBucket(_ bucket: String) {
        guard !solved, let s = sel, let k = pool.firstIndex(of: s) else { return }
        pool.remove(at: k)
        placed[s] = bucket
        sel = nil
        wrong = []
    }

    /// Richtige bleiben gesperrt liegen, falsche gehen zurück in den Vorrat
    mutating func check(_ p: LessonStep) {
        guard complete, !solved else { return }
        var bad: [String] = []
        for it in p.bucketItems ?? [] where !locked.contains(it.id) {
            if placed[it.id] == it.bucket { locked.insert(it.id) } else { bad.append(it.id) }
        }
        for id in bad { placed[id] = nil }
        pool += bad
        wrong = bad
        sel = nil
        if bad.isEmpty { solved = true } else { misses += 1 }
    }

    /// Erklärung zu einem falsch einsortierten Element
    static func why(_ it: LessonStep.BucketItem) -> String { it.why ?? "Gehört woanders hin." }

    mutating func reveal(_ p: LessonStep) {
        for it in p.bucketItems ?? [] { placed[it.id] = it.bucket; locked.insert(it.id) }
        pool = []; sel = nil; wrong = []; solved = true; revealed = true
    }
}

// MARK: terminal – Mini-Terminal

struct TerminalState: Hashable {
    /// Aktuelle Teilaufgabe; = Anzahl der Turns, wenn alles gelöst ist
    var turn = 0
    /// Angezeigte Reihenfolge der Befehle je Turn (gemischt)
    var order: [[String]] = []
    /// Im aktuellen Turn schon falsch ausgeführte Befehle (ausgegraut)
    var tried: [String] = []
    /// Zuletzt falsch ausgeführter Befehl: seine Ausgabe und `why` erscheinen unter den Optionen
    var lastWrong: String?
    /// Fehlversuche im aktuellen Turn
    var misses = 0
    /// Turns, deren Lösung gezeigt wurde
    var revealedTurns: Set<Int> = []

    init() {}
    init(_ p: LessonStep, shuffle: Bool = true) {
        order = (p.turns ?? []).map { t in
            let cmds = t.options.map(\.cmd)
            return shuffle ? Steps07.shuffledAway(cmds) : cmds
        }
    }

    func done(_ p: LessonStep) -> Bool { turn >= (p.turns ?? []).count }
    var canReveal: Bool { misses >= Steps08.revealAfter }
    var revealed: Bool { !revealedTurns.isEmpty }

    /// Richtig ausgeführte Turns: Verlauf im Terminal
    func history(_ p: LessonStep) -> [(turn: LessonStep.Turn, option: LessonStep.TermOption)] {
        (p.turns ?? []).prefix(turn).compactMap { t in t.options.first(where: \.ok).map { (turn: t, option: $0) } }
    }

    /// Befehl antippen = ausführen. Richtig: in den Verlauf, nächster Turn; falsch: Ausgabe zeigen, ausgrauen
    mutating func run(_ cmd: String, _ p: LessonStep) {
        guard let t = p.turns?[safe: turn], let o = t.options.first(where: { $0.cmd == cmd }), !tried.contains(cmd) else { return }
        if o.ok {
            turn += 1; tried = []; lastWrong = nil; misses = 0
        } else {
            tried.append(cmd); lastWrong = cmd; misses += 1
        }
    }

    /// Hinweis zum zuletzt falschen Befehl
    func wrongOption(_ p: LessonStep) -> LessonStep.TermOption? {
        guard let w = lastWrong else { return nil }
        return p.turns?[safe: turn]?.options.first { $0.cmd == w }
    }

    /// Führt den richtigen Befehl des aktuellen Turns aus
    mutating func reveal(_ p: LessonStep) {
        guard canReveal, let ok = p.turns?[safe: turn]?.options.first(where: \.ok) else { return }
        revealedTurns.insert(turn)
        run(ok.cmd, p)
    }

    static func why(_ o: LessonStep.TermOption) -> String { o.why ?? "Hilft hier nicht weiter." }
}

// MARK: packet – Paket zerlegen

/// Lage der Felder im Raster: Zeilen mit Feldern nebeneinander oder ein mehrzeiliges Feld über die ganze Breite
struct PacketLayout: Hashable {
    struct Cell: Hashable { let field: String; let col: Int; let span: Int }
    enum Line: Hashable {
        /// Eine Rasterzeile mit Feldern nebeneinander (die letzte darf kürzer sein)
        case row([Cell])
        /// Ein Feld über `rows` ganze Zeilen
        case block(field: String, rows: Int)
    }
    let width: Int
    let lines: [Line]

    /// nil, wenn das Raster nicht aufgeht
    init?(_ p: LessonStep) {
        guard let w = p.width, (1...32).contains(w), let fields = p.fields, (2...24).contains(fields.count),
              Set(fields.map(\.id)).count == fields.count else { return nil }
        var lines: [Line] = []
        var cur: [Cell] = []
        var col = 0
        for f in fields {
            guard f.span >= 1 else { return nil }
            if f.span <= w - col {
                cur.append(Cell(field: f.id, col: col, span: f.span))
                col += f.span
                if col == w { lines.append(.row(cur)); cur = []; col = 0 }
            } else if col == 0 && f.span % w == 0 {
                lines.append(.block(field: f.id, rows: f.span / w))
            } else {
                return nil
            }
        }
        if !cur.isEmpty { lines.append(.row(cur)) }
        width = w
        self.lines = lines
    }

    /// Kürzel für schmale Felder: bis 4 Zeichen
    static func short(_ label: String) -> String {
        label.count <= 4 ? label : String(label.prefix(4))
    }
}

struct PacketState: Hashable {
    /// Aktuelle Frage; = Anzahl der Fragen, wenn alles gelöst ist
    var ask = 0
    /// Richtig gefundene Felder (bleiben ✓ markiert)
    var found: [String] = []
    /// Zuletzt falsch angetipptes Feld (✗ und „Das ist …“)
    var miss: String?
    /// In der aktuellen Frage schon falsch angetippte Felder; jedes zählt einmal
    var missed: Set<String> = []
    /// Zuletzt richtig beantwortete Frage (für ihr `why`)
    var lastRight: Int?
    /// Nach dem Lösen angetipptes Feld (zeigt Name und `note`)
    var inspect: String?
    var revealedAsks: Set<Int> = []

    init() {}

    func done(_ p: LessonStep) -> Bool { ask >= (p.asks ?? []).count }
    var misses: Int { missed.count }
    var canReveal: Bool { misses >= Steps08.revealAfter }
    var revealed: Bool { !revealedAsks.isEmpty }

    /// Name sichtbar? Bei `hide` erst nach richtiger Antwort auf das Feld (oder nach dem Lösen)
    func labelShown(_ id: String, _ p: LessonStep) -> Bool {
        p.hide != true || found.contains(id) || done(p)
    }

    /// Feld antippen: beantwortet die aktuelle Frage; nach dem Lösen zeigt es Name und `note`
    mutating func tap(_ id: String, _ p: LessonStep) {
        guard let a = p.asks?[safe: ask] else {
            inspect = inspect == id ? nil : id
            return
        }
        if id == a.answer {
            if !found.contains(id) { found.append(id) }
            lastRight = ask; ask += 1
            miss = nil; missed = []
        } else {
            miss = id; missed.insert(id)
        }
    }

    /// Hinweis zum zuletzt falsch angetippten Feld: „Das ist {label}.“ und dessen `note`
    func missText(_ p: LessonStep) -> String? {
        guard let m = miss, let f = p.fields?.first(where: { $0.id == m }) else { return nil }
        return (["Das ist \(f.label)."] + [f.note].compactMap { $0 }).joined(separator: " ")
    }

    /// Markiert das gesuchte Feld der aktuellen Frage
    mutating func reveal(_ p: LessonStep) {
        guard canReveal, let a = p.asks?[safe: ask] else { return }
        revealedAsks.insert(ask)
        tap(a.answer, p)
    }
}

// MARK: sim – Simulation

struct SimState: Hashable {
    /// Reglerstellung (Index in `control.values`)
    var idx = 0
    /// Gewählte Option bei `ask.options`
    var pick: String?
    /// Schon falsch geprüfte Optionen
    var wrong: Set<String> = []
    /// Letztes „Prüfen“ war falsch; verschwindet bei der nächsten Bewegung
    var missed = false
    /// Zuletzt falsch geprüfte Reglerstellung: Erneutes Prüfen ohne Bewegen zählt nicht als Fehlversuch
    var checkedIdx: Int?
    var misses = 0
    var solved = false
    var revealed = false

    init() {}
    init(_ p: LessonStep) {
        let n = p.control?.values.count ?? 1
        idx = Swift.min(Swift.max(p.control?.start ?? 0, 0), Swift.max(n - 1, 0))
    }

    var canReveal: Bool { !solved && misses >= Steps08.revealAfter }
    static func isPick(_ p: LessonStep) -> Bool { p.simAsk?.pick != nil }
    /// „Prüfen“ möglich: bei `pick` immer, bei `options` erst nach der Wahl
    func canCheck(_ p: LessonStep) -> Bool { Self.isPick(p) || pick != nil }

    /// Regler bewegen; bleibt nach dem Lösen bedienbar
    mutating func set(_ i: Int, _ p: LessonStep) {
        let n = p.control?.values.count ?? 1
        let c = Swift.min(Swift.max(i, 0), n - 1)
        guard c != idx else { return }
        idx = c
        if !solved { missed = false }
    }

    mutating func choose(_ o: String) {
        guard !solved, !wrong.contains(o) else { return }
        pick = pick == o ? nil : o
        missed = false
    }

    mutating func check(_ p: LessonStep) {
        guard !solved, let a = p.simAsk else { return }
        if let pickValues = a.pick {
            let v = p.control?.values[safe: idx]
            if let v, pickValues.contains(v) {
                solved = true; missed = false; checkedIdx = nil
            } else {
                missed = true
                if checkedIdx != idx { misses += 1 }
                checkedIdx = idx
            }
        } else {
            guard let s = pick else { return }
            if s == a.answer {
                solved = true; missed = false
            } else {
                wrong.insert(s); pick = nil; missed = true; misses += 1
            }
        }
    }

    mutating func reveal(_ p: LessonStep) {
        guard let a = p.simAsk else { return }
        if let first = a.pick?.first, let i = p.control?.values.firstIndex(of: first) { idx = i }
        if a.pick == nil { pick = a.answer }
        missed = false; solved = true; revealed = true
    }

    /// Zustand der aktuellen Reglerstellung
    func snapshot(_ p: LessonStep) -> LessonStep.SimSnapshot? { p.states?[safe: idx] }

    /// Balkenbreite 0…1 (gekappt), nil ohne `max` oder ohne Zahl
    static func fraction(_ v: LessonStep.SimValue?, _ m: LessonStep.SimMetric) -> Double? {
        guard let mx = m.max, mx > 0, let n = v?.number else { return nil }
        return Swift.min(Swift.max(n / mx, 0), 1)
    }

    /// Wert mit Einheit, Zahlen deutsch (Dezimalkomma, Tausenderpunkte)
    static func format(_ v: LessonStep.SimValue?, _ m: LessonStep.SimMetric) -> String {
        let s: String
        switch v {
        case let .number(n)?: s = Fmt.num(n, 2)
        case let .text(t)?: s = t
        case nil: s = "–"
        }
        guard let u = m.unit, !u.isEmpty, v != nil else { return s }
        return "\(s) \(u)"
    }
}
