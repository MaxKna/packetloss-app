#!/usr/bin/env python3
"""Erzeugt eine Inhaltsquelle "screens" für Simulator-Screenshots.

Das Beispielpaket hat nur drei Atome; damit Kurse und Gedächtnis so voll aussehen wie mit echten
Inhalten, legt der Screenshot-Workflow diese Quelle als Download in den App-Container.
Texte sind Platzhalter im Stil der echten Inhalte, keine echten Lektionen.

    python3 fixture.py <zielordner>
"""
import json
import os
import sys

PATHS = [
    ("algo", "Algorithmen", "Algo", "algo", "tree", "Vom Suchen und Sortieren bis zu Graphen.",
     ["bigo", "hash", "sort", "graph"]),
    ("web", "Web", "Web", "web", "graph", "Wie Browser und Server miteinander reden.", ["http", "dns"]),
]

SECTIONS = {
    "bigo": ("O-Klassen", "Wie Laufzeit wächst", "Basic", [
        ("Konstant", "Ein Zugriff dauert gleich lang, egal wie groß die Liste ist."),
        ("Linear", "Doppelt so viele Daten, doppelt so viel Arbeit."),
        ("Logarithmisch", "Jeder Schritt halbiert, was noch übrig ist."),
        ("Quadratisch", "Jedes Element wird mit jedem verglichen."),
        ("Schlimmster Fall", "O beschreibt meist den ungünstigsten Fall."),
        ("Konstanten fallen weg", "O(2n) und O(n) sind dieselbe Klasse."),
    ], [("Wie Arbeit wächst", 6), ("Halbieren", 7), ("Verschachtelte Schleifen", 8), ("Klassen vergleichen", 6)]),
    "hash": ("Hash Maps", "Schlüssel und Werte", "Basic", [
        ("Hash-Funktion", "Aus einem Schlüssel wird eine Platznummer."),
        ("Kollision", "Zwei Schlüssel landen auf demselben Platz."),
        ("Mittlerer Zugriff", "Im Mittel findet eine Hash Map einen Wert in O(1)."),
        ("Füllgrad", "Ist die Tabelle zu voll, wird sie vergrößert."),
        ("Schlüssel ohne Reihenfolge", "Eine Hash Map merkt sich keine Reihenfolge."),
    ], [("Fächer mit Nummern", 6), ("Wenn es eng wird", 7), ("Wachsen", 5)]),
    "sort": ("Sortieren", "Ordnung in Listen", "Fortgeschritten", [
        ("Bubble Sort", "Benachbarte Paare tauschen, bis nichts mehr tauscht."),
        ("Merge Sort", "Halbieren, sortieren, zusammenführen."),
        ("Stabil sortieren", "Gleiche Werte behalten ihre Reihenfolge."),
        ("Quick Sort", "Ein Pivot teilt die Liste in kleiner und größer."),
    ], [("Tauschen", 7), ("Teilen und Mischen", 9), ("Das Pivot", 8)]),
    "graph": ("Graphen", "Knoten und Kanten", "Fortgeschritten", [
        ("Knoten und Kanten", "Ein Graph besteht aus Punkten und Verbindungen."),
        ("Breitensuche", "Erst alle Nachbarn, dann deren Nachbarn."),
        ("Tiefensuche", "Einem Weg folgen, bis es nicht weitergeht."),
    ], [("Netze aus Punkten", 6), ("Breit oder tief", 8)]),
    "http": ("HTTP", "Anfrage und Antwort", "Basic", [
        ("Anfrage und Antwort", "Der Browser fragt, der Server antwortet."),
        ("Statuscodes", "Die Zahl sagt, wie es ausgegangen ist."),
        ("Idempotent", "Zweimal senden ändert nichts gegenüber einmal."),
        ("Header", "Zusatzangaben stehen vor dem eigentlichen Inhalt."),
    ], [("Ein Gespräch", 5), ("Was die Zahlen sagen", 6), ("Nochmal senden", 6)]),
    "dns": ("DNS", "Namen zu Adressen", "Basic", [
        ("Namensauflösung", "Aus einem Namen wird eine IP-Adresse."),
        ("Resolver", "Er fragt sich durch, bis er die Antwort hat."),
        ("TTL", "So lange darf eine Antwort zwischengespeichert werden."),
    ], [("Vom Namen zur Adresse", 6), ("Zwischenspeichern", 5)]),
}


def atom_id(sid, k):
    return f"{sid}-{k + 1}"


def atom(sid, k, title, concept):
    return {
        "id": atom_id(sid, k), "rev": 1, "status": "draft", "concept": concept, "title": title, "requires": [],
        "variants": [{
            "id": "a", "kind": "recall", "type": "choice",
            "prompt": f"Was beschreibt „{title}“ am besten?",
            "options": [
                {"id": "a", "text": concept, "correct": True},
                {"id": "b", "text": "Die Anzahl der Zeilen im Programmcode, unabhängig von den Daten",
                 "why": "Es geht darum, wie die Arbeit mit den Daten wächst, nicht um die Länge des Codes."},
                {"id": "c", "text": "Wie schnell der Rechner ist, auf dem das Programm gerade läuft",
                 "why": "Die Hardware ändert nur Konstanten, nicht die Klasse."},
            ],
            "explain": concept,
        }],
    }


def lesson_steps(sid, i, atoms):
    title, concept = atoms[i % len(atoms)]
    steps = []
    if i == 0:
        steps.append({"type": "name", "title": "Die wichtigsten Begriffe",
                      "lead": "Ein paar Wörter, die in diesem Abschnitt ständig vorkommen.",
                      "items": [{"symbol": t.split()[0][:6], "name": t, "desc": c + " Das schauen wir uns gleich genauer an."}
                                for t, c in atoms[:3]]})
    steps.append({"type": "predict", "question": {
        "type": "choice", "prompt": f"Bevor es losgeht: Was vermutest du über „{title}“?",
        "options": [{"id": "a", "text": concept, "correct": True},
                    {"id": "b", "text": "Das spielt in der Praxis keine Rolle", "why": "Doch, gleich siehst du warum."}],
        "explain": concept}})
    quiz = [atom_id(sid, k) for k in range(len(atoms)) if k % max(1, len(atoms) // 2) == i % max(1, len(atoms) // 2)]
    steps.append({"type": "quiz", "atoms": quiz or [atom_id(sid, 0)]})
    return steps


SAMPLE = os.path.join(os.path.dirname(__file__), "..", "..", "Kernel", "Resources", "Content.bundle", "sample")


def main(out):
    out = os.path.join(out, "screens")
    os.makedirs(out, exist_ok=True)
    sections, packs = [], []
    order = [s for p in PATHS for s in p[6]]
    for n, sid in enumerate(order):
        name, sub, level, atoms, lessons = SECTIONS[sid]
        sections.append({
            "id": sid, "name": name, "sub": sub, "level": level, "prereq": [order[n - 1]] if n % 4 else [],
            "art": "tree", "desc": f"{sub}: die Grundlagen in kurzen Lektionen.",
            "learn": [t for t, _ in atoms[:3]],
            "lessons": [{"t": t, "k": "entdecken" if i == 0 else "üben", "min": m} for i, (t, m) in enumerate(lessons)],
        })
        pack = {"section": sid, "version": 1,
                "atoms": [atom(sid, k, t, c) for k, (t, c) in enumerate(atoms)],
                "lessons": [{"index": i, "steps": lesson_steps(sid, i, atoms)} for i in range(len(lessons))]}
        with open(os.path.join(out, f"{sid}.json"), "w") as f:
            json.dump(pack, f, ensure_ascii=False, indent=1)
        packs.append({"section": sid, "file": f"{sid}.json", "version": 1})
    # Der Abschnitt aus dem Beispielpaket bringt je ein Beispiel der neueren Schritttypen mit (Rundgang)
    with open(os.path.join(SAMPLE, "manifest.json")) as f:
        sample = json.load(f)
    for ref in sample["packs"]:
        with open(os.path.join(SAMPLE, ref["file"])) as src, open(os.path.join(out, ref["file"]), "w") as dst:
            dst.write(src.read())
    sections += sample["sections"]
    packs += sample["packs"]
    manifest = {
        "format": 2, "id": "screens", "version": 1,
        "paths": [{"id": i, "name": nm, "short": sh, "color": c, "art": a, "desc": d, "sections": s}
                  for i, nm, sh, c, a, d, s in PATHS] + sample["paths"],
        "sections": sections,
        "langs": sample.get("langs") or [{"id": "py", "name": "Python"}],
        "code": sample.get("code") or {},
        "packs": packs,
    }
    with open(os.path.join(out, "manifest.json"), "w") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main(sys.argv[1])
