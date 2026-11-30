import Foundation
import SwiftData

// Persistenz mit SwiftData, synchronisierbar über CloudKit (private Datenbank des Nutzers).
// CloudKit-Regeln: keine Unique-Constraints, jedes Attribut mit Standardwert oder optional.

// Aktuelle Modelle. Neue Schema-Version: nur die geänderten Klassen in eine neue `SchemaVn` kopieren
// und dort ändern, unveränderte aus der Vorversion referenzieren (SchemaV2 nutzt SchemaV1.AppState).
// Danach die Typaliase umstellen und eine Stufe im Migrationsplan ergänzen. Alte Versionen nie ändern.
typealias AppState = SchemaV1.AppState
typealias ReviewEvent = SchemaV2.ReviewEvent

/// Lernstand eines Atoms, berechnet aus den Ereignissen. R = 0.9^(t/S).
struct MemState: Hashable {
    var s: Double
    var last: Int
    var reps: Int
    var lapses: Int
}

/// Erledigte Aufgabe des Tages, speist den Git-Graphen.
struct LogItem: Hashable {
    enum Kind { case review, lesson }
    var k: Kind
    var atom: String?
    var ok: Bool?
    var sec: String?
    var i: Int?
}

/// Beispieldaten wie `freshState()` im Prototyp: Hash Maps und HTTP gelten als fertig.
/// Nur für den Demo-Modus (Debug-Menü „Mit Beispieldaten zurücksetzen“). Neue Installationen starten leer.
enum Seed {
    static let memories: [(String, Double, Int, Int, Int)] = [
        ("hash-avg", 3, -3, 3, 0),
        ("hash-collision", 8, -2, 4, 0),
        ("http-idem", 2, -2, 2, 1),
        ("http-status", 5, -6, 3, 0),
    ]
    static let xp = 340
    static let streak = 4
    static let streakHistory = [-4, -3, -2, -1]
    static let courses = ["hash": "done", "http": "done"]
}

// MARK: Schema-Versionen
//
// CloudKit erlaubt nur additive Änderungen: neue Attribute mit Standardwert,
// keine Umbenennungen, keine gelöschten Attribute.

/// Schema 1 (App 0.1.0)
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [AppState.self, ReviewEvent.self] }

    /// Einstellungen und Tageszähler (eine Zeile). Entspricht `state` im Prototyp, ohne Lernstand.
    @Model
    final class AppState {
        var startDate: Date = Date.distantPast
        /// Debug: „Tag vorspulen“ addiert hier einen Tag.
        var dayOffset: Int = 0
        // Standardwerte seit 0.8.1: Eine neue Installation startet bei null (vorher Beispiel-Fortschritt).
        // Nur die Standardwerte geändert, Namen und Typen bleiben (CloudKit, Leichtgewicht-Migration).
        var xp: Int = 0
        var streak: Int = 0
        var lastStreakDay: Int = -1
        /// Tage, an denen der Streak gezählt hat (für das Aktivitätsraster).
        var streakHistory: [Int] = []
        var langs: [String] = ["py"]
        var codeTab: String = "py"
        var path: String = "algo"
        var xpDayDay: Int = -999
        var xpDayValue: Int = 0
        /// Abschnitt → "active" | "done"
        var courses: [String: String] = [:]
        var watch: [String] = []
        /// Ergebnis der Kurs-Einstufung pro Lektion: known | partial | new
        var place: [String]?

        init() { startDate = Calendar.current.startOfDay(for: .now) }
    }

    /// Ein Ereignis im Lernverlauf. Der Lernstand (S, letzter Tag, Wiederholungen) wird daraus berechnet.
    /// Ereignisse werden nur angehängt, nie geändert. Darum gibt es beim Sync keine Konflikte,
    /// und ein neuer Scheduler (etwa FSRS) kann die ganze Historie neu durchrechnen.
    @Model
    final class ReviewEvent {
        enum Kind: String { case grade, known, seed, lesson }

        var id: UUID = UUID()
        var at: Date = Date()
        /// Simulierter Tag (Tage seit `AppState.startDate` plus Vorspulen)
        var day: Int = 0
        var kindRaw: String = Kind.grade.rawValue
        var atomId: String = ""
        var ok: Bool = false
        var variant: Int = 0
        /// Neu gelernt nach „Entdecken überspringen“: Start bei S = 5
        var boost: Bool = false
        /// Abfrage war eine fällige Wiederholung (für den Git-Graphen)
        var review: Bool = false
        /// Bei `lesson`: Abschnitt und Lektion
        var section: String = ""
        var lesson: Int = 0
        /// Bei `seed`: Startwerte der Beispieldaten
        var seedS: Double = 0
        var seedReps: Int = 0
        var seedLapses: Int = 0

        var kind: Kind { Kind(rawValue: kindRaw) ?? .grade }

        init(kind: Kind, day: Int, atomId: String = "") {
            self.kindRaw = kind.rawValue; self.day = day; self.atomId = atomId
        }
    }

}

/// Schema 2: ReviewEvent bekommt `variantId` (Atom-Format 2)
enum SchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { [SchemaV1.AppState.self, ReviewEvent.self] }

    /// Ein Ereignis im Lernverlauf. Der Lernstand (S, letzter Tag, Wiederholungen) wird daraus berechnet.
    /// Ereignisse werden nur angehängt, nie geändert. Darum gibt es beim Sync keine Konflikte,
    /// und ein neuer Scheduler (etwa FSRS) kann die ganze Historie neu durchrechnen.
    @Model
    final class ReviewEvent {
        enum Kind: String { case grade, known, seed, lesson }

        var id: UUID = UUID()
        var at: Date = Date()
        /// Simulierter Tag (Tage seit `AppState.startDate` plus Vorspulen)
        var day: Int = 0
        var kindRaw: String = Kind.grade.rawValue
        var atomId: String = ""
        var ok: Bool = false
        var variant: Int = 0
        /// Stabile Varianten-ID aus dem Inhalt (Format 2), z. B. "a". Leer bei Ereignissen aus Schema 1.
        var variantId: String = ""
        /// Neu gelernt nach „Entdecken überspringen“: Start bei S = 5
        var boost: Bool = false
        /// Abfrage war eine fällige Wiederholung (für den Git-Graphen)
        var review: Bool = false
        /// Bei `lesson`: Abschnitt und Lektion
        var section: String = ""
        var lesson: Int = 0
        /// Bei `seed`: Startwerte der Beispieldaten
        var seedS: Double = 0
        var seedReps: Int = 0
        var seedLapses: Int = 0

        var kind: Kind { Kind(rawValue: kindRaw) ?? .grade }

        init(kind: Kind, day: Int, atomId: String = "") {
            self.kindRaw = kind.rawValue; self.day = day; self.atomId = atomId
        }
    }

}

enum PacketLossMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)]
    }
}
