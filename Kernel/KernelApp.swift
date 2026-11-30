import SwiftUI
import SwiftData
import CoreData

@main
struct KernelApp: App {
    let container: ModelContainer
    @State private var engine: Engine
    @State private var updater = ContentUpdater()

    init() {
        Fonts.register()
        // Eigener Store-Name: Der Lernstand liegt jetzt als Event-Log vor (alter Store wird nicht migriert).
        // `.automatic` synchronisiert über CloudKit, sobald die App die iCloud-Berechtigung hat, sonst nur lokal.
        let schema = Schema(versionedSchema: SchemaV2.self)
        func makeContainer(_ db: ModelConfiguration.CloudKitDatabase) throws -> ModelContainer {
            try ModelContainer(for: schema, migrationPlan: PacketLossMigrationPlan.self,
                               configurations: ModelConfiguration("PacketLoss", schema: schema, cloudKitDatabase: db))
        }
        let c = (try? makeContainer(.automatic)) ?? (try! makeContainer(.none))
        container = c
        let e = Engine(context: c.mainContext)
        #if DEBUG
        ScreenshotHook.apply(e)
        #endif
        _engine = State(initialValue: e)
    }

    var body: some Scene {
        WindowGroup {
            RootView(engine: engine, updater: updater)
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    let engine: Engine
    let updater: ContentUpdater
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var E = engine
        TabView(selection: $E.tab) {
            TodayView().tabItem { Label("Heute", systemImage: "point.3.connected.trianglepath.dotted") }.tag(Tab.today)
            CoursesView().tabItem { Label("Kurse", systemImage: "book") }.tag(Tab.courses)
            MemoryView().tabItem { Label("Gedächtnis", systemImage: "waveform.path") }.tag(Tab.memory)
            SettingsView().tabItem { Label("Einstellungen", systemImage: "slider.horizontal.3") }.tag(Tab.settings)
        }
        .tint(K.ink)
        .environment(engine)
        .environment(updater)
        .fullScreenCover(item: Binding(get: { E.session.map(SessionBox.init) }, set: { if $0 == nil { E.session = nil } })) { box in
            SessionView(S: box.model).environment(engine)
        }
        // Tagesbudget: Hinweis statt Sperre beim Start einer neuen Lektion
        .alert("Für heute hast du genug Neues",
               isPresented: Binding(get: { E.budgetHint != nil }, set: { if !$0 { E.budgetHint = nil } }),
               presenting: E.budgetHint) { h in
            Button("Trotzdem weiter") { engine.startSession(.lesson, topic: h.section, lesson: h.lesson, force: true) }
            if h.due > 0 {
                Button("Wiederholen") { engine.startSession(.review) }
            }
            Button("Später", role: .cancel) {}
        } message: { h in
            Text(BudgetText.message(newToday: h.newToday, due: h.due))
        }
        .onChange(of: phase) { _, p in
            guard p == .active else { return }
            engine.now = .now; engine.reload()
            #if DEBUG
            updater.interval = 60
            #endif
            updater.checkIfDue { engine.applyContentUpdate() }
        }
        // Änderungen von anderen Geräten (CloudKit-Import) einlesen
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange).receive(on: RunLoop.main)) { _ in
            engine.reload()
        }
        .onAppear {
            let a = UITabBarAppearance()
            a.configureWithOpaqueBackground()
            a.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x0C0E12) : UIColor(hex: 0xF6F7F9) }
            a.shadowColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x21252D) : UIColor(hex: 0xE3E6EB) }
            UITabBar.appearance().standardAppearance = a
            UITabBar.appearance().scrollEdgeAppearance = a
        }
    }
}

struct SessionBox: Identifiable {
    let model: SessionModel
    var id: ObjectIdentifier { ObjectIdentifier(model) }
}

/// Kopfzeile wie im Prototyp: kernel▌ · Streak · Tagesziel
struct TopBar: View {
    @Environment(Engine.self) private var E
    @State private var blink = true
    var showDebug = true

    var body: some View {
        let st = E.shownStreak, x = E.xpToday
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 2) {
                    Wordmark(size: 15)
                    Rectangle().fill(K.accent).frame(width: 8, height: 15).opacity(blink ? 1 : 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Packet Loss")
                Spacer()
                HStack(spacing: 14) {
                    HStack(spacing: 4) {
                        Image(systemName: "flame").font(.system(size: 12, weight: .semibold))
                        Text("\(st)").font(.code(.footnote, .semibold)).foregroundStyle(st > 0 ? K.warn : K.ink)
                        Text("d").font(.code(.footnote))
                    }
                    .foregroundStyle(st > 0 ? K.warn : K.muted)
                    HStack(spacing: 5) {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(K.line2)
                                Capsule().fill(K.ok).frame(width: g.size.width * min(1, Double(x) / Double(Engine.goal)))
                            }
                        }
                        .frame(width: 34, height: 4)
                        Text("\(min(x, Engine.goal))").font(.code(.footnote, .semibold)).foregroundStyle(K.ink)
                        Text("/\(Engine.goal) xp").font(.code(.footnote)).foregroundStyle(K.muted)
                    }
                    .fixedSize()
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Tagesziel: \(x) von \(Engine.goal) XP")
                    if showDebug && E.demoMode { DebugMenu() }
                }
            }
            .padding(.horizontal, K.gutter)
            .padding(.top, 10).padding(.bottom, 12)
            Hairline()
        }
        .background(K.bg)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(550))
                blink.toggle()
            }
        }
    }
}

/// Debug-Menü: Tag vorspulen, Zurücksetzen
struct DebugMenu: View {
    @Environment(Engine.self) private var E
    @State private var confirmReset = false
    var body: some View {
        Menu {
            SwiftUI.Section("Debug · Tag \(E.day + 1)") {
                Button { E.advanceDay() } label: { Label("Tag vorspulen", systemImage: "forward.end") }
                Button(role: .destructive) { confirmReset = true } label: { Label("Zurücksetzen", systemImage: "arrow.counterclockwise") }
            }
        } label: {
            Image(systemName: "ladybug").font(.system(size: 14)).foregroundStyle(K.muted)
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .accessibilityLabel("Debug")
        .confirmationDialog("Alle Daten zurücksetzen?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Mit Beispieldaten", role: .destructive) { E.reset(sample: true) }
            Button("Leer zurücksetzen", role: .destructive) { E.reset() }
        } message: { Text("Fortschritt und Wiederholungen gehen verloren. Mit Beispieldaten startest du mit etwas Fortschritt zum Vorführen.") }
    }
}

/// Scroll-Container für Tabs
struct TabPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            TopBar()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) { content }
                    .padding(.horizontal, K.gutter)
                    .padding(.top, 24).padding(.bottom, 40)
                    .frame(maxWidth: 560, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
        }
        .background(K.bg)
    }
}

/// Texte zum Tagesbudget
enum BudgetText {
    static func message(newToday n: Int, due m: Int) -> String {
        let what = n == 1 ? "ein neues Konzept" : "\(n) neue Konzepte"
        var s = "Du hast heute schon \(what) gelernt. Morgen sitzt Neues besser."
        if m > 0 { s += " Erst \(m) \(m == 1 ? "Wiederholung" : "Wiederholungen")?" }
        return s
    }
}
