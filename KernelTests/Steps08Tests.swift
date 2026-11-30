import XCTest
@testable import Kernel

/// Schritttypen ab 0.8.0: Gültigkeit und Sitzungslogik (Model/Steps08.swift), Beispielpaket und Rundgang.
final class Steps08Tests: XCTestCase {

    private func step(_ json: String) throws -> LessonStep {
        try JSONDecoder().decode(LessonStep.self, from: Data(json.utf8))
    }

    // MARK: Beispiele aus der Spezifikation (Adressen aus Doku-Bereichen)

    private let bucketsJSON = #"""
    { "type": "buckets", "title": "TCP oder UDP?", "lead": "Welches Protokoll passt?",
      "buckets": [ {"id": "tcp", "label": "TCP"}, {"id": "udp", "label": "UDP"} ],
      "items": [
        {"id": "i1", "text": "Videotelefonie", "bucket": "udp", "why": "Ein verspätetes Bild nützt nichts mehr."},
        {"id": "i2", "text": "Datei herunterladen", "bucket": "tcp", "why": "Jedes Byte muss ankommen."},
        {"id": "i3", "text": "SSH-Sitzung", "bucket": "tcp"},
        {"id": "i4", "text": "DNS-Anfrage", "bucket": "udp"} ],
      "explain": "TCP garantiert Vollständigkeit, UDP ist schneller." }
    """#

    private let terminalJSON = #"""
    { "type": "terminal", "title": "Ist der Server erreichbar?", "lead": "Befehl für Befehl.", "lang": "bash",
      "prompt": "pc:~$", "intro": "intern.example lädt nicht.",
      "turns": [
        { "task": "Bekommt der Name eine Adresse?",
          "options": [
            {"cmd": "dig +short intern.example", "out": "192.0.2.10", "ok": true},
            {"cmd": "ping -c 2 intern.example", "out": "64 bytes from 192.0.2.10", "why": "Prüft zwei Dinge auf einmal."},
            {"cmd": "ip addr", "out": "inet 192.0.2.20/24"} ],
          "after": "DNS funktioniert." },
        { "task": "Läuft der Webserver auf Port 443?",
          "options": [ {"cmd": "nc -zv 192.0.2.10 443", "out": "Connection refused", "ok": true},
                       {"cmd": "traceroute 192.0.2.10", "why": "Zeigt den Weg, nicht den Dienst."} ] }
      ],
      "explain": "Name → Erreichbarkeit → Dienst." }
    """#

    private let packetJSON = #"""
    { "type": "packet", "title": "Der IPv4-Kopf", "lead": "Jede Zeile sind 32 Bit.", "name": "IPv4-Header", "width": 32, "unit": "Bit",
      "fields": [
        {"id": "ver", "label": "Version", "span": 4, "value": "4"},
        {"id": "ihl", "label": "IHL", "span": 4, "value": "5"},
        {"id": "tos", "label": "DSCP/ECN", "span": 8},
        {"id": "len", "label": "Gesamtlänge", "span": 16, "value": "60"},
        {"id": "ttl", "label": "TTL", "span": 8, "value": "64", "note": "Jeder Router zieht 1 ab."},
        {"id": "proto", "label": "Protokoll", "span": 8, "value": "6"},
        {"id": "csum", "label": "Prüfsumme", "span": 16},
        {"id": "src", "label": "Quelladresse", "span": 32, "value": "192.0.2.10"},
        {"id": "v6", "label": "IPv6-Adresse", "span": 128, "value": "2001:db8::1"} ],
      "asks": [
        {"q": "Welches Feld verhindert, dass ein Paket ewig im Kreis läuft?", "answer": "ttl", "why": "Bei 0 wird es verworfen."},
        {"q": "Wo steht, wer das Paket geschickt hat?", "answer": "src"} ],
      "hide": false,
      "explain": "Router lesen nur den Kopf." }
    """#

    private func simJSON(ask: String = #"{"q": "Ab wann?", "pick": ["1", "2", "5"], "why": "Schon 1 %."}"#) -> String {
        #"""
        { "type": "sim", "title": "Verlust", "lead": "Dreh am Regler.",
          "control": {"label": "Paketverlust", "unit": "%", "values": ["0", "0,1", "1", "2", "5"], "start": 0},
          "metrics": [ {"id": "tp", "label": "Durchsatz", "unit": "Mbit/s", "max": 100},
                       {"id": "rt", "label": "Wiederholungen", "unit": "pro s"} ],
          "states": [
            {"values": {"tp": 94, "rt": 0}, "text": "Volle Leitung."},
            {"values": {"tp": 60, "rt": 9}},
            {"values": {"tp": 22, "rt": 85}},
            {"values": {"tp": 14, "rt": 160}},
            {"values": {"tp": 6, "rt": "viele"}} ],
          "ask": \#(ask),
          "explain": "TCP bremst bei Verlust." }
        """#
    }

    // MARK: Gültigkeit

    func testSpecExamplesArePlayable() throws {
        let optionsAsk = #"{"q": "Was passiert?", "options": ["bremst", "gleich"], "answer": "bremst"}"#
        for json in [bucketsJSON, terminalJSON, packetJSON, simJSON(), simJSON(ask: optionsAsk)] {
            let p = try step(json)
            XCTAssertTrue(Steps08.types.contains(p.type))
            XCTAssertTrue(Steps08.playable(p), "\(p.type) sollte spielbar sein")
        }
        let t = try step(terminalJSON)
        XCTAssertEqual(t.turns?[1].options[1].out, "", "out fehlt → leer")
        XCTAssertEqual(t.turns?[0].options.filter(\.ok).count, 1)
        let s = try step(simJSON())
        XCTAssertEqual(s.states?[4].values["rt"], .text("viele"))
        XCTAssertEqual(s.states?[0].values["tp"]?.number, 94)
    }

    func testInvalidStepsAreNotPlayable() throws {
        // buckets: unbekannter Eimer, nur ein Eimer, zu wenige Elemente
        XCTAssertFalse(Steps08.playable(try step(bucketsJSON.replacingOccurrences(of: #""bucket": "tcp"}"#, with: #""bucket": "x"}"#))))
        var one = try step(bucketsJSON)
        one.buckets = [LessonStep.Bucket(id: "tcp", label: "TCP")]
        XCTAssertFalse(Steps08.playable(one))
        var few = try step(bucketsJSON)
        few.bucketItems = Array(few.bucketItems!.prefix(3))
        XCTAssertFalse(Steps08.playable(few))
        // terminal: zwei richtige, keine richtige, doppelter Befehl
        XCTAssertFalse(Steps08.playable(try step(terminalJSON.replacingOccurrences(of: #""out": "inet 192.0.2.20/24"}"#, with: #""out": "x", "ok": true}"#))))
        XCTAssertFalse(Steps08.playable(try step(terminalJSON.replacingOccurrences(of: #""Connection refused", "ok": true"#, with: #""Connection refused""#))))
        XCTAssertFalse(Steps08.playable(try step(terminalJSON.replacingOccurrences(of: #""cmd": "ip addr""#, with: #""cmd": "dig +short intern.example""#))))
        // packet: Raster geht nicht auf (Feld über die Zeilengrenze), unbekannte Antwort
        XCTAssertFalse(Steps08.playable(try step(packetJSON.replacingOccurrences(of: #""label": "DSCP/ECN", "span": 8"#, with: #""label": "DSCP/ECN", "span": 12"#))))
        XCTAssertFalse(Steps08.playable(try step(packetJSON.replacingOccurrences(of: #""answer": "src""#, with: #""answer": "dst""#))))
        // mehrzeilig nur am Zeilenanfang und als Vielfaches der Breite
        XCTAssertFalse(Steps08.playable(try step(packetJSON.replacingOccurrences(of: #""span": 128"#, with: #""span": 100"#))))
        // sim: falsche Anzahl States, Schlüssel fehlt, Balken ohne Zahl, pick = alle, beides, answer ∉ options
        XCTAssertFalse(Steps08.playable(try step(simJSON().replacingOccurrences(of: #", "5"], "start""#, with: #", "5", "9"], "start""#))))
        XCTAssertFalse(Steps08.playable(try step(simJSON().replacingOccurrences(of: #"{"tp": 60, "rt": 9}"#, with: #"{"tp": 60}"#))))
        XCTAssertFalse(Steps08.playable(try step(simJSON().replacingOccurrences(of: #""tp": 60,"#, with: #""tp": "viel","#))))
        XCTAssertFalse(Steps08.playable(try step(simJSON(ask: #"{"q": "?", "pick": ["0", "0,1", "1", "2", "5"]}"#))))
        XCTAssertFalse(Steps08.playable(try step(simJSON(ask: #"{"q": "?", "pick": ["7"]}"#))))
        XCTAssertFalse(Steps08.playable(try step(simJSON(ask: #"{"q": "?", "pick": ["1"], "options": ["a", "b"], "answer": "a"}"#))))
        XCTAssertFalse(Steps08.playable(try step(simJSON(ask: #"{"q": "?", "options": ["a", "b"], "answer": "c"}"#))))
        XCTAssertFalse(Steps08.playable(try step(simJSON().replacingOccurrences(of: #""start": 0"#, with: #""start": 9"#))))
    }

    /// Kaputte Felder eines neuen Typs lassen das Paket nicht scheitern, der Schritt fällt nur weg
    @MainActor
    func testMalformedNewStepDecodesButIsSkipped() throws {
        let p = try step(#"{ "type": "packet", "width": "breit", "fields": 3, "asks": [], "explain": "x" }"#)
        XCTAssertFalse(Steps08.playable(p))
        XCTAssertNil(SessionModel.step08(p))
        let q = try step(#"{ "type": "terminal", "turns": [ {"task": "x", "options": [ {"cmd": 1} ]} ], "explain": "x" }"#)
        XCTAssertNil(q.turns)
        XCTAssertFalse(Steps08.playable(q))
        let s = try XCTUnwrap(SessionModel.step08(try step(simJSON())))
        XCTAssertTrue(s.isExploreOrPredict, "Erkunden-Schritt: fällt ab Fortgeschritten beim Überspringen weg")
    }

    // MARK: buckets

    func testBucketsPlaceCheckAndWrongCounter() throws {
        let p = try step(bucketsJSON)
        var B = BucketsState(p, shuffle: false)
        XCTAssertNotEqual(BucketsState(p).pool, ["i1", "i2", "i3", "i4"], "Vorrat gemischt")
        XCTAssertEqual(B.pool, ["i1", "i2", "i3", "i4"])
        XCTAssertFalse(B.complete)
        // Eimer ohne Auswahl: nichts passiert
        B.tapBucket("tcp")
        XCTAssertEqual(B.pool.count, 4)
        // i1 falsch (tcp), i2 richtig, i3 richtig, i4 falsch (tcp)
        for (id, b) in [("i1", "tcp"), ("i2", "tcp"), ("i3", "tcp"), ("i4", "tcp")] {
            B.tapItem(id); XCTAssertEqual(B.sel, id); B.tapBucket(b)
        }
        XCTAssertTrue(B.complete)
        XCTAssertNil(B.sel)
        // Element im Eimer antippen: zurück in den Vorrat
        B.tapItem("i2")
        XCTAssertEqual(B.pool, ["i2"])
        XCTAssertFalse(B.complete)
        B.check(p)
        XCTAssertEqual(B.misses, 0, "unvollständig: kein Prüfen")
        B.tapItem("i2"); B.tapBucket("tcp")
        B.check(p)
        XCTAssertFalse(B.solved)
        XCTAssertEqual(B.misses, 1)
        XCTAssertEqual(Set(B.wrong), ["i1", "i4"])
        XCTAssertEqual(Set(B.pool), ["i1", "i4"], "falsche zurück in den Vorrat")
        XCTAssertEqual(B.locked, ["i2", "i3"])
        XCTAssertEqual(BucketsState.why(p.bucketItems![0]), "Ein verspätetes Bild nützt nichts mehr.")
        XCTAssertEqual(BucketsState.why(p.bucketItems![3]), "Gehört woanders hin.")
        // Richtige sind gesperrt
        B.tapItem("i2")
        XCTAssertEqual(B.placed["i2"], "tcp")
        // ✗ bleibt bis zur nächsten Bewegung
        B.tapItem("i1")
        XCTAssertFalse(B.wrong.isEmpty, "Auswählen ist noch keine Bewegung")
        B.tapBucket("tcp")
        XCTAssertTrue(B.wrong.isEmpty)
        B.tapItem("i4"); B.tapBucket("udp")
        B.check(p)
        XCTAssertEqual(B.misses, 2)
        XCTAssertTrue(B.canReveal)
        B.tapItem("i1"); B.tapBucket("udp")
        B.check(p)
        XCTAssertTrue(B.solved)
        XCTAssertFalse(B.revealed)
        XCTAssertFalse(B.canReveal)
    }

    func testBucketsReveal() throws {
        let p = try step(bucketsJSON)
        var B = BucketsState(p)
        B.reveal(p)
        XCTAssertTrue(B.solved && B.revealed)
        XCTAssertTrue(B.pool.isEmpty)
        for it in p.bucketItems! { XCTAssertEqual(B.placed[it.id], it.bucket) }
    }

    // MARK: terminal

    func testTerminalRunWrongAndRight() throws {
        let p = try step(terminalJSON)
        var T = TerminalState(p, shuffle: false)
        XCTAssertEqual(T.order[0], ["dig +short intern.example", "ping -c 2 intern.example", "ip addr"])
        T.run("ip addr", p)
        XCTAssertEqual(T.turn, 0)
        XCTAssertEqual(T.lastWrong, "ip addr")
        XCTAssertEqual(T.wrongOption(p)?.out, "inet 192.0.2.20/24")
        XCTAssertEqual(TerminalState.why(T.wrongOption(p)!), "Hilft hier nicht weiter.")
        XCTAssertEqual(T.misses, 1)
        // ausgegraut: nicht erneut wählbar
        T.run("ip addr", p)
        XCTAssertEqual(T.misses, 1)
        XCTAssertFalse(T.canReveal)
        T.run("ping -c 2 intern.example", p)
        XCTAssertEqual(TerminalState.why(T.wrongOption(p)!), "Prüft zwei Dinge auf einmal.")
        XCTAssertTrue(T.canReveal, "zwei Fehler im selben Turn")
        T.run("dig +short intern.example", p)
        XCTAssertEqual(T.turn, 1)
        XCTAssertEqual(T.misses, 0, "Zähler je Turn")
        XCTAssertTrue(T.tried.isEmpty)
        XCTAssertNil(T.lastWrong)
        XCTAssertEqual(T.history(p).map(\.option.cmd), ["dig +short intern.example"])
        XCTAssertFalse(T.done(p))
        T.run("nc -zv 192.0.2.10 443", p)
        XCTAssertTrue(T.done(p))
        XCTAssertFalse(T.revealed)
        XCTAssertEqual(T.history(p).count, 2)
    }

    func testTerminalRevealRunsRightCommand() throws {
        let p = try step(terminalJSON)
        var T = TerminalState(p)
        T.reveal(p)
        XCTAssertEqual(T.turn, 0, "vor zwei Fehlern keine Lösung")
        T.run("ip addr", p); T.run("ping -c 2 intern.example", p)
        T.reveal(p)
        XCTAssertEqual(T.turn, 1)
        XCTAssertTrue(T.revealed)
        T.run("traceroute 192.0.2.10", p)
        XCTAssertFalse(T.canReveal)
        XCTAssertEqual(T.wrongOption(p)?.out, "")
    }

    // MARK: packet

    func testPacketLayout() throws {
        let p = try step(packetJSON)
        let l = try XCTUnwrap(PacketLayout(p))
        XCTAssertEqual(l.width, 32)
        XCTAssertEqual(l.lines.count, 4)
        XCTAssertEqual(l.lines[0], .row([.init(field: "ver", col: 0, span: 4), .init(field: "ihl", col: 4, span: 4),
                                         .init(field: "tos", col: 8, span: 8), .init(field: "len", col: 16, span: 16)]))
        XCTAssertEqual(l.lines[1], .row([.init(field: "ttl", col: 0, span: 8), .init(field: "proto", col: 8, span: 8),
                                         .init(field: "csum", col: 16, span: 16)]))
        XCTAssertEqual(l.lines[2], .row([.init(field: "src", col: 0, span: 32)]))
        XCTAssertEqual(l.lines[3], .block(field: "v6", rows: 4))
        XCTAssertEqual(PacketLayout.short("Gesamtlänge"), "Gesa")
        XCTAssertEqual(PacketLayout.short("TTL"), "TTL")
        // Unvollständige letzte Zeile ist erlaubt
        var q = p
        q.fields = Array(p.fields!.prefix(2))
        q.asks = [LessonStep.PacketAsk(q: "?", answer: "ver", why: nil)]
        XCTAssertEqual(PacketLayout(q)?.lines.count, 1)
        XCTAssertTrue(Steps08.playable(q))
    }

    func testPacketAsksMissesAndReveal() throws {
        let p = try step(packetJSON)
        var P = PacketState()
        P.tap("len", p)
        XCTAssertEqual(P.miss, "len")
        XCTAssertEqual(P.missText(p), "Das ist Gesamtlänge.")
        P.tap("len", p)
        XCTAssertEqual(P.misses, 1, "dasselbe falsche Feld zählt einmal")
        XCTAssertFalse(P.canReveal)
        P.tap("ver", p)
        XCTAssertTrue(P.canReveal)
        P.reveal(p)
        XCTAssertEqual(P.found, ["ttl"])
        XCTAssertEqual(P.ask, 1)
        XCTAssertEqual(P.lastRight, 0)
        XCTAssertEqual(P.misses, 0, "Zähler je Frage")
        XCTAssertTrue(P.revealed)
        P.tap("ttl", p)
        XCTAssertEqual(P.missText(p), "Das ist TTL. Jeder Router zieht 1 ab.", "falsch: Name und note")
        P.tap("src", p)
        XCTAssertTrue(P.done(p))
        XCTAssertEqual(P.found, ["ttl", "src"])
        // Nach dem Lösen zeigt Antippen das Feld
        P.tap("ttl", p)
        XCTAssertEqual(P.inspect, "ttl")
        XCTAssertFalse(P.canReveal)
    }

    func testPacketHideShowsLabelAfterRightAnswer() throws {
        let p = try step(packetJSON.replacingOccurrences(of: #""hide": false"#, with: #""hide": true"#))
        var P = PacketState()
        XCTAssertFalse(P.labelShown("ttl", p))
        P.tap("ttl", p)
        XCTAssertTrue(P.labelShown("ttl", p))
        XCTAssertFalse(P.labelShown("src", p))
        XCTAssertTrue(PacketState().labelShown("src", try step(packetJSON)), "ohne hide immer sichtbar")
    }

    // MARK: sim

    func testSimPickCheckAndReveal() throws {
        let p = try step(simJSON())
        var M = SimState(p)
        XCTAssertEqual(M.idx, 0)
        XCTAssertTrue(M.canCheck(p))
        M.check(p)
        XCTAssertTrue(M.missed)
        XCTAssertEqual(M.misses, 1)
        M.check(p)
        XCTAssertEqual(M.misses, 1, "erneut prüfen ohne Bewegen zählt nicht")
        M.set(1, p)
        XCTAssertFalse(M.missed, "Bewegung räumt den Hinweis")
        M.check(p)
        XCTAssertEqual(M.misses, 2)
        XCTAssertTrue(M.canReveal)
        M.reveal(p)
        XCTAssertTrue(M.solved && M.revealed)
        XCTAssertEqual(M.idx, 2, "Regler auf den ersten Wert in pick")
        M.set(4, p)
        XCTAssertEqual(M.idx, 4, "Regler bleibt bedienbar")
        M.set(99, p)
        XCTAssertEqual(M.idx, 4, "gekappt")

        var N = SimState(p)
        N.set(3, p)
        N.check(p)
        XCTAssertTrue(N.solved)
        XCTAssertFalse(N.revealed)
    }

    func testSimOptions() throws {
        let p = try step(simJSON(ask: #"{"q": "Was passiert?", "options": ["bremst", "gleich", "schneller"], "answer": "bremst"}"#))
        var M = SimState(p)
        XCTAssertFalse(M.canCheck(p))
        M.choose("gleich")
        M.check(p)
        XCTAssertEqual(M.wrong, ["gleich"])
        XCTAssertNil(M.pick)
        M.choose("gleich")
        XCTAssertNil(M.pick, "falsch geprüfte Option gesperrt")
        M.choose("schneller"); M.check(p)
        XCTAssertTrue(M.canReveal)
        M.reveal(p)
        XCTAssertEqual(M.pick, "bremst")
        XCTAssertTrue(M.solved)
    }

    func testSimFormatAndBars() throws {
        let p = try step(simJSON())
        let tp = p.metrics![0], rt = p.metrics![1]
        XCTAssertEqual(SimState.format(.number(94), tp), "94 Mbit/s")
        XCTAssertEqual(SimState.format(.number(0.5), rt), "0,5 pro s")
        XCTAssertEqual(SimState.format(.text("viele"), rt), "viele pro s")
        XCTAssertEqual(SimState.fraction(.number(50), tp), 0.5)
        XCTAssertEqual(SimState.fraction(.number(150), tp), 1, "gekappt auf 100 %")
        XCTAssertNil(SimState.fraction(.number(50), rt), "ohne max kein Balken")
        XCTAssertEqual(SimState(try step(simJSON().replacingOccurrences(of: #""start": 0"#, with: #""start": 3"#))).idx, 3)
    }

    // MARK: Beispielpaket und Rundgang

    private func samplePack() throws -> (Manifest, Pack) {
        let dir = try XCTUnwrap(Bundle.main.url(forResource: "Content", withExtension: "bundle")?.appendingPathComponent("sample"))
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: dir.appendingPathComponent("manifest.json")))
        let pack = try JSONDecoder().decode(Pack.self, from: Data(contentsOf: dir.appendingPathComponent("demo.json")))
        return (manifest, pack)
    }

    func testSamplePackHasOnePlayableStepPerNewType() throws {
        let (manifest, pack) = try samplePack()
        XCTAssertEqual(manifest.minApp, "0.8.0")
        let steps = (pack.lessons ?? []).flatMap(\.steps).filter { Steps08.types.contains($0.type) }
        XCTAssertEqual(steps.count, 4)
        XCTAssertEqual(Set(steps.map(\.type)), Steps08.types)
        for s in steps {
            XCTAssertTrue(Steps08.playable(s), "\(s.type) im Beispielpaket ist nicht spielbar")
            XCTAssertFalse((s.explain ?? "").isEmpty)
        }
    }

    /// Durchlauf: jeder neue Schritt des Beispielpakets lässt sich lösen, auf dem direkten Weg und über „Lösung zeigen“
    func testSampleStepsCanBePlayedThrough() throws {
        let (_, pack) = try samplePack()
        let steps = (pack.lessons ?? []).flatMap(\.steps).filter { Steps08.types.contains($0.type) }
        for p in steps {
            switch p.type {
            case "buckets":
                var B = BucketsState(p)
                for it in p.bucketItems! { B.tapItem(it.id); B.tapBucket(it.bucket) }
                B.check(p)
                XCTAssertTrue(B.solved)
            case "terminal":
                var T = TerminalState(p)
                for t in p.turns! { T.run(t.options.first(where: \.ok)!.cmd, p) }
                XCTAssertTrue(T.done(p))
                var R = TerminalState(p)
                for t in p.turns! {
                    // zwei falsche (oder alle falschen, wenn es nur eine gibt), dann Lösung zeigen
                    for o in t.options where !o.ok { R.run(o.cmd, p) }
                    if R.canReveal { R.reveal(p) } else { R.run(t.options.first(where: \.ok)!.cmd, p) }
                }
                XCTAssertTrue(R.done(p))
            case "packet":
                var P = PacketState()
                for a in p.asks! { P.tap(a.answer, p) }
                XCTAssertTrue(P.done(p))
                XCTAssertNotNil(PacketLayout(p))
            case "sim":
                var M = SimState(p)
                if let pick = p.simAsk?.pick {
                    M.set(p.control!.values.firstIndex(of: pick[0])!, p)
                } else {
                    M.choose(p.simAsk!.answer!)
                }
                M.check(p)
                XCTAssertTrue(M.solved)
            default:
                XCTFail("unerwarteter Typ \(p.type)")
            }
        }
    }

    @MainActor
    func testShowcaseLabelsAfter07TypesBeforeQuiz() {
        let types = SessionModel.showcaseTypes.map(\.type)
        let labels = Dictionary(uniqueKeysWithValues: SessionModel.showcaseTypes.map { ($0.type, $0.label) })
        XCTAssertEqual(labels["buckets"], "Kategorien")
        XCTAssertEqual(labels["terminal"], "Terminal")
        XCTAssertEqual(labels["packet"], "Paket zerlegen")
        XCTAssertEqual(labels["sim"], "Simulation")
        let quiz = types.firstIndex(of: "quiz") ?? 0
        let lastOf07 = Steps07.types.compactMap { types.firstIndex(of: $0) }.max() ?? .max
        XCTAssertEqual(Array(types[(lastOf07 + 1)..<quiz]), ["buckets", "terminal", "packet", "sim"])
    }

    func testRevealThresholdIsTwo() {
        XCTAssertEqual(Steps08.revealAfter, 2)
    }
}
