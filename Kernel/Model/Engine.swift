import Foundation
import SwiftData
import Observation
import SwiftUI

enum Tab: Hashable { case today, courses, memory, settings }
enum Route: Hashable { case path(String), section(String) }

enum NodeState { case done, known, current, locked }

struct TodayTask: Hashable {
    enum Kind { case review, lesson }
    var kind: Kind
    var atom: String?
    var sec: String?
    var i: Int?
    var ok: Bool?
    var done = false
    var locked = false
    var note: String?
}

struct TodayBranch: Hashable {
    var path: LearningPath
    var tasks: [TodayTask]
    var open: Int
    var done: Bool
}

/// Scheduler, Regeln und Navigation. Hält AppState und das Event-Log aus SwiftData;
/// der Lernstand pro Atom (`mem`) wird aus den Ereignissen berechnet.
@MainActor
@Observable
final class Engine {
    static let goal = 30
    /// Wird nach einem Inhalts-Update erhöht, damit Ansichten neu zeichnen.
    private(set) var contentGeneration = 0
    var C: Content { _ = contentGeneration; return Content.shared }

    /// Übernimmt heruntergeladene Inhalte. Während einer Session erst danach.
    func applyContentUpdate() {
        guard session == nil else { pendingContentUpdate = true; return }
        Content.reload()
        pendingContentUpdate = false
        contentGeneration += 1
        // Ein geöffneter Pfad oder Abschnitt kann mit seiner Quelle verschwunden sein
        if !coursesPath.allSatisfy({ r in
            switch r {
            case .path(let id): path(id) != nil
            case .section(let id): C.sections[id] != nil
            }
        }) { coursesPath = [] }
        replay()
    }
    private(set) var pendingContentUpdate = false

    // MARK: Add-ons (pro Gerät eingeschaltet)

    private(set) var enabledAddons: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "addons.enabled") ?? [])
    func setAddon(_ id: String, on: Bool) {
        if on { enabledAddons.insert(id) } else { enabledAddons.remove(id) }
        UserDefaults.standard.set(Array(enabledAddons), forKey: "addons.enabled")
    }

    // MARK: Lernen (pro Gerät): Tagesbudget für neue Atome, Demo-Modus

    static let budgetOptions = [6, 12, 20, 30]
    static let defaultBudget = 12
    nonisolated private static func storedBudget() -> Int {
        let v = UserDefaults.standard.integer(forKey: "learn.newBudget")
        return budgetOptions.contains(v) ? v : defaultBudget
    }
    /// Wie viele neue Atome pro Tag, bevor beim Start einer neuen Lektion ein Hinweis kommt
    private(set) var newBudget: Int = Engine.storedBudget()
    func setNewBudget(_ n: Int) {
        guard Self.budgetOptions.contains(n) else { return }
        newBudget = n
        UserDefaults.standard.set(n, forKey: "learn.newBudget")
    }
    /// Demo-Modus: kein Tagesbudget, zum Ausprobieren und Vorführen
    private(set) var demoMode: Bool = UserDefaults.standard.bool(forKey: "learn.demoMode")
    func setDemoMode(_ on: Bool) {
        demoMode = on
        UserDefaults.standard.set(on, forKey: "learn.demoMode")
    }

    /// Lernpfade, wie der Nutzer sie sieht: mit den Abschnitten eingeschalteter Add-ons
    var paths: [LearningPath] { C.paths(withAddons: enabledAddons) }
    func path(_ id: String) -> LearningPath? { paths.first { $0.id == id } }
    /// Farbe eines Abschnitts: Marke des Add-ons, sonst Farbe des Lernpfads
    func color(of sid: String, in path: LearningPath? = nil) -> Color {
        if let b = C.addonOf(sid)?.brand { return K.brand(b) }
        return K.path((path ?? homePathFor(sid)).color)
    }
    /// Farbe einer Session: Lektionen tragen die Farbe ihres Abschnitts (auch Add-on-Marke),
    /// Wiederholungen mischen Abschnitte und nehmen die Pfadfarbe ihres ersten Atoms.
    func color(of S: SessionModel) -> Color {
        if S.kind == .review, case let .q(atom, _, _, _)? = S.steps.first, let sid = C.atoms[atom]?.topic {
            return K.path(homePathFor(sid).color)
        }
        return color(of: S.section)
    }
    func pathsOf(_ sid: String) -> [LearningPath] { C.pathsOf(sid).compactMap { path($0.id) } }

    private let context: ModelContext
    private(set) var state: AppState
    private(set) var events: [ReviewEvent] = []
    private(set) var mem: [String: MemState] = [:]
    /// „Jetzt“ – wird beim Aktivieren der App aktualisiert.
    var now = Date()

    // Navigation
    var tab: Tab = .today
    var coursesPath: [Route] = []
    var session: SessionModel?

    init(context: ModelContext) {
        self.context = context
        state = AppState()
        reload()
    }

    /// Lädt Zustand und Ereignisse neu, etwa nach einem CloudKit-Import von einem anderen Gerät.
    func reload() {
        let states = (try? context.fetch(FetchDescriptor<AppState>(sortBy: [SortDescriptor(\.startDate)]))) ?? []
        if let first = states.first {
            state = first
            // Zwei Geräte können vor dem ersten Sync je eine Zeile anlegen: die älteste gewinnt.
            for dup in states.dropFirst() { context.delete(dup) }
        } else {
            // Neue Installation: leer, ohne Beispiel-Fortschritt
            state = AppState()
            context.insert(state)
        }
        events = (try? context.fetch(FetchDescriptor<ReviewEvent>(sortBy: [SortDescriptor(\.at)]))) ?? []
        replay()
        save()
    }

    /// Beispiel-Fortschritt (nur Demo-Modus): Startwerte für einige Atome, XP, Streak, zwei fertige Abschnitte.
    func applySample() {
        for (k, (id, s, last, reps, lapses)) in Seed.memories.enumerated() {
            let e = ReviewEvent(kind: .seed, day: last, atomId: id)
            e.seedS = s; e.seedReps = reps; e.seedLapses = lapses
            e.at = Date.distantPast.addingTimeInterval(Double(k))
            context.insert(e)
            events.append(e)
        }
        state.xp = Seed.xp
        state.streak = Seed.streak
        state.lastStreakDay = day - 1
        state.streakHistory = Seed.streakHistory.map { day + $0 }
        for (sid, st) in Seed.courses where state.courses[sid] == nil { state.courses[sid] = st }
        replay()
        save()
    }

    /// Spielt alle Ereignisse in Reihenfolge ab und berechnet daraus den Lernstand.
    private func replay() {
        var m: [String: MemState] = [:]
        for e in events.sorted(by: { ($0.day, $0.at) < ($1.day, $1.at) }) where C.atoms[e.atomId] != nil {
            switch e.kind {
            case .seed:
                m[e.atomId] = MemState(s: e.seedS, last: e.day, reps: e.seedReps, lapses: e.seedLapses)
            case .known:
                if m[e.atomId] == nil { m[e.atomId] = MemState(s: 7, last: e.day, reps: 1, lapses: 0) }
            case .grade:
                if var x = m[e.atomId] {
                    x.s = e.ok ? x.s * 2.5 : max(1, x.s * 0.3)
                    x.last = e.day; x.reps += 1
                    if !e.ok { x.lapses += 1 }
                    m[e.atomId] = x
                } else {
                    m[e.atomId] = MemState(s: e.ok ? (e.boost ? 5 : 2) : 1, last: e.day, reps: 1, lapses: e.ok ? 0 : 1)
                }
            case .lesson: break
            }
        }
        mem = m
    }

    private func append(_ e: ReviewEvent) {
        context.insert(e)
        events.append(e)
        replay()
        save()
    }

    func save() { try? context.save() }

    // MARK: Tag

    var day: Int {
        let cal = Calendar.current
        let d = cal.dateComponents([.day], from: cal.startOfDay(for: state.startDate), to: cal.startOfDay(for: now)).day ?? 0
        return d + state.dayOffset
    }

    func advanceDay() { state.dayOffset += 1; save() }

    /// Alles löschen; danach leer wie eine neue Installation, mit `sample` (Demo-Modus) mit Beispieldaten.
    func reset(sample: Bool = false) {
        session = nil
        try? context.delete(model: ReviewEvent.self)
        try? context.delete(model: AppState.self)
        try? context.save()
        coursesPath = []
        reload()
        if sample { applySample() }
    }

    // MARK: Scheduler  R = 0.9^(t/S), fällig ab t ≥ round(S)

    func R(_ id: String) -> Double? {
        guard let m = mem[id] else { return nil }
        return pow(0.9, Double(max(0, day - m.last)) / m.s)
    }
    func ivl(_ m: MemState) -> Int { max(1, Int(m.s.rounded())) }
    /// Sechs sichtbare Stufen: 1 T, 3 T, 1 Wo, 3 Wo, 2 Mon, 6 Mon
    func stage(_ m: MemState) -> Int {
        let d = ivl(m)
        return d <= 1 ? 1 : d <= 3 ? 2 : d <= 7 ? 3 : d <= 21 ? 4 : d <= 60 ? 5 : 6
    }
    func isDue(_ id: String) -> Bool { guard let m = mem[id] else { return false }; return day - m.last >= ivl(m) }
    func dueAtoms() -> [String] {
        C.atomOrder.filter(isDue).sorted { (R($0) ?? 0) < (R($1) ?? 0) }
    }
    func dueIn(_ id: String) -> Int { mem[id].map { $0.last + ivl($0) - day } ?? 0 }

    /// Bewertet den ersten Versuch. Gibt das neue Intervall in Tagen zurück.
    @discardableResult
    func grade(_ id: String, ok: Bool, boost: Bool, variant: Int, review: Bool) -> Int {
        let e = ReviewEvent(kind: .grade, day: day, atomId: id)
        e.ok = ok; e.boost = boost; e.variant = variant; e.review = review
        e.variantId = C.atoms[id]?.qs[safe: variant]?.id ?? ""
        append(e)
        return mem[id].map(ivl) ?? 1
    }
    func variantFor(_ id: String) -> Int {
        guard let m = mem[id], let a = C.atoms[id], !a.qs.isEmpty else { return 0 }
        return m.reps % a.qs.count
    }
    /// Einstufung „bekannt“: Atome steigen auf Stufe 3 ein (fällig in einer Woche).
    func enterKnown(_ id: String) {
        guard mem[id] == nil else { return }
        append(ReviewEvent(kind: .known, day: day, atomId: id))
    }
    func completeLesson(section: String, index: Int) {
        let e = ReviewEvent(kind: .lesson, day: day)
        e.section = section; e.lesson = index
        append(e)
    }

    // MARK: Streak, XP, Log

    var shownStreak: Int { state.lastStreakDay >= day - 1 ? state.streak : 0 }

    enum StreakResult { case pending, already, counted }
    /// Der Streak zählt nur, wenn alle fälligen Wiederholungen erledigt sind.
    func countStreak() -> StreakResult {
        if !dueAtoms().isEmpty { return .pending }
        if state.lastStreakDay == day { return .already }
        state.streak = state.lastStreakDay == day - 1 ? state.streak + 1 : 1
        state.lastStreakDay = day
        if !state.streakHistory.contains(day) { state.streakHistory.append(day) }
        save()
        return .counted
    }

    var xpToday: Int { state.xpDayDay == day ? state.xpDayValue : 0 }
    func addXP(_ n: Int) {
        state.xp += n
        state.xpDayValue = xpToday + n
        state.xpDayDay = day
        save()
    }

    /// Was heute erledigt wurde, abgeleitet aus dem Event-Log.
    var todayLog: [LogItem] {
        events.filter { $0.day == day }.sorted { $0.at < $1.at }.compactMap { e in
            switch e.kind {
            case .grade where e.review && C.atoms[e.atomId] != nil: return LogItem(k: .review, atom: e.atomId, ok: e.ok)
            case .lesson where C.sections[e.section]?.lessons.indices.contains(e.lesson) == true: return LogItem(k: .lesson, sec: e.section, i: e.lesson)
            default: return nil
            }
        }
    }

    // MARK: Abschnitte

    func placeCount(_ k: String) -> Int { state.place?.filter { $0 == k }.count ?? 0 }

    func topicR(_ topic: String) -> Double? {
        let rs = C.atomsOf(topic).compactMap(R)
        return rs.isEmpty ? nil : rs.reduce(0, +) / Double(rs.count)
    }

    /// Atome, die eine Lektion abfragt (aus ihren quiz-Schritten).
    func lessonAtoms(_ sid: String, _ i: Int) -> [String] {
        (C.sections[sid]?.lessons[safe: i]?.steps ?? []).filter { $0.type == "quiz" }.flatMap { $0.atoms ?? [] }
    }
    /// Erledigt, wenn sie abgeschlossen wurde oder alle ihre Atome schon im Gedächtnis sind.
    func lessonLearned(_ sid: String, _ i: Int) -> Bool {
        if events.contains(where: { $0.kind == .lesson && $0.section == sid && $0.lesson == i }) { return true }
        let a = lessonAtoms(sid, i)
        return !a.isEmpty && a.allSatisfy { mem[$0] != nil }
    }
    /// Einstufung gilt für den Abschnitt mit Kurs-Einstufung (im Prototyp O-Klassen).
    func placeResult(_ sid: String, _ i: Int) -> String? { C.placement[sid] != nil ? state.place?[safe: i] : nil }

    // MARK: Tagesbudget

    /// „Neu heute“: verschiedene Atome, die heute zum ersten Mal bewertet wurden.
    /// Einstufung („bekannt“) und Startwerte sind kein neuer Stoff: Atome, die so schon einen Lernstand hatten, zählen nicht.
    var newToday: Int {
        var firstKind: [String: (day: Int, grade: Bool)] = [:]
        for e in events.sorted(by: { ($0.day, $0.at) < ($1.day, $1.at) }) where e.kind != .lesson {
            if firstKind[e.atomId] == nil { firstKind[e.atomId] = (e.day, e.kind == .grade) }
        }
        let today = day
        return firstKind.values.filter { $0.grade && $0.day == today }.count
    }
    /// Neue Atome einer Lektion: Atome ihrer quiz-Schritte ohne Lernstand.
    func newAtoms(_ sid: String, _ i: Int) -> Int {
        Set(lessonAtoms(sid, i)).filter { mem[$0] == nil }.count
    }
    /// Start dieser Lektion überschreitet das Tagesbudget. Nie für gelernte Lektionen, die erste des Tages oder im Demo-Modus.
    func overBudget(_ sid: String, _ i: Int) -> Bool {
        guard !demoMode, !lessonLearned(sid, i) else { return false }
        let n = newToday
        return n > 0 && n + newAtoms(sid, i) > newBudget
    }

    /// Hinweis statt Sperre, wenn eine neue Lektion das Tagesbudget überschreitet.
    struct BudgetHint: Identifiable {
        let id = UUID()
        let section: String
        let lesson: Int
        let newToday: Int
        let due: Int
    }
    var budgetHint: BudgetHint?

    /// Nächste offene Lektion eines Abschnitts.
    func nextLesson(_ sid: String) -> Int? {
        guard let s = C.sections[sid] else { return nil }
        return s.lessons.indices.first { !lessonLearned(sid, $0) && placeResult(sid, $0) != "known" }
    }
    var bigoLearned: Bool { lessonLearned("bigo", 0) }

    /// Zustand der Lektionen eines Abschnitts.
    func nodeStates(_ id: String) -> [NodeState] {
        let s = C.section(id), n = s.lessons.count
        if state.courses[id] == "done" { return Array(repeating: .done, count: n) }
        if state.courses[id] == nil && s.lessons.allSatisfy({ $0.steps == nil }) { return Array(repeating: .locked, count: n) }
        let next = nextLesson(id)
        return (0..<n).map { i in
            lessonLearned(id, i) ? .done : placeResult(id, i) == "known" ? .known : i == next ? .current : .locked
        }
    }

    func homePathFor(_ sid: String) -> LearningPath {
        let P = path(state.path) ?? paths[0]
        if P.sections.contains(sid) { return P }
        let home = C.pathsOf(sid).first.flatMap { path($0.id) } ?? P
        return home
    }

    /// Laufende Abschnitte (für die Links auf „Heute“).
    var activeSections: [String] { C.sectionOrder.filter { state.courses[$0] == "active" } }

    func toggleWatch(_ id: String) {
        if state.watch.contains(id) { state.watch.removeAll { $0 == id } } else { state.watch.append(id) }
        save()
    }

    func setHomePath(_ id: String) { state.path = id; save() }

    func toggleLang(_ id: String) -> Bool {
        let has = state.langs.contains(id)
        if has && state.langs.count == 1 { return false }
        if has { state.langs.removeAll { $0 == id } }
        else {
            state.langs = C.langs.map(\.id).filter { $0 == id || state.langs.contains($0) }
            state.codeTab = id
        }
        save()
        return true
    }
    func setCodeTab(_ id: String) { state.codeTab = id; save() }

    // MARK: Heute als Git-Graph: ein Branch pro Lernpfad

    func todayPlan() -> [TodayBranch] {
        let log = todayLog, due = dueAtoms()
        var branches: [TodayBranch] = []
        for P in paths {
            var done: [TodayTask] = [], open: [TodayTask] = [], locked: [TodayTask] = []
            for x in log {
                if x.k == .review, let a = x.atom, C.pathOfAtom(a) == P.id {
                    done.append(TodayTask(kind: .review, atom: a, ok: x.ok, done: true))
                }
                if x.k == .lesson, let s = x.sec, C.pathsOf(s).first?.id == P.id {
                    done.append(TodayTask(kind: .lesson, sec: s, i: x.i, ok: true, done: true))
                }
            }
            for a in due where C.pathOfAtom(a) == P.id { open.append(TodayTask(kind: .review, atom: a)) }
            // nächste Lektion aktiver Abschnitte, immer startbar; über dem Tagesbudget mit Hinweis beim Start
            for sid in P.sections where state.courses[sid] == "active" && C.pathsOf(sid).first?.id == P.id {
                guard let i = nextLesson(sid) else { continue }
                if C.section(sid).isPlayable(i) {
                    open.append(TodayTask(kind: .lesson, sec: sid, i: i, note: overBudget(sid, i) ? "tagesbudget erreicht" : nil))
                } else {
                    locked.append(TodayTask(kind: .lesson, sec: sid, i: i, locked: true, note: "im prototyp noch nicht gebaut"))
                }
            }
            if !done.isEmpty || !open.isEmpty {
                branches.append(TodayBranch(path: P, tasks: done + open + locked, open: open.count, done: open.isEmpty))
            }
        }
        return branches
    }

    var nextDueIn: Int? { mem.keys.map(dueIn).min() }

    // MARK: Sessions

    func startSection(_ kind: SessionModel.Kind, section: String = "bigo", lesson: Int? = nil) {
        if state.courses[section] == nil { state.courses[section] = "active"; save() }
        startSession(kind, topic: section, lesson: lesson)
    }

    /// Lektion: `topic` ist der Abschnitt, ohne `lesson` die nächste spielbare (sonst Lektion 01 zum Üben).
    /// Überschreitet eine neue Lektion das Tagesbudget, erscheint erst ein Hinweis (`budgetHint`); `force` startet trotzdem.
    func startSession(_ kind: SessionModel.Kind, topic: String? = nil, pathId: String? = nil, lesson: Int? = nil, force: Bool = false) {
        var lessonIndex = 0
        if kind == .lesson {
            let sid = topic ?? "bigo"
            let s = C.sections[sid]
            lessonIndex = lesson ?? nextLesson(sid).flatMap { s?.isPlayable($0) == true ? $0 : nil } ?? s?.firstPlayable ?? 0
            guard s?.isPlayable(lessonIndex) == true else { return }
            if !force && overBudget(sid, lessonIndex) {
                budgetHint = BudgetHint(section: sid, lesson: lessonIndex, newToday: newToday, due: dueAtoms().count)
                return
            }
        }
        budgetHint = nil
        session = SessionModel(engine: self, kind: kind, topic: kind == .lesson ? (topic ?? "bigo") : topic,
                               pathId: pathId, lesson: lessonIndex)
    }
    /// Demo-Modus: Rundgang durch die Schritttypen (`type` = ein Typ, sonst alle)
    func startShowcase(_ type: String? = nil) {
        budgetHint = nil
        session = SessionModel(engine: self, kind: .showcase, topic: type, pathId: nil)
    }
    func endSession() {
        session = nil
        if pendingContentUpdate { applyContentUpdate() }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
