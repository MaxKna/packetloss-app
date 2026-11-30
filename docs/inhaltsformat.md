# Inhaltsformat 2

Inhalte kommen aus einer oder mehreren Paketquellen. Eine Quelle ist ein Ordner mit `manifest.json` und einem Paket pro Abschnitt. Die App liest nur `format: 2`.

## Quellen

| Feld im Manifest | Bedeutung |
|---|---|
| `id` | Kennung der Quelle, gleich dem Ordnernamen (`core`, `radiologie` …). |
| `version` | Steigt mit jeder Veröffentlichung, je Quelle unabhängig. |
| `sample` | `true` für Beispielinhalt: nur sichtbar, wenn keine andere Quelle Lernpfade liefert. Darf Entwürfe enthalten, wird nie veröffentlicht. |
| `paths`, `langs`, `code`, `tips` | Dürfen fehlen, etwa bei reinen Add-ons. |

- Pfad-, Abschnitts-, Atom- und Add-on-IDs sind über alle Quellen eindeutig. Bei Konflikten lässt die App die später geladene Quelle weg. Quellen mit Lernpfaden lädt sie zuerst.
- Jeder Abschnitt gehört zu einem Pfad oder Add-on.
- Verweist ein Add-on auf eine andere Quelle, braucht die Prüfung deren IDs: `node tools/validate-content.js --deps=deps/core.json`. Diese Datei schreibt die andere Quelle mit `--exports=exports.json`.

## Atom

Ein Atom ist ein Konzept mit mehreren Fragevarianten. Der Lernstand hängt an der Atom-ID, jede Antwort im Lernverlauf zusätzlich an der Varianten-ID.

```json
{
  "id": "bigo-linear",
  "rev": 2,
  "status": "reviewed",
  "source": "human",
  "concept": "Unsortiert suchen braucht im schlimmsten Fall so viele Schritte, wie es Elemente gibt.",
  "title": "Unsortiert suchen: Schritte wachsen mit n",
  "requires": [],
  "variants": [
    {
      "id": "a", "kind": "recall", "type": "choice", "format": "code",
      "prompt": "Du suchst eine Zahl in 50 unsortierten Karten. Wie viele musst du im schlimmsten Fall aufdecken?",
      "options": [
        { "id": "o1", "text": "1",  "why": "Das wäre der beste Fall." },
        { "id": "o2", "text": "6",  "why": "So wenige reichen nur, wenn die Karten sortiert sind." },
        { "id": "o3", "text": "25", "why": "Das ist der Durchschnitt, nicht der schlimmste Fall." },
        { "id": "o4", "text": "50", "correct": true }
      ],
      "explain": "Unsortiert verrät dir keine Karte etwas über die anderen."
    }
  ]
}
```

| Feld | Pflicht | Bedeutung |
|---|---|---|
| `id` | ja | Stabil, nie löschen oder umdeuten. Neue Bedeutung bedeutet neue ID. |
| `rev` | ja | Steigt bei inhaltlichen Korrekturen am Atom. |
| `status` | ja | `draft` oder `reviewed`. Entwürfe blockieren CI und Veröffentlichung (`--release`), damit nichts Ungeprüftes erscheint. |
| `source` | ja | `ai` oder `human`. |
| `concept` | ja | Ein Satz (mindestens 15 Zeichen): was das Atom lehrt. Daran werden Varianten geprüft. |
| `title` | ja | Kurzer Titel für Gedächtnis und Git-Graph. |
| `requires` | ja | Atome, die vorausgesetzt werden. Keine Kreise. |
| `variants` | ja | Mindestens 2 (Fehler), damit nach einem Fehler anders gefragt werden kann. |

### Variante

| Feld | Pflicht | Bedeutung |
|---|---|---|
| `id` | ja | Stabil innerhalb des Atoms (`a`, `b` …). Nie löschen, höchstens umformulieren. |
| `kind` | ja | `recall` (wiedererkennen) oder `transfer` (anwenden). Unbekannte Werte ignoriert die App. |
| `type` | ja | `choice` (Auswahl) oder `fill` (Lückensatz mit `sentence` und genau einem `___`). |
| `options` | ja | Mindestens 2, jede mit `id` und nicht leerem `text`. Genau eine hat `correct: true`. |
| `options[].why` | nein | Nur an falschen Optionen: warum genau diese Antwort nicht passt. |
| `format` | nein | `code` setzt die Optionen in Mono. |
| `code` | nein | Schlüssel in `manifest.code` für Code pro Sprache. |
| `explain` | empfohlen | Erklärung nach dem Prüfen. |
| `image` | nein | Geräte-Piktogramm über der Frage, z. B. `switch`, `patchpanel`, `konnektor` (Liste in `Kernel/UI/Devices.swift`). `node` ist ein neutraler Knoten für Graphen (ab 0.6.0). |

Vorhersagen, Einstufungsfragen (`check`) und die Kurs-Einstufung (`placement`, zusätzlich mit `lesson`) nutzen dasselbe Fragenformat ohne `id` und `kind`. Die App mischt die Optionen jeder Frage. Der Validator warnt, wenn die richtige Option deutlich länger ist als die falschen: Sie soll sich nicht an der Länge erraten lassen.

## Prüfungen

`node tools/validate-content.js` prüft alle Regeln oben, dazu eindeutige IDs, existierende `requires` ohne Kreise und dass Lektionen nur Atome ihres eigenen Abschnitts abfragen. Mit `--release` (so rufen es CI und `publish-content.js` auf) sind Entwürfe Fehler.

`node tools/publish-content.js` bricht zusätzlich ab, wenn gegenüber dem letzten Release Atom- oder Varianten-IDs verschwinden würden (Exit 1). Ist nur die Version nicht erhöht, endet es mit Exit 2; CI macht daraus einen Hinweis.

## Schritt „topology“

Ein Netzplan zum Antippen. Erst werden die Geräte erkundet, jedes zeigt seine `info`. Danach führt der Knopf „Zur Frage“ optional zu einer Frage, bei der man das passende Gerät antippt. Der Schritt wird nicht bewertet.

```json
{
  "type": "topology",
  "title": "Das Netz einer kleinen Praxis",
  "lead": "Tippe jedes Gerät an.",
  "nodes": [
    { "id": "router", "kind": "router", "label": "Router", "x": 0.5, "y": 0.1, "info": "Verbindet das Praxisnetz mit dem Internet." },
    { "id": "switch", "kind": "switch", "label": "Switch", "x": 0.5, "y": 0.5, "info": "Verbindet die Geräte in der Praxis." }
  ],
  "links": [ { "a": "router", "b": "switch", "label": "LAN" } ],
  "ask": { "prompt": "Über welches Gerät geht jedes Paket ins Internet?", "answer": "router", "explain": "…" },
  "minTaps": 2
}
```

- `x` und `y` liegen relativ zwischen 0 und 1.
- `style` einer Verbindung ist `wifi` (gestrichelt) oder `vpn` (Akzentfarbe).
- `minTaps` (Standard: alle Geräte mit `info`) legt fest, wie viele Geräte angetippt sein müssen.
- In Namenskarten (`name`) kann jeder Eintrag ein `image` statt des Symbols haben.

## Schritte ab App 0.5.0: sort, match, subnet, trace

Vier Erkunden-Schritte zum Ausprobieren. Sie werden nicht bewertet und zählen nicht zum Lernstand, ab Fortgeschritten fallen sie wie `name` und `topology` beim Überspringen weg. Weiter ist erst aktiv, wenn die Aufgabe gelöst ist; falsche Versuche zeigen Hinweise, versuchen darf man beliebig oft.

- Gemeinsame Felder: `type`, `title`, `lead`, optional `note`. Alle außer `subnet` haben ein `explain`, das nach dem Lösen erscheint.
- Ältere Apps überspringen diese Typen. Wer sie nutzt, setzt im Manifest `minApp` auf mindestens `"0.5.0"`, sonst meldet die Prüfung einen Fehler.
- Backticks werden wörtlich angezeigt und sind in `text`, `left`, `right`, `explain`, `prompt` und `lead` verboten. Nur `hops[].text` und `nodes[].info` dürfen sie enthalten.

### Schritt „sort“

Einträge in die richtige Reihenfolge bringen. `items` steht in der **richtigen** Reihenfolge, die App mischt (nie schon richtig). Antippen und mit Pfeilen verschieben (Web zusätzlich Ziehen und Pfeiltasten), „Prüfen“ markiert richtige und falsche Positionen.

```json
{
  "type": "sort",
  "title": "Der Verbindungsaufbau",
  "lead": "Bring die Schritte in die richtige Reihenfolge.",
  "items": [
    { "id": "s1", "text": "Der Client schickt SYN" },
    { "id": "s2", "text": "Der Server antwortet SYN-ACK" },
    { "id": "s3", "text": "Der Client bestätigt mit ACK" }
  ],
  "explain": "Erst danach fließen Daten."
}
```

- 3 bis 7 Einträge, jeder mit `id` und `text`. IDs und Texte sind eindeutig.

### Schritt „match“

Zuordnen. Links stehen die Einträge in fester Reihenfolge, rechts gemischt. Links antippen, dann rechts: Das Paar bekommt eine Farbe und Nummer, erneutes Antippen löst es. „Prüfen“ (wenn alle gepaart sind) löst falsche Paare wieder.

```json
{
  "type": "match",
  "title": "Welcher Dienst, welcher Port?",
  "lead": "Ordne jedem Dienst seinen Port zu.",
  "pairs": [
    { "id": "p1", "left": "Webseite (https)", "right": "443" },
    { "id": "p2", "left": "Namensauflösung (DNS)", "right": "53" }
  ],
  "explain": "Ports sagen, welches Programm auf dem Zielgerät gemeint ist."
}
```

- 2 bis 6 Paare, jedes mit `id`, `left` und `right`. IDs, `left`- und `right`-Texte sind eindeutig.

### Schritt „subnet“

Ein Subnetz-Rechner. Zum eingestellten Präfix zeigt die App die Schreibweise (`192.168.10.0/26`), die Subnetzmaske, die 32 Bits als Balken (Netzteil farbig, Geräteteil grau), Netz- und Broadcast-Adresse, erste und letzte Geräteadresse und die Zahl nutzbarer Adressen (2^(32−p) − 2). `address` wird auf das Netz des Präfixes abgerundet.

```json
{
  "type": "subnet",
  "title": "Die Maske verschieben",
  "lead": "Schieb den Regler und sieh, wie das Netz kleiner wird.",
  "address": "192.168.10.0", "prefix": 24, "min": 16, "max": 30,
  "ask": {
    "prompt": "Stell ein Netz ein, in das genau 62 Geräte passen.",
    "prefix": 26,
    "explain": "/26 hat 64 Adressen, abzüglich Netz- und Broadcast-Adresse bleiben 62."
  }
}
```

- `address` ist eine IPv4-Adresse, `prefix` der Startwert. `min` und `max` (Standard 8 und 30) begrenzen den Regler, es gilt 8 ≤ `min` ≤ `prefix` ≤ `max` ≤ 30. /31 und /32 gibt es nicht.
- Ohne `ask` ist der Schritt gelöst, sobald der Regler einmal bewegt wurde.
- Mit `ask` vergleicht „Prüfen“ das eingestellte Präfix mit `ask.prefix` (zwischen `min` und `max`). Falsch: „Noch nicht: {n} nutzbare Adressen“, richtig: `ask.explain`.

### Schritt „trace“

Einem Paket folgen. `nodes` und `links` sind genau wie bei `topology` (gleiche Prüfung, gleiche Darstellung). Der Knoten des aktuellen Hops und die Verbindung vom vorigen sind hervorgehoben, ein Paket-Punkt springt mit, der Text steht im Info-Panel. „Nächster Schritt“ geht weiter.

```json
{
  "type": "trace",
  "title": "Ein Paket ins Internet",
  "lead": "Folge dem Paket Schritt für Schritt.",
  "nodes": [
    { "id": "pc", "kind": "pc", "label": "PC", "x": 0.15, "y": 0.8 },
    { "id": "switch", "kind": "switch", "label": "Switch", "x": 0.45, "y": 0.8 },
    { "id": "router", "kind": "router", "label": "Router", "x": 0.75, "y": 0.5 },
    { "id": "inet", "kind": "internet", "label": "Internet", "x": 0.75, "y": 0.1 }
  ],
  "links": [ { "a": "pc", "b": "switch" }, { "a": "switch", "b": "router" }, { "a": "router", "b": "inet" } ],
  "hops": [
    { "at": "pc", "text": "Der PC schickt das Paket an sein Gateway." },
    { "at": "switch", "text": "Der Switch leitet es zum Router weiter." },
    { "at": "router", "text": "Der Router tauscht die Absenderadresse (NAT).",
      "ask": { "prompt": "Wohin geht das Paket als Nächstes?", "answer": "inet" } },
    { "at": "inet", "text": "Weitere Router reichen es bis zum Ziel." }
  ],
  "explain": "Auf dem Rückweg geht es dieselbe Strecke zurück."
}
```

- 2 bis 10 `hops`, `at` ist eine Geräte-ID. Aufeinanderfolgende Hops müssen durch eine Verbindung in `links` verbunden sein.
- Hat ein Hop `ask`, muss vor dem Weitergehen das Gerät `ask.answer` angetippt werden.
- Nach dem letzten Hop erscheint `explain`.

## Manifest: minApp

`minApp` (optional, z. B. `"0.3.0"`) nennt die kleinste App-Version, die alle Inhalte darstellt. Wer `sort`, `match`, `subnet` oder `trace` nutzt, braucht mindestens `"0.5.0"`. Die Prüfung gibt es ab App 0.3.0: Solche Apps laden zu neue Inhalte nicht und melden, dass ein Update nötig ist. App 0.2.0 kennt `minApp` nicht und würde die Inhalte laden. Bevor ein öffentlicher Inhalts-Host online geht, muss klar sein, dass 0.2.0 nirgends mehr läuft.

## Add-ons

Add-ons ergänzen einen bestehenden Lernpfad um Abschnitte mit Branchen- oder Firmenwissen, etwa die Telematikinfrastruktur für Arztpraxen. Der Kernkurs bleibt dabei branchenneutral. Die Abschnitte eines Add-ons stehen wie alle anderen in `manifest.sections` und haben eigene Pakete. Das Add-on legt nur fest, in welchen Pfad sie gehören und an welche Stelle.

```json
"addons": [
  {
    "id": "radiologie",
    "name": "Radiologie",
    "publisher": "Beispiel GmbH",
    "desc": "TI, Konnektor und Modalitäten im Netz einer radiologischen Praxis.",
    "path": "netz",
    "sections": [ { "id": "rad-ti", "after": "netz-internet" }, { "id": "rad-modalitaeten", "after": "netz-doku" } ]
  }
]
```

- Eingeschaltet werden Add-ons pro Gerät in den Einstellungen. Ihre Abschnitte erscheinen dann mit einem Abzeichen im Pfad.
- `after` ist ein Abschnitt des ergänzten Pfads. Fehlt es, kommt der Abschnitt ans Ende.
- Ein Add-on-Abschnitt darf in keinem Pfad direkt stehen und nur zu einem Add-on gehören.
- Wiederholungen aus Add-on-Abschnitten bleiben dem Pfad zugeordnet, auch wenn das Add-on später ausgeschaltet wird.
- `brand` (optional) gibt dem Add-on das Aussehen des Herausgebers: `color` und `colorDark` als Hexwert ohne Raute, `wordmark` (sonst `publisher`), `serif` für einen Schriftzug mit Serifen, `logo` als Name eines Bildes im Asset-Katalog. Ohne `brand` gilt die Farbe des Lernpfads.
