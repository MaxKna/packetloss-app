import Foundation

// Ziehen und Ablegen (ab 0.8.1) in sort, match, fill, sequence und buckets.
// Jede Ablage setzt sich nur aus der vorhandenen Tipp-Logik zusammen, damit es keine zweiten Regeln gibt:
// Ziehen ist eine Abkürzung für eine Folge von Tipps. Gesperrte Elemente (richtig geprüft, fix, gelöst)
// lehnen ab wie beim Tippen.

extension SessionModel {
    /// sort: Eintrag an die Position `to` ziehen, die anderen rücken (Pfeil-Logik Schritt für Schritt)
    func sortDrop(_ item: Int, at to: Int) {
        guard !sortSolved, let from = sortOrder.firstIndex(of: item), sortOrder.indices.contains(to), from != to else { return }
        let by = to > from ? 1 : -1
        for _ in 0..<abs(to - from) { sortMove(item, by: by) }
        // Nach dem Ziehen keine Auswahl mit Pfeilen stehen lassen
        if sortSel == item { sortTap(item) }
    }

    /// match: rechtes Element `r` auf linkes `l` ziehen. Ein bestehendes Paar von `l` oder `r` wird gelöst.
    func matchDrop(_ r: Int, on l: Int) {
        guard !matchSolved, matchRight.contains(r), matchLinks[l] != r else { return }
        if matchLinks[l] != nil { matchTapLeft(l) }   // Paar von l lösen
        if matchSel != l { matchTapLeft(l) }          // l auswählen
        matchTapRight(r)                              // r zuordnen (ein altes Paar von r löst sich dabei)
    }
}

extension FillState {
    /// Kachel auf eine Lücke ziehen: Lücke auswählen und füllen (überschreibt). Kacheln bleiben mehrfach nutzbar.
    mutating func dropTile(_ text: String, on id: String) {
        guard !solved, order.contains(id), marks[id] != true else { return }
        if sel != id { tapBlank(id) }
        tapTile(text)
    }
}

extension BucketsState {
    /// Element in einen Eimer ziehen, aus dem Vorrat oder aus einem anderen Eimer
    mutating func dropItem(_ id: String, on bucket: String) {
        guard !solved, !locked.contains(id), placed[id] != bucket, pool.contains(id) || placed[id] != nil else { return }
        if placed[id] != nil { tapItem(id) }   // erst zurück in den Vorrat
        if sel != id { tapItem(id) }           // auswählen
        tapBucket(bucket)
    }

    /// Element aus einem Eimer zurück in den Vorrat ziehen
    mutating func dropToPool(_ id: String) {
        guard placed[id] != nil else { return }
        tapItem(id)
    }
}

extension SequenceState {
    /// Nicht fixe, gelegte Nachrichten von oben nach unten
    var movable: [String] { slots.compactMap { $0 }.filter { !fixed.contains($0) } }

    /// Nachricht auf Platz `k` ziehen.
    /// Freier Platz: wie Antippen (die Nachricht kommt hinter die gelegten, Plätze bleiben lückenlos).
    /// Belegter Platz: aus dem Vorrat verdrängt sie die Nachricht dort (zurück in den Vorrat);
    /// eine gelegte Nachricht tauscht den Platz mit ihr. Fixe Plätze nehmen nichts an.
    mutating func drop(_ id: String, onSlot k: Int) {
        guard !solved, !fixed.contains(id), slots.indices.contains(k) else { return }
        let fromPool = pool.contains(id)
        guard fromPool || slots.contains(id) else { return }
        var order = movable
        if let target = slots[k] {
            guard !fixed.contains(target), target != id, let t = order.firstIndex(of: target) else { return }
            if let s = order.firstIndex(of: id) { order.swapAt(s, t) } else { order[t] = id }
        } else if fromPool {
            place(id)
            return
        } else {
            order.removeAll { $0 == id }
            order.append(id)
        }
        arrange(order)
    }

    /// Gelegte Nachricht zurück in den Vorrat ziehen (wie Antippen)
    mutating func dropToPool(_ id: String) {
        guard let k = slots.firstIndex(of: id) else { return }
        remove(at: k)
    }

    /// Gelegte Nachrichten in die Reihenfolge `order` bringen, nur mit `remove` und `place`
    private mutating func arrange(_ order: [String]) {
        while let k = slots.indices.last(where: { slots[$0].map { !fixed.contains($0) } ?? false }) { remove(at: k) }
        for id in order { place(id) }
    }
}
