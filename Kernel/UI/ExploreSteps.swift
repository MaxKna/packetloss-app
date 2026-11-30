import SwiftUI

// Erkunden-Schritte ab 0.5.0: sort, match, subnet, trace. Nicht bewertet, beliebig viele Versuche;
// „Weiter“ (im Fuß, SessionView) wird erst aktiv, wenn die Aufgabe gelöst ist.

/// Kopf wie bei den anderen Erkunden-Schritten
struct StepHeader: View {
    let tag: String
    let step: LessonStep
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Tag2(text: tag, color: color)
            if let t = step.title { H2(t) }
            if let l = step.lead { Text(l).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// Hinweis nach einem Fehlversuch
struct MissPanel: View {
    let text: String
    var body: some View {
        Text(text).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.badSoft, in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: Reihenfolge

/// Schritt „sort“: Eintrag antippen, mit den Pfeilen verschieben, dann prüfen.
struct SortStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color
    @Environment(DragDrop.self) private var dnd

    private var items: [LessonStep.SortItem] { step.sortItems ?? [] }

    var body: some View {
        StepHeader(tag: "Entdecken · Reihenfolge", step: step, color: color)
        Text((S.sortSolved ? "Richtige Reihenfolge" : "Tippe einen Schritt an und verschieb ihn mit den Pfeilen oder halte und zieh ihn").sentenceCased)
            .font(.ui(.footnote)).foregroundStyle(K.muted)
        VStack(spacing: 8) {
            ForEach(Array(S.sortOrder.enumerated()), id: \.element) { pos, item in
                row(pos: pos, item: item)
            }
        }
        if let marks = S.sortMarks, !S.sortSolved {
            let n = marks.filter { $0 }.count
            MissPanel(text: "\(n) von \(marks.count) stehen an der richtigen Stelle. Verschieb die markierten und prüf noch einmal.")
        }
        if let note = step.note { Note(text: note) }
    }

    func row(pos: Int, item: Int) -> some View {
        let selected = S.sortSel == item
        let mark = S.sortMarks?[safe: pos]
        let right = mark == true, wrong = mark == false
        let last = S.sortOrder.count - 1
        return HStack(spacing: 10) {
            Button {
                guard dnd.tapAllowed else { return }
                Haptic.tap()
                withAnimation(.easeOut(duration: 0.15)) { S.sortTap(item) }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(pos + 1)").font(.code(.callout, .medium)).foregroundStyle(right ? K.ok : wrong ? K.bad : K.muted)
                        .monospacedDigit().frame(width: 18, alignment: .leading)
                    Text(items[safe: item]?.text ?? "").font(.ui(.body)).foregroundStyle(K.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if right { Text("✓").font(.code(.callout, .semibold)).foregroundStyle(K.ok) }
                    if wrong { Text("✗").font(.code(.callout, .semibold)).foregroundStyle(K.bad) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(!S.sortSolved)
            .accessibilityLabel("Position \(pos + 1): \(items[safe: item]?.text ?? "")")
            .accessibilityValue(right ? "richtig" : wrong ? "falsch" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
            if selected && !S.sortSolved {
                arrow("chevron.up", "Nach oben", enabled: pos > 0) { S.sortMove(item, by: -1) }
                arrow("chevron.down", "Nach unten", enabled: pos < last) { S.sortMove(item, by: 1) }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(right ? K.okSoft : wrong ? K.badSoft : K.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(right ? K.ok : wrong ? K.bad : selected ? K.ink : K.line2, lineWidth: right || wrong || selected ? 2 : 1)
        )
        // Ziehen: auf einen anderen Eintrag ablegen, dieser Eintrag kommt an dessen Position
        .dropTarget("sort:\(item)", color: color) { src in !S.sortSolved && src != "sort:\(item)" && src.hasPrefix("sort:") }
        .dragSource("sort:\(item)", label: items[safe: item]?.text ?? "", enabled: !S.sortSolved) { target in
            guard let t = Int(target.dropFirst(5)), let to = S.sortOrder.firstIndex(of: t) else { return }
            S.sortDrop(item, at: to)
        }
    }

    func arrow(_ icon: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.2)) { action() }
        } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(enabled ? K.ink : K.faint)
                .frame(width: 36, height: 32)
                .background(K.sunk, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

// MARK: Zuordnen

/// Schritt „match“: links antippen, dann rechts. Erneutes Antippen löst ein Paar.
struct MatchStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color
    @Environment(DragDrop.self) private var dnd

    private var pairs: [LessonStep.Pair] { step.pairs ?? [] }

    /// Nummer eines gebildeten Paars: Position des linken Eintrags
    private func number(left l: Int) -> Int? { S.matchLinks[l] != nil ? l + 1 : nil }
    private func number(right r: Int) -> Int? { S.matchLinks.first { $0.value == r }.map { $0.key + 1 } }

    var body: some View {
        StepHeader(tag: "Entdecken · Zuordnen", step: step, color: color)
        Text((S.matchSolved ? "Alle Paare stimmen" : S.matchSel != nil ? "Jetzt rechts das Passende antippen" : "Tippe links an, dann rechts, oder zieh rechts nach links").sentenceCased)
            .font(.ui(.footnote)).foregroundStyle(K.muted)
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 8) {
                ForEach(pairs.indices, id: \.self) { l in
                    cell(pairs[l].left, number: number(left: l), selected: S.matchSel == l, wrong: S.matchWrong.contains(l)) {
                        S.matchTapLeft(l)
                    }
                    .dropTarget("left:\(l)", color: color) { src in !S.matchSolved && src.hasPrefix("right:") }
                }
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 8) {
                ForEach(S.matchRight, id: \.self) { r in
                    cell(pairs[safe: r]?.right ?? "", number: number(right: r), selected: false, wrong: false) {
                        S.matchTapRight(r)
                    }
                    .dragSource("right:\(r)", label: pairs[safe: r]?.right ?? "", enabled: !S.matchSolved) { target in
                        guard let l = Int(target.dropFirst(5)) else { return }
                        S.matchDrop(r, on: l)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        if !S.matchWrong.isEmpty && !S.matchSolved {
            let n = pairs.count - S.matchWrong.count
            MissPanel(text: "\(n) von \(pairs.count) Paaren stimmen. Die falschen sind gelöst und markiert, ordne sie neu zu.")
        }
        if let note = step.note { Note(text: note) }
    }

    func cell(_ text: String, number: Int?, selected: Bool, wrong: Bool, action: @escaping () -> Void) -> some View {
        let paired = number != nil
        let done = S.matchSolved
        return Button {
            guard dnd.tapAllowed else { return }
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.15)) { action() }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(text).font(.ui(.body)).foregroundStyle(K.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let number {
                    Text("\(number)").font(.code(.footnote, .semibold)).foregroundStyle(K.surface)
                        .monospacedDigit()
                        .frame(minWidth: 20, minHeight: 20)
                        .background(done ? K.ok : color, in: Circle())
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(done ? K.okSoft : paired ? color.opacity(0.12) : wrong ? K.badSoft : K.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(done ? K.ok : selected ? K.ink : wrong ? K.bad : paired ? color : K.line2,
                                  lineWidth: selected || wrong || paired || done ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!done)
        .accessibilityLabel(text)
        .accessibilityValue(number.map { "Paar \($0)" } ?? (wrong ? "falsch zugeordnet" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Subnetz

/// Schritt „subnet“: Präfix per Regler oder +/− verschieben, Netz und Adressen ablesen, optional eine Frage.
struct SubnetStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    var body: some View {
        let range = SessionModel.subnetRange(step)
        StepHeader(tag: "Entdecken · Subnetz", step: step, color: color)
        if let net = Subnet(address: step.address ?? "", prefix: S.subPrefix) {
            VStack(alignment: .leading, spacing: 14) {
                Text(net.notation).font(.mono(24, .medium)).monospacedDigit()
                    .contentTransition(.numericText())
                    .accessibilityLabel("Netz \(net.notation)")
                bits(net)
                controls(range)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))

            VStack(spacing: 0) {
                infoRow("Subnetzmaske", net.maskText)
                Hairline()
                infoRow("Netzadresse", Subnet.text(net.network))
                Hairline()
                infoRow("Broadcast", Subnet.text(net.broadcast))
                Hairline()
                infoRow("Erstes Gerät", Subnet.text(net.firstHost))
                Hairline()
                infoRow("Letztes Gerät", Subnet.text(net.lastHost))
                Hairline()
                infoRow("Nutzbare Adressen", Fmt.int(net.usable), strong: true)
            }
            .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
        }
        if let ask = step.subnetAsk {
            if S.subSolved {
                VStack(alignment: .leading, spacing: 6) {
                    Text("✓ richtig · /\(ask.prefix)").font(.code(.callout, .semibold)).foregroundStyle(K.ok)
                    if let e = ask.explain { FbText(e) }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(K.okSoft, in: RoundedRectangle(cornerRadius: 10))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Frage").font(.ui(.footnote)).foregroundStyle(color)
                    Text(ask.prompt).font(.ui(.headline, .semibold)).fixedSize(horizontal: false, vertical: true)
                    Text("Stell das Präfix ein und tippe auf „Prüfen“.").font(.ui(.callout)).foregroundStyle(K.muted)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
                if let miss = S.subMiss { MissPanel(text: "Noch nicht: \(Fmt.int(miss)) nutzbare Adressen") }
            }
        }
        if let note = step.note { Note(text: note) }
    }

    /// 32 Bits der Netzadresse in vier Oktetten: Netzteil farbig, Geräteteil grau
    func bits(_ net: Subnet) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                ForEach(0..<4, id: \.self) { o in
                    HStack(spacing: 1.5) {
                        ForEach(0..<8, id: \.self) { k in
                            let i = o * 8 + k
                            let isNet = i < net.prefix
                            Text(net.bit(i) ? "1" : "0")
                                .font(.diagram(11.5, .medium))
                                .foregroundStyle(isNet ? K.surface : K.muted)
                                .frame(maxWidth: .infinity, minHeight: 22)
                                .background(isNet ? color : K.sunk, in: RoundedRectangle(cornerRadius: 2.5))
                        }
                    }
                }
            }
            HStack {
                Text("\(net.prefix) bit netz").foregroundStyle(color)
                Spacer()
                Text("\(32 - net.prefix) bit geräte").foregroundStyle(K.muted)
            }
            .font(.code(.footnote))
        }
        .accessibilityElement()
        .accessibilityLabel("\(net.prefix) Bit Netzteil, \(32 - net.prefix) Bit Geräteteil")
    }

    @ViewBuilder func controls(_ range: ClosedRange<Int>) -> some View {
        HStack(spacing: 10) {
            stepButton("minus", "Präfix kleiner", enabled: S.subPrefix > range.lowerBound) { S.setPrefix(S.subPrefix - 1, in: step) }
            if range.upperBound > range.lowerBound {
                Slider(value: Binding(get: { Double(S.subPrefix) }, set: { S.setPrefix(Int($0.rounded()), in: step) }),
                       in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
                    .tint(color)
                    .accessibilityLabel("Präfix")
                    .accessibilityValue("/\(S.subPrefix)")
            } else {
                Spacer()
            }
            stepButton("plus", "Präfix größer", enabled: S.subPrefix < range.upperBound) { S.setPrefix(S.subPrefix + 1, in: step) }
        }
        HStack {
            Text("/\(range.lowerBound)")
            Spacer()
            Text("/\(range.upperBound)")
        }
        .font(.code(.footnote)).foregroundStyle(K.muted)
    }

    func stepButton(_ icon: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            withAnimation(.snappy) { action() }
        } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(enabled ? K.ink : K.faint)
                .frame(width: 36, height: 32)
                .background(K.sunk, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    func infoRow(_ label: String, _ value: String, strong: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(.ui(.body)).foregroundStyle(K.muted)
            Spacer(minLength: 8)
            Text(value).font(.code(strong ? .body : .callout, strong ? .semibold : .regular)).foregroundStyle(strong ? color : K.ink)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Paketweg

/// Schritt „trace“: einem Paket Hop für Hop durch den Netzplan folgen. Hat ein Hop eine Frage,
/// muss erst das richtige Gerät angetippt werden.
struct TraceStepView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    private var nodes: [LessonStep.Node] { step.nodes ?? [] }
    private var hops: [LessonStep.Hop] { step.hops ?? [] }
    private func node(_ id: String?) -> LessonStep.Node? { nodes.first { $0.id == id } }
    private var current: LessonStep.Hop? { hops[safe: S.hop] }
    /// Frage des aktuellen Hops ist offen: Geräte sind antippbar
    private var asking: Bool { current?.ask != nil && !S.hopSolved }
    /// Verbindung vom vorigen zum aktuellen Hop
    private var hotLink: (String, String)? {
        guard S.hop > 0, let prev = hops[safe: S.hop - 1], let cur = current else { return nil }
        return (prev.at, cur.at)
    }

    var body: some View {
        StepHeader(tag: "Entdecken · Paketweg", step: step, color: color)
        HStack {
            Text((asking ? "Tippe das Gerät an" : "Folge dem Paket").sentenceCased).font(.ui(.footnote)).foregroundStyle(K.muted)
            Spacer()
            Text("Schritt \(min(S.hop + 1, hops.count))/\(hops.count)").font(.ui(.footnote)).foregroundStyle(K.muted).monospacedDigit()
        }
        NetPlan(nodes: nodes, links: step.links ?? [], color: color,
                hot: hotLink,
                packet: current?.at) { n in nodeButton(n) }
            .frame(height: 340)
            .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
        if let h = current { hopPanel(h) }
        if let note = step.note { Note(text: note) }
    }

    func nodeButton(_ n: LessonStep.Node) -> some View {
        let here = current?.at == n.id
        let visited = hops.prefix(S.hop).contains { $0.at == n.id }
        let isAnswer = S.hopSolved && current?.ask?.answer == n.id
        let miss = S.hopMiss == n.id
        let ring: Color = isAnswer ? K.ok : miss ? K.bad : here ? color : visited ? color.opacity(0.5) : K.line
        return Button {
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.15)) { S.traceTap(n.id, in: step) }
        } label: {
            NodeBox(node: n, color: color, ring: ring, fill: isAnswer ? K.okSoft : miss ? K.badSoft : here ? color.opacity(0.12) : K.bg,
                    thick: here || isAnswer || miss)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(asking)
        .accessibilityLabel(n.label)
        .accessibilityValue(here ? "Paket ist hier" : isAnswer ? "richtig" : miss ? "falsch" : visited ? "schon passiert" : "")
        .accessibilityAddTraits(here ? .isSelected : [])
    }

    @ViewBuilder func hopPanel(_ h: LessonStep.Hop) -> some View {
        let n = node(h.at)
        HStack(alignment: .top, spacing: 12) {
            if let n { DeviceGlyph(kind: n.kind, color: K.ink, accent: color).frame(width: 54, height: 36) }
            VStack(alignment: .leading, spacing: 4) {
                Text(n?.label ?? h.at).font(.ui(.body, .semibold))
                Text(Inline.render(h.text)).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)

        if let ask = h.ask {
            if S.hopSolved {
                VStack(alignment: .leading, spacing: 6) {
                    Text("✓ richtig · \(node(ask.answer)?.label ?? ask.answer)").font(.code(.callout, .semibold)).foregroundStyle(K.ok)
                    if let e = ask.explain { Text(Inline.render(e)).font(.ui(.body)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(K.okSoft, in: RoundedRectangle(cornerRadius: 10))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Frage").font(.ui(.footnote)).foregroundStyle(color)
                    Text(ask.prompt).font(.ui(.headline, .semibold)).fixedSize(horizontal: false, vertical: true)
                    Text("Tippe das Gerät im Plan an.").font(.ui(.callout)).foregroundStyle(K.muted)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
                if let miss = S.hopMiss {
                    MissPanel(text: "Nicht ganz: \(node(miss)?.label ?? miss) ist es nicht. Versuch es noch einmal.")
                }
            }
        }
    }
}
