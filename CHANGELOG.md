# Changelog

Alle nennenswerten Änderungen an der App. Format nach [Keep a Changelog](https://keepachangelog.com/de/1.1.0/), Versionen nach [SemVer](https://semver.org/lang/de/).
Inhalte haben eigene Versionen (Tags `content-vN`) und stehen nicht hier.

## [Unveröffentlicht]

## [0.8.1] – 2026-11-30

### Hinzugefügt
- Ziehen und Ablegen in den Schritten Reihenfolge, Zuordnen, Code-Lücke, Ablaufdiagramm und Kategorien, zusätzlich zum Tippen: kurz halten (etwa 0,2 s), dann ziehen. Schnelles Wischen scrollt weiter, kurzes Tippen bleibt Tippen. Die Kachel folgt dem Finger, mögliche Ziele sind gestrichelt markiert, das Ziel unter dem Finger deutlich. Loslassen ohne Ziel legt sie zurück. Haptik beim Aufnehmen und Ablegen; bei „Bewegung reduzieren“ ohne Flug-Animation. Gesperrte Elemente (richtig geprüft, fest, gelöst) lassen sich nicht ziehen.
- Ablaufdiagramm: Auf einen belegten Platz gezogen tauschen zwei Nachrichten den Platz, eine Nachricht aus dem Vorrat verdrängt die dortige zurück in den Vorrat. Auf einen freien Platz gezogen kommt sie wie beim Tippen hinter die gelegten. Beim Ziehen bleibt der Vorrat als Ziel sichtbar, auch wenn er leer ist (auch bei Kategorien).
- Lektionen: Wischen vom linken Rand nach rechts fragt „Lektion verlassen?“ (Verlassen oder Weiterlernen), wie ein Zurück. Mit VoiceOver geht das auch mit der Geste „Zurück“ (Zwei-Finger-Z).
- Unit-Tests für die Ablage-Logik und den leeren Start.

### Geändert
- Eine neue Installation startet bei null: keine XP, kein Streak, keine Abschnitte, keine Beispiel-Erinnerungen. Vorhandene Lernstände bleiben unverändert. Beispieldaten gibt es nur noch im Demo-Modus („Zurücksetzen“ im Debug-Menü → „Mit Beispieldaten“).
- Lesbarkeit: neue Schriftskala (Seitentitel 30, Überschriften 22, Fließtext 17, Nebentext 15, Metadaten 13 pt), die mit der Textgröße des Systems (Dynamic Type) wächst. Nichts Lesbares ist mehr kleiner als 13 pt; Zeilen im Git-Graphen werden mit größerer Schrift höher.
- Kontrast: Text nutzt nicht mehr die sehr helle Farbe für Linien, sondern mindestens das gedämpfte Grau (≥ 4,5:1 hell und dunkel).
- Ruhigere Seiten: Überschriften normal geschrieben statt kleiner Mono-Kleinschrift, weniger Trennlinien, mehr Abstand, Knöpfe und Links mit mindestens 44 pt Tippfläche.
- Startseite: oben „Heute“ mit einer Zeile Überblick und einer Karte „Als Nächstes“ mit einem großen Knopf; der Git-Graph darunter mit größeren Zeilen und kurzer Metazeile. Die Debug-Zeile „Tag vorspulen“ und der Käfer oben erscheinen nur noch im Demo-Modus (in den Einstellungen bleibt „Debug“).
- Gedächtnis: oben drei Zahlen (fällig heute, in Wiederholung, sicher gelernt), kompakteres Aktivitätsraster, Konzepte je Abschnitt eingeklappt mit Anzahl und fälligen; eine Zeile zeigt Titel, Fälligkeit und Balken, Antippen zeigt Stufe und Übungen. Vergessenskurve und Erklärung stecken hinter „Wie funktioniert das?“.
- Lektionen: Rückmeldung nach dem Prüfen ohne Code-Schrift für normale Antworten; die gewählte falsche Option wird nicht noch einmal wiederholt.

### Behoben
- Der Hinweis auf Beispieldaten im Gedächtnis erscheint nur noch mit dem Beispielinhalt, nicht mit echten Inhalten.

## [0.8.0] – 2026-11-30

### Hinzugefügt
- Vier neue Lektionsschritte zum Erkunden (nicht bewertet, beliebig viele Versuche, ab Fortgeschritten überspringbar): `buckets` (Elemente in zwei bis vier Kategorien einsortieren), `terminal` (Mini-Terminal: Befehl für Befehl ein Problem untersuchen, falsche Befehle zeigen ihre Ausgabe), `packet` (Paket zerlegen: im Raster eines Paketkopfs das passende Feld antippen, optional mit verdeckten Namen) und `sim` (Simulation: Regler verstellen, Messwerte und Balken beobachten, eine Frage dazu beantworten). Das Terminal ist auch im hellen Modus dunkel; die Balken bewegen sich bei „Bewegung reduzieren“ ohne Animation. Nach zwei Fehlversuchen (bei `terminal` und `packet` je Teilaufgabe) gibt es „Lösung zeigen“. Ungültige Schritte überspringt die App. Inhalte damit brauchen `minApp` 0.8.0.
- Rundgang im Demo-Modus mit den vier neuen Typen (Kategorien, Terminal, Paket zerlegen, Simulation).
- Beispielinhalt: vierte Lektion „Netze untersuchen“ mit je einem Schritt der neuen Typen und einer Abfrage zur TTL.
- Unit-Tests für die Logik der neuen Schritte und einen Durchlauf durch die Beispiel-Lektion.

## [0.7.0] – 2026-11-30

### Hinzugefügt
- Sechs neue Lektionsschritte zum Erkunden (nicht bewertet, beliebig viele Versuche, ab Fortgeschritten überspringbar): `fill` (Code-Lücke: Kacheln in Lücken im Code setzen), `bugline` (die fehlerhafte Code-Zeile antippen, danach die korrigierte Zeile), `stepper` (Code Schritt für Schritt mit Variablen-Tabelle und optionalem Aufrufstapel, an Fragen den nächsten Wert wählen), `gitgraph` (Git-Graph vor und nach Befehlen: Ergebnis vorhersagen oder ausführen), `sequence` (Nachrichten eines Ablaufdiagramms in die richtige Reihenfolge legen) und `estimate` (Wert mit Regler schätzen, linear oder logarithmisch, mit Toleranz). Code erscheint mit Zeilennummern, waagerecht scrollbar. Nach zwei Fehlversuchen gibt es „Lösung zeigen“. Ungültige Schritte überspringt die App. Inhalte damit brauchen `minApp` 0.7.0.
- Demo-Modus: Einstellungen → „Schritttypen ansehen“ startet einen Rundgang mit je einem echten Beispiel pro Schritttyp, einzeln oder alle nacheinander, jetzt auch mit den sechs neuen Typen. Jeder Schritt lässt sich überspringen; Antworten ändern den Lernstand nicht.
- Beispielinhalt: dritte Lektion „Code, Git und Abläufe“ mit je einem Schritt der neuen Typen und einer Abfrage zum Merge-Commit.
- Unit-Tests (Ziel `KernelTests`) für die Logik der neuen Schritte; die CI führt sie im Simulator aus.

## [0.6.0] – 2026-11-30

### Geändert
- Einstufungsfragen am Anfang einer Lektion mischen ihre Antworten wie jede andere Frage. Vorher stand die richtige Antwort meist oben, und wer immer die erste tippte, konnte ab Fortgeschritten das Entdecken überspringen.

### Hinzugefügt
- Bild `node` (neutraler Knoten) für Graphen und Aufrufbäume in Netzplänen (`topology`, `trace`); Kantengewichte stehen in `links[].label`. Ältere Apps zeigen dort „?“.
- `tools/validate-content.js` warnt, wenn die richtige Option deutlich länger ist als die falschen (länger als die längste falsche und mehr als 1,25 × deren Mittel oder 15 Zeichen länger).

### Behoben
- In Kursen führt Wischen vom linken Bildschirmrand wieder zurück zur vorigen Seite (Pfad, Lernpfade). Die ausgeblendete Navigationsleiste hatte die Geste abgeschaltet.
- Der Ring in der Wortmarke ist so groß wie das „o“ der Schrift und sitzt auf der Grundlinie.

## [0.5.0] – 2026-11-29

### Geändert
- Tagesbudget für neue Konzepte statt „eine Lektion pro Abschnitt und Tag“: Lektionen sind nicht mehr bis morgen gesperrt. Wer heute schon Neues gelernt hat und mit der nächsten Lektion über das Budget (Standard 12) käme, bekommt einen Hinweis mit „Trotzdem weiter“, „Wiederholen“ oder „Später“. „Heute“ zeigt „neu heute n/budget“ und am Eintrag „tagesbudget erreicht“.
- „Entdecken überspringen“ gibt es nur noch ab Fortgeschritten. In Basic-Abschnitten läuft jede Lektion vollständig, damit keine Frage zu etwas Unerklärtem kommt.

### Hinzugefügt
- Vier neue Lektionsschritte zum Erkunden (nicht bewertet, beliebig viele Versuche, ab Fortgeschritten überspringbar): `sort` (Schritte antippen und mit Pfeilen in die richtige Reihenfolge bringen), `match` (links und rechts antippen, um Paare zu bilden), `subnet` (Subnetz-Rechner mit Regler und +/−, zeigt Maske, Bits, Netz-, Broadcast- und Geräteadressen, optional mit Frage nach dem passenden Präfix) und `trace` (einem Paket Hop für Hop durch einen Netzplan folgen, optional das nächste Gerät antippen). Inhalte damit brauchen `minApp` 0.5.0.
- Einstellungen → Lernen: Tagesbudget (6, 12, 20, 30) und Demo-Modus ohne Budget, beides pro Gerät.
- Signierte Manifeste (Ed25519): Die App lädt Inhalte nur, wenn `manifest.json.sig` zum Schlüssel in `CONTENT_SIGNING_KEY` passt. `tools/content-key.js` erzeugt Schlüssel und prüft Signaturen, `tools/publish-content.js --sign` signiert.
- Release-Builds kennen den Signaturschlüssel der Inhalte; Debug lädt lokal weiter auch Unsigniertes.

## [0.4.0] – 2026-11-24

### Hinzugefügt
- Inhalte kommen aus mehreren Paketquellen (Kernkurse, Add-ons), jede mit eigener Version und eigenem Download. Passt eine Quelle nicht, fällt nur sie weg; die Einstellungen nennen den Grund.
- Beispielinhalt, der erscheint, wenn keine anderen Inhalte da sind.
- `tools/sync-content.sh` übernimmt private Inhalte ins App-Bundle, ohne dass sie ins Repo gelangen.

### Geändert
- Die eigentlichen Kurse liegen nicht mehr im App-Repo.
- Inhalts-Downloads sind je Quelle in der Gesamtgröße und je Datei in der Dauer begrenzt.

### Behoben
- Absturz, wenn ein Inhalts-Update geöffnete Pfade oder Abschnitte entfernt.
- Scheitert die Übernahme mehrerer Quellen, bleiben alle auf dem alten Stand.
- Nicht ladbare Downloads lassen sich in den Einstellungen entfernen.
- `tools/sync-content.sh` behält bei Fehlern den alten Stand und prüft Dateinamen und Version.
- `tools/publish-content.js` bricht ab, wenn in `dist/content` noch ein flacher Stand derselben Quelle liegt.

## [0.3.0] – 2026-11-24

### Hinzugefügt
- Geräte-Piktogramme für Netzwerk-Lektionen (Router, Switch, Patchfeld, Access Point, TI-Konnektor, Kartenterminal und mehr).
- Fragen können ein Geräte-Bild zeigen (`image`), Namenskarten ebenfalls.
- Neuer Lektionsschritt `topology`: Netzplan erkunden und das passende Gerät antippen.
- `minApp` im Manifest: Inhalte, die eine neuere App brauchen, werden nicht geladen.
- Add-ons: Branchen- oder Firmenwissen ergänzt bestehende Lernpfade um eigene Abschnitte. Einschalten in den Einstellungen, Abzeichen mit Herausgeber im Pfad.
- Add-ons können die Marke ihres Herausgebers zeigen (Farbe, Schriftzug, optional Logo).
- Gerätebilder für Radiologie: CT, MRT, Röntgen, Chipkarte, Befundplatz.

### Geändert
- Jeder Abschnitt mit spielbaren Lektionen lässt sich starten, nicht mehr nur O-Klassen. Die Einstufung erscheint nur, wo es eine gibt.
- Session-Farben folgen dem Lernpfad des Abschnitts.
- „Eine Lektion pro Tag“ gilt jetzt auch im Tab „Kurse“, nicht nur auf „Heute“. Gelernte Lektionen lassen sich jederzeit üben.

## [0.2.0] – 2026-11-24

### Geändert
- Lernpfade als Kachelraster mit Illustration, Umfang, Fortschritt und „weiter“-Hinweis.
- Inhaltsformat 2 für Atome: Kernaussage, Status und Herkunft, Abhängigkeiten, Varianten mit stabiler ID und Art, Optionen mit ID (siehe `docs/inhaltsformat.md`).
- Bei falscher Antwort erklärt die App, warum gerade die gewählte Option nicht passt (sofern hinterlegt).
- Transfer-Fragen sind als „abfrage · anwenden“ markiert.
- Datenmodell Schema 2: Antworten speichern die Varianten-ID. Leichte Migration aus Schema 1.

## [0.1.0] – 2026-11-23

### Hinzugefügt
- Native iOS-App in SwiftUI (iOS 17+), Vorlage ist HTML-Prototyp v9.
- Tabs Heute (Git-Graph mit einem Branch pro Lernpfad), Kurse, Gedächtnis (Vergessenskurve, Aktivitätsraster) und Einstellungen.
- Spielbar: O-Klassen Lektion 01 und die Kurs-Einstufung mit 12 Fragen.
- Scheduler R = 0.9^(t/S) mit sechs Stufen. Bewertet wird nur der erste Versuch, falsche Antworten kommen in anderer Variante wieder.
- Lernstand als Event-Log in SwiftData, Sync über CloudKit, versioniertes Schema (`SchemaV1`).
- Inhalte als versionierte Pakete mit Manifest, Prüfskript und Download mit Prüfsummen.
- Name „Packet Loss“, Bitstream-Logo, Wortmarke, IBM Plex Sans und Mono.
- Debug-Menü mit „Tag vorspulen“ und „Zurücksetzen“.
