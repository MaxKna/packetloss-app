import SwiftUI

/// Tab „Einstellungen“: Programmiersprachen, Code-Vorschau, sprachspezifische Hinweise.
struct SettingsView: View {
    @Environment(Engine.self) private var E
    @Environment(ContentUpdater.self) private var U
    @State private var langWarn = false
    @State private var confirmReset = false
    @State private var confirmRemove = false

    var body: some View {
        let tips = E.state.langs.filter { E.C.tips[$0] != nil }
        TabPage {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(text: "\(Fmt.int(E.state.xp)) XP gesamt · Tagesziel \(Engine.goal) XP")
                Text("Einstellungen").font(.ui(.largeTitle, .semibold)).tracking(-0.5)
            }
            learnSection
            if !E.C.langs.isEmpty { VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Programmiersprachen")
                Note(text: "Code erscheint in den Sprachen, die du auswählst. Bei mehreren schaltest du in jeder Aufgabe um. Die Konzepte sind überall gleich. Lektion 01 bis 03 von O-Klassen kommen ohne Code aus.")
                Flow(spacing: 8) {
                    ForEach(E.C.langs) { l in
                        let on = E.state.langs.contains(l.id)
                        Button {
                            Haptic.tap()
                            langWarn = !E.toggleLang(l.id)
                        } label: {
                            Text(l.name).font(.code(.callout))
                                .foregroundStyle(on ? K.bg : K.ink)
                                .padding(.horizontal, 14).frame(minHeight: 44)
                                .background(on ? K.ink : K.surface, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? K.ink : K.line2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                if langWarn { Text("Mindestens eine Sprache muss ausgewählt bleiben.").font(.ui(.callout)).foregroundStyle(K.bad) }
            } }
            if !E.C.sample.isEmpty { VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Vorschau")
                Note(text: "Gibt es in der Liste ein Element doppelt? Zwei Schleifen ineinander vergleichen jedes Paar: O(n²).")
                CodeBlock(code: E.C.sample)
            } }
            if !tips.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Label2(text: "Sprachspezifisch")
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(tips, id: \.self) { l in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(E.C.langName(l)).font(.ui(.footnote, .semibold)).foregroundStyle(K.muted)
                                Text(Inline.render(E.C.tips[l] ?? "")).font(.ui(.body))
                            }
                        }
                    }
                }
            }
            addonSection
            contentSection
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Debug")
                HStack(spacing: 10) {
                    Button("Tag vorspulen") { E.advanceDay() }.kButton(.outline, small: true, full: false)
                    Button("Zurücksetzen") { confirmReset = true }.kButton(.outline, small: true, full: false)
                }
                Note(text: "Simulierter Tag \(E.day + 1). Vorspulen lässt Wiederholungen fällig werden.", mono: false)
            }
        }
        .confirmationDialog("Heruntergeladene Inhalte aller Quellen entfernen?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Entfernen", role: .destructive) { Task { await U.removeDownloads(); E.applyContentUpdate() } }
        }
        .confirmationDialog("Alle Daten zurücksetzen?", isPresented: $confirmReset, titleVisibility: .visible) {
            if E.demoMode { Button("Mit Beispieldaten", role: .destructive) { E.reset(sample: true) } }
            Button(E.demoMode ? "Leer zurücksetzen" : "Zurücksetzen", role: .destructive) { E.reset() }
        } message: { Text("Fortschritt und Wiederholungen gehen verloren.") }
    }
}

extension SettingsView {
    /// Demo-Modus: jeden Schritttyp mit einem echten Beispiel ansehen, ohne Bewertung
    @ViewBuilder var showcaseList: some View {
        let items = SessionModel.showcaseItems(E.C).map(\.item)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Schritttypen ansehen").font(.ui(.body, .semibold))
                Flow(spacing: 8) {
                    pill("Alle nacheinander") { E.startShowcase() }
                    ForEach(items, id: \.type) { it in pill(it.label) { E.startShowcase(it.type) } }
                }
                Note(text: "Je ein Beispiel aus den Lektionen. Antworten zählen nicht für den Lernstand.")
            }
        }
    }

    private func pill(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); action() } label: {
            Text(label).font(.code(.callout)).foregroundStyle(K.ink)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(K.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(K.line2))
        }
        .buttonStyle(.plain)
    }

    /// Lernen: Tagesbudget für neue Atome und Demo-Modus, pro Gerät
    var learnSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label2(text: "Lernen")
            Text("Tagesbudget für Neues").font(.ui(.body, .semibold))
            Note(text: "So viele neue Konzepte nimmst du dir pro Tag vor. Darüber fragt die App beim Start einer neuen Lektion kurz nach. Üben und Wiederholen zählen nicht.")
            HStack(spacing: 8) {
                ForEach(Engine.budgetOptions, id: \.self) { n in
                    let on = E.newBudget == n
                    Button {
                        Haptic.tap()
                        E.setNewBudget(n)
                    } label: {
                        Text("\(n)").font(.code(.callout))
                            .foregroundStyle(on ? K.bg : K.ink)
                            .frame(minWidth: 28)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(on ? K.ink : K.surface, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? K.ink : K.line2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(n) neue Konzepte pro Tag")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .opacity(E.demoMode ? 0.5 : 1)
            Toggle(isOn: Binding(get: { E.demoMode }, set: { E.setDemoMode($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Demo-Modus").font(.ui(.body, .semibold))
                    Text("Unbegrenzt neue Lektionen, zum Ausprobieren und Vorführen.").font(.ui(.callout)).foregroundStyle(K.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(K.accent)
            .padding(14)
            .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
            if E.demoMode { showcaseList }
        }
    }

    /// Add-ons: Branchen- oder Firmenwissen, das bestehende Lernpfade ergänzt
    @ViewBuilder var addonSection: some View {
        if !E.C.addons.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label2(text: "Add-ons")
                Note(text: "Add-ons ergänzen Lernpfade um Abschnitte mit Branchen- oder Firmenwissen. Sie erscheinen im Pfad an passender Stelle.")
                ForEach(E.C.addons) { a in
                    let on = E.enabledAddons.contains(a.id)
                    Toggle(isOn: Binding(get: { on }, set: { E.setAddon(a.id, on: $0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            if a.brand != nil { BrandMark(addon: a, size: 14, color: a.brand.map(K.brand) ?? K.ink) }
                            Text(a.name).font(.ui(.body, .semibold))
                            Text("\(a.publisher) · ergänzt \(E.C.path(a.path)?.name ?? a.path) · \(a.sections.count) abschnitte")
                                .font(.ui(.footnote)).foregroundStyle(K.muted)
                            Text(a.desc).font(.ui(.callout)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(a.brand.map(K.brand) ?? K.path(E.C.path(a.path)?.color ?? "algo"))
                    .padding(14)
                    .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
                }
            }
        }
    }

    /// Inhalte: Version, Quelle, Update-Status
    @ViewBuilder var contentSection: some View {
        let C = E.C
        VStack(alignment: .leading, spacing: 10) {
            Label2(text: "Inhalte")
            Text("App \(AppInfo.version)").font(.ui(.footnote)).foregroundStyle(K.muted)
            ForEach(C.sources) { s in
                Text("\(s.isSample ? "Beispielinhalt" : s.id) v\(s.version) · \(s.origin == .bundle ? "aus der App" : "heruntergeladen") · \(s.packs) \(s.packs == 1 ? "Paket" : "Pakete")")
                    .font(.ui(.footnote)).foregroundStyle(K.muted)
            }
            ForEach(C.rejected.sorted { $0.key < $1.key }, id: \.key) { id, reason in
                Text("\(id) nicht geladen: \(reason)").font(.ui(.footnote)).foregroundStyle(K.bad)
            }
            HStack(spacing: 6) {
                Circle().fill(statusColor).frame(width: 6, height: 6)
                Text(statusText.sentenceCased).font(.ui(.footnote)).foregroundStyle(K.muted)
            }
            HStack(spacing: 10) {
                Button("Nach Updates suchen") {
                    Task { await U.check { E.applyContentUpdate() } }
                }
                .kButton(.outline, small: true, full: false)
                .disabled(U.status == .checking || U.baseURL == nil)
                if C.hasDownloads {
                    Button("Auf App-Version zurück") { confirmRemove = true }
                        .kButton(.outline, small: true, full: false)
                }
            }
            if E.pendingContentUpdate { Note(text: "Neue Inhalte werden nach der laufenden Session übernommen.") }
        }
    }

    var statusText: String {
        let last = U.lastCheck.map { "zuletzt geprüft " + $0.formatted(date: .omitted, time: .shortened) } ?? "noch nicht geprüft"
        switch U.status {
        case .idle: return last
        case .checking: return "prüfe …"
        case .upToDate: return "aktuell · " + last
        case .downloading(let v): return "lade \(v) …"
        case .installed(let v): return "\(v) installiert"
        case .failed(let m): return m.lowercased()
        case .notConfigured: return "kein inhalts-server eingestellt"
        }
    }
    var statusColor: Color {
        switch U.status {
        case .failed: return K.bad
        case .installed, .upToDate: return K.ok
        case .checking, .downloading: return K.warn
        default: return K.faint
        }
    }
}

/// `code` in Backticks → Mono mit Hintergrund
enum Inline {
    static func render(_ s: String) -> AttributedString {
        var out = AttributedString()
        for (i, part) in s.components(separatedBy: "`").enumerated() {
            var a = AttributedString(part)
            if i % 2 == 1 {
                a.font = .code(.callout); a.backgroundColor = K.codeBg
            }
            out += a
        }
        return out
    }
}

/// Code-Block mit Sprach-Tabs und einfacher Hervorhebung
struct CodeBlock: View {
    @Environment(Engine.self) private var E
    let code: CodeByLang

    var body: some View {
        let sel = E.state.langs.filter { code[$0] != nil }
        let list = sel.isEmpty ? [code.keys.sorted().first ?? ""] : sel
        let act = list.contains(E.state.codeTab) ? E.state.codeTab : list[0]
        VStack(alignment: .leading, spacing: 8) {
            if list.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(list, id: \.self) { l in
                            Button { E.setCodeTab(l) } label: {
                                VStack(spacing: 6) {
                                    Text(E.C.langName(l)).font(.code(.footnote)).foregroundStyle(l == act ? K.ink : K.muted)
                                    Rectangle().fill(l == act ? K.ink : .clear).frame(height: 2)
                                }
                                .padding(.horizontal, 10).padding(.top, 6)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(l == act ? .isSelected : [])
                        }
                    }
                }
                .overlay(alignment: .bottom) { Hairline() }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                Text(Highlight.render(code[act] ?? ""))
                    .font(.code(.callout)).lineSpacing(5)
                    .padding(.vertical, 14).padding(.horizontal, 16)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.codeBg, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(K.line))
        }
    }
}

enum Highlight {
    static let kws: Set<String> = ["function", "const", "let", "for", "of", "while", "if", "else", "return", "def", "in", "range",
                                   "True", "False", "true", "false", "func", "bool", "boolean", "int", "size_t", "foreach", "var",
                                   "für", "jedes", "wenn", "gib", "zurück"]
    static func render(_ src: String) -> AttributedString {
        var out = AttributedString()
        var word = ""
        var prev: Character = " "
        func flush() {
            guard !word.isEmpty else { return }
            var a = AttributedString(word)
            if kws.contains(word) { a.foregroundColor = K.kw }
            else if word.allSatisfy(\.isNumber) && !(prev.isLetter || prev == "_" || prev == "#") { a.foregroundColor = K.num }
            out += a; word = ""
        }
        var before: Character = " "
        for ch in src {
            if ch.isLetter || ch.isNumber || ch == "_" {
                if word.isEmpty { prev = before }
                word.append(ch)
            } else {
                flush(); out += AttributedString(String(ch))
            }
            before = ch
        }
        flush()
        return out
    }
}

enum AppInfo {
    static var short: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    /// Vergleicht SemVer-Versionen numerisch (0.10.0 > 0.9.0)
    static func isOlder(than other: String) -> Bool {
        let a = short.split(separator: ".").map { Int($0) ?? 0 }, b = other.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = a[safe: i] ?? 0, y = b[safe: i] ?? 0
            if x != y { return x < y }
        }
        return false
    }
    /// z. B. „0.1.0 (1)“
    static var version: String {
        let i = Bundle.main.infoDictionary ?? [:]
        return "\(i["CFBundleShortVersionString"] as? String ?? "?") (\(i["CFBundleVersion"] as? String ?? "?"))"
    }
}
