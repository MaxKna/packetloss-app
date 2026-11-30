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

## Schritte ab App 0.7.0: fill, bugline, stepper, gitgraph, sequence, estimate

Sechs weitere Erkunden-Schritte. Wie die Schritte ab 0.5.0 werden sie nicht bewertet, fallen ab Fortgeschritten beim Überspringen weg und lassen beliebig viele Versuche zu; „Weiter“ ist erst aktiv, wenn die Aufgabe gelöst ist.

- Gemeinsame Felder: `type`, `title`, `lead`, optional `note`. `explain` ist bei allen sechs Pflicht und erscheint nach dem Lösen.
- **Lösung zeigen:** Nach 2 falschen „Prüfen“ in einem Schritt erscheint neben „Prüfen“ der Knopf „Lösung zeigen“. Er setzt die richtige Lösung ein, zeigt `explain` und macht „Weiter“ aktiv (bei `stepper` je Frame, bei `estimate` stellt er den Regler auf `answer`).
- Ältere Apps überspringen diese Typen. Wer sie nutzt, setzt im Manifest `minApp` auf mindestens `"0.7.0"`, sonst meldet die Prüfung einen Fehler.
- Code (`fill`, `bugline`, `stepper`) erscheint in Mono mit Zeilennummern, ohne Umbruch. `lang` (optional) ist nur ein Etikett und einer von `pseudo`, `py`, `js`, `java`, `ts`, `go`, `cs`, `sql`, `bash`, `ps`, `cmd`, `text`, `yaml`, `http`, `hl7` (`ps` und `cmd` ab App 0.8.0). Ein Schritt hat genau eine Sprache.
- Backticks werden wörtlich angezeigt. Erlaubt sind sie nur in `code`, `commands`, `tiles`, `fix` und in den Werten von `stepper` (`values`, `ask.options`, `ask.answer`). In allen anderen Texten (`title`, `lead`, `note`, `explain`, `hint`, `notes`, `text`, `stack`, `why`, `prompt`, `unit`, `msg`, `label`, `lane`, Branch- und Variablennamen) sind sie ein Fehler.
- Anzahlen und Längen in den Regeln unten gelten einschließlich der Grenzen. Zeilen zählen ab 1, `code` wird an `\n` geteilt.

### Schritt „fill“

Code-Lücke. Die Lücken stehen als `{{id}}` im Code und werden mit Kacheln gefüllt; jede Kachel ist beliebig oft verwendbar. „Prüfen“ markiert richtige Lücken, leert falsche und zeigt deren `hint`.

```json
{
  "type": "fill",
  "title": "Die Abbruchbedingung",
  "lead": "Setz die fehlenden Teile ein.",
  "lang": "py",
  "code": "def fak(n):\n    if n {{a}} 1:\n        return 1\n    return n * fak({{b}})",
  "blanks": [
    { "id": "a", "answer": "<=", "hint": "Auch fak(0) soll enden." },
    { "id": "b", "answer": "n - 1" }
  ],
  "tiles": ["<=", ">=", "n - 1", "n + 1", "n"],
  "explain": "Ohne Abbruch ruft sich fak endlos selbst auf."
}
```

- `code` hat 1 bis 15 Zeilen und 1 bis 5 Lücken. Eine Lücken-id besteht aus a–z und 0–9 und steht genau einmal im Code.
- `blanks` deckt genau die Lücken im Code ab: jede mit `id` und `answer`, `hint` optional. IDs sind eindeutig.
- `tiles` hat 3 bis 8 eindeutige Texte. Jede `answer` ist darunter, mindestens eine Kachel ist keine Antwort.

### Schritt „bugline“

Fehlerzeile finden. Eine Zeile antippen, „Prüfen“. Falsch: der Hinweis aus `notes` oder „Diese Zeile ist in Ordnung.“. Richtig: `fix` als „So stimmt es:“ und `explain`.

```json
{
  "type": "bugline",
  "title": "Wo ist der Fehler?",
  "lead": "Die Schleife soll alle Werte addieren. Tipp die fehlerhafte Zeile an.",
  "lang": "py",
  "code": "summe = 0\nfor i in range(1, len(werte)):\n    summe += werte[i]\nprint(summe)",
  "answer": 2,
  "notes": {
    "1": "Mit 0 anzufangen ist richtig: Noch nichts addiert.",
    "3": "Addieren ist richtig – nur welche i kommen hier an?"
  },
  "fix": "for i in range(len(werte)):",
  "explain": "range(1, …) beginnt bei Index 1, werte[0] fehlt in der Summe."
}
```

- `code` hat 2 bis 15 Zeilen, `answer` ist eine Zeilennummer darin.
- `notes` (optional, sonst Warnung) ordnet Zeilennummern als Text (`"1"`) einen Hinweis zu; jede Nummer liegt im Code.
- `fix` (optional) ist die korrigierte Zeile.

### Schritt „stepper“

Code Schritt für Schritt. Jeder Frame hebt eine Zeile hervor und zeigt die Variablen als Tabelle, geänderte Werte hervorgehoben. „Zurück“ und „Nächster Schritt“ blättern. Ein Frame mit `ask` zeigt den Wert als „?“ mit Optionen; weiter geht es erst nach der richtigen Wahl.

```json
{
  "type": "stepper",
  "title": "Die Summe wächst",
  "lead": "Geh den Code Zeile für Zeile durch.",
  "lang": "py",
  "code": "summe = 0\nfor x in [3, 5, 2]:\n    summe += x",
  "vars": ["x", "summe"],
  "frames": [
    { "line": 1, "values": { "x": "–", "summe": "0" }, "text": "summe beginnt bei 0." },
    { "line": 3, "values": { "x": "3", "summe": "3" } },
    { "line": 3, "values": { "x": "5", "summe": "8" },
      "ask": { "var": "summe", "options": ["5", "8", "15"], "answer": "8" } },
    { "line": 3, "values": { "x": "2", "summe": "10" },
      "ask": { "var": "summe", "options": ["2", "10", "12"], "answer": "10", "why": "8 + 2 = 10" } }
  ],
  "explain": "Die Variable trägt das Zwischenergebnis von Runde zu Runde."
}
```

- `code` ist optional (ohne Code nur die Tabelle, etwa für eine Warteschlange) und hat dann 1 bis 15 Zeilen. Mit Code braucht jeder Frame `line` (eine Zeile des Codes), ohne Code ist `line` ein Fehler.
- `vars` hat 1 bis 5 eindeutige Namen. `frames` hat 2 bis 12 Einträge.
- `values` hat in jedem Frame genau die Schlüssel aus `vars`, jeder Wert ist Text („–“ für noch nicht belegt).
- `text` (Kommentar) und `stack` (Liste von Texten, oberstes zuletzt) sind optional.
- Mindestens ein Frame hat `ask`: `var` steht in `vars`, `options` hat 2 bis 4 eindeutige Texte, `answer` steht unter `options` und ist gleich `values[var]` desselben Frames. `why` ist optional.

### Schritt „gitgraph“

Ein Git-Graph vor und nach Befehlen. Mit `options` ist es eine Vorhersage: Jede Option ist ein kleiner Graph als Karte, „Prüfen“ zeigt bei falscher Wahl deren `why`. Ohne `options` zeigt der Knopf „Ausführen“ den Graphen `after`.

```json
{
  "type": "gitgraph",
  "title": "Was macht der Merge?",
  "lead": "Du stehst auf main und mergst feature.",
  "before": {
    "commits": [
      { "id": "A", "lane": "main" },
      { "id": "B", "lane": "main", "parents": ["A"] },
      { "id": "C", "lane": "feature", "parents": ["A"], "msg": "Login-Seite" }
    ],
    "refs": { "main": "B", "feature": "C" },
    "head": "main"
  },
  "commands": ["git merge feature"],
  "options": [
    {
      "id": "o1",
      "graph": {
        "commits": [
          { "id": "A", "lane": "main" },
          { "id": "B", "lane": "main", "parents": ["A"] },
          { "id": "C", "lane": "feature", "parents": ["A"], "msg": "Login-Seite" },
          { "id": "M", "lane": "main", "parents": ["B", "C"] }
        ],
        "refs": { "main": "M", "feature": "C" },
        "head": "main"
      }
    },
    {
      "id": "o2",
      "graph": {
        "commits": [
          { "id": "A", "lane": "main" },
          { "id": "B", "lane": "main", "parents": ["A"] },
          { "id": "C'", "lane": "main", "parents": ["B"], "msg": "Login-Seite" }
        ],
        "refs": { "main": "C'", "feature": "C'" },
        "head": "main"
      },
      "why": "So sähe ein Rebase aus, nicht ein Merge."
    }
  ],
  "answer": "o1",
  "explain": "Der Merge-Commit M hat zwei Eltern: B und C."
}
```

- Ein Graph hat `commits` in zeitlicher Reihenfolge, 1 bis 10. Jeder Commit hat eine eindeutige `id` mit höchstens 4 Zeichen (`A`, `C'`, `M`) und eine `lane` (Spur, von oben nach unten in Reihenfolge des ersten Auftretens). `parents` hat 0 bis 2 verschiedene ids von Commits, die vorher stehen. `msg` (optional) hat höchstens 20 Zeichen.
- `refs` (optional) ordnet Branch-Namen einen vorhandenen Commit zu. `head` ist Pflicht: ein Branch aus `refs` oder eine Commit-id (detached).
- `commands` hat 1 bis 4 Zeilen, angezeigt mit „$ “ davor.
- Mit `options`: 2 bis 4, jede mit eindeutiger `id` und gültigem `graph`. `answer` ist eine dieser ids. `why` gehört nur an falsche Optionen (Fehler an der richtigen, Warnung, wenn es an einer falschen fehlt). `after` gibt es dann nicht.
- Ohne `options`: `after` (ein gültiger Graph) ist Pflicht, `answer` gibt es dann nicht.

### Schritt „sequence“

Ablaufdiagramm. Akteure stehen oben mit Lebenslinien, Nachrichten werden aus einem gemischten Vorrat auf die Plätze von oben nach unten gelegt. „Prüfen“ (wenn alle liegen) schickt ab der ersten falschen Position alle nicht fixen Nachrichten zurück in den Vorrat.

```json
{
  "type": "sequence",
  "title": "Der TLS-Handshake",
  "lead": "Leg die Nachrichten in die richtige Reihenfolge.",
  "actors": [ { "id": "c", "label": "Browser" }, { "id": "s", "label": "Server" } ],
  "messages": [
    { "id": "m1", "from": "c", "to": "s", "text": "ClientHello" },
    { "id": "m2", "from": "s", "to": "c", "text": "ServerHello + Zertifikat" },
    { "id": "m3", "from": "c", "to": "s", "text": "Finished" }
  ],
  "fixed": ["m1"],
  "explain": "Erst nach dem Austausch ist die Verbindung verschlüsselt."
}
```

- `actors` hat 2 bis 4 Einträge mit eindeutiger `id` und `label` (höchstens 14 Zeichen).
- `messages` hat 3 bis 8 Einträge in der **richtigen** Reihenfolge, mit eindeutiger `id`. `from` und `to` sind verschiedene, vorhandene Akteure, `text` hat höchstens 40 Zeichen.
- `fixed` (optional) nennt Nachrichten, die von Anfang an an ihrer richtigen Stelle stehen: vorhandene, verschiedene ids, aber nicht alle.

### Schritt „estimate“

Schätzen mit einem Regler. „Prüfen“: im Toleranzfenster richtig (mit der genauen `answer`), sonst „Zu hoch“ oder „Zu niedrig“.

```json
{
  "type": "estimate",
  "title": "Wie oft halbieren?",
  "lead": "Binäre Suche in einer sortierten Liste mit 1 000 000 Einträgen.",
  "prompt": "Wie viele Vergleiche braucht sie höchstens?",
  "min": 1, "max": 1000000, "scale": "log", "unit": "Vergleiche",
  "answer": 20, "tolerance": { "factor": 1.5 },
  "explain": "2^20 ≈ 1 Million: nach 20 Halbierungen bleibt ein Eintrag."
}
```

- `scale` ist `lin` (Standard) oder `log`; bei `log` ist `min` größer als 0. `min`, `max` und `answer` sind Zahlen mit `min` < `answer` < `max`. `prompt` und `unit` sind optional.
- `tolerance` hat genau eins von `abs` (Zahl ≥ 0, richtig ist |Wert − answer| ≤ abs) und `factor` (größer als 1, richtig ist answer/factor ≤ Wert ≤ answer·factor).
- Das Toleranzfenster deckt höchstens ein Drittel des Reglerwegs ab. Gemessen wird auf der Skala des Reglers (bei `log` mit Logarithmen), und zwar nur der Teil des Fensters, der zwischen `min` und `max` liegt – Werte außerhalb kann der Regler nicht erreichen.
- `start` (optional, sonst Mitte) liegt zwischen `min` und `max`. `step` (optional, größer als 0, Standard 1) gibt es nur bei `lin`; `log` rastet auf 2 gültige Ziffern. `decimals` ist 0, 1 oder 2 (Standard 0).

## Schritte ab App 0.8.0: buckets, terminal, packet, sim

Vier weitere Erkunden-Schritte. Sie verhalten sich wie die Schritte ab 0.7.0: nicht bewertet, ab Fortgeschritten beim Überspringen weg, beliebig viele Versuche, „Weiter“ erst, wenn gelöst.

- Gemeinsame Felder: `type`, `title`, `lead`, optional `note`. `explain` ist Pflicht und erscheint nach dem Lösen.
- **Lösung zeigen:** nach 2 Fehlversuchen, bei `terminal` je Turn, bei `packet` je Frage. Er setzt die Lösung ein und zeigt `explain` bzw. `why`.
- Ältere Apps überspringen diese Typen. Wer sie nutzt, setzt im Manifest `minApp` auf mindestens `"0.8.0"`, sonst meldet die Prüfung einen Fehler.
- `lang` (optional, bei `terminal`) ist einer der Werte aus dem Abschnitt zu 0.7.0, dazu `ps` (PowerShell) und `cmd` (Windows-Eingabeaufforderung). Auch ein 0.7.0-Schritt mit `ps` oder `cmd` braucht `minApp` 0.8.0.
- Backticks sind nur in `cmd`, `out` (bei `terminal`) und `value` (bei `packet`) erlaubt, in allen anderen Texten ein Fehler.
- Anzahlen und Längen gelten einschließlich der Grenzen. Optionale Texte dürfen fehlen, aber nicht leer sein.

### Schritt „buckets“

In Kategorien sortieren. Kachel antippen, dann Eimer antippen; „Prüfen“ (wenn alles einsortiert ist) lässt richtige mit ✓ liegen und schickt falsche mit ✗ und ihrem `why` zurück in den Vorrat. Ein „Prüfen“ mit mindestens einem Fehler zählt als ein Fehlversuch.

```json
{
  "type": "buckets",
  "title": "TCP oder UDP?",
  "lead": "Welches Protokoll passt zu welcher Anwendung?",
  "buckets": [ { "id": "tcp", "label": "TCP" }, { "id": "udp", "label": "UDP" } ],
  "items": [
    { "id": "i1", "text": "Videotelefonie", "bucket": "udp", "why": "Ein verspätetes Bild nützt nichts mehr – lieber weiter." },
    { "id": "i2", "text": "Datei herunterladen", "bucket": "tcp", "why": "Jedes Byte muss ankommen." },
    { "id": "i3", "text": "Webseite laden", "bucket": "tcp" },
    { "id": "i4", "text": "DNS-Anfrage", "bucket": "udp" }
  ],
  "explain": "TCP garantiert Vollständigkeit, UDP ist schneller und verzeiht Verluste."
}
```

- `buckets` hat 2 bis 4 Eimer mit eindeutiger `id` und `label` (höchstens 24 Zeichen).
- `items` hat 4 bis 10 Elemente mit eindeutiger `id`, `text` (höchstens 60 Zeichen) und `bucket` (ein vorhandener Eimer). `why` ist optional (sonst „Gehört woanders hin.“).
- Jeder Eimer bekommt mindestens ein Element. Liegen mehr als 70 % der Elemente in einem Eimer, warnt die Prüfung: Dann lässt sich zu leicht raten.

### Schritt „terminal“

Mini-Terminal. Je Turn eine Aufgabe und 2 bis 4 Befehle; antippen heißt ausführen. Der richtige Befehl wandert mit Ausgabe in den Verlauf, ein falscher zeigt seine Ausgabe mit ✗ und `why` (sonst „Hilft hier nicht weiter.“) und ist danach ausgegraut.

```json
{
  "type": "terminal",
  "title": "Ist der Server erreichbar?",
  "lead": "Untersuch das Problem Befehl für Befehl.",
  "lang": "bash",
  "prompt": "pc:~$",
  "intro": "Die Webseite intern.example lädt nicht.",
  "turns": [
    {
      "task": "Bekommt der Name überhaupt eine Adresse?",
      "options": [
        { "cmd": "dig +short intern.example", "out": "10.0.0.5", "ok": true },
        { "cmd": "ping -c 2 intern.example", "out": "64 bytes from 10.0.0.5: icmp_seq=1 ttl=63 time=0.8 ms", "why": "Klappt auch, prüft aber gleich zwei Dinge auf einmal." },
        { "cmd": "ip addr", "out": "2: eth0: … inet 10.0.0.20/24", "why": "Zeigt nur die eigene Adresse." }
      ],
      "after": "DNS funktioniert: 10.0.0.5."
    },
    {
      "task": "Läuft der Webserver auf Port 443?",
      "options": [
        { "cmd": "nc -zv 10.0.0.5 443", "out": "nc: connect to 10.0.0.5 port 443 (tcp) failed: Connection refused", "ok": true },
        { "cmd": "traceroute 10.0.0.5", "out": " 1  10.0.0.5  0.512 ms", "why": "Zeigt den Weg, nicht den Dienst." }
      ]
    }
  ],
  "explain": "Schicht für Schicht: Name → Erreichbarkeit → Dienst."
}
```

- `prompt` (optional, Standard `$`) steht vor jedem Befehl im Verlauf. `intro` (optional) steht über dem Terminal.
- `turns` hat 1 bis 5 Einträge. Jeder hat `task` (Pflicht), `after` (optional, erscheint im Verlauf als Kommentar mit `#`) und `options`.
- `options` hat 2 bis 4 Befehle. `cmd` ist im Turn eindeutig, eine Zeile, höchstens 70 Zeichen. `out` ist Pflicht und hat höchstens 15 Zeilen, darf aber leer sein (`""`). **Genau eine** Option hat `"ok": true`.
- Falsche Optionen sollten ein `why` haben, sonst warnt die Prüfung.
- Ausgaben sind realistisch (echt ausgeführt oder aus der Doku), Adressen aus den Doku-Bereichen (RFC 5737, RFC 3849, `example`), keine echten Namen oder Pfade.

### Schritt „packet“

Paket zerlegen. Die Felder eines Kopfes liegen in einem Raster; je Frage tippt man das passende Feld an. Richtig: Feld bleibt mit ✓ markiert, `why`, nächste Frage. Falsch: „Das ist {label}.“ und dessen `note`.

```json
{
  "type": "packet",
  "title": "Der IPv4-Kopf",
  "lead": "Jede Zeile sind 32 Bit.",
  "name": "IPv4-Header",
  "width": 32,
  "unit": "Bit",
  "fields": [
    { "id": "ver", "label": "Version", "span": 4, "value": "4" },
    { "id": "ihl", "label": "IHL", "span": 4, "value": "5" },
    { "id": "tos", "label": "DSCP/ECN", "span": 8 },
    { "id": "len", "label": "Gesamtlänge", "span": 16, "value": "60" },
    { "id": "ttl", "label": "TTL", "span": 8, "value": "64", "note": "Time to Live: jeder Router zieht 1 ab." },
    { "id": "proto", "label": "Protokoll", "span": 8, "value": "6" },
    { "id": "chk", "label": "Prüfsumme", "span": 16 },
    { "id": "src", "label": "Quelladresse", "span": 32, "value": "192.0.2.10" }
  ],
  "asks": [
    { "q": "Welches Feld verhindert, dass ein Paket ewig im Kreis läuft?", "answer": "ttl", "why": "Bei 0 wird das Paket verworfen." },
    { "q": "Wo steht, wer das Paket geschickt hat?", "answer": "src" }
  ],
  "hide": false,
  "explain": "Router lesen nur den Kopf – die Nutzdaten bleiben unberührt."
}
```

- `width` ist eine ganze Zahl von 1 bis 32 (Spalten je Zeile). `fields` hat 2 bis 24 Felder in Reihenfolge von links oben, mit eindeutiger `id`, `label` (höchstens 24 Zeichen) und `span` (ganze Zahl ≥ 1).
- **Raster-Regel:** Ein Feld passt entweder in den Rest seiner Zeile oder beginnt am Zeilenanfang und belegt ganze Zeilen (`span` ist ein Vielfaches von `width`, etwa 128 für eine IPv6-Adresse bei `width` 32). Im Beispiel füllen `ttl`, `proto` und `chk` die zweite Zeile; ohne `proto` und `chk` würde `src` in Spalte 8 beginnen und wäre ein Fehler. Das Raster muss hinten nicht voll sein.
- `value` (optional, höchstens 40 Zeichen) erscheint in Mono im Feld. `note` (optional) erscheint, wenn das Feld falsch angetippt wird.
- `unit` (optional, höchstens 10 Zeichen, etwa `Bit` oder `Byte`) zeigt ein Lineal über dem Raster. Ohne `unit` kein Lineal, etwa für Text-Formate wie HTTP oder HL7. `name` (optional) ist die Überschrift.
- `hide: true` zeigt die `label` erst, wenn das Feld richtig angetippt wurde (für Profi).
- `asks` hat 1 bis 6 Fragen mit `q`, `answer` (eine Feld-`id`) und optional `why`.

### Schritt „sim“

Simulation. Ein Regler mit Rasten schaltet zwischen vorberechneten Zuständen; je Zustand zeigen die Metriken ihren Wert, bei `max` mit Balken. Darunter steht eine Frage, „Prüfen“ geht jederzeit.

```json
{
  "type": "sim",
  "title": "Wenn Pakete verloren gehen",
  "lead": "Dreh am Paketverlust und beobachte TCP.",
  "control": { "label": "Paketverlust", "unit": "%", "values": ["0", "0,1", "1", "2", "5"], "start": 0 },
  "metrics": [
    { "id": "tp", "label": "Durchsatz", "unit": "Mbit/s", "max": 100 },
    { "id": "rt", "label": "Wiederholungen", "unit": "pro s" }
  ],
  "states": [
    { "values": { "tp": 94, "rt": 0 }, "text": "Volle Leitung." },
    { "values": { "tp": 60, "rt": 9 } },
    { "values": { "tp": 22, "rt": 85 }, "text": "Jeder Verlust halbiert das Sendefenster." },
    { "values": { "tp": 14, "rt": 160 } },
    { "values": { "tp": 6, "rt": 380 } }
  ],
  "ask": { "q": "Ab welchem Verlust bleibt weniger als ein Viertel des Durchsatzes?", "pick": ["1", "2", "5"], "why": "Schon 1 % drückt TCP auf etwa ein Fünftel." },
  "explain": "TCP deutet Verlust als Stau und bremst – deshalb wirkt wenig Verlust so stark."
}
```

- `control`: `label` (höchstens 24 Zeichen), `unit` optional, `values` 2 bis 12 eindeutige Beschriftungen (Text, etwa `"0,1"`), `start` optional (Index in `values`, Standard 0).
- `metrics` hat 1 bis 4 Einträge mit eindeutiger `id`, `label` (höchstens 24 Zeichen), `unit` optional und `max` optional (Zahl größer als 0, dann mit Balken).
- `states` hat genau so viele Einträge wie `control.values`. Jeder hat `values` mit genau den Metrik-ids: bei Metriken mit `max` eine Zahl, sonst Zahl oder Text. `text` ist optional. Hat eine Metrik weder `max` noch irgendwo eine Zahl, warnt die Prüfung.
- `ask` ist Pflicht und hat `q`, optional `why` und **genau eins** von
  - `options` (2 bis 4 eindeutige Texte) mit `answer` (einer davon): Auswahl wie bei `predict`;
  - `pick`: nicht leere Liste von Werten aus `control.values`, aber nicht alle. „Prüfen“ wertet die aktuelle Reglerstellung. `answer` gibt es hier nicht.
- Zahlen in `states` sind nachvollziehbar (Formel, Messung oder Quelle) und gerundet, keine Scheingenauigkeit.

## Manifest: minApp

`minApp` (optional, z. B. `"0.3.0"`) nennt die kleinste App-Version, die alle Inhalte darstellt. Wer `sort`, `match`, `subnet` oder `trace` nutzt, braucht mindestens `"0.5.0"`. Wer `fill`, `bugline`, `stepper`, `gitgraph`, `sequence` oder `estimate` nutzt, braucht mindestens `"0.7.0"`. Wer `buckets`, `terminal`, `packet` oder `sim` nutzt, braucht mindestens `"0.8.0"`. Die Prüfung gibt es ab App 0.3.0: Solche Apps laden zu neue Inhalte nicht und melden, dass ein Update nötig ist. App 0.2.0 kennt `minApp` nicht und würde die Inhalte laden. Bevor ein öffentlicher Inhalts-Host online geht, muss klar sein, dass 0.2.0 nirgends mehr läuft.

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
