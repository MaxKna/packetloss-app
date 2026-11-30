import Foundation

#if DEBUG
/// Nur in Debug-Builds: Startargumente für Simulator-Screenshots (.github/workflows/screenshots.yml).
///
///     -plScreen today|courses|path|section|memory|settings|lesson|showcase|fresh
///     -plSection <id>   Abschnitt für section/lesson (Standard: erster Abschnitt des ersten Pfads)
///     -plLesson <n>     Lektion (Standard 0)
///     -plStep <n>       Schritt der Lektion (Standard 0)
///     -plAnswer <n>     wählt Option n der Frage und prüft sie
///
/// Setzt den Lernstand zurück und legt Beispiel-Fortschritt an, damit jede Seite Daten zeigt.
/// `fresh` zeigt „Heute“ wie nach einer neuen Installation: ohne jeden Fortschritt.
@MainActor
enum ScreenshotHook {
    static func apply(_ E: Engine) {
        let d = UserDefaults.standard
        guard let screen = d.string(forKey: "plScreen") else { return }
        if screen == "fresh" { E.reset(); E.tab = .today; return }
        seed(E)
        let P = E.paths.first
        let sid = d.string(forKey: "plSection") ?? P?.sections.first ?? "bigo"
        switch screen {
        case "courses": E.tab = .courses
        case "path": E.tab = .courses; E.coursesPath = P.map { [.path($0.id)] } ?? []
        case "section": E.tab = .courses; E.coursesPath = P.map { [.path($0.id), .section(sid)] } ?? []
        case "memory": E.tab = .memory
        case "settings": E.tab = .settings
        case "lesson":
            E.startSession(.lesson, topic: sid, lesson: d.integer(forKey: "plLesson"), force: true)
            guard let S = E.session else { return }
            S.i = min(d.integer(forKey: "plStep"), max(0, S.steps.count - 1))
            S.initStep()
            if d.object(forKey: "plAnswer") != nil {
                S.select(d.integer(forKey: "plAnswer"))
                S.check()
            }
        case "showcase":
            E.startShowcase()
            guard let S = E.session else { return }
            S.i = min(d.integer(forKey: "plStep"), max(0, S.steps.count - 1))
            S.initStep()
        default: E.tab = .today
        }
    }

    /// Fortschritt über drei Wochen: erste Abschnitte gelernt, einige Wiederholungen heute fällig.
    static func seed(_ E: Engine) {
        E.reset()
        let C = E.C
        let secs = E.paths.flatMap(\.sections).filter { !C.atomsOf($0).isEmpty }
        let st = E.state
        // Der erste Abschnitt läuft, der zweite ist fertig, der dritte und vierte laufen gerade an
        for (k, sid) in secs.prefix(4).enumerated() { st.courses[sid] = k == 1 ? "done" : "active" }
        for (k, sid) in secs.prefix(3).enumerated() {
            let atoms = C.atomsOf(sid)
            let start = -20 + k * 4
            for (j, a) in atoms.prefix(k == 2 ? 2 : atoms.count).enumerated() {
                // Erstes Lernen, dann Wiederholungen im wachsenden Abstand
                var day = start + j % 3, gap = 2
                while day <= -1 {
                    st.dayOffset = day
                    E.grade(a, ok: (j + day) % 5 != 0, boost: false, variant: 0, review: day != start + j % 3)
                    day += gap; gap = gap * 5 / 2 + (j % 2)
                }
            }
            let lessons = C.section(sid).lessons.indices.filter { C.section(sid).isPlayable($0) }
            for i in lessons.prefix(k == 1 ? lessons.count : 1) {
                st.dayOffset = start; E.completeLesson(section: sid, index: i)
            }
        }
        st.dayOffset = 0
        st.streakHistory = [-20, -19, -18, -16, -15, -14, -12, -11, -9, -8, -7, -5, -4, -3, -2, -1]
        st.streak = 5; st.lastStreakDay = -1
        st.xpDayDay = 0; st.xpDayValue = 20; st.xp = 1240
        E.save()
        E.reload()
    }
}
#endif
