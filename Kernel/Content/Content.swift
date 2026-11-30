import Foundation

// Inhalte als versionierte Pakete aus einer oder mehreren Quellen (Resources/Content.bundle/<quelle>):
// je Quelle eine manifest.json plus ein Paket pro Abschnitt.
// Struktur: Lernpfad → Abschnitt → Lektion (Schrittliste) → Atom (ein Konzept mit mehreren Fragevarianten).
// Atom-IDs sind stabil: Der Lernstand hängt an ihnen. Ändert sich die Bedeutung, gibt es eine neue ID.

/// Fragetypen im Inhalt: Auswahl oder Lückensatz (die Optionen sind die Bausteine)
enum QuestionType: String, Decodable { case choice, fill }

/// Code-Snippet pro Sprache, oder eine Referenz auf SAMPLE / CODE_SEQ.
typealias CodeByLang = [String: String]

/// Antwortoption mit stabiler ID. `why` erklärt, warum eine falsche Option falsch ist.
struct AnswerOption: Decodable, Hashable {
    var id: String
    var text: String
    var correct: Bool = false
    var why: String?

    enum CodingKeys: String, CodingKey { case id, text, correct, why }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        text = try c.decode(String.self, forKey: .text)
        correct = try c.decodeIfPresent(Bool.self, forKey: .correct) ?? false
        why = try c.decodeIfPresent(String.self, forKey: .why)
    }
}

/// Eine Frage (Format 2): Variante eines Atoms, Einstufungs-, Vorhersage- oder Kurs-Einstufungsfrage.
/// `type` ist "choice" (Auswahl) oder "fill" (Lückensatz, die Optionen sind die Bausteine).
struct Question: Decodable, Hashable {
    enum Kind: String, Decodable { case recall, transfer }

    /// Varianten-ID, stabil über Inhalts-Versionen (nur bei Atom-Varianten)
    var id: String?
    var kind: Kind?
    var type: QuestionType
    var prompt: String
    var choices: [AnswerOption] = []
    var sentence: String?
    var mono: Bool = false
    var explain: String = ""
    var lesson: Int?          // nur bei Kurs-Einstufung
    var codeRef: String?      // Schlüssel in manifest.code
    /// Geräte-Piktogramm über der Frage (siehe `DeviceGlyph.known`), etwa für „Was ist das?“
    var image: String?

    enum CodingKeys: String, CodingKey { case id, kind, type, prompt, options, sentence, format, explain, lesson, code, image }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        // Unbekannte Art (aus neuerem Inhalt) nur als fehlende Beschriftung behandeln
        kind = (try? c.decodeIfPresent(Kind.self, forKey: .kind)) ?? nil
        type = try c.decode(QuestionType.self, forKey: .type)
        prompt = try c.decode(String.self, forKey: .prompt)
        choices = try c.decode([AnswerOption].self, forKey: .options)
        sentence = try c.decodeIfPresent(String.self, forKey: .sentence)
        mono = try c.decodeIfPresent(String.self, forKey: .format) == "code"
        explain = try c.decodeIfPresent(String.self, forKey: .explain) ?? ""
        lesson = try c.decodeIfPresent(Int.self, forKey: .lesson)
        codeRef = try c.decodeIfPresent(String.self, forKey: .code)
        image = try c.decodeIfPresent(String.self, forKey: .image)
    }

    /// Texte der Optionen (bei „fill“ die Bausteine)
    var options: [String] { choices.map(\.text) }
    var tokens: [String] { options }
    var answerIndex: Int? { choices.firstIndex { $0.correct } }
    var answerText: String? { answerIndex.map { options[$0] } }
    /// Warum die gewählte Option falsch ist, falls hinterlegt
    func why(_ index: Int?) -> String? { index.flatMap { choices[safe: $0] }.flatMap { $0.correct ? nil : $0.why } }

    /// Lösung als Text (für „Richtig wäre …“)
    var rightText: String { answerText ?? "" }
}

struct Atom: Hashable {
    var id: String
    var topic: String
    var title: String
    /// Ein Satz: was das Atom lehrt
    var concept: String
    var rev: Int
    var requires: [String]
    var qs: [Question]
}

/// Ein Schritt einer Lektion. Der Typ wählt die Interaktion, die App liefert den Code dazu.
/// Unbekannte Typen überspringt die App, damit neue Inhalte ältere App-Versionen nicht brechen.
struct LessonStep: Decodable, Hashable {
    struct NameItem: Decodable, Hashable {
        var symbol: String; var name: String; var desc: String
        /// Optional ein Geräte-Piktogramm statt des Symbols
        var image: String?
    }
    /// Gerät in einem Netzplan; x und y relativ (0…1) zur Zeichenfläche
    struct Node: Decodable, Hashable { var id: String; var kind: String; var label: String; var x: Double; var y: Double; var info: String? }
    /// Verbindung zwischen zwei Geräten; `style` "wifi" zeichnet gestrichelt, "vpn" in Akzentfarbe
    struct Link: Decodable, Hashable { var a: String; var b: String; var label: String?; var style: String? }
    /// Frage zum Netzplan: das richtige Gerät antippen (wird nicht bewertet)
    struct Ask: Decodable, Hashable { var prompt: String; var answer: String; var explain: String? }

    // sort, match, subnet, trace (ab App 0.5.0)
    /// Eintrag einer Reihenfolge; im Inhalt stehen die Einträge in der richtigen Reihenfolge
    struct SortItem: Decodable, Hashable { var id: String; var text: String }
    /// Paar beim Zuordnen: links fest, rechts gemischt
    struct Pair: Decodable, Hashable { var id: String; var left: String; var right: String }
    /// Frage beim Subnetz-Rechner: das passende Präfix einstellen
    struct SubnetAsk: Decodable, Hashable { var prompt: String; var prefix: Int; var explain: String? }
    /// Station eines Pakets im Netzplan, optional mit Frage nach dem nächsten Gerät
    struct Hop: Decodable, Hashable { var at: String; var text: String; var ask: Ask? }

    // fill, bugline, stepper, gitgraph, sequence, estimate (ab App 0.7.0)
    /// Lücke `{{id}}` im Code bei `fill`
    struct Blank: Decodable, Hashable { var id: String; var answer: String; var hint: String? }
    /// Frage in einem Frame von `stepper`: Welchen Wert hat `variable` jetzt?
    struct FrameAsk: Decodable, Hashable {
        var variable: String
        var options: [String]
        var answer: String
        var why: String?
        enum CodingKeys: String, CodingKey { case variable = "var", options, answer, why }
    }
    /// Zustand nach einer Zeile bei `stepper`
    struct Frame: Decodable, Hashable {
        var line: Int?
        var values: [String: String]
        var text: String?
        var ask: FrameAsk?
        /// Aufrufstapel, oberstes zuletzt
        var stack: [String]?
    }
    /// Commit in einem Git-Graphen; `lane` ist der Name der Spur
    struct Commit: Decodable, Hashable {
        var id: String
        var lane: String
        var parents: [String]
        var msg: String?
        enum CodingKeys: String, CodingKey { case id, lane, parents, msg }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            lane = try c.decode(String.self, forKey: .lane)
            parents = try c.decodeIfPresent([String].self, forKey: .parents) ?? []
            msg = try c.decodeIfPresent(String.self, forKey: .msg)
        }
    }
    /// Git-Graph: Commits in zeitlicher Reihenfolge, Branches → Commit, HEAD als Branch-Name oder Commit-ID
    struct Graph: Decodable, Hashable { var commits: [Commit]; var refs: [String: String]; var head: String }
    /// Antwort bei `gitgraph`: ein möglicher Graph nach den Befehlen
    struct GraphOption: Decodable, Hashable { var id: String; var graph: Graph; var why: String? }
    /// Beteiligter bei `sequence`
    struct Actor: Decodable, Hashable { var id: String; var label: String }
    /// Nachricht bei `sequence`; im Inhalt in der richtigen Reihenfolge
    struct Message: Decodable, Hashable { var id: String; var from: String; var to: String; var text: String }
    /// Toleranz bei `estimate`: genau eins von `abs` (Abstand) oder `factor` (> 1)
    struct Tolerance: Decodable, Hashable { var abs: Double?; var factor: Double? }

    // buckets, terminal, packet, sim (ab App 0.8.0)
    /// Eimer bei `buckets`
    struct Bucket: Decodable, Hashable { var id: String; var label: String }
    /// Element bei `buckets` (im JSON `items`), gehört in den Eimer `bucket`
    struct BucketItem: Decodable, Hashable { var id: String; var text: String; var bucket: String; var why: String? }
    /// Befehl zur Auswahl bei `terminal`; genau einer je Turn hat `ok`
    struct TermOption: Decodable, Hashable {
        var cmd: String
        var out: String
        var ok: Bool
        var why: String?
        enum CodingKeys: String, CodingKey { case cmd, out, ok, why }
        init(cmd: String, out: String = "", ok: Bool = false, why: String? = nil) {
            self.cmd = cmd; self.out = out; self.ok = ok; self.why = why
        }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            cmd = try c.decode(String.self, forKey: .cmd)
            out = try c.decodeIfPresent(String.self, forKey: .out) ?? ""
            ok = try c.decodeIfPresent(Bool.self, forKey: .ok) ?? false
            why = try c.decodeIfPresent(String.self, forKey: .why)
        }
    }
    /// Teilaufgabe bei `terminal`
    struct Turn: Decodable, Hashable { var task: String; var options: [TermOption]; var after: String? }
    /// Feld im Raster bei `packet`; `span` Spalten
    struct PacketField: Decodable, Hashable { var id: String; var label: String; var span: Int; var value: String?; var note: String? }
    /// Frage bei `packet`: das Feld `answer` antippen
    struct PacketAsk: Decodable, Hashable { var q: String; var answer: String; var why: String? }
    /// Regler bei `sim`: Rasten an `values`, Start-Index `start`
    struct SimControl: Decodable, Hashable { var label: String; var unit: String?; var values: [String]; var start: Int? }
    /// Messgröße bei `sim`; mit `max` als Balken
    struct SimMetric: Decodable, Hashable { var id: String; var label: String; var unit: String?; var max: Double? }
    /// Wert einer Messgröße: Zahl oder Text
    enum SimValue: Decodable, Hashable {
        case number(Double)
        case text(String)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let n = try? c.decode(Double.self) { self = .number(n); return }
            self = .text(try c.decode(String.self))
        }
        var number: Double? { if case let .number(n) = self { return n }; return nil }
    }
    /// Zustand bei `sim` für eine Reglerstellung (im JSON ein Eintrag von `states`)
    struct SimSnapshot: Decodable, Hashable { var values: [String: SimValue]; var text: String? }
    /// Frage bei `sim`: genau eins von `options` + `answer` oder `pick` (richtige Reglerstellungen)
    struct SimAsk: Decodable, Hashable { var q: String; var options: [String]?; var answer: String?; var pick: [String]?; var why: String? }

    var type: String
    var question: Question?
    var atoms: [String]?
    var title: String?
    var lead: String?
    var note: String?
    var count: Int?
    var sorted: Bool?
    var target: Int?
    var start: Int?
    /// Namenskarten bei `name`
    var items: [NameItem]?
    // topology, trace
    var nodes: [Node]?
    var links: [Link]?
    var ask: Ask?
    /// Wie viele Geräte mit `info` angetippt sein müssen, bevor es weitergeht (Standard: alle)
    var minTaps: Int?
    /// Erklärung, sobald sort, match, trace gelöst sind
    var explain: String?
    /// Einträge bei `sort` (im JSON ebenfalls `items`)
    var sortItems: [SortItem]?
    var pairs: [Pair]?
    // subnet
    var address: String?
    var prefix: Int?
    var minPrefix: Int?
    var maxPrefix: Int?
    /// Frage bei `subnet` (im JSON ebenfalls `ask`)
    var subnetAsk: SubnetAsk?
    var hops: [Hop]?
    // fill, bugline, stepper: Code mit Zeilennummern, `lang` nur als Etikett
    var lang: String?
    var code: String?
    var blanks: [Blank]?
    var tiles: [String]?
    /// Fehlerhafte Zeile bei `bugline` (1-basiert, im JSON `answer`)
    var bugLine: Int?
    /// Hinweise je Zeilennummer bei `bugline`
    var notes: [String: String]?
    var fix: String?
    var vars: [String]?
    var frames: [Frame]?
    // gitgraph
    var before: Graph?
    var after: Graph?
    var commands: [String]?
    /// Antworten bei `gitgraph` (im JSON `options`) und die richtige (im JSON `answer`)
    var graphOptions: [GraphOption]?
    var graphAnswer: String?
    // sequence
    var actors: [Actor]?
    var messages: [Message]?
    var fixed: [String]?
    // estimate (im JSON `min`, `max`, `start`, `answer`, `step`)
    var prompt: String?
    var estMin: Double?
    var estMax: Double?
    var estStart: Double?
    var estAnswer: Double?
    var estStep: Double?
    var scale: String?
    var unit: String?
    var decimals: Int?
    var tolerance: Tolerance?
    // buckets
    var buckets: [Bucket]?
    /// Elemente bei `buckets` (im JSON `items`)
    var bucketItems: [BucketItem]?
    // terminal (dazu `lang`, `prompt`)
    var intro: String?
    var turns: [Turn]?
    // packet (dazu `unit`)
    var name: String?
    var width: Int?
    var fields: [PacketField]?
    var asks: [PacketAsk]?
    var hide: Bool?
    // sim
    var control: SimControl?
    var metrics: [SimMetric]?
    var states: [SimSnapshot]?
    /// Frage bei `sim` (im JSON `ask`)
    var simAsk: SimAsk?

    enum CodingKeys: String, CodingKey {
        case type, question, atoms, title, lead, note, count, sorted, target, start, items, nodes, links, ask, minTaps
        case explain, pairs, address, prefix, min, max, hops
        case lang, code, blanks, tiles, answer, notes, fix, vars, frames, before, after, commands, options
        case actors, messages, fixed, prompt, step, scale, unit, decimals, tolerance
        case buckets, intro, turns, name, width, fields, asks, hide, control, metrics, states
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        // Die Typen ab 0.7.0 tolerant lesen: Ein kaputter Schritt fällt allein weg (`Steps07.playable`), nicht das ganze Paket
        // ebenso die ab 0.8.0 (`Steps08.playable`)
        let strict = Self.known.contains(type) && !Steps07.types.contains(type) && !Steps08.types.contains(type)
        // Felder bekannter Typen streng lesen; bei unbekannten Typen aus neuerem Inhalt nichts scheitern lassen
        func field<T: Decodable>(_ t: T.Type, _ k: CodingKeys) throws -> T? {
            if strict { return try c.decodeIfPresent(t, forKey: k) }
            return try? c.decodeIfPresent(t, forKey: k)
        }
        question = try field(Question.self, .question)
        atoms = try field([String].self, .atoms)
        title = try field(String.self, .title)
        lead = try field(String.self, .lead)
        note = try field(String.self, .note)
        count = try field(Int.self, .count)
        sorted = try field(Bool.self, .sorted)
        target = try field(Int.self, .target)
        start = try field(Int.self, .start)
        nodes = try field([Node].self, .nodes)
        links = try field([Link].self, .links)
        minTaps = try field(Int.self, .minTaps)
        explain = try field(String.self, .explain)
        pairs = try field([Pair].self, .pairs)
        address = try field(String.self, .address)
        prefix = try field(Int.self, .prefix)
        minPrefix = try field(Int.self, .min)
        maxPrefix = try field(Int.self, .max)
        hops = try field([Hop].self, .hops)
        // `items` und `ask` haben je nach Typ eine andere Form
        switch type {
        case "sort": sortItems = try field([SortItem].self, .items)
        case "buckets": bucketItems = try field([BucketItem].self, .items)
        default: items = try field([NameItem].self, .items)
        }
        switch type {
        case "subnet": subnetAsk = try field(SubnetAsk.self, .ask)
        case "sim": simAsk = try field(SimAsk.self, .ask)
        case "stepper": break
        default: ask = try field(Ask.self, .ask)
        }
        lang = try field(String.self, .lang)
        code = try field(String.self, .code)
        blanks = try field([Blank].self, .blanks)
        tiles = try field([String].self, .tiles)
        notes = try field([String: String].self, .notes)
        fix = try field(String.self, .fix)
        vars = try field([String].self, .vars)
        frames = try field([Frame].self, .frames)
        before = try field(Graph.self, .before)
        after = try field(Graph.self, .after)
        commands = try field([String].self, .commands)
        actors = try field([Actor].self, .actors)
        messages = try field([Message].self, .messages)
        fixed = try field([String].self, .fixed)
        prompt = try field(String.self, .prompt)
        scale = try field(String.self, .scale)
        unit = try field(String.self, .unit)
        decimals = try field(Int.self, .decimals)
        tolerance = try field(Tolerance.self, .tolerance)
        buckets = try field([Bucket].self, .buckets)
        intro = try field(String.self, .intro)
        turns = try field([Turn].self, .turns)
        name = try field(String.self, .name)
        width = try field(Int.self, .width)
        fields = try field([PacketField].self, .fields)
        asks = try field([PacketAsk].self, .asks)
        hide = try field(Bool.self, .hide)
        control = try field(SimControl.self, .control)
        metrics = try field([SimMetric].self, .metrics)
        states = try field([SimSnapshot].self, .states)
        // `answer`, `options`, `min`, `max`, `start` haben je nach Typ eine andere Form
        switch type {
        case "bugline": bugLine = try field(Int.self, .answer)
        case "gitgraph":
            graphOptions = try field([GraphOption].self, .options)
            graphAnswer = try field(String.self, .answer)
        case "estimate":
            estMin = try field(Double.self, .min)
            estMax = try field(Double.self, .max)
            estStart = try field(Double.self, .start)
            estAnswer = try field(Double.self, .answer)
            estStep = try field(Double.self, .step)
        default: break
        }
    }

    static let known: Set<String> = ["check", "explore.cardSearch", "explore.doubling", "predict", "name", "quiz", "topology",
                                     "sort", "match", "subnet", "trace",
                                     "fill", "bugline", "stepper", "gitgraph", "sequence", "estimate",
                                     "buckets", "terminal", "packet", "sim"]
}

struct Lesson: Decodable, Hashable {
    var t: String?
    var k: String
    var min: Int
    /// Aus dem Paket, nur bei spielbaren Lektionen
    var steps: [LessonStep]?
}

struct Section: Decodable, Hashable {
    var id: String
    var name: String
    var sub: String
    var level: String
    var prereq: [String]
    var art: String
    var soon: Bool = false
    var desc: String
    var learn: [String]?
    var lessons: [Lesson]

    enum CodingKeys: String, CodingKey { case id, name, sub, level, prereq, art, soon, desc, learn, lessons }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        sub = try c.decode(String.self, forKey: .sub)
        level = try c.decode(String.self, forKey: .level)
        prereq = try c.decode([String].self, forKey: .prereq)
        art = try c.decode(String.self, forKey: .art)
        soon = try c.decodeIfPresent(Bool.self, forKey: .soon) ?? false
        desc = try c.decode(String.self, forKey: .desc)
        learn = try c.decodeIfPresent([String].self, forKey: .learn)
        lessons = try c.decode([Lesson].self, forKey: .lessons)
    }
    /// Platzhalter für einen Abschnitt, den es nach einem Inhaltswechsel nicht mehr gibt
    init(missing id: String) {
        self.id = id; name = ""; sub = ""; level = ""; prereq = []; art = ""; desc = ""; lessons = []
    }
    var minutes: Int { lessons.reduce(0) { $0 + $1.min } }
    var allReal: Bool { lessons.allSatisfy { $0.t != nil } }
    var firstPlayable: Int? { lessons.firstIndex { $0.steps != nil } }
    func isPlayable(_ i: Int) -> Bool { lessons[safe: i]?.steps != nil }
}

struct LearningPath: Decodable, Hashable, Identifiable {
    var id: String
    var name: String
    var short: String
    var color: String
    var art: String
    var desc: String
    var sections: [String]
}

struct Lang: Decodable, Hashable, Identifiable { var id: String; var name: String }

/// Add-on: ergänzt einen bestehenden Lernpfad um eigene Abschnitte, etwa mit Branchen- oder Firmenwissen.
/// Die Abschnitte stehen wie alle anderen in `manifest.sections`; das Add-on sagt nur, wohin sie gehören.
struct Addon: Decodable, Hashable, Identifiable {
    struct Placement: Decodable, Hashable {
        var id: String
        /// Abschnitt des Pfads, hinter dem dieser Add-on-Abschnitt erscheint; fehlt er, ans Ende
        var after: String?
    }
    var id: String
    var name: String
    /// Wer das Add-on herausgibt (Firma, Verband, Team)
    var publisher: String
    var desc: String
    /// Lernpfad, der ergänzt wird
    var path: String
    var sections: [Placement]
    /// Auftritt des Herausgebers; ohne Angabe gilt die Farbe des Lernpfads
    var brand: Brand?

    struct Brand: Decodable, Hashable {
        /// Hex ohne Raute, für helles und dunkles Erscheinungsbild
        var color: String
        var colorDark: String
        /// Schriftzug, sonst der Herausgeber-Name
        var wordmark: String?
        /// Schriftzug in Serifenschrift
        var serif: Bool?
        /// Name eines Bildes im Asset-Katalog (offizielles Logo). Fehlt es, erscheint der Schriftzug.
        var logo: String?
    }
}

struct Manifest: Decodable {
    struct PackRef: Decodable {
        var section: String; var file: String; var version: Int
        /// Nur in veröffentlichten Manifesten (tools/publish-content.js)
        var sha256: String?; var bytes: Int?
    }
    /// Höchstes Manifest-Format, das diese App-Version lesen kann
    static let supportedFormat = 2
    var format: Int
    /// Kennung der Quelle, gleich dem Ordnernamen (etwa "core")
    var id: String
    /// Beispielinhalt: nur sichtbar, wenn keine andere Quelle Lernpfade liefert
    var sample: Bool?
    var version: Int
    /// Mindestversion der App (SemVer), die diese Inhalte vollständig darstellt
    var minApp: String?
    // Reine Add-on-Quellen haben keine Pfade, Sprachen, Code-Beispiele oder Tipps
    var paths: [LearningPath]?
    var sections: [Section]
    var langs: [Lang]?
    var code: [String: CodeByLang]?
    var tips: [String: String]?
    var packs: [PackRef]
    var addons: [Addon]?
}

struct Pack: Decodable {
    struct PackAtom: Decodable {
        var id: String; var rev: Int; var status: String; var concept: String; var title: String
        var requires: [String]; var variants: [Question]
    }
    struct PackLesson: Decodable { var index: Int; var steps: [LessonStep] }
    var section: String
    var version: Int
    var atoms: [PackAtom]
    var lessons: [PackLesson]?
    var placement: [Question]?
}

/// Eine gelesene, in sich vollständige Paketquelle.
struct ContentSource {
    enum Origin: String { case bundle, download }
    struct Invalid: Error { let reason: String; init(_ r: String) { reason = r } }

    let id: String
    let origin: Origin
    let manifest: Manifest
    let packs: [Pack]
    var isSample: Bool { manifest.sample == true }
    var hasPaths: Bool { !(manifest.paths ?? []).isEmpty }

    /// Liest Manifest und alle Pakete eines Ordners. Wirft, wenn etwas fehlt oder kaputt ist.
    init(dir: URL, id: String, origin: Origin) throws {
        let dec = JSONDecoder()
        let m = try dec.decode(Manifest.self, from: Data(contentsOf: dir.appendingPathComponent("manifest.json")))
        guard m.format == Manifest.supportedFormat else { throw Invalid("Format \(m.format) nicht unterstützt") }
        guard m.id == id else { throw Invalid("Kennung \(m.id) passt nicht zum Ordner \(id)") }
        if let min = m.minApp, AppInfo.isOlder(than: min) { throw Invalid("braucht App \(min)") }
        packs = try m.packs.map { ref in
            guard Self.isPlainFile(ref.file) else { throw Invalid("Dateiname \(ref.file) ungültig") }
            let p = try dec.decode(Pack.self, from: Data(contentsOf: dir.appendingPathComponent(ref.file)))
            guard p.section == ref.section, p.version == ref.version else { throw Invalid("\(ref.file) passt nicht zum Manifest") }
            return p
        }
        manifest = m; self.id = id; self.origin = origin
    }

    /// Nur ein Dateiname, kein Pfad: Manifeste aus dem Netz dürfen nicht aus ihrem Ordner heraus schreiben.
    static func isPlainFile(_ f: String) -> Bool { !f.isEmpty && !f.contains("/") && !f.hasPrefix(".") }
    static func isValidId(_ id: String) -> Bool { id.range(of: "^[a-z0-9]+(-[a-z0-9]+)*$", options: .regularExpression) != nil }
}

/// Globaler Inhalt, zusammengesetzt aus allen Paketquellen. Je Quelle gewinnt der neuere Stand aus App-Bundle
/// und Download. Eine Quelle, die nicht zu den übrigen passt, fällt als Ganzes weg, statt die App zu gefährden.
/// `reload()` tauscht den Inhalt nach einem Download aus.
final class Content {
    private(set) static var shared: Content = {
        // Vor dem ersten Lesen einen unterbrochenen Tausch zurücknehmen
        _ = try? DownloadSwap.standard.recover()
        return load()
    }()

    /// Geladene Quellen in der Reihenfolge, in der sie zusammengesetzt wurden
    struct SourceInfo: Hashable, Identifiable {
        var id: String; var version: Int; var origin: ContentSource.Origin; var isSample: Bool; var packs: Int
    }
    private(set) var sources: [SourceInfo] = []
    /// Abgelehnte Stände mit Grund
    private(set) var skipped: [String: [ContentSource.Origin: String]] = [:]
    /// Quellen, von denen kein Stand geladen wurde. Ein kaputter Download neben einem guten Stand in der App zählt nicht.
    var rejected: [String: String] {
        skipped.filter { source($0.key) == nil }.compactMapValues { $0[.download] ?? $0[.bundle] }
    }

    private(set) var atoms: [String: Atom] = [:]
    private(set) var atomOrder: [String] = []
    private(set) var langs: [Lang] = []
    private(set) var code: [String: CodeByLang] = [:]
    private(set) var tips: [String: String] = [:]
    private(set) var sections: [String: Section] = [:]
    private(set) var sectionOrder: [String] = []
    private(set) var paths: [LearningPath] = []
    /// Kurs-Einstufung pro Abschnitt
    private(set) var placement: [String: [Question]] = [:]
    private(set) var addons: [Addon] = []

    /// Downloads liegen je Quelle in einem Unterordner
    static var downloadDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Content")
    }
    static let bundleDir = Bundle.main.url(forResource: "Content", withExtension: "bundle")

    static func reload() { shared = load() }

    private static func load() -> Content { Content(candidates: candidates()) }

    /// Quellen-Ordner unterhalb von `dir`
    static func sourceIds(in dir: URL?) -> [String] {
        guard let dir, let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return names.filter {
            ContentSource.isValidId($0)
                && FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).appendingPathComponent("manifest.json").path)
        }.sorted()
    }

    /// Gelesene Stände und, für unlesbare, der Grund
    struct Candidates {
        var sources: [ContentSource] = []
        var unreadable: [(id: String, origin: ContentSource.Origin, reason: String)] = []
        mutating func read(_ dir: URL, _ id: String, _ origin: ContentSource.Origin) {
            do { sources.append(try ContentSource(dir: dir, id: id, origin: origin)) }
            catch let e as ContentSource.Invalid { unreadable.append((id, origin, e.reason)) }
            catch { unreadable.append((id, origin, "nicht lesbar")) }
        }
    }

    /// Alle Stände. `staged` ersetzt Downloads einzelner Quellen, um sie vor der Übernahme zu prüfen.
    static func candidates(staged: [String: URL] = [:]) -> Candidates {
        var out = Candidates()
        for id in sourceIds(in: bundleDir) { out.read(bundleDir!.appendingPathComponent(id), id, .bundle) }
        for id in sourceIds(in: downloadDir) where staged[id] == nil { out.read(downloadDir.appendingPathComponent(id), id, .download) }
        for (id, dir) in staged.sorted(by: { $0.key < $1.key }) { out.read(dir, id, .download) }
        return out
    }

    /// Setzt die Quellen zusammen: erst die mit Lernpfaden, dann reine Add-ons, jeweils nach Kennung.
    /// Passt der neueste Stand einer Quelle nicht, kommt der nächstältere zum Zug. Beispiele nur ersatzweise.
    init(candidates: Candidates) {
        for u in candidates.unreadable { skipped[u.id, default: [:]][u.origin] = u.reason }
        func add(_ list: [ContentSource]) {
            let byId = Dictionary(grouping: list, by: \.id)
            let order = byId.keys.sorted {
                let a = byId[$0]!.contains(where: \.hasPaths), b = byId[$1]!.contains(where: \.hasPaths)
                return a == b ? $0 < $1 : a
            }
            for id in order {
                // Bei gleicher Version gewinnt der Stand aus der App
                let versions = byId[id]!.sorted { ($0.manifest.version, $0.origin == .bundle ? 1 : 0) > ($1.manifest.version, $1.origin == .bundle ? 1 : 0) }
                for s in versions {
                    if let reason = problem(s) { skipped[id, default: [:]][s.origin] = reason; continue }
                    merge(s)
                    break
                }
            }
        }
        add(candidates.sources.filter { !$0.isSample })
        if paths.isEmpty { add(candidates.sources.filter(\.isSample)) }
        precondition(!paths.isEmpty, "Kein lesbarer Inhalt in Content.bundle, auch kein Beispielinhalt")
    }

    /// Warum eine Quelle nicht zu den bereits geladenen passt; nil, wenn alles stimmt
    private func problem(_ s: ContentSource) -> String? {
        func duplicate(_ ids: [String]) -> String? { var seen = Set<String>(); return ids.first { !seen.insert($0).inserted } }
        let m = s.manifest, newPaths = m.paths ?? [], newAddons = m.addons ?? []
        let secIds = m.sections.map(\.id), atomIds = s.packs.flatMap { $0.atoms.map(\.id) }
        if let d = duplicate(paths.map(\.id) + newPaths.map(\.id)) { return "Lernpfad \(d) doppelt" }
        if let d = duplicate(sectionOrder + secIds) { return "Abschnitt \(d) doppelt" }
        if let d = duplicate(atomOrder + atomIds) { return "Atom \(d) doppelt" }
        if let d = duplicate(addons.map(\.id) + newAddons.map(\.id)) { return "Add-on \(d) doppelt" }
        if let d = (m.code ?? [:]).first(where: { code[$0.key] != nil && code[$0.key] != $0.value })?.key { return "Code-Beispiel \(d) doppelt" }
        let own = Set(secIds), pathIds = Set(paths.map(\.id) + newPaths.map(\.id))
        if let d = newPaths.flatMap(\.sections).first(where: { !own.contains($0) }) { return "Abschnitt \(d) fehlt" }
        if let a = newAddons.first(where: { !pathIds.contains($0.path) }) { return "Lernpfad \(a.path) fehlt" }
        if let d = newAddons.flatMap(\.sections).first(where: { !own.contains($0.id) }) { return "Abschnitt \(d.id) fehlt" }
        if let d = s.packs.first(where: { !own.contains($0.section) }) { return "Abschnitt \(d.section) fehlt" }
        // Jeder Abschnitt braucht einen Lernpfad, sonst hätten seine Wiederholungen keinen Platz
        let homed = Set(newPaths.flatMap(\.sections) + newAddons.flatMap { $0.sections.map(\.id) })
        if let d = secIds.first(where: { !homed.contains($0) }) { return "Abschnitt \(d) gehört zu keinem Lernpfad" }
        // Lektionen dürfen nur vorhandene Atome abfragen
        let known = Set(atomOrder + atomIds)
        for step in s.packs.flatMap({ $0.lessons ?? [] }).flatMap(\.steps) {
            if let d = (step.atoms ?? []).first(where: { !known.contains($0) }) { return "Atom \(d) fehlt" }
        }
        return nil
    }

    private func merge(_ s: ContentSource) {
        let m = s.manifest
        for sec in m.sections {
            var sec = sec
            // Voraussetzungen aus einer nicht geladenen Quelle entfallen
            sec.prereq.removeAll { p in sections[p] == nil && !m.sections.contains { $0.id == p } }
            sections[sec.id] = sec; sectionOrder.append(sec.id)
        }
        for p in s.packs {
            for a in p.atoms {
                atoms[a.id] = Atom(id: a.id, topic: p.section, title: a.title, concept: a.concept,
                                   rev: a.rev, requires: a.requires, qs: a.variants)
                atomOrder.append(a.id)
            }
            for l in p.lessons ?? [] where sections[p.section]?.lessons.indices.contains(l.index) == true {
                sections[p.section]!.lessons[l.index].steps = l.steps
            }
            if let pl = p.placement { placement[p.section] = pl }
        }
        paths += m.paths ?? []
        addons += m.addons ?? []
        langs += (m.langs ?? []).filter { l in !langs.contains { $0.id == l.id } }
        code.merge(m.code ?? [:]) { a, _ in a }
        tips.merge(m.tips ?? [:]) { a, _ in a }
        sources.append(SourceInfo(id: s.id, version: m.version, origin: s.origin, isSample: s.isSample, packs: s.packs.count))
    }

    func source(_ id: String) -> SourceInfo? { sources.first { $0.id == id } }
    /// Auch abgelehnte Downloads, damit sie sich entfernen lassen
    var hasDownloads: Bool { sources.contains { $0.origin == .download } || skipped.values.contains { $0[.download] != nil } }

    var sample: CodeByLang { code["SAMPLE"] ?? [:] }
    /// Lektionen von O-Klassen (für Texte, die sich darauf beziehen)
    var course: [Lesson] { sections["bigo"]?.lessons ?? [] }
    var cp: [Question] { placement["bigo"] ?? [] }

    // Nach einem Inhaltswechsel zeichnen Ansichten kurz noch mit alten IDs neu. Darum nie hart zugreifen.
    func section(_ id: String) -> Section { sections[id] ?? Section(missing: id) }
    func atom(_ id: String) -> Atom { atoms[id] ?? Atom(id: id, topic: "", title: "", concept: "", rev: 0, requires: [], qs: []) }
    func path(_ id: String) -> LearningPath? { paths.first { $0.id == id } }
    /// Pfade, zu denen ein Abschnitt gehört. Add-on-Abschnitte gehören immer zum ergänzten Pfad,
    /// auch wenn das Add-on gerade nicht eingeschaltet ist (sonst verlören Wiederholungen ihren Pfad).
    func pathsOf(_ sid: String) -> [LearningPath] {
        let core = paths.filter { $0.sections.contains(sid) }
        if !core.isEmpty { return core }
        return addonOf(sid).flatMap { a in path(a.path).map { [$0] } } ?? []
    }
    func addonOf(_ sid: String) -> Addon? { addons.first { $0.sections.contains { $0.id == sid } } }
    /// Lernpfade mit eingefügten Abschnitten der eingeschalteten Add-ons
    func paths(withAddons enabled: Set<String>) -> [LearningPath] {
        paths.map { P in
            var p = P
            for a in addons where enabled.contains(a.id) && a.path == P.id {
                for pl in a.sections where sections[pl.id] != nil && !p.sections.contains(pl.id) {
                    if let after = pl.after, let i = p.sections.firstIndex(of: after) {
                        // hinter dem Ziel und hinter bereits eingefügten Add-on-Abschnitten desselben Ziels
                        var j = i + 1
                        while j < p.sections.count, addonOf(p.sections[j]) != nil { j += 1 }
                        p.sections.insert(pl.id, at: j)
                    } else {
                        p.sections.append(pl.id)
                    }
                }
            }
            return p
        }
    }
    func atomsOf(_ topic: String) -> [String] { atomOrder.filter { atoms[$0]?.topic == topic } }
    func pathOfAtom(_ a: String) -> String? { atoms[a].flatMap { pathsOf($0.topic).first?.id } }
    func code(_ ref: String?) -> CodeByLang? { ref.flatMap { code[$0] } }
    func langName(_ id: String) -> String { langs.first { $0.id == id }?.name ?? id }
}

// Formatierung wie im Prototyp
enum Fmt {
    static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
    static func dur(_ m: Int) -> String {
        if m < 90 { return "\(m) min" }
        let h = (Double(m) / 30).rounded() / 2
        return "\(num(h, 1)) h"
    }
    static func days(_ n: Int) -> String { n == 1 ? "1 Tag" : "\(n) Tagen" }
    static func num(_ x: Double, _ digits: Int = 0) -> String {
        let f = NumberFormatter(); f.locale = Locale(identifier: "de_DE"); f.numberStyle = .decimal
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: x)) ?? "\(x)"
    }
    static func int(_ x: Int) -> String { num(Double(x)) }
    static func time(_ ms: Double) -> String {
        if ms < 1000 { return num(ms, 0) + " ms" }
        if ms < 60000 { return num(ms / 1000, 1) + " s" }
        if ms < 3.6e6 { return num(ms / 60000, 1) + " min" }
        if ms < 8.64e7 { return num(ms / 3.6e6, 1) + " h" }
        return num(ms / 8.64e7, 1) + " Tage"
    }
}
