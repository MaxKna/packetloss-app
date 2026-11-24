import SwiftUI

/// Schritt „topology“: Ein Netzplan zum Antippen. Erst die Geräte erkunden (jedes zeigt seine Info),
/// dann optional eine Frage, bei der man das passende Gerät antippt. Wird nicht bewertet.
struct TopologyView: View {
    @Bindable var S: SessionModel
    let step: LessonStep
    let color: Color

    private var nodes: [LessonStep.Node] { step.nodes ?? [] }
    private func node(_ id: String?) -> LessonStep.Node? { nodes.first { $0.id == id } }
    private var asking: Bool { step.ask != nil && S.askStarted }

    var body: some View {
        let withInfo = nodes.filter { $0.info != nil }
        Tag2(text: "entdecken · netzplan", color: color)
        if let t = step.title { H2(t) }
        if let l = step.lead { Text(l).font(.sans(15)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }

        HStack {
            Text(asking ? "frage" : "tippe die geräte an").font(.mono(12)).foregroundStyle(K.muted)
            Spacer()
            Text("\(S.tapped.intersection(withInfo.map(\.id)).count)/\(min(step.minTaps ?? withInfo.count, withInfo.count)) erkundet")
                .font(.mono(12)).foregroundStyle(K.muted).monospacedDigit()
        }

        diagram
            .frame(height: 340)
            .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))

        if let ask = step.ask, asking {
            askPanel(ask)
        } else if let n = node(S.focusNode), let info = n.info {
            infoPanel(n, info)
        }
    }

    // MARK: Plan

    var diagram: some View {
        GeometryReader { g in
            let pt = { (n: LessonStep.Node) -> CGPoint in Self.point(n, in: g.size) }
            ZStack {
                // Verbindungen
                Canvas { ctx, _ in
                    for l in step.links ?? [] {
                        guard let a = node(l.a), let b = node(l.b) else { continue }
                        var p = Path(); p.move(to: pt(a)); p.addLine(to: pt(b))
                        let style = StrokeStyle(lineWidth: l.style == "vpn" ? 2.5 : 1.6, lineCap: .round,
                                                dash: l.style == "wifi" ? [4, 4] : [])
                        ctx.stroke(p, with: .color(l.style == "vpn" ? color : K.line2), style: style)
                        if let label = l.label {
                            // Beschriftung mittig auf der Linie, mit Hintergrund, damit sie lesbar bleibt
                            let mid = CGPoint(x: (pt(a).x + pt(b).x) / 2, y: (pt(a).y + pt(b).y) / 2)
                            let t = ctx.resolve(Text(label).font(.mono(9.5)).foregroundColor(K.muted))
                            let sz = t.measure(in: CGSize(width: 200, height: 40))
                            let box = CGRect(x: mid.x - sz.width / 2 - 3, y: mid.y - sz.height / 2 - 1, width: sz.width + 6, height: sz.height + 2)
                            ctx.fill(Path(roundedRect: box, cornerRadius: 3), with: .color(K.surface))
                            ctx.draw(t, at: mid, anchor: .center)
                        }
                    }
                }
                // Geräte
                ForEach(nodes, id: \.id) { n in
                    nodeButton(n).position(pt(n))
                }
            }
        }
    }

    /// Relative Koordinaten (0…1) auf die Fläche abbilden, mit Rand für Symbol und Beschriftung
    static func point(_ n: LessonStep.Node, in size: CGSize) -> CGPoint {
        let padX: CGFloat = 36, padY: CGFloat = 30
        return CGPoint(x: padX + CGFloat(n.x) * (size.width - 2 * padX), y: padY + CGFloat(n.y) * (size.height - 2 * padY))
    }

    func nodeButton(_ n: LessonStep.Node) -> some View {
        let isFocus = S.focusNode == n.id
        let seen = S.tapped.contains(n.id)
        let answered = S.askPick != nil
        let isAnswer = answered && step.ask?.answer == n.id
        let wrongPick = answered && S.askPick == n.id && !isAnswer
        let ring: Color = isAnswer ? K.ok : wrongPick ? K.bad : isFocus ? color : seen ? K.line2 : (n.info != nil ? color.opacity(0.5) : K.line)
        return Button {
            Haptic.tap()
            withAnimation(.easeOut(duration: 0.15)) { S.tapNode(n.id, in: step) }
        } label: {
            VStack(spacing: 2) {
                DeviceGlyph(kind: n.kind, color: K.ink, accent: color)
                    .frame(width: 46, height: 30)
                    .padding(4)
                    .background(isAnswer ? K.okSoft : wrongPick ? K.badSoft : K.bg, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ring, lineWidth: isFocus || isAnswer || wrongPick ? 2 : 1))
                Text(n.label).font(.mono(9.5, .medium)).foregroundStyle(K.ink2).lineLimit(1).fixedSize()
                    .padding(.horizontal, 3)
                    .background(K.surface, in: RoundedRectangle(cornerRadius: 3))
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!answered)
        .accessibilityLabel(n.label)
        .accessibilityValue(isAnswer ? "richtige Antwort" : wrongPick ? "deine Antwort, falsch" : seen ? "erkundet" : "")
        .accessibilityAddTraits(isFocus ? .isSelected : [])
    }

    // MARK: Info und Frage

    func infoPanel(_ n: LessonStep.Node, _ info: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            DeviceGlyph(kind: n.kind, color: K.ink, accent: color).frame(width: 54, height: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(n.label).font(.sans(15, .semibold))
                Text(Inline.render(info)).font(.sans(14)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder func askPanel(_ ask: LessonStep.Ask) -> some View {
        if let pick = S.askPick {
            let ok = pick == ask.answer
            VStack(alignment: .leading, spacing: 6) {
                Text(ok ? "✓ richtig" : "✗ nicht ganz · gemeint ist \(node(ask.answer)?.label ?? ask.answer)")
                    .font(.mono(13, .semibold)).foregroundStyle(ok ? K.ok : K.bad)
                if let e = ask.explain { Text(Inline.render(e)).font(.sans(14)).foregroundStyle(K.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ok ? K.okSoft : K.badSoft, in: RoundedRectangle(cornerRadius: 10))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("frage").font(.mono(12)).foregroundStyle(color)
                Text(ask.prompt).font(.sans(16, .semibold)).fixedSize(horizontal: false, vertical: true)
                Text("Tippe das Gerät im Plan an.").font(.sans(13)).foregroundStyle(K.muted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.sunk, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
