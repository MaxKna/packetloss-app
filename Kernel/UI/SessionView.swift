import SwiftUI

/// Session-Bildschirm: Lektion, Wiederholung, Einstufung.
struct SessionView: View {
    @Environment(Engine.self) private var E
    @Bindable var S: SessionModel
    @State private var dnd = DragDrop()
    @State private var confirmLeave = false

    var pathColor: Color { E.color(of: S) }

    /// Rand-Wischen (linker Rand, ≈ 20 pt) ab dieser Strecke nach rechts fragt, ob die Lektion verlassen werden soll
    static let edgeZone: CGFloat = 20
    static let edgeDistance: CGFloat = 80

    var body: some View {
        VStack(spacing: 0) {
            top
            if S.kind == .lesson, let a = E.C.addonOf(S.section), a.brand != nil {
                HStack {
                    BrandMark(addon: a, size: 13, color: pathColor)
                    Spacer()
                }
                .padding(.horizontal, K.gutter).padding(.bottom, 6)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) { content }
                        .padding(.horizontal, K.gutter)
                        .padding(.top, 16).padding(.bottom, 24)
                        .frame(maxWidth: 560, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .id("top")
                }
                .onChange(of: S.i) { _, _ in proxy.scrollTo("top", anchor: .top) }
                // Während eine Kachel am Finger hängt, scrollt nichts weg
                .scrollDisabled(dnd.item != nil)
            }
            foot
        }
        .background(K.bg)
        .sensoryFeedback(.selection, trigger: S.sel)
        .overlay { DragPreview(color: pathColor) }
        .overlay(alignment: .leading) { edgeSwipe }
        .environment(dnd)
        .accessibilityAction(.escape) { requestLeave() }
        .alert(leaveText.title, isPresented: $confirmLeave) {
            Button("Verlassen", role: .destructive) { E.endSession() }
            Button("Weiterlernen", role: .cancel) {}
        } message: {
            Text(leaveText.message)
        }
    }

    // MARK: Verlassen per Rand-Wischen

    /// Schmaler Streifen am linken Rand: Wischen nach rechts wie „Zurück“. Kacheln liegen weiter innen
    /// (Rand 16 pt plus Innenabstand), darum stört er das Ziehen nicht; während gezogen wird, ist er aus.
    var edgeSwipe: some View {
        Color.clear
            .frame(width: Self.edgeZone)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .global)
                    .onEnded { v in
                        if Self.isBackSwipe(v.translation) { requestLeave() }
                    }
            )
            .allowsHitTesting(dnd.item == nil && !confirmLeave)
            .accessibilityHidden(true)
    }

    /// Nach rechts, weit genug und eher waagerecht als senkrecht
    static func isBackSwipe(_ t: CGSize) -> Bool {
        t.width > edgeDistance && abs(t.height) < t.width
    }

    /// Wie das X, aber mitten in der Session erst nachfragen; am Ende direkt schließen
    func requestLeave() {
        if S.atEnd { E.endSession() } else { Haptic.tap(); confirmLeave = true }
    }

    var leaveText: (title: String, message: String) {
        switch S.kind {
        case .review: ("Wiederholung verlassen?", "Schon beantwortete Fragen bleiben gespeichert, der Rest bleibt fällig.")
        case .placement: ("Einstufung verlassen?", "Deine Antworten in der Einstufung gehen verloren.")
        case .showcase: ("Rundgang verlassen?", "Der Lernstand ändert sich dadurch nicht.")
        case .lesson: ("Lektion verlassen?", "Dein Fortschritt in dieser Lektion geht verloren.")
        }
    }

    // MARK: Kopf

    var top: some View {
        let total = S.steps.count, n = min(S.i + 1, total)
        return HStack(spacing: 14) {
            Button { E.endSession() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(K.muted)
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Session beenden")
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(K.line)
                    Capsule().fill(pathColor).frame(width: g.size.width * S.progress)
                        .animation(.easeOut(duration: 0.3), value: S.progress)
                }
            }
            .frame(height: 3)
            Text(S.atEnd ? "fertig" : "\(Fmt.pad(n))/\(Fmt.pad(total))").font(.code(.footnote)).foregroundStyle(K.muted).monospacedDigit()
        }
        .padding(.horizontal, K.gutter).padding(.top, 14).padding(.bottom, 10)
    }

    // MARK: Inhalt

    @ViewBuilder var content: some View {
        if S.atEnd {
            switch S.kind {
            case .placement: PlacementResults(S: S)
            case .showcase: showcaseEnd
            default: Results(S: S)
            }
        } else if let st = S.current {
            if S.kind == .showcase { showcaseTag }
            switch st {
            case .cardSearch(let p), .doubling(let p), .name(let p): ExploreView(S: S, step: p, color: pathColor)
            case .topology(let p): TopologyView(S: S, step: p, color: pathColor)
            case .sort(let p): SortStepView(S: S, step: p, color: pathColor)
            case .match(let p): MatchStepView(S: S, step: p, color: pathColor)
            case .subnet(let p): SubnetStepView(S: S, step: p, color: pathColor)
            case .trace(let p): TraceStepView(S: S, step: p, color: pathColor)
            case .fill(let p): FillStepView(S: S, step: p, color: pathColor)
            case .bugline(let p): BuglineStepView(S: S, step: p, color: pathColor)
            case .stepper(let p): StepperStepView(S: S, step: p, color: pathColor)
            case .gitgraph(let p): GitgraphStepView(S: S, step: p, color: pathColor)
            case .sequence(let p): SequenceStepView(S: S, step: p, color: pathColor)
            case .estimate(let p): EstimateStepView(S: S, step: p, color: pathColor)
            case .buckets(let p): BucketsStepView(S: S, step: p, color: pathColor)
            case .terminal(let p): TerminalStepView(S: S, step: p, color: pathColor)
            case .packet(let p): PacketStepView(S: S, step: p, color: pathColor)
            case .sim(let p): SimStepView(S: S, step: p, color: pathColor)
            case .offer: offer
            default: QuestionBody(S: S, st: st, color: pathColor)
            }
        }
    }

    /// Rundgang: welcher Schritttyp, woher das Beispiel stammt, Überspringen
    @ViewBuilder var showcaseTag: some View {
        if let it = S.showcase[safe: S.i] {
            VStack(alignment: .leading, spacing: 6) {
                Tag2(text: "Rundgang · \(it.label) · \(it.type)", color: pathColor)
                HStack(spacing: 12) {
                    Note(text: "beispiel aus \(E.C.sections[it.section]?.name ?? it.section) · lektion \(Fmt.pad(it.lesson + 1))", mono: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(S.i + 1 < S.steps.count ? "Überspringen" : "Beenden") { S.next() }.kButton(.outline, small: true, full: false)
                }
            }
        }
    }

    @ViewBuilder var showcaseEnd: some View {
        H2("Rundgang beendet", size: 24)
        Text("\(S.steps.count == 1 ? "Ein Schritttyp" : "\(S.steps.count) Schritttypen") angesehen. Der Lernstand ist unverändert.")
            .font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder var offer: some View {
        let known = E.placeResult(S.section, S.lessonIndex) == "known"
        Tag2(text: "Aus deiner Einstufung", color: K.muted)
        H2(known ? "Das kennst du schon" : "Einiges davon kennst du schon")
        Text(known
             ? "Laut Einstufung kennst du diese Lektion. Ihre Konzepte sind schon für eine Wiederholung eingeplant. Du kannst sie trotzdem ganz durchgehen oder direkt zu den Abfragen springen."
             : "Du kannst den Teil zum Ausprobieren überspringen und direkt zu den Abfragen gehen. Richtige Antworten starten dann eine Stufe höher.")
            .font(.ui(.body)).foregroundStyle(K.ink2)
    }

    // MARK: Fuß

    @ViewBuilder var foot: some View {
        if S.atEnd {
            Foot { Button(S.kind == .showcase ? "Fertig" : "Zum Pfad") { E.endSession() }.kButton() }
        } else if let st = S.current {
            switch st {
            case let .topology(p) where p.ask != nil && S.topologyExplored(p) && !S.askStarted:
                Foot { Button("Zur Frage") { withAnimation(.easeOut(duration: 0.15)) { S.startAsk(p) } }.kButton() }
            case .cardSearch, .doubling, .name, .topology:
                Foot {
                    Button(S.exploreReady ? "Weiter" : {
                        switch st {
                        case .doubling: return "Erst verdoppeln"
                        case let .topology(p): return p.ask != nil && S.askStarted ? "Erst das Gerät antippen" : "Erst die Geräte erkunden"
                        default: return "Erst die Karte finden"
                        }
                    }()) { S.next() }
                        .kButton().disabled(!S.exploreReady)
                }
            case .sort, .match, .subnet, .trace:
                taskFoot(st)
            case .fill, .bugline, .stepper, .gitgraph, .sequence, .estimate:
                foot07(st)
            case .buckets, .terminal, .packet, .sim:
                foot08(st)
            case .offer:
                Foot {
                    HStack(spacing: 10) {
                        Button("Alles machen") { S.next() }.kButton(.outline)
                        Button("Zu den Abfragen") { S.skipExplore() }.kButton()
                    }
                }
            case .cp:
                Foot {
                    HStack(spacing: 10) {
                        Button("Weiß ich nicht") { S.cpAnswer(skip: true) }.kButton(.outline)
                        Button("Weiter") { S.cpAnswer(skip: false) }.kButton().disabled(S.sel == nil)
                    }
                }
            default:
                questionFoot(st)
            }
        }
    }

    /// Fuß der Aufgaben-Schritte (sort, match, subnet, trace): erst lösen, dann Erklärung und „Weiter“
    @ViewBuilder
    func taskFoot(_ st: SessionModel.Step) -> some View {
        if S.exploreReady {
            let explain: String? = {
                switch st {
                case let .sort(p), let .match(p), let .trace(p): return p.explain
                default: return nil
                }
            }()
            let headline: String? = {
                switch st {
                case .sort: return "✓ Richtige Reihenfolge"
                case .match: return "✓ Alle Paare stimmen"
                case .trace: return "✓ Angekommen"
                default: return nil
                }
            }()
            if let headline {
                Foot(kind: .ok) {
                    Text(headline.sentenceCased).font(.ui(.headline, .semibold)).foregroundStyle(K.ok)
                    if let explain { Text(Inline.render(explain)).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }
                    Button("Weiter") { S.next() }.kButton(.ok)
                }
            } else {
                Foot { Button("Weiter") { S.next() }.kButton() }
            }
        } else {
            Foot {
                switch st {
                case .sort:
                    Button("Prüfen") { S.sortCheck(); Haptic.result(S.sortSolved) }.kButton()
                case .match:
                    Button(S.matchComplete ? "Prüfen" : "Erst alle zuordnen") { S.matchCheck(); Haptic.result(S.matchSolved) }
                        .kButton().disabled(!S.matchComplete)
                case let .subnet(p):
                    if p.subnetAsk != nil {
                        Button("Prüfen") { S.subnetCheck(p); Haptic.result(S.subSolved) }.kButton()
                    } else {
                        Button("Erst den Regler bewegen") {}.kButton().disabled(true)
                    }
                case let .trace(p):
                    Button(S.hopClear(p) ? "Nächster Schritt" : "Erst das Gerät antippen") {
                        Haptic.tap()
                        withAnimation(.easeInOut(duration: 0.35)) { S.traceNext(p) }
                    }
                    .kButton().disabled(!S.hopClear(p))
                default:
                    EmptyView()
                }
            }
        }
    }

    /// Fuß der Schritte ab 0.7.0: „Prüfen“ (oder Blättern bei stepper, „Ausführen“ bei gitgraph ohne Optionen),
    /// nach zwei Fehlversuchen daneben „Lösung zeigen“; gelöst: Erklärung und „Weiter“
    @ViewBuilder
    func foot07(_ st: SessionModel.Step) -> some View {
        if S.exploreReady {
            let p: LessonStep? = {
                switch st {
                case let .fill(p), let .bugline(p), let .stepper(p), let .gitgraph(p), let .sequence(p), let .estimate(p): return p
                default: return nil
                }
            }()
            let revealed: Bool = {
                switch st {
                case .fill: return S.fillS.revealed
                case .bugline: return S.bugS.revealed
                case .gitgraph: return S.gitS.revealed
                case .sequence: return S.seqS.revealed
                case .estimate: return S.estS.revealed
                default: return false
                }
            }()
            let headline: String = {
                if revealed { return "Lösung gezeigt" }
                switch st {
                case .fill: return "✓ Alle Lücken stimmen"
                case .bugline: return "✓ Fehler gefunden"
                case .stepper: return "✓ Durchgerechnet"
                case .gitgraph: return S.gitS.executed ? "✓ Ausgeführt" : "✓ Richtig vorhergesagt"
                case .sequence: return "✓ Richtige Reihenfolge"
                case .estimate: return "✓ Gut geschätzt"
                default: return "✓"
                }
            }()
            let isStepper: Bool = { if case .stepper = st { return true }; return false }()
            Foot(kind: .ok) {
                Text(headline.sentenceCased).font(.ui(.headline, .semibold)).foregroundStyle(K.ok)
                if let e = p?.explain { Text(Inline.render(e)).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }
                if isStepper {
                    HStack(spacing: 10) {
                        Button("Zurück") { Haptic.tap(); withAnimation(.easeOut(duration: 0.15)) { S.stepS.back() } }
                            .kButton(.outline)
                            .disabled(S.stepS.isFirst)
                        Button("Weiter") { S.next() }.kButton(.ok)
                    }
                } else {
                    Button("Weiter") { S.next() }.kButton(.ok)
                }
            }
        } else {
            Foot {
                switch st {
                case let .stepper(p):
                    // „Lösung zeigen“ steht bei stepper im Fragefeld (StepperStepView)
                    HStack(spacing: 10) {
                        Button("Zurück") { Haptic.tap(); withAnimation(.easeOut(duration: 0.15)) { S.stepS.back() } }
                            .kButton(.outline)
                            .disabled(S.stepS.isFirst)
                        Button(S.stepS.frameClear(p) ? "Nächster Schritt" : "Erst den Wert wählen") {
                            Haptic.tap()
                            withAnimation(.easeOut(duration: 0.15)) { S.stepS.next(p) }
                        }
                        .kButton()
                        .disabled(!S.stepS.frameClear(p))
                    }
                case let .gitgraph(p) where p.graphOptions == nil:
                    Button("Ausführen") {
                        Haptic.tap()
                        withAnimation(.easeInOut(duration: 0.4)) { S.gitS.execute() }
                    }
                    .kButton()
                default:
                    HStack(spacing: 10) {
                        if S.canReveal {
                            Button("Lösung zeigen") { Haptic.tap(); withAnimation(.easeOut(duration: 0.15)) { S.reveal() } }.kButton(.outline)
                        }
                        check07(st)
                    }
                }
            }
        }
    }

    /// „Prüfen“ der Schritte ab 0.7.0; ohne vollständige Eingabe mit Hinweis im Knopf und inaktiv
    @ViewBuilder
    func check07(_ st: SessionModel.Step) -> some View {
        switch st {
        case let .fill(p):
            Button(S.fillS.complete ? "Prüfen" : "Erst alle Lücken füllen") {
                withAnimation(.easeOut(duration: 0.15)) { S.fillS.check(p) }
                Haptic.result(S.fillS.solved)
            }
            .kButton().disabled(!S.fillS.complete)
        case let .bugline(p):
            Button(S.bugS.sel != nil ? "Prüfen" : "Erst eine Zeile antippen") {
                withAnimation(.easeOut(duration: 0.15)) { S.bugS.check(p) }
                Haptic.result(S.bugS.solved)
            }
            .kButton().disabled(S.bugS.sel == nil)
        case let .gitgraph(p):
            Button(S.gitS.pick != nil ? "Prüfen" : "Erst eine Option wählen") {
                withAnimation(.easeOut(duration: 0.15)) { S.gitS.check(p) }
                Haptic.result(S.gitS.solved)
            }
            .kButton().disabled(S.gitS.pick == nil)
        case let .sequence(p):
            Button(S.seqS.complete ? "Prüfen" : "Erst alle Nachrichten legen") {
                withAnimation(.easeOut(duration: 0.15)) { S.seqS.check(p) }
                Haptic.result(S.seqS.solved)
            }
            .kButton().disabled(!S.seqS.complete)
        case let .estimate(p):
            Button("Prüfen") {
                withAnimation(.easeOut(duration: 0.15)) { S.estS.check(p) }
                Haptic.result(S.estS.solved)
            }
            .kButton()
        default:
            EmptyView()
        }
    }

    /// Fuß der Schritte ab 0.8.0: „Prüfen“ (bei terminal und packet ist Antippen schon die Antwort),
    /// nach zwei Fehlversuchen daneben „Lösung zeigen“; gelöst: Erklärung und „Weiter“
    @ViewBuilder
    func foot08(_ st: SessionModel.Step) -> some View {
        if S.exploreReady {
            let p: LessonStep? = {
                switch st {
                case let .buckets(p), let .terminal(p), let .packet(p), let .sim(p): return p
                default: return nil
                }
            }()
            let headline: String = {
                switch st {
                case .buckets: return S.bucketS.revealed ? "Lösung gezeigt" : "✓ Alles richtig einsortiert"
                case .terminal: return "✓ Alle Befehle ausgeführt"
                case .packet: return "✓ Alle Felder gefunden"
                case .sim: return S.simS.revealed ? "Lösung gezeigt" : "✓ Richtig beobachtet"
                default: return "✓"
                }
            }()
            Foot(kind: .ok) {
                Text(headline.sentenceCased).font(.ui(.headline, .semibold)).foregroundStyle(K.ok)
                if let e = p?.explain { Text(Inline.render(e)).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }
                Button("Weiter") { S.next() }.kButton(.ok)
            }
        } else {
            Foot {
                HStack(spacing: 10) {
                    if S.canReveal {
                        Button("Lösung zeigen") { Haptic.tap(); withAnimation(.easeOut(duration: 0.15)) { S.reveal() } }.kButton(.outline)
                    }
                    check08(st)
                }
            }
        }
    }

    /// „Prüfen“ der Schritte ab 0.8.0; ohne vollständige Eingabe mit Hinweis im Knopf und inaktiv
    @ViewBuilder
    func check08(_ st: SessionModel.Step) -> some View {
        switch st {
        case let .buckets(p):
            Button(S.bucketS.complete ? "Prüfen" : "Erst alles einsortieren") {
                withAnimation(.easeOut(duration: 0.15)) { S.bucketS.check(p) }
                Haptic.result(S.bucketS.solved)
            }
            .kButton().disabled(!S.bucketS.complete)
        case .terminal:
            // Antippen führt den Befehl aus; der Knopf ist nur ein Hinweis
            Button("Erst den passenden Befehl wählen") {}.kButton().disabled(true)
        case .packet:
            Button("Erst das passende Feld antippen") {}.kButton().disabled(true)
        case let .sim(p):
            Button(S.simS.canCheck(p) ? "Prüfen" : "Erst eine Antwort wählen") {
                withAnimation(.easeOut(duration: 0.15)) { S.simS.check(p) }
                Haptic.result(S.simS.solved)
            }
            .kButton().disabled(!S.simS.canCheck(p))
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    func questionFoot(_ st: SessionModel.Step) -> some View {
        let q = S.question(st)!
        if !S.checked {
            Foot {
                if st.isCheck {
                    HStack(spacing: 10) {
                        Button("Weiß ich nicht") { S.unknown() }.kButton(.outline)
                        Button("Prüfen") { doCheck() }.kButton().disabled(!S.canCheck)
                    }
                } else {
                    Button("Prüfen") { doCheck() }.kButton().disabled(!S.canCheck)
                }
            }
        } else if st.isCheck {
            if S.ok == true {
                Foot(kind: .ok) {
                    Text("✓ Richtig, das kennst du schon").font(.ui(.headline, .semibold)).foregroundStyle(K.ok)
                    if S.canSkip {
                        FbText(q.explain + " Du kannst das Entdecken überspringen. Die Abfragen kommen trotzdem, und richtige Antworten starten dann eine Stufe höher.")
                        HStack(spacing: 10) {
                            Button("Alles machen") { S.next() }.kButton(.outline)
                            Button("Überspringen") { S.skipExplore() }.kButton(.ok)
                        }
                    } else {
                        FbText(q.explain + " Die Lektion geht jetzt Schritt für Schritt in die Tiefe.")
                        Button("Weiter") { S.next() }.kButton(.ok)
                    }
                }
            } else {
                Foot(kind: .info) {
                    Text("Kein Problem").font(.ui(.headline, .semibold))
                    FbText("Genau das baust du in den nächsten Minuten selbst auf. Am Ende kannst du diese Frage beantworten.")
                    Button("Los geht’s") { S.next() }.kButton()
                }
            }
        } else {
            let ok = S.ok == true
            let isQ: Bool = { if case .q = st { return true }; return false }()
            let retry: Bool = { if case let .q(_, _, _, r) = st { return r }; return false }()
            let sched: String? = !isQ ? nil : S.lastGraded.map { "Nächste Abfrage in \(Fmt.days($0))" } ?? (retry ? "Sitzt besser. Die Planung bleibt bei morgen." : nil)
            Foot(kind: ok ? .ok : .bad) {
                Text(ok ? "✓ Richtig" : "✗ Nicht ganz").font(.ui(.headline, .semibold)).foregroundStyle(ok ? K.ok : K.bad)
                if !ok {
                    (Text("Richtig wäre: ") + Text(q.rightText).font(q.mono ? .code(.body, .semibold) : .ui(.body, .semibold)).foregroundColor(K.ink))
                        .font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
                }
                // Warum gerade die gewählte Antwort nicht passt (Format 2: why an der Option)
                // Die gewählte Option ist oben schon rot markiert, darum hier nur der Grund
                if !ok, let why = q.why(S.sel) {
                    FbText(why)
                }
                // Nach „Richtig wäre: …“ nicht dieselbe Antwort noch einmal als Erklärung
                if !(!ok && Self.sameText(q.explain, q.rightText)) { FbText(q.explain) }
                if !ok && isQ { Text("Kommt in dieser Session nochmal, anders gefragt.").font(.ui(.footnote)).foregroundStyle(K.muted) }
                if ok, let sched { Text(sched).font(.ui(.footnote)).foregroundStyle(K.muted) }
                Button("Weiter") { S.next() }.kButton(ok ? .ok : .bad)
            }
        }
    }

    /// Gleicher Text bis auf Leerraum und Schlusspunkt
    static func sameText(_ a: String, _ b: String) -> Bool {
        func norm(_ s: String) -> String {
            var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            while let l = t.last, ".!".contains(l) { t.removeLast() }
            return t.lowercased()
        }
        return norm(a) == norm(b)
    }

    func doCheck() {
        S.check()
        Haptic.result(S.ok == true)
    }
}

// MARK: Bausteine

struct H2: View {
    let t: String
    var size: CGFloat = 21
    init(_ t: String, size: CGFloat = 21) { self.t = t; self.size = size }
    var body: some View {
        // Stufe statt freier Größe: unter 20 pt Zeilentitel, sonst Überschrift
        Text(t).font(.ui(size < 20 ? .headline : .title, .semibold)).tracking(-0.3).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }
}

struct Tag2: View {
    let text: String
    var color: Color
    var body: some View { Text(text.sentenceCased).font(.ui(.footnote, .semibold)).foregroundStyle(color) }
}

struct FbText: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }
}

struct Callout: View {
    let text: AttributedString
    var body: some View {
        Text(text).font(.ui(.body))
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
    }
    /// **fett** am Anfang
    static func bold(_ b: String, _ rest: String) -> AttributedString {
        var a = AttributedString(b); a.font = .ui(.body, .semibold)
        return a + AttributedString(" " + rest)
    }
}

struct Foot<Content: View>: View {
    enum Kind { case plain, ok, bad, info }
    var kind: Kind = .plain
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(.horizontal, K.gutter).padding(.top, 14).padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(bg.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Hairline() }
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
    var bg: Color {
        switch kind { case .plain: return K.bg; case .ok: return K.okSoft; case .bad: return K.badSoft; case .info: return K.sunk }
    }
}

// MARK: Fragen

struct QuestionBody: View {
    @Environment(Engine.self) private var E
    @Bindable var S: SessionModel
    let st: SessionModel.Step
    let color: Color

    var body: some View {
        let q = S.question(st)!
        tag
        if st.isCheck {
            H2("Weißt du das schon?")
            Text("Wenn ja, überspringst du den Entdecken-Teil und gehst direkt zu den Abfragen.").font(.ui(.body)).foregroundStyle(K.ink2)
        }
        if let img = q.image {
            DeviceGlyph(kind: img, color: K.ink, accent: color)
                .frame(height: 120)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
        }
        H2(q.prompt, size: st.isCheck ? 18 : 21)
        if let code = E.C.code(q.codeRef) { CodeBlock(code: code) }
        switch q.type {
        case .fill: fill(q)
        case .choice: options(q)
        }
    }

    @ViewBuilder var tag: some View {
        switch st {
        case let .cp(i):
            Tag2(text: "Einstufung · Frage \(i + 1)/\(S.steps.count) · Lektion \(Fmt.pad((S.question(st)?.lesson ?? 0) + 1))", color: K.muted)
        case .check: Tag2(text: "Einstufung · wird nicht bewertet", color: K.muted)
        case .predict: Tag2(text: "Vorhersage", color: color)
        case let .q(atom, _, review, retry):
            if retry { Tag2(text: "Nochmal · anders gefragt", color: K.bad) }
            else if review { Tag2(text: "Wiederholung · \(E.C.section(E.C.atom(atom).topic).name)", color: K.warn) }
            else { Tag2(text: S.question(st)?.kind == .transfer ? "Abfrage · anwenden" : "Abfrage", color: color) }
        default: EmptyView()
        }
    }

    func options(_ q: Question) -> some View {
        VStack(spacing: 8) {
            ForEach(S.perm, id: \.self) { i in
                let selected = S.sel == i
                let right = S.checked && i == q.answerIndex
                let wrong = S.checked && selected && i != q.answerIndex
                Button { S.select(i) } label: {
                    Text(q.options[i])
                        .font(q.mono ? .code(.callout) : .ui(.body))
                        .foregroundStyle(K.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(right ? K.okSoft : wrong ? K.badSoft : K.surface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(right ? K.ok : wrong ? K.bad : selected ? K.ink : K.line2,
                                              lineWidth: right || wrong || selected ? 2 : 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .allowsHitTesting(!S.checked)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    static func sentence(_ parts: [String], _ blank: String, _ c: Color) -> AttributedString {
        var b = AttributedString(" \(blank) ")
        b.font = .mono(17, .medium); b.foregroundColor = c; b.underlineStyle = .single
        b.underlineColor = UIColor(c)
        return AttributedString(parts.first ?? "") + b + AttributedString(parts.count > 1 ? parts[1] : "")
    }

    @ViewBuilder func fill(_ q: Question) -> some View {
        let parts = (q.sentence ?? "").components(separatedBy: "___")
        let blank = S.sel.map { q.tokens[$0] } ?? "      "
        let c: Color = S.checked ? (S.ok == true ? K.ok : K.bad) : K.ink
        let sentence = Self.sentence(parts, blank, c)
        Text(sentence).font(.ui(.body)).lineSpacing(10)
        Flow(spacing: 8) {
            ForEach(S.perm, id: \.self) { i in
                Button { S.select(i) } label: {
                    Text(q.tokens[i]).font(.code(.callout))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(K.surface, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(K.line2))
                }
                .buttonStyle(.plain)
                .foregroundStyle(K.ink)
                .opacity(S.sel == i ? 0 : 1)
                .allowsHitTesting(!S.checked)
            }
        }
    }
}

// MARK: Entdecken

struct ExploreView: View {
    @Bindable var S: SessionModel
    /// Schritt aus dem Inhaltspaket: Titel, Einleitung und Parameter
    let step: LessonStep
    let color: Color

    var body: some View {
        switch step.type {
        case "explore.cardSearch": if step.sorted == true { sorted } else { unsorted }
        case "explore.doubling": double
        default: names
        }
    }

    @ViewBuilder func header(_ tag: String) -> some View {
        Tag2(text: tag, color: color)
        if let t = step.title { H2(t) }
        if let l = step.lead { Text(l).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }
    }

    var cols: Int { S.count <= 8 ? 4 : 5 }

    func card(_ label: String, up: Bool, hit: Bool, out: Bool, hint: String?, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { Haptic.tap(); action() }) {
            Color.clear
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                VStack(spacing: 2) {
                    Text(label).font(.mono(18, .medium))
                    if let hint { Text(hint).font(.code(.footnote)).foregroundStyle(K.muted) }
                }
                .foregroundStyle(hit ? K.ok : up ? K.ink : K.muted)
            }
            .contentShape(Rectangle())
            .background(up ? K.surface : K.sunk, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(hit ? K.ok : K.line2, lineWidth: hit ? 2 : 1))
            .opacity(out ? 0.25 : 1)
            .animation(.easeOut(duration: 0.2), value: out)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!disabled)
    }

    func gameHead(_ target: Int, _ counter: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Gesucht ").font(.ui(.body)).foregroundStyle(K.muted) + Text("\(target)").font(.mono(17, .semibold)).foregroundStyle(K.ink)
            Spacer()
            Text(counter).font(.code(.footnote)).foregroundStyle(K.muted).monospacedDigit()
        }
    }

    @ViewBuilder var unsorted: some View {
        let n = S.upUnsorted.count, total = S.count, t = S.target
        header("Entdecken")
        gameHead(t, "\(n) aufgedeckt")
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: cols), spacing: 6) {
            ForEach(S.cards.indices, id: \.self) { i in
                let up = S.upUnsorted.contains(i)
                card(up ? "\(S.cards[i])" : "?", up: up, hit: up && S.cards[i] == t, out: false, hint: nil, disabled: up || S.found) { S.flipUnsorted(i) }
                    .accessibilityLabel(up ? "\(S.cards[i])" : "verdeckte Karte")
            }
        }
        if S.found {
            Callout(text: (n == total
                ? Callout.bold("Alle \(total) aufgedeckt.", "Das ist der schlimmste Fall: Die \(t) lag ganz hinten.")
                : Callout.bold("Gefunden nach \(n) Karte\(n > 1 ? "n" : "").", "Das war Glück. Im schlimmsten Fall liegt die \(t) ganz hinten, dann brauchst du alle \(total)."))
                + AttributedString(" Bei gemischten Karten hilft dir keine aufgedeckte Karte bei der nächsten."))
        }
    }

    @ViewBuilder var sorted: some View {
        let f = S.flips, left = S.found ? 1 : S.hi - S.lo + 1, mx = S.maxTries
        header("Entdecken")
        gameHead(S.target, "\(f) versuch\(f == 1 ? "" : "e") · \(left) möglich")
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: cols), spacing: 6) {
            ForEach(S.cards.indices, id: \.self) { i in
                let u = S.upSorted[i]
                let out = u == nil && (i < S.lo || i > S.hi)
                card(u != nil ? "\(S.cards[i])" : "?", up: u != nil, hit: u == "hit", out: out && !S.found,
                     hint: u == "higher" ? "höher ›" : u == "lower" ? "‹ tiefer" : nil,
                     disabled: u != nil || out || S.found) { S.flipSorted(i) }
                    .accessibilityLabel(u != nil ? "\(S.cards[i])" : out ? "ausgeschlossen" : "verdeckte Karte")
            }
        }
        if !S.found && f > 0 { Note(text: "Ausgegraute Karten können es nicht mehr sein.") }
        if S.found {
            Callout(text: f <= mx
                ? Callout.bold("Gefunden in \(f) Versuch\(f == 1 ? "" : "en").", "Jeder Versuch schließt etwa die Hälfte der übrigen Karten aus. Wer immer die Mitte nimmt, braucht bei \(S.count) Karten nie mehr als \(mx).")
                : Callout.bold("Gefunden in \(f) Versuchen.", "Tipp: Nimm immer die Mitte des Bereichs, der noch übrig ist. Dann fällt jedes Mal die Hälfte weg, und \(mx) Versuche reichen immer."))
            Button("Nochmal mit neuen Karten") { S.newSortedGame() }.kButton(.outline, small: true, full: false)
        }
    }

    @ViewBuilder var double: some View {
        let n = S.dn, lg = Int(log2(Double(n + 1)).rounded()), show = S.lastOpDouble
        header("Entdecken")
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("n =").font(.code(.callout)).foregroundStyle(K.muted)
                Text(Fmt.int(n)).font(.mono(26, .medium)).monospacedDigit().contentTransition(.numericText())
            }
            dblRow("Gemischt durchsuchen", Fmt.int(n), Fmt.time(Double(n)), show ? "×2" : nil, lin: true)
            dblRow("Sortiert halbieren", "\(lg)", Fmt.time(Double(lg)), show ? "+1" : nil, lin: false)
            HStack(spacing: 10) {
                Button("Verdoppeln") { withAnimation(.snappy) { S.doubleN() } }.kButton(.outline, small: true).disabled(n >= 1 << 30)
                Button("Auf 1 Million") { withAnimation(.snappy) { S.jumpMillion() } }.kButton(.outline, small: true).disabled(n >= (1 << 20) - 1)
            }
        }
        if S.presses > 0 {
            if n >= (1 << 20) - 1 {
                let size = n >= (1 << 30) - 1 ? "einer Milliarde" : "\(Fmt.int(Int((Double(n) / 1e6).rounded()))) Million" + (n >= 2_000_000 ? "en" : "")
                Callout(text: AttributedString("Bei rund \(size) Karten: ") + Callout.bold(Fmt.time(Double(n)), "gegen")
                        + Callout.bold(" " + Fmt.time(Double(lg)) + ".", "Je größer n, desto weiter liegen die beiden auseinander."))
            } else {
                Callout(text: AttributedString("Gemischt verdoppeln sich die Schritte mit n. Sortiert kommt bei jeder Verdopplung nur ein Schritt dazu."))
            }
        }
        Note(text: "Genau genommen wird aus n jeweils 2n + 1, damit beim Halbieren immer eine Mitte da ist.")
    }

    func dblRow(_ label: String, _ steps: String, _ time: String, _ delta: String?, lin: Bool) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.ui(.body)).foregroundStyle(K.muted)
                Text(steps).font(.mono(22, .medium)).monospacedDigit().contentTransition(.numericText())
                Text("\(time) im schlimmsten Fall").font(.code(.footnote)).foregroundStyle(K.muted)
            }
            Spacer()
            if let delta {
                Text(delta).font(.code(.callout, .medium))
                    .foregroundStyle(lin ? K.bad : K.ok)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(lin ? K.badSoft : K.okSoft, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(K.line))
    }

    @ViewBuilder var names: some View {
        header("Benennen")
        VStack(spacing: 0) {
            Hairline()
            ForEach(step.items ?? [], id: \.self) { it in
                nameCard(it.symbol, it.name, it.desc, image: it.image)
                Hairline()
            }
        }
        if let note = step.note { Callout(text: AttributedString(note)) }
    }

    func nameCard(_ o: String, _ name: String, _ desc: String, image: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if let image { DeviceGlyph(kind: image, color: K.ink, accent: color).frame(width: 64, height: 42) }
                else { Text(o).font(.mono(18, .medium)).foregroundStyle(color).lineLimit(1).fixedSize() }
            }
            .frame(width: 100, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.ui(.body, .semibold))
                Text(desc).font(.ui(.body)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 12)
    }
}

// MARK: Ergebnisse

struct KPI: View {
    let value: String, label: String
    var ok = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.mono(22, .medium)).monospacedDigit().foregroundStyle(ok ? K.ok : K.ink)
            Text(label).font(.ui(.footnote)).foregroundStyle(K.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct KPIRow: View {
    let items: [KPI]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, k in
                if i > 0 { Rectangle().fill(K.line).frame(width: 1) }
                k
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
    }
}

struct Results: View {
    @Environment(Engine.self) private var E
    let S: SessionModel

    var body: some View {
        let ids = S.firstOrder
        let okN = ids.filter { S.first[$0] == true }.count
        let left = E.dueAtoms().count
        let x = E.xpToday
        let goalHit = S.goalBefore < Engine.goal && x >= Engine.goal
        VStack(alignment: .leading, spacing: 6) {
            Tag2(text: S.kind == .lesson ? "Lektion abgeschlossen" : "Wiederholung abgeschlossen", color: E.color(of: S))
            H2(S.kind == .lesson ? "\(E.C.sections[S.section]?.name ?? "") · \(Fmt.pad(S.lessonIndex + 1)) \(E.C.sections[S.section]?.lessons[safe: S.lessonIndex]?.t ?? "")" : "\(ids.count) Konzept\(ids.count == 1 ? "" : "e") wiederholt", size: 24)
            Text(okN == ids.count ? "Alles beim ersten Versuch richtig." : "\(okN) von \(ids.count) beim ersten Versuch richtig. Der Rest kommt morgen wieder.")
                .font(.ui(.body)).foregroundStyle(K.muted)
        }
        KPIRow(items: [
            KPI(value: "\(okN)/\(ids.count)", label: "Korrekt", ok: true),
            KPI(value: "+\(S.xp)", label: "XP"),
            KPI(value: "\(min(x, Engine.goal))/\(Engine.goal)", label: goalHit ? "Tagesziel ✓" : "Tagesziel", ok: x >= Engine.goal),
        ])
        VStack(alignment: .leading, spacing: 10) {
            Week()
            streakLine(left: left).font(.code(.footnote))
        }
        if !ids.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Label2(text: "planung · nächste abfrage")
                ForEach(ids, id: \.self) { id in
                    let ok = S.first[id] == true
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(ok ? "✓" : "✗").font(.code(.footnote)).foregroundStyle(ok ? K.ok : K.bad).frame(width: 16)
                        Text(E.C.atom(id).title).font(.ui(.body))
                        Spacer(minLength: 6)
                        Text("+\(S.firstInt[id] ?? 0) d").font(.code(.footnote))
                        Text("s\(E.mem[id].map(E.stage) ?? 1)").font(.code(.footnote)).foregroundStyle(K.muted)
                    }
                    .padding(.vertical, 10)
                    Hairline()
                }
            }
        }
        if S.kind == .lesson, let n = E.nextLesson(S.section), let L = E.C.sections[S.section]?.lessons[safe: n] {
            Note(text: "Als Nächstes: \(Fmt.pad(n + 1)) · \(L.t ?? "") · \(L.k.components(separatedBy: ":").first ?? "")")
        }
    }

    @ViewBuilder func streakLine(left: Int) -> some View {
        switch S.streakResult {
        case .counted:
            Text("Streak ").foregroundStyle(K.muted) + Text("\(E.state.streak) \(E.state.streak == 1 ? "Tag" : "Tage")").foregroundStyle(K.ok).fontWeight(.semibold) + Text(" · heute gezählt").foregroundStyle(K.muted)
        case .already:
            Text("Streak ").foregroundStyle(K.muted) + Text("\(E.state.streak) Tage").foregroundStyle(K.ok).fontWeight(.semibold) + Text(" · heute schon gezählt").foregroundStyle(K.muted)
        default:
            Text("Streak ").foregroundStyle(K.muted) + Text("offen").foregroundStyle(K.warn).fontWeight(.semibold) + Text(" · noch \(left) Wiederholung\(left > 1 ? "en" : "") fällig, dann zählt der Tag").foregroundStyle(K.muted)
        }
    }
}

struct Week: View {
    @Environment(Engine.self) private var E
    var body: some View {
        let on = Set(E.state.streakHistory)
        let names = ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
        HStack(spacing: 6) {
            ForEach(-6...0, id: \.self) { off in
                let d = E.day + off
                let date = Calendar.current.date(byAdding: .day, value: off, to: .now)!
                let wd = Calendar.current.component(.weekday, from: date) - 1
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(on.contains(d) ? K.ok : K.sunk)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(on.contains(d) ? K.ok : K.line))
                        .overlay(off == 0 ? RoundedRectangle(cornerRadius: 7).stroke(K.ink).padding(-3) : nil)
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 36)
                    Text(names[wd]).font(.code(.footnote)).foregroundStyle(off == 0 ? K.ink : K.muted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Streak: \(E.shownStreak) Tage")
    }
}

struct PlacementResults: View {
    @Environment(Engine.self) private var E
    let S: SessionModel
    var body: some View {
        let r = S.placeRes ?? []
        let c = { (k: String) in r.filter { $0 == k }.count }
        let saved = E.C.course.indices.reduce(0) { $0 + (r[safe: $1] == "known" ? E.C.course[$1].min : 0) }
        VStack(alignment: .leading, spacing: 6) {
            Tag2(text: "Einstufung abgeschlossen", color: E.color(of: S))
            H2("Dein Einstieg in O-Klassen", size: 24)
        }
        KPIRow(items: [KPI(value: "\(c("known"))/8", label: "Lektionen bekannt", ok: true), KPI(value: "\(saved) min", label: "Lektionszeit gespart")])
        VStack(spacing: 0) {
            Hairline()
            ForEach(E.C.course.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(Fmt.pad(i + 1)).font(.code(.footnote)).foregroundStyle(K.muted).frame(width: 28, alignment: .leading)
                    Text(E.C.course[i].t ?? "").font(.ui(.body))
                    Spacer()
                    switch r[safe: i] {
                    case "known": Text("Bekannt").font(.ui(.footnote)).foregroundStyle(K.ok)
                    case "partial": Text("Kürzer").font(.ui(.footnote)).foregroundStyle(K.warn)
                    default: Text("Neu").font(.ui(.footnote)).foregroundStyle(K.muted)
                    }
                }
                .padding(.vertical, 10)
                Hairline()
            }
        }
        VStack(alignment: .leading, spacing: 12) {
            tip("bekannt", "Die Lektion entfällt. Ihre Konzepte steigen auf Stufe 3 ein und kommen in einer Woche als Wiederholung. Sitzen sie dann nicht, fallen sie normal zurück.")
            tip("kürzer", "Ab Fortgeschritten kannst du den Teil zum Ausprobieren überspringen. Die Abfragen bleiben. In Basic läuft immer die ganze Lektion.")
            tip("neu", "Die ganze Lektion, wie gewohnt.")
        }
        Note(text: "Im Prototyp wirkt sich das nur auf Lektion 01 aus. Für die anderen siehst du das Ergebnis auf dem Pfad.")
    }
    func tip(_ b: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(b).font(.code(.footnote, .medium)).foregroundStyle(K.muted)
            Text(t).font(.ui(.body)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
