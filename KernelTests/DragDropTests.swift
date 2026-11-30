import XCTest
import SwiftData
@testable import Kernel

/// Ziehen und Ablegen (Model/Drops.swift): Ablagen nutzen die Tipp-Logik. Dazu der leere Start einer neuen Installation.
@MainActor
final class DragDropTests: XCTestCase {

    private func step(_ json: String) throws -> LessonStep {
        try JSONDecoder().decode(LessonStep.self, from: Data(json.utf8))
    }

    /// Hält die Container der Testläufe am Leben
    private var containers: [ModelContainer] = []

    private func engine() throws -> Engine {
        let schema = Schema(versionedSchema: SchemaV2.self)
        let c = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        containers.append(c)
        return Engine(context: c.mainContext)
    }

    private func session(_ E: Engine, _ st: SessionModel.Step) -> SessionModel {
        let S = SessionModel(engine: E, kind: .showcase, topic: "sort", pathId: nil)
        S.steps = [st]; S.i = 0
        S.initStep()
        return S
    }

    private let sortJSON = #"""
    { "type": "sort", "title": "Reihenfolge", "items": [ {"id": "a", "text": "A"}, {"id": "b", "text": "B"}, {"id": "c", "text": "C"}, {"id": "d", "text": "D"} ] }
    """#
    private let matchJSON = #"""
    { "type": "match", "title": "Paare", "pairs": [ {"id": "p1", "left": "https", "right": "443"}, {"id": "p2", "left": "ssh", "right": "22"}, {"id": "p3", "left": "dns", "right": "53"} ] }
    """#
    private let fillJSON = #"""
    { "type": "fill", "title": "Lücken", "lang": "py", "code": "if n {{a}} 1:\n    return fak({{b}})",
      "blanks": [ {"id": "a", "answer": "<="}, {"id": "b", "answer": "n - 1"} ], "tiles": ["<=", ">=", "n - 1", "n"] }
    """#
    private let sequenceJSON = #"""
    { "type": "sequence", "title": "Ablauf", "actors": [ {"id": "c", "label": "Browser"}, {"id": "s", "label": "Server"} ],
      "messages": [ {"id": "m1", "from": "c", "to": "s", "text": "1"}, {"id": "m2", "from": "s", "to": "c", "text": "2"},
                    {"id": "m3", "from": "c", "to": "s", "text": "3"}, {"id": "m4", "from": "s", "to": "c", "text": "4"} ],
      "fixed": ["m1"] }
    """#
    private let bucketsJSON = #"""
    { "type": "buckets", "title": "TCP oder UDP?", "buckets": [ {"id": "tcp", "label": "TCP"}, {"id": "udp", "label": "UDP"} ],
      "items": [ {"id": "i1", "text": "Video", "bucket": "udp"}, {"id": "i2", "text": "Datei", "bucket": "tcp"} ] }
    """#

    // MARK: Neue Installation

    func testFreshInstallStartsEmpty() throws {
        let E = try engine()
        XCTAssertEqual(E.state.xp, 0)
        XCTAssertEqual(E.state.streak, 0)
        XCTAssertEqual(E.shownStreak, 0)
        XCTAssertTrue(E.state.streakHistory.isEmpty)
        XCTAssertTrue(E.state.courses.isEmpty)
        XCTAssertTrue(E.events.isEmpty, "keine Beispiel-Erinnerungen")
        XCTAssertTrue(E.mem.isEmpty)
        // Zurücksetzen ohne Demo-Daten bleibt leer
        E.reset()
        XCTAssertEqual(E.state.xp, 0)
        XCTAssertTrue(E.events.isEmpty)
    }

    func testSampleDataOnlyOnRequest() throws {
        let E = try engine()
        E.reset(sample: true)
        XCTAssertEqual(E.state.xp, Seed.xp)
        XCTAssertEqual(E.shownStreak, Seed.streak)
        XCTAssertEqual(E.state.courses["hash"], "done")
        XCTAssertEqual(E.events.filter { $0.kind == .seed }.count, Seed.memories.count)
        E.reset()
        XCTAssertEqual(E.state.xp, 0)
        XCTAssertTrue(E.events.isEmpty)
    }

    // MARK: sort

    func testSortDropMovesAndOthersShift() throws {
        let p = try step(sortJSON)
        let S = session(try engine(), .sort(p))
        S.sortOrder = [0, 1, 2, 3]
        S.sortDrop(0, at: 2)
        XCTAssertEqual(S.sortOrder, [1, 2, 0, 3], "Eintrag kommt an die Position, die anderen rücken")
        XCTAssertNil(S.sortSel, "keine Pfeil-Auswahl nach dem Ziehen")
        S.sortDrop(3, at: 0)
        XCTAssertEqual(S.sortOrder, [3, 1, 2, 0])
        S.sortDrop(3, at: 0)
        XCTAssertEqual(S.sortOrder, [3, 1, 2, 0], "auf sich selbst: nichts")
        S.sortDrop(3, at: 9)
        XCTAssertEqual(S.sortOrder, [3, 1, 2, 0], "außerhalb: nichts")
        S.sortOrder = [1, 0, 2, 3]
        S.sortDrop(0, at: 0)
        S.sortCheck()
        XCTAssertTrue(S.sortSolved)
        S.sortDrop(3, at: 0)
        XCTAssertEqual(S.sortOrder, [0, 1, 2, 3], "gelöst: gesperrt")
    }

    // MARK: match

    func testMatchDropPairsAndReleasesOldPairs() throws {
        let p = try step(matchJSON)
        let S = session(try engine(), .match(p))
        S.matchDrop(1, on: 0)
        XCTAssertEqual(S.matchLinks, [0: 1])
        // r1 auf l2: altes Paar von r1 löst sich
        S.matchDrop(1, on: 2)
        XCTAssertEqual(S.matchLinks, [2: 1])
        // r0 auf l2: bestehendes Paar von l2 wird ersetzt
        S.matchDrop(0, on: 2)
        XCTAssertEqual(S.matchLinks, [2: 0])
        S.matchDrop(1, on: 1); S.matchDrop(2, on: 0)
        S.matchCheck()
        XCTAssertFalse(S.matchSolved)
        XCTAssertEqual(S.matchWrong, [0, 2])
        S.matchDrop(0, on: 0)
        XCTAssertFalse(S.matchWrong.contains(0), "neu zugeordnet: nicht mehr als falsch markiert")
        S.matchDrop(2, on: 2)
        S.matchCheck()
        XCTAssertTrue(S.matchSolved)
        S.matchDrop(0, on: 1)
        XCTAssertEqual(S.matchLinks[1], 1, "gelöst: gesperrt")
    }

    // MARK: fill

    func testFillDropFillsOverwritesAndRespectsLock() throws {
        let p = try step(fillJSON)
        var F = FillState(p)
        F.dropTile("n", on: "b")
        XCTAssertEqual(F.values["b"], "n")
        XCTAssertNil(F.values["a"])
        F.dropTile("n - 1", on: "b")
        XCTAssertEqual(F.values["b"], "n - 1", "überschreibt")
        F.dropTile("n - 1", on: "a")
        XCTAssertEqual(F.values["a"], "n - 1", "Kacheln bleiben mehrfach nutzbar")
        F.check(p)
        XCTAssertEqual(F.marks["b"], true)
        F.dropTile("n", on: "b")
        XCTAssertEqual(F.values["b"], "n - 1", "richtig geprüfte Lücke ist gesperrt")
        F.dropTile("<=", on: "a")
        F.dropTile("<=", on: "zz")
        F.check(p)
        XCTAssertTrue(F.solved)
    }

    // MARK: sequence

    func testSequenceDropOnFreeSlotPlacesLikeTap() throws {
        let p = try step(sequenceJSON)
        var Q = SequenceState(p, shuffle: false)
        XCTAssertEqual(Q.slots, ["m1", nil, nil, nil])
        Q.drop("m3", onSlot: 3)
        XCTAssertEqual(Q.slots, ["m1", "m3", nil, nil], "freier Platz: hinter die gelegten, ohne Lücke")
        Q.drop("m2", onSlot: 0)
        XCTAssertEqual(Q.slots, ["m1", "m3", nil, nil], "fixer Platz nimmt nichts an")
        Q.drop("m1", onSlot: 2)
        XCTAssertEqual(Q.slots, ["m1", "m3", nil, nil], "fixe Nachricht ist nicht ziehbar")
    }

    func testSequenceDropSwapsAndDisplacesToPool() throws {
        let p = try step(sequenceJSON)
        var Q = SequenceState(p, shuffle: false)
        Q.place("m3"); Q.place("m2")
        XCTAssertEqual(Q.slots, ["m1", "m3", "m2", nil])
        // gelegte auf belegten Platz: tauschen
        Q.drop("m2", onSlot: 1)
        XCTAssertEqual(Q.slots, ["m1", "m2", "m3", nil])
        XCTAssertEqual(Q.pool, ["m4"])
        // aus dem Vorrat auf belegten Platz: die verdrängte geht in den Vorrat
        Q.drop("m4", onSlot: 2)
        XCTAssertEqual(Q.slots, ["m1", "m2", "m4", nil])
        XCTAssertEqual(Q.pool, ["m3"])
        // gelegte auf freien Platz: ans Ende der gelegten
        Q.drop("m2", onSlot: 3)
        XCTAssertEqual(Q.slots, ["m1", "m4", "m2", nil])
        // zurück in den Vorrat, die folgenden rücken auf
        Q.dropToPool("m4")
        XCTAssertEqual(Q.slots, ["m1", "m2", nil, nil])
        XCTAssertEqual(Set(Q.pool), ["m3", "m4"])
        Q.dropToPool("m1")
        XCTAssertEqual(Q.slots, ["m1", "m2", nil, nil], "fixe bleibt")
        Q.drop("m3", onSlot: 2); Q.drop("m4", onSlot: 3)
        Q.check(p)
        XCTAssertTrue(Q.solved)
        Q.drop("m4", onSlot: 1)
        XCTAssertEqual(Q.slots, ["m1", "m2", "m3", "m4"], "gelöst: gesperrt")
    }

    func testSequenceDropKeepsFixedInMiddle() throws {
        let json = sequenceJSON.replacingOccurrences(of: #""fixed": ["m1"]"#, with: #""fixed": ["m2"]"#)
        let p = try step(json)
        var Q = SequenceState(p, shuffle: false)
        XCTAssertEqual(Q.slots, [nil, "m2", nil, nil])
        Q.place("m4"); Q.place("m3")
        XCTAssertEqual(Q.slots, ["m4", "m2", "m3", nil])
        Q.drop("m3", onSlot: 0)
        XCTAssertEqual(Q.slots, ["m3", "m2", "m4", nil], "Tausch über den fixen Platz hinweg")
        Q.drop("m1", onSlot: 0)
        XCTAssertEqual(Q.slots, ["m1", "m2", "m4", nil])
        XCTAssertEqual(Q.pool, ["m3"])
    }

    // MARK: buckets

    func testBucketsDropFromPoolBetweenBucketsAndBack() throws {
        let p = try step(bucketsJSON)
        var B = BucketsState(p, shuffle: false)
        B.dropItem("i1", on: "tcp")
        XCTAssertEqual(B.placed["i1"], "tcp")
        XCTAssertEqual(B.pool, ["i2"])
        XCTAssertNil(B.sel)
        // ausgewählt war ein anderes Element: Ziehen nimmt trotzdem das gezogene
        B.tapItem("i2")
        B.dropItem("i1", on: "udp")
        XCTAssertEqual(B.placed["i1"], "udp", "von Eimer zu Eimer")
        XCTAssertEqual(B.pool, ["i2"])
        B.dropToPool("i1")
        XCTAssertNil(B.placed["i1"])
        XCTAssertEqual(Set(B.pool), ["i1", "i2"])
        B.dropItem("i1", on: "tcp"); B.dropItem("i2", on: "tcp")
        B.check(p)
        XCTAssertEqual(B.misses, 1)
        XCTAssertEqual(B.locked, ["i2"])
        B.dropItem("i2", on: "udp")
        XCTAssertEqual(B.placed["i2"], "tcp", "richtig geprüft: gesperrt")
        B.dropToPool("i2")
        XCTAssertEqual(B.placed["i2"], "tcp")
        B.dropItem("i1", on: "udp")
        B.check(p)
        XCTAssertTrue(B.solved)
    }

    // MARK: Rand-Wischen

    func testBackSwipeThreshold() {
        XCTAssertTrue(SessionView.isBackSwipe(CGSize(width: 120, height: 20)))
        XCTAssertFalse(SessionView.isBackSwipe(CGSize(width: 60, height: 0)), "zu kurz")
        XCTAssertFalse(SessionView.isBackSwipe(CGSize(width: 100, height: 140)), "eher senkrecht")
        XCTAssertFalse(SessionView.isBackSwipe(CGSize(width: -120, height: 0)), "nach links")
    }
}
