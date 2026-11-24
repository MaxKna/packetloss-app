# Arbeitsweise

## Branches und Pull Requests

- `main` ist immer baubar und wird nur über Pull Requests geändert, auch für Releases.
- Ein Hook sperrt direkte Pushes auf `main`. Einmal pro Klon einrichten: `git config core.hooksPath tools/hooks`.
- Im Repo ist nur „Squash and merge“ erlaubt, gemergte Branches werden automatisch gelöscht.
- Serverseitiger Schutz (Pflicht-PR, grüne CI als Bedingung) braucht bei privaten Repos GitHub Pro. Bis dahin gilt die Regel per Hook und Absprache.
- Jede Änderung bekommt einen eigenen Branch und einen Pull Request nach `main`:
  - `feat/…` neue Funktion, `fix/…` Fehler, `content/…` Inhalte, `chore/…` Werkzeuge und Aufräumen, `release/…` Versionssprung.
- Ein PR enthält eine Art von Änderung. Wegen Squash-Merge wird er ein einziger Commit und lässt sich nur als Ganzes zurücknehmen.
- Ein PR wird gemergt, wenn die CI grün ist (Inhalte prüfen, App bauen). Gemergt wird per „Squash and merge“, der PR-Titel wird zur Commit-Nachricht.

## Commit-Nachrichten

Nach [Conventional Commits](https://www.conventionalcommits.org/de/v1.0.0/), auf Deutsch:

```
feat(heute): Branch-Merge animieren
fix(scheduler): Fälligkeit am Tageswechsel
content(bigo): Lektion 02 „Jeder mit jedem“
chore(ci): Xcode-Version festlegen
```

`feat` erhöht beim nächsten Release die Minor-Version, `fix` die Patch-Version. Brechende Änderungen (`feat!:`) die Major-Version, ab 1.0.

## Drei Versionen

| Was | Wo | Wie erhöhen | Tag |
|---|---|---|---|
| App | `MARKETING_VERSION` und Build-Nummer im Xcode-Projekt | `tools/version.sh bump patch\|minor\|major` | `vX.Y.Z`, beim Merge |
| Inhalte (in ihren eigenen Repos) | `version` in `manifest.json` und in jedem Paket | `node tools/content-version.js bump` | `content-vN`, beim Merge |
| Datenmodell | `SchemaV1`, `SchemaV2` … in `Kernel/Model/Store.swift` | neue `VersionedSchema` plus Stufe im `PacketLossMigrationPlan` | – |

- **App und Inhalte sind unabhängig.** Neue Lektionen brauchen kein App-Update, solange sie nur bekannte Schritttypen nutzen. Neue Schritttypen oder Felder brauchen eine neue App-Version. Ein neues Manifest-`format` nur, wenn ältere Apps die Inhalte gar nicht mehr lesen können. Dann im selben PR auch die App-Version erhöhen.
- **Inhaltsformat:** beschrieben in [docs/inhaltsformat.md](docs/inhaltsformat.md).
- **Atom- und Varianten-IDs sind dauerhaft.** Nie löschen oder umdeuten, der Lernstand hängt an ihnen. Ändert sich die Bedeutung, gibt es eine neue ID. Publish-Skript und CI brechen sonst ab.
- **Entwürfe** (`status: "draft"`, typisch für KI-Vorschläge) lassen CI scheitern. Sie werden im PR kuratiert und dann auf `reviewed` gesetzt.
- **Datenmodell nur additiv** (CloudKit): neue Attribute mit Standardwert, keine Umbenennungen, nichts löschen.
- **CloudKit-Schema:** Vor jedem App-Store- oder TestFlight-Release mit neuem Schema im CloudKit-Dashboard „Deploy Schema Changes“ von Development nach Production ausführen. Sonst können Geräte mit der neuen Version nicht synchronisieren.

## Inhalte

Im App-Repo liegt nur das Beispielpaket; die CI lehnt andere Inhalte ab. Kurse und Add-ons haben eigene Repos mit einer Kopie von `tools/` in fester Version (`tools/APP_VERSION`).

## Release

Releases entstehen beim Merge nach `main`. Der Workflow „Release“ schaut nach jedem Merge, ob die App-Version neu ist (noch kein Tag). Wenn ja, baut er, setzt das Tag und legt das GitHub-Release an.

App, auf einem Branch:

```bash
git switch -c release/v0.2.0
```

```bash
tools/version.sh bump minor
```

```bash
git commit -am "chore(release): v0.2.0" && git push -u origin HEAD && gh pr create --fill
```

Nach dem Merge entstehen Tag `v0.2.0` und das Release mit den Notizen aus dem `CHANGELOG.md`.

Inhalte, im jeweiligen Inhalts-Repo und meist im selben PR wie die Änderung:

```bash
node tools/content-version.js bump
```

Das Skript erhöht nur Pakete, die sich seit dem letzten `content-vN` geändert haben, und zählt im selben Branch nicht doppelt. Beide Versions-Skripte holen vorher die Tags vom Server und brechen ab, wenn der Branch hinter `main` ist. Ist eine Inhalts-Version beim Merge schon vergeben, scheitert der Release-Workflow laut, statt die Inhalte still zu überspringen. Nach dem Merge prüft der Workflow gegen das vorige Inhalts-Release (keine verschwundenen Atom-IDs), baut die Pakete mit Prüfsummen und hängt sie an das Release `content-vN`.

## Lokal prüfen

```bash
node tools/validate-content.js
```

```bash
xcodebuild -project Kernel.xcodeproj -scheme Kernel -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd build
```
