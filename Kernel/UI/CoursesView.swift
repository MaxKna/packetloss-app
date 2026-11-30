import SwiftUI

/// Tab „Kurse“: Lernpfade → Pfad-Detail → Abschnitt-Detail
struct CoursesView: View {
    @Environment(Engine.self) private var E

    var body: some View {
        @Bindable var E = E
        NavigationStack(path: $E.coursesPath) {
            PathList()
                .navigationDestination(for: Route.self) { r in
                    switch r {
                    case .path(let id): PathDetail(pid: id)
                    case .section(let id): SectionDetail(sid: id)
                    }
                }
        }
    }
}

struct BackLink: View {
    let text: String
    @Environment(Engine.self) private var E
    var body: some View {
        Button { if !E.coursesPath.isEmpty { E.coursesPath.removeLast() } } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left").font(.ui(.callout, .semibold))
                Text(text)
            }
            .font(.ui(.callout, .medium)).foregroundStyle(K.muted)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PathList: View {
    @Environment(Engine.self) private var E
    var body: some View {
        TabPage {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(text: "\(E.paths.count) Lernpfade · \(Set(E.paths.flatMap(\.sections)).count) Abschnitte")
                Text("Lernpfade").font(.ui(.largeTitle, .semibold)).tracking(-0.5)
                Text("Jeder Pfad ist eine empfohlene Reihenfolge. Jeden Abschnitt kannst du auch einzeln starten.")
                    .font(.ui(.body)).foregroundStyle(K.muted)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 12)], spacing: 12) {
                ForEach(E.paths) { P in
                    NavigationLink(value: Route.path(P.id)) { PathTile(P: P) }
                        .buttonStyle(TileButtonStyle())
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Lernpfad als Kachel: Illustration in der Pfadfarbe, Name, Umfang, Fortschritt.
struct PathTile: View {
    @Environment(Engine.self) private var E
    let P: LearningPath

    var body: some View {
        let c = K.path(P.color)
        let st = P.sections.map { E.state.courses[$0] }
        let done = st.filter { $0 == "done" }.count
        let active = P.sections.first { E.state.courses[$0] == "active" }
        let total = P.sections.reduce(0) { $0 + E.C.section($1).minutes }
        let home = E.state.path == P.id
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Rectangle().fill(c.opacity(0.08))
                Illo(kind: P.art, color: c)
                    .padding(.horizontal, 28).padding(.vertical, 16)
                if home {
                    Text("Startseite").font(.code(.footnote, .medium)).foregroundStyle(c)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(K.surface.opacity(0.85), in: Capsule())
                        .padding(8)
                }
            }
            .frame(height: 92)
            .overlay(alignment: .bottom) { Rectangle().fill(c.opacity(0.18)).frame(height: 1) }

            VStack(alignment: .leading, spacing: 6) {
                Text(P.name).font(.ui(.body, .semibold)).tracking(-0.2)
                    .foregroundStyle(K.ink).lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                Text("\(P.sections.count) Abschnitte · \(Fmt.dur(total))").font(.ui(.footnote)).foregroundStyle(K.muted)
                Segs(path: P).padding(.top, 2)
                Group {
                    if let a = active {
                        Text("Weiter: \(E.C.section(a).name)").foregroundStyle(c)
                    } else if done > 0 {
                        Text("\(done) von \(P.sections.count) fertig").foregroundStyle(K.muted)
                    } else {
                        Text("Noch nicht begonnen").foregroundStyle(K.muted)
                    }
                }
                .font(.code(.footnote)).lineLimit(1)
            }
            .padding(12)
        }
        .background(K.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(home ? c.opacity(0.45) : K.line))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Lernpfad öffnen")
    }
}

/// Dezentes Eindrücken statt Hervorhebung
struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PathDetail: View {
    @Environment(Engine.self) private var E
    let pid: String
    var body: some View {
        let P = E.path(pid) ?? E.paths[0], c = K.path(P.color)
        let total = P.sections.reduce(0) { $0 + E.C.section($1).minutes }
        TabPage {
            BackLink(text: "Lernpfade")
            ZStack(alignment: .topTrailing) {
                Illo(kind: P.art, color: c).frame(width: 150, height: 100).opacity(0.16).offset(x: 6, y: -10)
                VStack(alignment: .leading, spacing: 8) {
                    Text(P.name).font(.ui(.largeTitle, .semibold)).tracking(-0.5)
                    Text(P.desc).font(.ui(.body)).foregroundStyle(K.ink2)
                    Text("\(P.sections.count) Abschnitte · \(Fmt.dur(total))").font(.ui(.footnote)).foregroundStyle(K.muted)
                    Segs(path: P)
                    if E.state.path == pid {
                        Text("Auf deiner Startseite").font(.ui(.footnote, .medium)).foregroundStyle(c)
                    } else {
                        Button("Auf die Startseite") { E.setHomePath(pid) }.kButton(.outline, small: true, full: false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Abschnitte")
                Note(text: "Empfohlene Reihenfolge. Jeden Abschnitt kannst du auch einzeln starten.")
                VStack(spacing: 0) {
                    ForEach(Array(P.sections.enumerated()), id: \.offset) { i, sid in
                        NavigationLink(value: Route.section(sid)) { SectionRow(sid: sid, idx: i, P: P) }.buttonStyle(.plain)
                        Hairline()
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct StatusText: View {
    @Environment(Engine.self) private var E
    let sid: String
    var body: some View {
        let s = E.C.section(sid), st = E.state.courses[sid]
        let (t, c): (String, Color) =
            st == "done" ? ("fertig", K.ok) :
            st == "active" ? ("aktiv", E.color(of: sid)) :
            s.soon ? (E.state.watch.contains(sid) ? ("vorgemerkt", K.warn) : ("bald", K.muted)) :
            ("verfügbar", K.ink)
        Text(t.sentenceCased).font(.ui(.footnote, .medium)).foregroundStyle(c)
    }
}

struct SectionRow: View {
    @Environment(Engine.self) private var E
    let sid: String, idx: Int, P: LearningPath
    var body: some View {
        let s = E.C.section(sid)
        let others = E.pathsOf(sid).filter { $0.id != P.id }
        let soon = s.soon && E.state.courses[sid] == nil
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("§\(Fmt.pad(idx + 1))").font(.code(.footnote)).foregroundStyle(E.color(of: sid, in: P)).frame(width: 36, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                if let a = E.C.addonOf(sid) { AddonBadge(addon: a, color: E.color(of: sid, in: P)) }
                Text(s.name).font(.ui(.headline, .semibold)).foregroundStyle(soon ? K.muted : K.ink)
                Text("\(s.sub) · \(s.lessons.count) Lektionen" + (others.isEmpty ? "" : " · auch in \(others.map(\.short).joined(separator: ", "))"))
                    .font(.ui(.callout)).foregroundStyle(K.muted)
            }
            Spacer(minLength: 8)
            StatusText(sid: sid)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

struct SectionDetail: View {
    @Environment(Engine.self) private var E
    let sid: String
    @State private var openRow: Int?? = .none   // .none = Standard (aktuelle Lektion)

    var body: some View {
        let s = E.C.section(sid), st = E.state.courses[sid]
        let P: LearningPath = {
            if case let .path(pid)? = E.coursesPath.first, let p = E.path(pid), p.sections.contains(sid) { return p }
            return E.homePathFor(sid)
        }()
        let c = E.color(of: sid, in: P)
        let others = E.pathsOf(sid).filter { $0.id != P.id }
        TabPage {
            BackLink(text: P.name)
            if let a = E.C.addonOf(sid), a.brand != nil { BrandBanner(addon: a) }
            ZStack(alignment: .topTrailing) {
                Illo(kind: s.art, color: c).frame(width: 150, height: 100).opacity(0.16).offset(x: 6, y: -10)
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: "§\(Fmt.pad((P.sections.firstIndex(of: sid) ?? 0) + 1)) · \(s.level) · \(s.lessons.count) Lektionen · \(Fmt.dur(s.minutes))")
                    if let a = E.C.addonOf(sid), a.brand == nil { AddonBadge(addon: a, color: c) }
                    Text(s.name).font(.ui(.largeTitle, .semibold)).tracking(-0.5)
                    Text(s.desc).font(.ui(.body)).foregroundStyle(K.ink2)
                    if !others.isEmpty {
                        Text("Auch im Pfad \(others.map(\.name).joined(separator: ", "))").font(.ui(.footnote)).foregroundStyle(K.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Panel { startPanel(s: s, st: st, c: c) }
            if let learn = s.learn {
                VStack(alignment: .leading, spacing: 10) {
                    Label2(text: "lernziele")
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(learn, id: \.self) { x in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("→").font(.code(.callout)).foregroundStyle(c).frame(width: 18, alignment: .leading)
                                Text(x).font(.ui(.body))
                            }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "voraussetzungen")
                if s.prereq.isEmpty {
                    Note(text: "Keine. Du kannst direkt einsteigen.")
                } else {
                    Flow(spacing: 8) {
                        ForEach(s.prereq, id: \.self) { pid in
                            let met = E.state.courses[pid] != nil
                            Button { E.coursesPath.append(.section(pid)) } label: {
                                Text((met ? "✓ " : "") + E.C.section(pid).name).font(.code(.footnote))
                                    .foregroundStyle(met ? K.ok : K.ink)
                                    .padding(.horizontal, 12).frame(minHeight: 44)
                                    .background(K.surface, in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(met ? K.ok.opacity(0.4) : K.line2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Note(text: "Empfohlen, aber keine Pflicht.")
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "lektionen")
                if s.allReal { LessonRail(sid: sid, color: c, openRow: $openRow) }
                else { Note(text: "\(s.lessons.count) Lektionen werden gerade erstellt.") }
                if sid == "bigo" {
                    Note(text: "Im Prototyp ist nur Lektion 01 spielbar.")
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    func startPanel(s: Section, st: String?, c: Color) -> some View {
        if s.soon && st == nil {
            let w = E.state.watch.contains(sid)
            Text("Dieser Abschnitt ist in Arbeit. Merk ihn dir vor, dann siehst du ihn, sobald er fertig ist.").font(.ui(.body))
            Button(w ? "✓ Vorgemerkt" : "Vormerken") { E.toggleWatch(sid) }.kButton(.outline, small: true, full: false)
        } else if st == "done" {
            let due = E.C.atomsOf(sid).filter(E.isDue).count
            Eyebrow(text: "Fertig", color: K.ok)
            Text("Die Konzepte sind in der Wiederholung" + (due > 0 ? ", \(due) davon heute fällig." : " und gerade nicht fällig.")).font(.ui(.body))
            RBar(r: E.topicR(sid))
            if due > 0 {
                Button("Diesen Abschnitt wiederholen") { E.startSession(.review, topic: sid) }.kButton(.primary, small: true, full: false)
            }
        } else if st == "active" {
            let next = E.nextLesson(sid)
            let playable = next.map { s.isPlayable($0) } ?? false
            let hasPlacement = E.C.placement[sid] != nil
            Eyebrow(text: "Aktiv", color: c)
            if let n = next {
                Text("Nächste Lektion: \(Fmt.pad(n + 1)) · \(s.lessons[n].t ?? "")" + (playable ? "" : ". Noch nicht spielbar.")).font(.ui(.body))
            } else {
                Text("Alle Lektionen erledigt. Die Konzepte sind in der Wiederholung.").font(.ui(.body))
            }
            if let n = next, playable {
                Button("Lektion \(Fmt.pad(n + 1)) starten →") { E.startSession(.lesson, topic: sid, lesson: n) }
                    .kButton(.path(c), small: true, full: false)
                if E.overBudget(sid, n) {
                    Text("Tagesbudget erreicht: heute \(E.newToday) von \(E.newBudget) neu").font(.ui(.footnote)).foregroundStyle(K.muted)
                }
            } else if let f = s.firstPlayable {
                Button("Lektion \(Fmt.pad(f + 1)) nochmal üben →") { E.startSession(.lesson, topic: sid, lesson: f) }
                    .kButton(.outline, small: true, full: false)
            }
            if hasPlacement {
                if E.state.place != nil {
                    HStack(spacing: 4) {
                        Text("Einstufung: \(E.placeCount("known")) bekannt · \(E.placeCount("partial")) kürzer · \(E.placeCount("new")) neu ·").font(.ui(.footnote)).foregroundStyle(K.muted)
                        MonoLink(text: "neu einstufen") { E.startSession(.placement, topic: sid) }
                    }
                } else {
                    HStack(spacing: 4) {
                        Text("Vorwissen?").font(.ui(.footnote)).foregroundStyle(K.muted)
                        MonoLink(text: "einstufung nachholen") { E.startSession(.placement, topic: sid) }
                    }
                }
            }
        } else if let f = s.firstPlayable {
            if E.C.placement[sid] != nil {
                VStack(alignment: .leading, spacing: 6) {
                    Button("Mit Einstufung starten") { E.startSection(.placement, section: sid) }.kButton(.path(c))
                    Note(text: "\(E.C.placement[sid]?.count ?? 0) Fragen, ca. 3 min. Für alle mit Vorwissen. Was du schon kannst, überspringst du.")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Button("Von vorn beginnen") { E.startSection(.lesson, section: sid) }
                    .kButton(E.C.placement[sid] != nil ? .outline : .path(c))
                Note(text: "Startet direkt mit Lektion \(Fmt.pad(f + 1)). Ohne Vorwissen der beste Weg.")
            }
        } else {
            Eyebrow(text: "Verfügbar")
            Text("Für diesen Abschnitt gibt es noch keine spielbaren Lektionen.").font(.ui(.body))
        }
    }
}

/// Lektionen als Schiene mit Punkten (wie ein Commit-Graph).
struct LessonRail: View {
    @Environment(Engine.self) private var E
    let sid: String
    let color: Color
    @Binding var openRow: Int??

    var body: some View {
        let s = E.C.section(sid), states = E.nodeStates(sid)
        let cur: Int? = openRow ?? states.firstIndex(of: .current)
        VStack(spacing: 0) {
            ForEach(Array(s.lessons.enumerated()), id: \.offset) { i, L in
                let ns = states[i], open = cur == i
                HStack(alignment: .top, spacing: 10) {
                    ZStack(alignment: .top) {
                        // Schiene
                        GeometryReader { g in
                            let top: CGFloat = i == 0 ? 18 : 0
                            let bottom: CGFloat = i == s.lessons.count - 1 ? 18 : g.size.height
                            Rectangle().fill(K.line2).frame(width: 1, height: max(0, bottom - top))
                                .offset(x: 17.5, y: top)
                        }
                        RailDot(state: ns, color: color).padding(.top, 13)
                    }
                    .frame(width: 36)
                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) { openRow = .some(open ? nil : i) }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(Fmt.pad(i + 1)).font(.code(.footnote)).foregroundStyle(ns == .current ? color : K.muted)
                                Text(L.t ?? "In Arbeit").font(.ui(.body, ns == .current ? .semibold : .medium))
                                    .foregroundStyle(ns == .locked ? K.muted : K.ink)
                                Spacer()
                                Text("\(L.min) min").font(.code(.footnote)).foregroundStyle(K.muted)
                            }
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if open { detail(i: i, ns: ns, L: L).padding(.leading, 30).padding(.bottom, 14) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    func detail(i: Int, ns: NodeState, L: Lesson) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !L.k.isEmpty { Text(L.k).font(.ui(.body)).foregroundStyle(K.ink2) }
            if E.C.section(sid).isPlayable(i), ns != .locked {
                let known = E.placeResult(sid, i) == "known", learned = E.lessonLearned(sid, i)
                Text(known ? "Laut Einstufung bekannt" : learned ? "Erledigt"
                     : E.overBudget(sid, i) ? "Bereit · Tagesbudget erreicht" : "Bereit").font(.ui(.footnote)).foregroundStyle(K.muted)
                HStack(spacing: 14) {
                    Button((known ? "Trotzdem ansehen" : learned ? "Nochmal üben" : "Starten") + " →") { E.startSection(.lesson, section: sid, lesson: i) }
                        .kButton(.path(color), small: true, full: false)
                    if E.C.placement[sid] != nil && E.state.place == nil && !learned {
                        MonoLink(text: "erst einstufen · 3 min") { E.startSection(.placement, section: sid) }
                    }
                }
            } else {
                Text(ns == .done ? "Erledigt · Konzepte in der Wiederholung"
                     : ns == .known ? "Laut Einstufung bekannt · direkt in der Wiederholung"
                     : ns == .current ? "Als Nächstes · noch nicht gebaut"
                     : "Gesperrt · wird frei nach \(Fmt.pad(i))")
                    .font(.ui(.footnote)).foregroundStyle(K.muted)
            }
        }
    }
}

struct RailDot: View {
    let state: NodeState
    let color: Color
    var body: some View {
        ZStack {
            switch state {
            case .done: Circle().fill(color)
            case .current:
                Circle().fill(color.opacity(0.22)).frame(width: 19, height: 19)
                Circle().fill(color).frame(width: 11, height: 11)
            case .known: Circle().fill(K.bg).overlay(Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2])))
            case .locked: Circle().fill(K.bg).overlay(Circle().strokeBorder(K.line2, lineWidth: 1.5))
            }
        }
        .frame(width: 11, height: 11)
    }
}

/// Kennzeichnet Abschnitte aus einem Add-on mit Herausgeber
struct AddonBadge: View {
    let addon: Addon
    let color: Color
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "puzzlepiece.extension").font(.system(size: 10, weight: .semibold))
            Text("\(addon.publisher) · \(addon.name.lowercased())").font(.code(.footnote, .medium)).lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(color.opacity(0.1), in: Capsule())
        .accessibilityLabel("Add-on \(addon.name) von \(addon.publisher)")
    }
}

/// Schriftzug oder Logo des Herausgebers. Das Logo kommt aus dem Asset-Katalog, wenn es dort liegt.
struct BrandMark: View {
    let addon: Addon
    var size: CGFloat = 18
    var color: Color
    var body: some View {
        if let l = addon.brand?.logo, UIImage(named: l) != nil {
            Image(l).resizable().scaledToFit().frame(height: size * 1.3)
                .accessibilityLabel(addon.publisher)
        } else {
            Text(addon.brand?.wordmark ?? addon.publisher)
                .font(addon.brand?.serif == true ? .system(size: size, weight: .semibold, design: .serif) : .sans(size, .semibold))
                .foregroundStyle(color)
        }
    }
}

/// Markenband über Abschnitten eines Add-ons
struct BrandBanner: View {
    let addon: Addon
    var body: some View {
        let c = addon.brand.map(K.brand) ?? K.accent
        HStack(alignment: .firstTextBaseline) {
            BrandMark(addon: addon, color: c)
            Spacer()
            Text("Add-on · \(addon.name)").font(.ui(.footnote)).foregroundStyle(K.muted)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(c.opacity(0.08))
        .overlay(alignment: .leading) { Rectangle().fill(c).frame(width: 3) }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}
