# Packet Loss

Native iOS-App (SwiftUI, iOS 17+) einer CS-Lern-App: gegen den Paketverlust im Kopf. Vorlage ist der HTML-Prototyp v9. Projekt und Target heißen intern weiter `Kernel`, der angezeigte App-Name ist „Packet Loss“.

## Bauen

```bash
xcodebuild -project Kernel.xcodeproj -scheme Kernel -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd build
```

Alternativ `Kernel.xcodeproj` in Xcode öffnen. Die Dateien unter `Kernel/` werden automatisch eingebunden (synchronisierte Ordner).

## Auf das iPhone bringen

iPhone verbinden und entsperren, dann:

```bash
tools/deploy-device.sh
```

Das Skript baut, signiert, installiert und startet die App (`--help` zeigt alle Optionen). Mit einem kostenlosen Personal Team läuft sie ohne iCloud-Sync unter eigener Bundle-ID und muss nach 7 Tagen erneut installiert werden.

## Arbeitsweise und Versionen

Branches, Commit-Stil, Versionierung von App, Inhalten und Datenmodell sowie der Release-Ablauf stehen in [CONTRIBUTING.md](CONTRIBUTING.md). Änderungen der App stehen in [CHANGELOG.md](CHANGELOG.md).

## Aufbau

- **Inhalte** (`Kernel/Resources/Content.bundle/<quelle>/`):
  - Jede Quelle hat eine `manifest.json` (Lernpfade, Abschnitte, Paketliste) und ein Paket pro Abschnitt. Die App setzt alle Quellen zusammen.
  - Eingecheckt ist nur `sample`, ein kleiner Beispielkurs. Er erscheint, wenn keine andere Quelle da ist.
  - Eigene oder private Inhalte: Repo nach `content-sources/<name>` klonen und `tools/sync-content.sh` ausführen (macht `tools/deploy-device.sh` automatisch). Beide Ordner sind von Git ausgenommen.
  - Je Quelle gewinnt der neuere Stand aus Bundle und Download (`Application Support/Content/<quelle>`).
- **Format:** Atome, Varianten und Fragen sind in [docs/inhaltsformat.md](docs/inhaltsformat.md) beschrieben.
- **Schritttypen einer Lektion:**
  - `check`: Einstufungsfrage, nur als erster Schritt
  - `explore.cardSearch` mit `count`, `sorted` und `target`
  - `explore.doubling`
  - `predict`
  - `name`
  - `topology`: Netzplan zum Antippen, optional mit Frage
  - `sort`: Einträge in die richtige Reihenfolge bringen (ab App 0.5.0)
  - `match`: Paare zuordnen (ab App 0.5.0)
  - `subnet`: Subnetz-Rechner mit Regler, optional mit Frage (ab App 0.5.0)
  - `trace`: einem Paket durch einen Netzplan folgen (ab App 0.5.0)
  - `quiz` mit einer Liste von Atom-IDs

  Unbekannte Typen überspringt die App, damit neue Inhalte ältere App-Versionen nicht brechen. Quellen mit den Typen ab 0.5.0 brauchen `minApp: "0.5.0"`, das prüft der Validator.
- **Prüfen:** `node tools/validate-content.js` kontrolliert Schema, Antwort-Indizes, Code-Referenzen, eindeutige und stabile Atom-IDs und die Regel „Abfragen nur aus dem eigenen Abschnitt“. Der Exit-Code ist 1, sobald es Fehler gibt, das Skript eignet sich also für CI.
- **Veröffentlichen:** `node tools/publish-content.js` prüft die Inhalte, schreibt sha256 und Größe jedes Pakets ins Manifest und legt alles nach `dist/content/<quelle>`. Beispielpakete lehnt es ab. Der Ordner kann auf jeden statischen Host (CDN, R2/S3, GitHub Pages). Das Skript bricht ab, wenn die Manifest-Version nicht steigt oder Atom-IDs verschwinden würden.
- **Download** (`Kernel/Content/ContentUpdater.swift`):
  - Die Basis-URL steht in der Build-Einstellung `CONTENT_BASE_URL`, in Debug `http://localhost:8787/content`, in Release noch leer.
  - Je Quelle liest die App `<basis>/<quelle>/manifest.json`. Welche Quellen ohne vorherigen Inhalt gesucht werden, steht unter `ContentSources` in der Info.plist.
  - Die App prüft beim Aktivieren (alle 6 h, in Debug jede Minute) oder per Knopf in den Einstellungen.
  - Neue Pakete werden gegen sha256 und Größe geprüft, probeweise geladen und erst dann atomar übernommen, während einer Session erst danach. Bei jedem Fehler bleibt der bisherige Inhalt aktiv.
  - Außerhalb von Debug nur https, mit Größenlimits. Weiterleitungen auf andere Hosts nur, wenn sie unter `ContentRedirectHosts` in der Info.plist stehen.
  - **Signatur:** Neben `manifest.json` liegt `manifest.json.sig` (Ed25519). Die App prüft sie gegen den öffentlichen Schlüssel aus der Build-Einstellung `CONTENT_SIGNING_KEY`. In Release ist er gesetzt, in Debug leer (lokale Tests ohne Signatur). Außerhalb von Debug lädt sie ohne gültigen Schlüssel nichts, in Debug ohne Schlüssel auch Unsigniertes.
    - Schlüssel anlegen: `node tools/content-key.js new ~/packetloss-signing.pem`. Der private Schlüssel gehört nicht ins Repo, sondern in einen Passwort-Manager oder als Secret in die CI.
    - Signieren: `node tools/publish-content.js <quelle> --sign=<datei.pem>`, in der CI mit dem PEM-Text in `CONTENT_SIGNING_PRIVATE_KEY`. Prüfen: `node tools/content-key.js verify <ordner> <öffentlicher schlüssel>`.
  - Zum lokalen Testen: `node tools/publish-content.js content-sources/core/content`, dann `cd dist && python3 -m http.server 8787`.
- **Lernstand** (`Kernel/Model/Store.swift`):
  - Jede Antwort ist ein `ReviewEvent`, das nur angehängt wird. Die `Engine` spielt alle Ereignisse ab und berechnet daraus S, den letzten Tag und die Zahl der Wiederholungen pro Atom.
  - `AppState` hält nur Einstellungen und Tageszähler.
- **Sync:** SwiftData mit `cloudKitDatabase: .automatic` (Container `iCloud.de.knappe.kernel`, siehe `Kernel.entitlements`). Ohne iCloud-Konto speichert die App nur lokal. Ändert sich der Store auf einem anderen Gerät, lädt die App die Ereignisse neu.
- **UI** (`Kernel/UI/`): Tabs Heute, Kurse, Gedächtnis und Einstellungen, der Session-Bildschirm und das Theme.

## Scheduler

- R = 0.9^(t/S). Ein Atom ist fällig ab t ≥ round(S).
- Richtig: S × 2,5. Falsch: S × 0,3, mindestens 1.
- Neue Atome: richtig S = 2, nach „Entdecken überspringen“ S = 5, falsch S = 1.
- Einstufung „bekannt“: S = 7, das entspricht Stufe 3.
- Bewertet wird nur der erste Versuch. Falsche Antworten kommen in derselben Session in einer anderen Variante wieder.

## Regeln

- Lektionen eines Abschnitts kommen der Reihe nach. Gesperrt sind nur Lektionen, die noch nicht gebaut sind (ohne Inhalt) oder deren Vorgänger offen ist. Gelernte Lektionen lassen sich jederzeit üben.
- **Tagesbudget für neue Atome:** Standard 12, einstellbar unter Einstellungen → Lernen (6, 12, 20, 30), pro Gerät gespeichert, nicht synchronisiert.
  - „Neu heute“ zählt die Atome, deren erstes Ereignis überhaupt eine Bewertung von heute ist. Einstufung („bekannt“) und Startwerte sind kein neuer Stoff.
  - Neue Atome einer Lektion sind die Atome ihrer quiz-Schritte ohne Lernstand.
  - Startet man eine noch nicht gelernte Lektion, obwohl heute schon Neues dazukam und Neu heute plus die neuen Atome der Lektion das Budget überschreiten, kommt ein Hinweis statt einer Sperre: „Trotzdem weiter“, „Wiederholen“ (nur wenn etwas fällig ist) oder „Später“. Die erste Lektion des Tages und das Üben gelernter Lektionen lösen nie einen Hinweis aus.
  - „Heute“ zeigt dezent „neu heute n/budget“; über dem Budget trägt die nächste Lektion die Notiz „tagesbudget erreicht“ und bleibt antippbar.
- **Demo-Modus** (Einstellungen → Lernen, pro Gerät, Standard aus): kein Tagesbudget, also nie ein Hinweis. Scheduler, Bewertung und Streak bleiben gleich.

## Schrift

Die App nutzt IBM Plex, sobald `IBMPlexSans-*.ttf` und `IBMPlexMono-*.ttf` (Regular, Medium, SemiBold, Bold) unter `Kernel/Resources/Fonts/` liegen. Sie sind eingebunden (Lizenz: SIL OFL, `OFL.txt`). Fehlen sie, nimmt die App SF und SF Mono.

## Debug

Das Käfer-Menü oben rechts und der Abschnitt „debug“ in den Einstellungen bieten „Tag vorspulen“ und „Zurücksetzen“.

## Marke

- `Branding/icon-light.svg` und `Branding/icon-dark.svg`: das App-Icon „Bitstream“. Vier Bits, eins verloren, als gestrichelter Ring.
- `Branding/wordmark.svg`: die Wortmarke „packet l◌ss“ in IBM Plex Mono SemiBold. In der App baut sie die View `Wordmark` in `Theme.swift` nach.
- `Branding/render-icons.swift` rendert die drei 1024er-PNGs (hell, dunkel, getönt) ins `AppIcon`-Set: `swift Branding/render-icons.swift Kernel/Assets.xcassets/AppIcon.appiconset`
