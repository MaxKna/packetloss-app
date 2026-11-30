import Foundation
import Observation

/// Eine laufende Session: Lektion, Wiederholung oder Kurs-Einstufung.
/// Lektionen kommen als Schrittliste aus dem Inhaltspaket; die Logik folgt dem Prototyp
/// (startSession, initStep, check, next, skipExplore).
@MainActor
@Observable
final class SessionModel {
    enum Kind { case lesson, review, placement, showcase }

    /// Rundgang im Demo-Modus: je Schritttyp ein Beispiel aus den echten Inhalten, ohne Bewertung
    struct ShowcaseItem: Hashable { let type: String; let label: String; let section: String; let lesson: Int }
    static let showcaseTypes: [(type: String, label: String)] = [
        ("check", "Einstufungsfrage"), ("name", "Namenskarten"), ("explore.cardSearch", "Karten suchen"),
        ("explore.doubling", "Verdoppeln"), ("predict", "Vorhersage"), ("topology", "Netzplan"), ("trace", "Paketweg"),
        ("sort", "Reihenfolge"), ("match", "Zuordnen"), ("subnet", "Subnetz-Rechner"),
        ("fill", "Code-Lücke"), ("bugline", "Fehler finden"), ("stepper", "Schritt für Schritt"),
        ("gitgraph", "Git-Graph"), ("sequence", "Ablaufdiagramm"), ("estimate", "Schätzen"),
        ("buckets", "Kategorien"), ("terminal", "Terminal"), ("packet", "Paket zerlegen"), ("sim", "Simulation"),
        ("quiz", "Abfrage"),
    ]

    /// Erstes Beispiel je Schritttyp, in der Reihenfolge der Lernpfade
    static func showcaseItems(_ C: Content) -> [(item: ShowcaseItem, step: Step)] {
        var order: [String] = []
        for sid in C.paths.flatMap(\.sections) + C.sections.keys.sorted() where !order.contains(sid) { order.append(sid) }
        var out: [(item: ShowcaseItem, step: Step)] = []
        for (type, label) in showcaseTypes {
            search: for sid in order {
                for (l, lesson) in (C.sections[sid]?.lessons ?? []).enumerated() {
                    for st in lesson.steps ?? [] where st.type == type {
                        var step: Step?
                        switch st.type {
                        case "check": step = st.question.map { .check($0) }
                        case "predict": step = st.question.map { .predict($0) }
                        case "explore.cardSearch": step = .cardSearch(st)
                        case "explore.doubling": step = .doubling(st)
                        case "name": step = .name(st)
                        case "topology" where !(st.nodes ?? []).isEmpty: step = .topology(st)
                        case "sort" where (st.sortItems ?? []).count >= 2: step = .sort(st)
                        case "match" where (st.pairs ?? []).count >= 2: step = .match(st)
                        case "subnet" where Subnet(address: st.address ?? "", prefix: 24) != nil: step = .subnet(st)
                        case "trace" where !(st.nodes ?? []).isEmpty && !(st.hops ?? []).isEmpty: step = .trace(st)
                        case let t where Steps07.types.contains(t): step = Self.step07(st)
                        case let t where Steps08.types.contains(t): step = Self.step08(st)
                        case "quiz":
                            if let id = (st.atoms ?? []).first(where: { !(C.atoms[$0]?.qs.isEmpty ?? true) }) {
                                step = .q(atom: id, v: 0, review: false, retry: false)
                            }
                        default: break
                        }
                        if let step {
                            out.append((ShowcaseItem(type: type, label: label, section: sid, lesson: l), step))
                            break search
                        }
                    }
                }
            }
        }
        return out
    }

    enum Step: Hashable {
        case check(Question)             // Einstufungsfrage am Anfang der Lektion
        case offer                       // Angebot aus der Kurs-Einstufung
        case cardSearch(LessonStep)      // Karten suchen, gemischt oder sortiert
        case doubling(LessonStep)        // Verdopplungs-Test
        case name(LessonStep)            // Benennen
        case topology(LessonStep)        // Netzplan erkunden, optional Gerät antippen
        case sort(LessonStep)            // in die richtige Reihenfolge bringen
        case match(LessonStep)           // Paare zuordnen
        case subnet(LessonStep)          // Subnetz-Rechner, optional mit Frage
        case trace(LessonStep)           // einem Paket durch den Netzplan folgen
        case fill(LessonStep)            // Code-Lücke füllen
        case bugline(LessonStep)         // Fehlerzeile finden
        case stepper(LessonStep)         // Code Schritt für Schritt durchgehen
        case gitgraph(LessonStep)        // Git-Graph vorhersagen oder zeigen
        case sequence(LessonStep)        // Ablaufdiagramm ordnen
        case estimate(LessonStep)        // Schätzen mit Regler
        case buckets(LessonStep)         // in Kategorien sortieren
        case terminal(LessonStep)        // Mini-Terminal: Befehl für Befehl
        case packet(LessonStep)          // Paket zerlegen: Felder im Raster finden
        case sim(LessonStep)             // Simulation mit Regler und Messwerten
        case predict(Question)           // Vorhersage, wird nicht geplant
        case q(atom: String, v: Int, review: Bool, retry: Bool)
        case cp(Int)                     // Kurs-Einstufung, Frage i

        var isExploreOrPredict: Bool {
            switch self {
            case .cardSearch, .doubling, .name, .predict, .topology, .sort, .match, .subnet, .trace,
                 .fill, .bugline, .stepper, .gitgraph, .sequence, .estimate,
                 .buckets, .terminal, .packet, .sim: return true
            default: return false
            }
        }
        var isCheck: Bool { if case .check = self { return true }; return false }
    }

    /// Schritt für einen Typ ab 0.7.0; nil, wenn er nicht spielbar ist (wird dann übersprungen)
    static func step07(_ st: LessonStep) -> Step? {
        guard Steps07.playable(st) else { return nil }
        switch st.type {
        case "fill": return .fill(st)
        case "bugline": return .bugline(st)
        case "stepper": return .stepper(st)
        case "gitgraph": return .gitgraph(st)
        case "sequence": return .sequence(st)
        case "estimate": return .estimate(st)
        default: return nil
        }
    }

    /// Schritt für einen Typ ab 0.8.0; nil, wenn er nicht spielbar ist (wird dann übersprungen)
    static func step08(_ st: LessonStep) -> Step? {
        guard Steps08.playable(st) else { return nil }
        switch st.type {
        case "buckets": return .buckets(st)
        case "terminal": return .terminal(st)
        case "packet": return .packet(st)
        case "sim": return .sim(st)
        default: return nil
        }
    }

    let kind: Kind
    /// Abschnitt und Lektion (bei `lesson`), Abschnitt der Einstufung (bei `placement`)
    let section: String
    let lessonIndex: Int
    unowned let engine: Engine
    var steps: [Step] = []
    var i = 0
    /// Rundgang: Herkunft je Schritt (parallel zu `steps`)
    var showcase: [ShowcaseItem] = []

    // Bewertung: nur der erste Versuch zählt
    var first: [String: Bool] = [:]
    var firstOrder: [String] = []
    var firstInt: [String: Int] = [:]
    var xp = 0
    var boost = false
    var cpResults: [Int: Bool] = [:]
    let goalBefore: Int

    // Schrittzustand
    var sel: Int?
    var checked = false
    var ok: Bool?
    var lastGraded: Int?
    var perm: [Int] = []

    // Spiele
    var cards: [Int] = []
    var upUnsorted: [Int] = []
    var upSorted: [Int: String] = [:]     // higher | lower | hit
    var found = false
    var target = 0
    var lo = 0
    var hi = 14
    var flips = 0
    var count = 8
    var dn = 15
    // Netzplan
    var tapped: Set<String> = []
    var focusNode: String?
    var askPick: String?
    /// Frage zum Netzplan läuft; erst ab hier zählt ein Tipp als Antwort
    var askStarted = false
    var presses = 0
    var lastOpDouble = false
    // Reihenfolge: Position → Index in `sortItems`
    var sortOrder: [Int] = []
    /// Ausgewählter Eintrag (Index in `sortItems`), den die Pfeile verschieben
    var sortSel: Int?
    /// Nach „Prüfen“ je Position, ob sie stimmt; verschwindet beim nächsten Verschieben
    var sortMarks: [Bool]?
    var sortSolved = false
    // Zuordnen: Reihenfolge rechts (Paar-Indizes) und gebildete Paare links → rechts
    var matchRight: [Int] = []
    var matchLinks: [Int: Int] = [:]
    var matchSel: Int?
    /// Links-Einträge, deren Paar beim letzten Prüfen falsch war und gelöst wurde
    var matchWrong: Set<Int> = []
    var matchSolved = false
    // Subnetz
    var subPrefix = 24
    var subMoved = false
    var subSolved = false
    /// Nutzbare Adressen beim letzten falschen Prüfen
    var subMiss: Int?
    // Paketweg
    var hop = 0
    /// Falsch angetipptes Gerät bei der Frage des aktuellen Hops
    var hopMiss: String?
    var hopSolved = false
    // Schritte ab 0.7.0 (Logik in Steps07.swift)
    var fillS = FillState()
    var bugS = BuglineState()
    var stepS = StepperState()
    var gitS = GitgraphState()
    var seqS = SequenceState()
    var estS = EstimateState()
    // Schritte ab 0.8.0 (Logik in Steps08.swift)
    var bucketS = BucketsState()
    var termS = TerminalState()
    var packetS = PacketState()
    var simS = SimState()

    // Ergebnis
    var finished = false
    var streakResult: Engine.StreakResult?
    var placeRes: [String]?

    init(engine: Engine, kind: Kind, topic: String?, pathId: String?, lesson: Int = 0) {
        self.engine = engine
        self.kind = kind
        let C = engine.C
        // Rundgang: `topic` ist ein Schritttyp oder fehlt (alle Typen nacheinander)
        let tour = kind == .showcase ? Self.showcaseItems(C).filter { topic == nil || $0.item.type == topic } : []
        self.section = kind == .showcase ? (tour.first?.item.section ?? "bigo") : (topic ?? "bigo")
        self.lessonIndex = lesson
        self.goalBefore = engine.xpToday
        switch kind {
        case .showcase:
            steps = tour.map(\.step)
            showcase = tour.map(\.item)
        case .placement:
            steps = (C.placement[section] ?? []).indices.map { .cp($0) }
        case .lesson:
            for (idx, st) in (C.sections[section]?.lessons[safe: lesson]?.steps ?? []).enumerated() {
                switch st.type {
                case "check":
                    guard idx == 0, let q = st.question else { continue }
                    let pl = engine.placeResult(section, lesson)
                    // Basic: nie Erklärungen überspringen, darum dort kein Angebot aus der Einstufung
                    if pl == nil { steps.append(.check(q)) } else if pl != "new" && Self.canSkip(C.sections[section]) { steps.append(.offer) }
                case "explore.cardSearch": steps.append(.cardSearch(st))
                case "explore.doubling": steps.append(.doubling(st))
                case "name": steps.append(.name(st))
                case "topology" where !(st.nodes ?? []).isEmpty: steps.append(.topology(st))
                case "sort" where (st.sortItems ?? []).count >= 2: steps.append(.sort(st))
                case "match" where (st.pairs ?? []).count >= 2: steps.append(.match(st))
                case "subnet" where Subnet(address: st.address ?? "", prefix: 24) != nil: steps.append(.subnet(st))
                case "trace" where !(st.nodes ?? []).isEmpty && !(st.hops ?? []).isEmpty: steps.append(.trace(st))
                case let t where Steps07.types.contains(t): if let s = Self.step07(st) { steps.append(s) }
                case let t where Steps08.types.contains(t): if let s = Self.step08(st) { steps.append(s) }
                case "predict": if let q = st.question { steps.append(.predict(q)) }
                case "quiz":
                    for id in st.atoms ?? [] where !(C.atoms[id]?.qs.isEmpty ?? true) {
                        steps.append(.q(atom: id, v: engine.variantFor(id), review: false, retry: false))
                    }
                default: break   // unbekannter Typ aus neuerem Inhalt: überspringen
                }
            }
        case .review:
            steps = engine.dueAtoms()
                .filter { (topic == nil || C.atom($0).topic == topic) && (pathId == nil || C.pathOfAtom($0) == pathId) }
                .filter { !(C.atoms[$0]?.qs.isEmpty ?? true) }
                .map { .q(atom: $0, v: engine.variantFor($0), review: true, retry: false) }
        }
        initStep()
        if steps.isEmpty { finish() }
    }

    var current: Step? { steps[safe: i] }
    var atEnd: Bool { i >= steps.count }
    var progress: Double { steps.isEmpty ? 1 : atEnd ? 1 : Double(i) / Double(steps.count) }

    /// Inhalt, mit dem die Session begann; bleibt gültig, auch wenn beim Schließen ein Update übernommen wird
    let content = Content.shared

    func question(_ st: Step) -> Question? {
        let C = content
        switch st {
        case let .q(atom, v, _, _): return C.atoms[atom]?.qs[safe: v]
        case let .predict(q), let .check(q): return q
        case let .cp(i): return C.placement[section]?[safe: i]
        default: return nil
        }
    }

    func initStep() {
        sel = nil; checked = false; ok = nil; lastGraded = nil
        guard let st = current else { return }
        if let q = question(st) {
            // Immer gemischt, auch Einstufungsfragen: sonst verrät die Position die Antwort
            perm = Array(q.options.indices).shuffled()
        }
        switch st {
        case let .cardSearch(p):
            count = p.count ?? 8
            if p.sorted == true { newSortedGame() }
            else {
                target = p.target ?? 37
                cards = (Self.randDistinct(count - 1, 10, 99, exclude: target) + [target]).shuffled()
                upUnsorted = []; found = false
            }
        case let .doubling(p): dn = p.start ?? 15; presses = 0; lastOpDouble = false
        case .topology: tapped = []; focusNode = nil; askPick = nil; askStarted = false
        case let .sort(p):
            let n = (p.sortItems ?? []).count
            sortOrder = Self.shuffledNotIdentity(n); sortSel = nil; sortMarks = nil; sortSolved = false
        case let .match(p):
            let n = (p.pairs ?? []).count
            matchRight = Self.shuffledNotIdentity(n); matchLinks = [:]; matchSel = nil; matchWrong = []; matchSolved = false
        case let .subnet(p):
            let r = Self.subnetRange(p)
            subPrefix = Swift.min(Swift.max(p.prefix ?? 24, r.lowerBound), r.upperBound)
            subMoved = false; subSolved = false; subMiss = nil
        case .trace: hop = 0; hopMiss = nil; hopSolved = false
        case let .fill(p): fillS = FillState(p)
        case .bugline: bugS = BuglineState()
        case .stepper: stepS = StepperState()
        case let .gitgraph(p): gitS = GitgraphState(p)
        case let .sequence(p): seqS = SequenceState(p)
        case let .estimate(p): estS = EstimateState(p)
        case let .buckets(p): bucketS = BucketsState(p)
        case let .terminal(p): termS = TerminalState(p)
        case .packet: packetS = PacketState()
        case let .sim(p): simS = SimState(p)
        default: break
        }
    }

    /// Gemischte Reihenfolge 0..<n, nie schon richtig (ab zwei Einträgen)
    static func shuffledNotIdentity(_ n: Int) -> [Int] {
        let id = Array(0..<n)
        guard n >= 2 else { return id }
        var p = id.shuffled()
        while p == id { p = id.shuffled() }
        return p
    }

    /// Höchstzahl Versuche beim Halbieren: ⌈log2(n + 1)⌉
    var maxTries: Int { Int(ceil(log2(Double(count + 1)))) }

    static func randDistinct(_ k: Int, _ lo: Int, _ hi: Int, exclude: Int? = nil) -> [Int] {
        var set = Set<Int>()
        while set.count < k { let v = Int.random(in: lo...hi); if v != exclude { set.insert(v) } }
        return Array(set)
    }

    func newSortedGame() {
        cards = Self.randDistinct(count, 1, 99).sorted()
        target = cards[Int.random(in: 0..<count)]
        lo = 0; hi = count - 1; upSorted = [:]; flips = 0; found = false
    }

    // MARK: Aktionen

    func select(_ idx: Int) {
        guard !checked, let st = current, question(st) != nil else { return }
        sel = idx
    }

    var canCheck: Bool { sel != nil }

    func check() {
        guard let st = current, let q = question(st) else { return }
        let right = sel != nil && sel == q.answerIndex
        checked = true; ok = right; lastGraded = nil
        if case let .q(atom, v, review, _) = st, kind != .showcase {
            if first[atom] == nil {
                first[atom] = right; firstOrder.append(atom)
                let d = engine.grade(atom, ok: right, boost: boost, variant: v, review: review)
                lastGraded = d; firstInt[atom] = d
                if right { xp += 10; engine.addXP(10) }
            }
            if !right {
                // falsch: kommt in dieser Session in anderer Variante wieder
                let n = max(1, engine.C.atoms[atom]?.qs.count ?? 1)
                steps.append(.q(atom: atom, v: (v + 1) % n, review: review, retry: true))
            }
        }
    }

    func unknown() { sel = -1; checked = true; ok = false }

    func cpAnswer(skip: Bool) {
        guard case let .cp(idx) = current, let q = question(.cp(idx)) else { return }
        cpResults[idx] = skip ? false : sel == q.answerIndex
        next()
    }

    func next() {
        i += 1
        if i < steps.count { initStep() } else { finish() }
    }

    /// Erklärungen überspringen nur außerhalb von Basic: In Basic wird alles Abgefragte vorher erklärt,
    /// eine einzelne Einstufungsfrage deckt das nicht ab.
    static func canSkip(_ s: Section?) -> Bool { (s?.level ?? "Basic") != "Basic" }
    var canSkip: Bool { kind == .lesson && Self.canSkip(content.sections[section]) }

    func skipExplore() {
        guard canSkip else { next(); return }
        boost = true
        steps = steps.enumerated().filter { $0.offset <= i || !$0.element.isExploreOrPredict }.map(\.element)
        next()
    }

    // Spiele
    func flipUnsorted(_ idx: Int) {
        guard !found, !upUnsorted.contains(idx) else { return }
        upUnsorted.append(idx)
        if cards[idx] == target { found = true }
    }
    func flipSorted(_ idx: Int) {
        guard !found, upSorted[idx] == nil, idx >= lo, idx <= hi else { return }
        flips += 1
        let v = cards[idx]
        if v == target { upSorted[idx] = "hit"; found = true }
        else if v < target { upSorted[idx] = "higher"; lo = idx + 1 }
        else { upSorted[idx] = "lower"; hi = idx - 1 }
    }
    // Netzplan
    func topologyExplored(_ p: LessonStep) -> Bool {
        let withInfo = (p.nodes ?? []).filter { $0.info != nil }.map(\.id)
        let need = min(p.minTaps ?? withInfo.count, withInfo.count)
        return tapped.intersection(withInfo).count >= need
    }
    /// Wechselt vom Erkunden zur Frage (eigener Knopf, damit auch die letzte Info gelesen werden kann).
    func startAsk(_ p: LessonStep) {
        guard p.ask != nil, topologyExplored(p) else { return }
        askStarted = true; focusNode = nil
    }
    /// Phase „erkunden“: Info zeigen. Phase „fragen“: ersten Tipp als Antwort festhalten.
    func tapNode(_ id: String, in p: LessonStep) {
        if let ask = p.ask, askStarted {
            guard askPick == nil else { return }
            askPick = id
            focusNode = ask.answer
            return
        }
        tapped.insert(id); focusNode = id
    }

    // Reihenfolge
    func sortTap(_ item: Int) {
        guard !sortSolved else { return }
        sortSel = sortSel == item ? nil : item
    }
    /// Ausgewählten Eintrag um `by` Positionen verschieben (−1 hoch, +1 runter)
    func sortMove(_ item: Int, by: Int) {
        guard !sortSolved, let from = sortOrder.firstIndex(of: item) else { return }
        let to = from + by
        guard sortOrder.indices.contains(to) else { return }
        sortOrder.swapAt(from, to)
        sortSel = item; sortMarks = nil
    }
    func sortCheck() {
        let marks = sortOrder.enumerated().map { $0.offset == $0.element }
        sortMarks = marks; sortSel = nil
        sortSolved = marks.allSatisfy { $0 }
    }

    // Zuordnen
    func matchTapLeft(_ l: Int) {
        guard !matchSolved else { return }
        if matchLinks[l] != nil { matchLinks[l] = nil; matchSel = nil; return }
        matchSel = matchSel == l ? nil : l
    }
    func matchTapRight(_ r: Int) {
        guard !matchSolved else { return }
        let owner = matchLinks.first { $0.value == r }?.key
        if let l = matchSel {
            if let owner { matchLinks[owner] = nil }
            matchLinks[l] = r; matchWrong.remove(l); matchSel = nil
        } else if let owner {
            matchLinks[owner] = nil
        }
    }
    var matchComplete: Bool { !matchRight.isEmpty && matchLinks.count == matchRight.count }
    /// Falsche Paare werden markiert und gelöst
    func matchCheck() {
        let wrong = matchLinks.filter { $0.key != $0.value }.map(\.key)
        for l in wrong { matchLinks[l] = nil }
        matchWrong = Set(wrong); matchSel = nil
        matchSolved = wrong.isEmpty && matchComplete
    }

    // Subnetz
    static func subnetRange(_ p: LessonStep) -> ClosedRange<Int> {
        let lo = Swift.min(Swift.max(p.minPrefix ?? 8, 1), 30)
        let hi = Swift.min(Swift.max(p.maxPrefix ?? 30, lo), 30)
        return lo...hi
    }
    func setPrefix(_ v: Int, in p: LessonStep) {
        let r = Self.subnetRange(p)
        let n = Swift.min(Swift.max(v, r.lowerBound), r.upperBound)
        guard n != subPrefix else { return }
        subPrefix = n; subMoved = true; subMiss = nil
    }
    func subnetCheck(_ p: LessonStep) {
        guard let ask = p.subnetAsk else { return }
        if subPrefix == ask.prefix { subSolved = true; subMiss = nil } else { subMiss = Subnet.usable(subPrefix) }
    }

    // Paketweg
    func traceTap(_ id: String, in p: LessonStep) {
        guard let ask = p.hops?[safe: hop]?.ask, !hopSolved else { return }
        if id == ask.answer { hopSolved = true; hopMiss = nil } else { hopMiss = id }
    }
    /// Frage des aktuellen Hops beantwortet (oder keine da)
    func hopClear(_ p: LessonStep) -> Bool { p.hops?[safe: hop]?.ask == nil || hopSolved }
    func traceDone(_ p: LessonStep) -> Bool { hop >= (p.hops ?? []).count - 1 && hopClear(p) }
    func traceNext(_ p: LessonStep) {
        guard hopClear(p), hop < (p.hops ?? []).count - 1 else { return }
        hop += 1; hopMiss = nil; hopSolved = false
    }

    /// „Lösung zeigen“ ist da: nach `Steps07.revealAfter` falschen „Prüfen“ (nur Typen ab 0.7.0)
    var canReveal: Bool {
        switch current {
        case .fill: return fillS.canReveal
        case .bugline: return bugS.canReveal
        case let .stepper(p): return stepS.canReveal(p)
        case .gitgraph: return gitS.canReveal
        case .sequence: return seqS.canReveal
        case .estimate: return estS.canReveal
        case .buckets: return bucketS.canReveal
        case let .terminal(p): return !termS.done(p) && termS.canReveal
        case let .packet(p): return !packetS.done(p) && packetS.canReveal
        case .sim: return simS.canReveal
        default: return false
        }
    }
    /// Setzt die richtige Lösung ein; danach erscheint `explain` und „Weiter“ wird aktiv
    func reveal() {
        switch current {
        case let .fill(p): fillS.reveal(p)
        case let .bugline(p): bugS.reveal(p)
        case let .stepper(p): stepS.reveal(p)
        case let .gitgraph(p): gitS.reveal(p)
        case let .sequence(p): seqS.reveal(p)
        case let .estimate(p): estS.reveal(p)
        case let .buckets(p): bucketS.reveal(p)
        case let .terminal(p): termS.reveal(p)
        case let .packet(p): packetS.reveal(p)
        case let .sim(p): simS.reveal(p)
        default: break
        }
    }

    func doubleN() { dn = dn * 2 + 1; presses += 1; lastOpDouble = true }
    func jumpMillion() { dn = (1 << 20) - 1; presses += 1; lastOpDouble = false }

    var exploreReady: Bool {
        switch current {
        case .cardSearch: return found
        case .doubling: return presses > 0
        case let .topology(p): return topologyExplored(p) && (p.ask == nil || askPick != nil)
        case .sort: return sortSolved
        case .match: return matchSolved
        case let .subnet(p): return p.subnetAsk == nil ? subMoved : subSolved
        case let .trace(p): return traceDone(p)
        case .fill: return fillS.solved
        case .bugline: return bugS.solved
        case let .stepper(p): return stepS.done(p)
        case .gitgraph: return gitS.solved
        case .sequence: return seqS.solved
        case .estimate: return estS.solved
        case .buckets: return bucketS.solved
        case let .terminal(p): return termS.done(p)
        case let .packet(p): return packetS.done(p)
        case .sim: return simS.solved
        default: return true
        }
    }

    // MARK: Abschluss

    private func finish() {
        guard !finished else { return }
        finished = true
        if kind == .showcase { return }   // Rundgang verändert den Lernstand nicht
        if kind == .placement {
            let C = engine.C
            let cp = C.placement[section] ?? []
            let res: [String] = (C.sections[section]?.lessons ?? []).indices.map { l in
                let idx = cp.indices.filter { cp[$0].lesson == l }
                let okN = idx.filter { cpResults[$0] == true }.count
                return idx.isEmpty ? "new" : okN == idx.count ? "known" : okN > 0 ? "partial" : "new"
            }
            placeRes = res
            engine.state.place = res
            // bekannte Lektionen: ihre Atome steigen auf Stufe 3 ein
            for (l, r) in res.enumerated() where r == "known" { engine.lessonAtoms(section, l).forEach(engine.enterKnown) }
            engine.save()
            return
        }
        if kind == .lesson {
            xp += 10; engine.addXP(10)
            engine.completeLesson(section: section, index: lessonIndex)
        }
        streakResult = engine.countStreak()
    }
}
