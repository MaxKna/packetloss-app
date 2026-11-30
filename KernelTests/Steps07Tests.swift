import XCTest
@testable import Kernel

/// Schritttypen ab 0.7.0: Gültigkeit und Sitzungslogik (Model/Steps07.swift), Beispielpaket und Rundgang.
final class Steps07Tests: XCTestCase {

    private func step(_ json: String) throws -> LessonStep {
        try JSONDecoder().decode(LessonStep.self, from: Data(json.utf8))
    }

    // MARK: Beispiele aus der Spezifikation

    private let fillJSON = #"""
    { "type": "fill", "title": "Die Abbruchbedingung", "lead": "Setz die fehlenden Teile ein.", "lang": "py",
      "code": "def fak(n):\n    if n {{a}} 1:\n        return 1\n    return n * fak({{b}})",
      "blanks": [ {"id": "a", "answer": "<=", "hint": "Auch fak(0) soll enden."}, {"id": "b", "answer": "n - 1"} ],
      "tiles": ["<=", ">=", "n - 1", "n + 1", "n"],
      "explain": "Ohne Abbruch ruft sich fak endlos selbst auf." }
    """#

    private let buglineJSON = #"""
    { "type": "bugline", "title": "Wo ist der Fehler?", "lead": "Tipp die fehlerhafte Zeile an.", "lang": "py",
      "code": "summe = 0\nfor i in range(1, len(werte)):\n    summe += werte[i]\nprint(summe)",
      "answer": 2,
      "notes": { "1": "Mit 0 anzufangen ist richtig: Noch nichts addiert.", "3": "Addieren ist richtig – nur welche i kommen hier an?" },
      "fix": "for i in range(len(werte)):",
      "explain": "range(1, …) beginnt bei Index 1, werte[0] fehlt in der Summe." }
    """#

    private let stepperJSON = #"""
    { "type": "stepper", "title": "Die Summe wächst", "lead": "Geh den Code Zeile für Zeile durch.", "lang": "py",
      "code": "summe = 0\nfor x in [3, 5, 2]:\n    summe += x",
      "vars": ["x", "summe"],
      "frames": [
        { "line": 1, "values": {"x": "–", "summe": "0"}, "text": "summe beginnt bei 0." },
        { "line": 3, "values": {"x": "3", "summe": "3"} },
        { "line": 3, "values": {"x": "5", "summe": "8"}, "ask": {"var": "summe", "options": ["5", "8", "15"], "answer": "8"} },
        { "line": 3, "values": {"x": "2", "summe": "10"}, "ask": {"var": "summe", "options": ["2", "10", "12"], "answer": "10", "why": "8 + 2 = 10" } }
      ],
      "explain": "Die Variable trägt das Zwischenergebnis von Runde zu Runde." }
    """#

    private let gitgraphJSON = #"""
    { "type": "gitgraph", "title": "Was macht der Merge?", "lead": "Du stehst auf main und mergst feature.",
      "before": { "commits": [ {"id": "A", "lane": "main"}, {"id": "B", "lane": "main", "parents": ["A"]}, {"id": "C", "lane": "feature", "parents": ["A"], "msg": "Login-Seite"} ],
                  "refs": {"main": "B", "feature": "C"}, "head": "main" },
      "commands": ["git merge feature"],
      "options": [
        { "id": "o1", "graph": { "commits": [ {"id": "A", "lane": "main"}, {"id": "B", "lane": "main", "parents": ["A"]}, {"id": "C", "lane": "feature", "parents": ["A"]}, {"id": "M", "lane": "main", "parents": ["B", "C"]} ], "refs": {"main": "M", "feature": "C"}, "head": "main" } },
        { "id": "o2", "graph": { "commits": [ {"id": "A", "lane": "main"}, {"id": "B", "lane": "main", "parents": ["A"]}, {"id": "C'", "lane": "feature", "parents": ["B"]} ], "refs": {"main": "B", "feature": "C'"}, "head": "feature" }, "why": "So sähe ein Rebase aus, nicht ein Merge." }
      ],
      "answer": "o1",
      "explain": "Der Merge-Commit M hat zwei Eltern: B und C." }
    """#

    private let sequenceJSON = #"""
    { "type": "sequence", "title": "Der TLS-Handshake", "lead": "Leg die Nachrichten in die richtige Reihenfolge.",
      "actors": [ {"id": "c", "label": "Browser"}, {"id": "s", "label": "Server"} ],
      "messages": [ {"id": "m1", "from": "c", "to": "s", "text": "ClientHello"},
                    {"id": "m2", "from": "s", "to": "c", "text": "ServerHello + Zertifikat"},
                    {"id": "m3", "from": "c", "to": "s", "text": "Finished"} ],
      "fixed": ["m1"],
      "explain": "Erklärung" }
    """#

    private func estimateJSON(scale: String = "log", min: Double = 1, max: Double = 1_000_000, answer: Double = 20,
                              tolerance: String = #"{"factor": 1.5}"#, extra: String = "") -> String {
        #"""
        { "type": "estimate", "title": "Wie oft halbieren?", "lead": "Binäre Suche.", "prompt": "Wie viele Vergleiche?",
          "min": \#(min), "max": \#(max), "scale": "\#(scale)", "unit": "Vergleiche",
          "answer": \#(answer), "tolerance": \#(tolerance)\#(extra),
          "explain": "2^20 ≈ 1 Million." }
        """#
    }

    // MARK: Gültigkeit

    func testSpecExamplesArePlayable() throws {
        for json in [fillJSON, buglineJSON, stepperJSON, gitgraphJSON, sequenceJSON, estimateJSON()] {
            let p = try step(json)
            XCTAssertTrue(Steps07.types.contains(p.type))
            XCTAssertTrue(Steps07.playable(p), "\(p.type) sollte spielbar sein")
        }
    }

    func testInvalidStepsAreNotPlayable() throws {
        // fill: Antwort fehlt unter den Kacheln, Lücke doppelt, Lücke ohne Eintrag in blanks
        XCTAssertFalse(Steps07.playable(try step(fillJSON.replacingOccurrences(of: #""tiles": ["<=", ">=","#, with: #""tiles": [">=","#))))
        XCTAssertFalse(Steps07.playable(try step(fillJSON.replacingOccurrences(of: "fak({{b}})", with: "fak({{a}})"))))
        XCTAssertFalse(Steps07.playable(try step(fillJSON.replacingOccurrences(of: "fak({{b}})", with: "fak({{c}})"))))
        // bugline: Zeile außerhalb
        XCTAssertFalse(Steps07.playable(try step(buglineJSON.replacingOccurrences(of: #""answer": 2"#, with: #""answer": 5"#))))
        XCTAssertFalse(Steps07.playable(try step(buglineJSON.replacingOccurrences(of: #""answer": 2"#, with: #""answer": 0"#))))
        // stepper: ask.answer ≠ Wert, Variable fehlt in values, Zeile außerhalb, keine Frage
        XCTAssertFalse(Steps07.playable(try step(stepperJSON.replacingOccurrences(of: #""answer": "8""#, with: #""answer": "15""#))))
        XCTAssertFalse(Steps07.playable(try step(stepperJSON.replacingOccurrences(of: #"{"x": "3", "summe": "3"}"#, with: #"{"x": "3"}"#))))
        XCTAssertFalse(Steps07.playable(try step(stepperJSON.replacingOccurrences(of: #""line": 1,"#, with: #""line": 9,"#))))
        var noAsk = try step(stepperJSON)
        noAsk.frames = noAsk.frames?.map { var f = $0; f.ask = nil; return f }
        XCTAssertFalse(Steps07.playable(noAsk))
        // gitgraph: Antwort unbekannt, ohne Optionen auch ohne after
        XCTAssertFalse(Steps07.playable(try step(gitgraphJSON.replacingOccurrences(of: #""answer": "o1""#, with: #""answer": "o9""#))))
        var noOptions = try step(gitgraphJSON)
        noOptions.graphOptions = nil
        XCTAssertFalse(Steps07.playable(noOptions))
        noOptions.after = noOptions.before
        XCTAssertTrue(Steps07.playable(noOptions))
        // sequence: Absender = Empfänger, Akteur unbekannt, alle fix
        XCTAssertFalse(Steps07.playable(try step(sequenceJSON.replacingOccurrences(of: #""from": "s", "to": "c""#, with: #""from": "s", "to": "s""#))))
        XCTAssertFalse(Steps07.playable(try step(sequenceJSON.replacingOccurrences(of: #""from": "s", "to": "c""#, with: #""from": "x", "to": "c""#))))
        XCTAssertFalse(Steps07.playable(try step(sequenceJSON.replacingOccurrences(of: #""fixed": ["m1"]"#, with: #""fixed": ["m1", "m2", "m3"]"#))))
        // estimate: answer nicht zwischen min und max, log mit min 0, beide Toleranzen, factor ≤ 1
        XCTAssertFalse(Steps07.playable(try step(estimateJSON(answer: 1))))
        XCTAssertFalse(Steps07.playable(try step(estimateJSON(min: 0))))
        XCTAssertTrue(Steps07.playable(try step(estimateJSON(scale: "lin", min: 0, max: 100, tolerance: #"{"abs": 3}"#))))
        XCTAssertFalse(Steps07.playable(try step(estimateJSON(tolerance: #"{"abs": 3, "factor": 1.5}"#))))
        XCTAssertFalse(Steps07.playable(try step(estimateJSON(tolerance: #"{"factor": 1}"#))))
        // eingerastete Antwort (15) liegt nicht im Fenster 20 ± 2
        XCTAssertFalse(Steps07.playable(try step(estimateJSON(scale: "lin", min: 0, max: 100, tolerance: #"{"abs": 2}"#, extra: #", "step": 15"#))))
    }

    /// Kaputte Felder eines neuen Typs lassen das Paket nicht scheitern, der Schritt fällt nur weg
    func testMalformedNewStepDecodesButIsSkipped() throws {
        let p = try step(#"{ "type": "bugline", "code": "a\nb", "answer": "zwei", "explain": "x" }"#)
        XCTAssertNil(p.bugLine)
        XCTAssertFalse(Steps07.playable(p))
        let q = try step(#"{ "type": "estimate", "min": "eins", "max": 10, "answer": 5, "tolerance": {"abs": 1}, "explain": "x" }"#)
        XCTAssertFalse(Steps07.playable(q))
    }

    // MARK: fill

    func testFillParsesBlanksInOrder() throws {
        let lines = FillState.parse("def fak(n):\n    if n {{a}} 1:\n    return n * fak({{b}})")
        XCTAssertEqual(lines.count, 3)
        XCTAssertEqual(lines[1], [.text("    if n "), .blank("a"), .text(" 1:")])
        XCTAssertEqual(FillState.blankIds(lines), ["a", "b"])
        XCTAssertEqual(Steps07.lines("a\nb\n"), ["a", "b"])
    }

    func testFillTilesSelectionAndCheck() throws {
        let p = try step(fillJSON)
        var F = FillState(p)
        XCTAssertEqual(F.sel, "a", "die erste leere Lücke ist ausgewählt")
        XCTAssertFalse(F.complete)

        F.tapTile(">=")
        XCTAssertEqual(F.values["a"], ">=")
        XCTAssertEqual(F.sel, "b", "Auswahl springt zur nächsten leeren")
        F.tapTile("n + 1")
        XCTAssertTrue(F.complete)
        XCTAssertNil(F.sel)

        F.check(p)
        XCTAssertFalse(F.solved)
        XCTAssertEqual(F.marks["a"], false)
        XCTAssertNil(F.values["a"], "falsche Lücken werden geleert")
        XCTAssertNil(F.values["b"])
        XCTAssertEqual(F.hints(p), ["Auch fak(0) soll enden."], "nur vorhandene Hinweise")
        XCTAssertEqual(F.misses, 1)
        XCTAssertFalse(F.canReveal)

        F.tapTile("<=")
        F.tapTile("n")
        F.check(p)
        XCTAssertEqual(F.marks["a"], true)
        XCTAssertEqual(F.values["a"], "<=", "richtige Lücken bleiben")
        XCTAssertNil(F.values["b"])
        XCTAssertEqual(F.misses, 2)
        XCTAssertTrue(F.canReveal, "nach zwei Fehlversuchen „Lösung zeigen“")

        // Richtig geprüfte Lücke bleibt stehen und ist gesperrt
        XCTAssertEqual(F.sel, "b")
        F.tapBlank("a")
        XCTAssertEqual(F.sel, "b")
        XCTAssertEqual(F.values["a"], "<=")

        // Gefüllte Lücke antippen: auswählen, nochmal antippen: leeren
        F.tapTile("n")
        F.tapBlank("b")
        XCTAssertEqual(F.sel, "b")
        F.tapBlank("b")
        XCTAssertNil(F.values["b"])

        F.tapTile("n - 1")
        F.check(p)
        XCTAssertTrue(F.solved)
        XCTAssertFalse(F.revealed)
    }

    func testFillReveal() throws {
        let p = try step(fillJSON)
        var F = FillState(p)
        F.reveal(p)
        XCTAssertTrue(F.solved)
        XCTAssertTrue(F.revealed)
        XCTAssertEqual(F.values, ["a": "<=", "b": "n - 1"])
    }

    // MARK: bugline

    func testBuglineWrongLineShowsNoteAndClearsSelection() throws {
        let p = try step(buglineJSON)
        var B = BuglineState()
        B.check(p)
        XCTAssertEqual(B.misses, 0, "ohne Auswahl kein Prüfen")

        B.tap(1)
        B.check(p)
        XCTAssertNil(B.sel)
        XCTAssertTrue(B.wrong.contains(1))
        XCTAssertEqual(B.hint(p), "Mit 0 anzufangen ist richtig: Noch nichts addiert.")

        B.tap(4)
        B.check(p)
        XCTAssertEqual(B.hint(p), "Diese Zeile ist in Ordnung.", "ohne Notiz der Standardhinweis")
        XCTAssertTrue(B.canReveal)

        B.tap(2)
        B.check(p)
        XCTAssertTrue(B.solved)
        XCTAssertNil(B.hint(p))
    }

    func testBuglineReveal() throws {
        let p = try step(buglineJSON)
        var B = BuglineState()
        B.reveal(p)
        XCTAssertTrue(B.solved)
        XCTAssertEqual(B.sel, 2)
    }

    // MARK: stepper

    func testStepperNavigationAndAsk() throws {
        let p = try step(stepperJSON)
        var T = StepperState()
        XCTAssertTrue(T.isFirst)
        XCTAssertTrue(T.changed(p, "x") == false, "im ersten Frame ist nichts geändert")
        T.next(p)
        XCTAssertEqual(T.frame, 1)
        XCTAssertTrue(T.changed(p, "summe"))
        T.next(p)
        XCTAssertEqual(T.frame, 2)
        XCTAssertEqual(T.shown(p, "summe"), "?", "gefragter Wert bleibt verdeckt")
        XCTAssertEqual(T.shown(p, "x"), "5")
        XCTAssertFalse(T.frameClear(p))

        T.next(p)
        XCTAssertEqual(T.frame, 2, "erst nach richtiger Wahl weiter")

        T.pick("5", p)
        XCTAssertEqual(T.missPick, "5")
        XCTAssertFalse(T.canReveal(p))
        T.pick("15", p)
        XCTAssertTrue(T.canReveal(p), "zwei Fehler im selben Frame")
        T.reveal(p)
        XCTAssertTrue(T.frameClear(p))
        XCTAssertEqual(T.shown(p, "summe"), "8")
        XCTAssertNil(T.missPick)
        XCTAssertFalse(T.changed(p, "summe"), "der gefragte Wert wird nicht als geändert hervorgehoben")
        XCTAssertTrue(T.changed(p, "x"))

        T.next(p)
        XCTAssertEqual(T.frame, 3)
        XCTAssertEqual(T.misses, 0, "Fehler zählen je Frame")
        XCTAssertFalse(T.done(p))
        T.pick("10", p)
        XCTAssertTrue(T.done(p))

        T.back()
        XCTAssertEqual(T.frame, 2)
        XCTAssertEqual(T.shown(p, "summe"), "8", "zurückblättern zeigt beantwortete Werte")
    }

    // MARK: gitgraph

    func testGitgraphLanesAndRefs() throws {
        let p = try step(gitgraphJSON)
        let g = try XCTUnwrap(p.before)
        let L = GitLayout(g)
        XCTAssertEqual(L.lanes, ["main", "feature"], "Spuren in Reihenfolge des ersten Auftretens")
        XCTAssertEqual(L.col["A"], 0)
        XCTAssertEqual(L.col["C"], 2)
        XCTAssertEqual(L.row["B"], 0)
        XCTAssertEqual(L.row["C"], 1)
        XCTAssertEqual(GitLayout.refs(g)["B"], ["main"])
        let head = GitLayout.head(g)
        XCTAssertEqual(head.commit, "B")
        XCTAssertEqual(head.branch, "main")

        // Detached HEAD: direkt auf einen Commit
        var detached = g
        detached.head = "A"
        XCTAssertEqual(GitLayout.head(detached).commit, "A")
        XCTAssertNil(GitLayout.head(detached).branch)
        XCTAssertTrue(Steps07.graphValid(detached))

        // Spuren: feature zuerst, wenn der erste Commit dort liegt
        let other = LessonStep.Graph(commits: [g.commits[2], g.commits[0]], refs: [:], head: "C")
        XCTAssertEqual(GitLayout(other).lanes, ["feature", "main"])
        // … aber Eltern müssen vorher stehen
        XCTAssertFalse(Steps07.graphValid(other))
        var badHead = g
        badHead.head = "release"
        XCTAssertFalse(Steps07.graphValid(badHead))
    }

    func testGitgraphCheckAndExecute() throws {
        let p = try step(gitgraphJSON)
        var G = GitgraphState()
        G.choose("o2")
        G.check(p)
        XCTAssertFalse(G.solved)
        XCTAssertTrue(G.wrong.contains("o2"))
        XCTAssertNil(G.pick)
        XCTAssertEqual(G.misses, 1)
        G.choose("o1")
        G.check(p)
        XCTAssertTrue(G.solved)

        var R = GitgraphState()
        R.reveal(p)
        XCTAssertEqual(R.pick, "o1")
        XCTAssertTrue(R.solved)

        let shuffled = GitgraphState(p)
        XCTAssertEqual(Set(shuffled.order), ["o1", "o2"])
        XCTAssertNotEqual(shuffled.order, ["o1", "o2"], "Optionen gemischt")

        var X = GitgraphState()
        X.execute()
        XCTAssertTrue(X.executed)
        XCTAssertTrue(X.solved)
    }

    // MARK: sequence

    func testSequencePlaceRemoveAndCheck() throws {
        let p = try step(sequenceJSON)
        var Q = SequenceState(p, shuffle: false)
        XCTAssertEqual(Q.slots, ["m1", nil, nil], "fixe Nachricht steht an ihrer Stelle")
        XCTAssertEqual(Q.pool, ["m2", "m3"])

        Q.place("m3")
        Q.place("m2")
        XCTAssertEqual(Q.slots, ["m1", "m3", "m2"])
        XCTAssertTrue(Q.complete)

        // Platzierte Nachricht zurück, Nachfolgende rücken auf; fixe bleibt
        Q.remove(at: 1)
        XCTAssertEqual(Q.slots, ["m1", "m2", nil])
        XCTAssertEqual(Q.pool, ["m3"])
        Q.remove(at: 0)
        XCTAssertEqual(Q.slots, ["m1", "m2", nil])

        Q.remove(at: 1)
        Q.place("m3")
        Q.place("m2")
        Q.check(p)
        XCTAssertFalse(Q.solved)
        XCTAssertEqual(Q.slots, ["m1", nil, nil], "ab der ersten falschen Position zurück in den Vorrat")
        XCTAssertEqual(Set(Q.pool), ["m2", "m3"])
        XCTAssertEqual(Q.missText, "Bis Nachricht 1 stimmt es.")

        Q.place("m2")
        Q.place("m3")
        Q.check(p)
        XCTAssertTrue(Q.solved)
    }

    func testSequenceFirstWrongAndFixedInMiddle() throws {
        let json = sequenceJSON
            .replacingOccurrences(of: #"{"id": "m3", "from": "c", "to": "s", "text": "Finished"} ]"#,
                                  with: #"{"id": "m3", "from": "c", "to": "s", "text": "Finished"}, {"id": "m4", "from": "s", "to": "c", "text": "Finished"} ]"#)
            .replacingOccurrences(of: #""fixed": ["m1"]"#, with: #""fixed": ["m3"]"#)
        let p = try step(json)
        XCTAssertTrue(Steps07.playable(p))
        var Q = SequenceState(p, shuffle: false)
        XCTAssertEqual(Q.slots, [nil, nil, "m3", nil])
        Q.place("m4")
        Q.place("m1")
        Q.place("m2")
        XCTAssertEqual(Q.slots, ["m4", "m1", "m3", "m2"], "fixe Plätze werden übersprungen")
        Q.check(p)
        XCTAssertEqual(Q.slots, [nil, nil, "m3", nil])
        XCTAssertEqual(Q.missText, "Schon die erste stimmt nicht.")
        XCTAssertEqual(Q.misses, 1)
        Q.place("m2")
        Q.place("m1")
        Q.place("m4")
        Q.check(p)
        XCTAssertTrue(Q.canReveal)
        Q.reveal(p)
        XCTAssertEqual(Q.slots, ["m1", "m2", "m3", "m4"])
        XCTAssertTrue(Q.pool.isEmpty)
    }

    func testSequenceShufflesPoolAway() throws {
        let p = try step(sequenceJSON)
        for _ in 0..<20 {
            XCTAssertNotEqual(SequenceState(p).pool, ["m2", "m3"], "Vorrat nie in der richtigen Reihenfolge")
        }
    }

    // MARK: estimate

    func testEstimateSnapping() throws {
        let log = try step(estimateJSON())
        XCTAssertEqual(EstimateState.sig2(1234), 1200, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.sig2(987_654), 990_000, accuracy: 1e-6)
        XCTAssertEqual(EstimateState.snap(1234, log), 1200, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.snap(5_000_000, log), 1_000_000, accuracy: 1e-9, "nie über max")
        XCTAssertEqual(EstimateState.snap(0.2, log), 1, accuracy: 1e-9, "nie unter min")
        XCTAssertEqual(EstimateState.startValue(log), 1000, accuracy: 1e-6, "Mitte des logarithmischen Wegs")
        XCTAssertEqual(EstimateState.nudge(100, up: false, log), 99, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.nudge(1200, up: true, log), 1300, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.nudge(99, up: true, log), 100, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.nudge(100, up: true, log), 110, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.nudge(1, up: false, log), 1, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.value(atFraction: 0, log), 1, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.value(atFraction: 1, log), 1_000_000, accuracy: 1e-6)
        XCTAssertEqual(EstimateState.fraction(1000, log), 0.5, accuracy: 1e-9)

        let lin = try step(estimateJSON(scale: "lin", min: 0, max: 100, answer: 40, tolerance: #"{"abs": 5}"#, extra: #", "step": 5"#))
        XCTAssertEqual(EstimateState.snap(12, lin), 10, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.snap(13, lin), 15, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.snap(-7, lin), 0, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.startValue(lin), 50, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.nudge(50, up: true, lin), 55, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.nudge(100, up: true, lin), 100, accuracy: 1e-9)

        // lin rastet auf min + k·step
        let fromOne = try step(estimateJSON(scale: "lin", min: 1, max: 101, answer: 41, tolerance: #"{"abs": 5}"#, extra: #", "step": 5"#))
        XCTAssertEqual(EstimateState.snap(12, fromOne), 11, accuracy: 1e-9)
        XCTAssertEqual(EstimateState.snap(14, fromOne), 16, accuracy: 1e-9)

        let dec = try step(estimateJSON(scale: "lin", min: 0, max: 1, answer: 0.5, tolerance: #"{"abs": 0.1}"#, extra: #", "step": 0.05, "decimals": 2"#))
        XCTAssertEqual(EstimateState.snap(0.333, dec), 0.35, accuracy: 1e-9)
    }

    func testEstimateTolerance() throws {
        let factor = try step(estimateJSON())
        XCTAssertTrue(EstimateState.within(20, factor))
        XCTAssertTrue(EstimateState.within(30, factor), "answer · f liegt noch im Fenster")
        XCTAssertFalse(EstimateState.within(31, factor))
        XCTAssertTrue(EstimateState.within(14, factor))
        XCTAssertFalse(EstimateState.within(13, factor), "unter answer / f")

        let abs = try step(estimateJSON(scale: "lin", min: 0, max: 100, answer: 40, tolerance: #"{"abs": 5}"#))
        XCTAssertTrue(EstimateState.within(45, abs))
        XCTAssertTrue(EstimateState.within(35, abs))
        XCTAssertFalse(EstimateState.within(46, abs))
    }

    func testEstimateCheckHighLowAndReveal() throws {
        let p = try step(estimateJSON())
        var E = EstimateState(p)
        XCTAssertEqual(E.value, 1000, accuracy: 1e-6)
        E.check(p)
        XCTAssertEqual(E.result, .high)
        XCTAssertFalse(E.solved)
        E.check(p)
        XCTAssertEqual(E.misses, 1, "erneutes Prüfen ohne Verschieben zählt nicht")
        E.set(5, p)
        XCTAssertNil(E.result, "neuer Wert, alter Hinweis weg")
        E.check(p)
        XCTAssertEqual(E.result, .low)
        XCTAssertTrue(E.canReveal)
        E.reveal(p)
        XCTAssertEqual(E.value, 20, accuracy: 1e-9)
        XCTAssertTrue(E.solved)

        var F = EstimateState(p)
        F.set(22, p)
        F.check(p)
        XCTAssertTrue(F.solved)
        XCTAssertFalse(F.canReveal)
        XCTAssertEqual(EstimateState.format(1_000_000, p), Fmt.num(1_000_000))
    }

    // MARK: „Lösung zeigen“

    func testRevealThresholdIsTwo() throws {
        XCTAssertEqual(Steps07.revealAfter, 2)
        let p = try step(buglineJSON)
        var B = BuglineState()
        B.tap(1); B.check(p)
        XCTAssertFalse(B.canReveal, "nach einem Fehler noch nicht")
        B.tap(3); B.check(p)
        XCTAssertTrue(B.canReveal, "nach zwei Fehlern")
        B.reveal(p)
        XCTAssertFalse(B.canReveal, "gelöst: kein Knopf mehr")
    }

    // MARK: Beispielpaket und Rundgang

    func testSamplePackHasOnePlayableStepPerNewType() throws {
        let dir = try XCTUnwrap(Bundle.main.url(forResource: "Content", withExtension: "bundle")?.appendingPathComponent("sample"))
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: dir.appendingPathComponent("manifest.json")))
        XCTAssertEqual(manifest.minApp, "0.8.0")
        let pack = try JSONDecoder().decode(Pack.self, from: Data(contentsOf: dir.appendingPathComponent("demo.json")))
        let steps = (pack.lessons ?? []).flatMap(\.steps).filter { Steps07.types.contains($0.type) }
        XCTAssertEqual(Set(steps.map(\.type)), Steps07.types)
        for s in steps {
            XCTAssertTrue(Steps07.playable(s), "\(s.type) im Beispielpaket ist nicht spielbar")
            XCTAssertFalse((s.explain ?? "").isEmpty)
        }
    }

    @MainActor
    func testShowcaseLabelsBeforeQuiz() {
        let types = SessionModel.showcaseTypes.map(\.type)
        let labels = Dictionary(uniqueKeysWithValues: SessionModel.showcaseTypes.map { ($0.type, $0.label) })
        XCTAssertEqual(labels["fill"], "Code-Lücke")
        XCTAssertEqual(labels["bugline"], "Fehler finden")
        XCTAssertEqual(labels["stepper"], "Schritt für Schritt")
        XCTAssertEqual(labels["gitgraph"], "Git-Graph")
        XCTAssertEqual(labels["sequence"], "Ablaufdiagramm")
        XCTAssertEqual(labels["estimate"], "Schätzen")
        let quiz = try? XCTUnwrap(types.firstIndex(of: "quiz"))
        for t in Steps07.types {
            XCTAssertLessThan(types.firstIndex(of: t) ?? .max, quiz ?? 0, "\(t) steht vor quiz")
        }
    }

    @MainActor
    func testInvalidNewStepIsSkipped() throws {
        XCTAssertNotNil(SessionModel.step07(try step(fillJSON)))
        XCTAssertNil(SessionModel.step07(try step(buglineJSON.replacingOccurrences(of: #""answer": 2"#, with: #""answer": 9"#))))
        let s = try XCTUnwrap(SessionModel.step07(try step(estimateJSON())))
        XCTAssertTrue(s.isExploreOrPredict, "Erkunden-Schritt: fällt ab Fortgeschritten beim Überspringen weg")
    }
}
