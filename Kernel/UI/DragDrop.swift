import SwiftUI

// Ziehen und Ablegen in den Lektionsschritten (sort, match, fill, sequence, buckets), zusätzlich zum Tippen.
//
// Ziehen startet nach kurzem Halten (0,2 s) und dann mit Bewegung. Ein schnelles Wischen scrollt die Lektion
// wie bisher, ein kurzes Tippen bleibt Tippen. Während gezogen wird, ist das Scrollen gesperrt.
// Ziele melden ihre Rahmen (global) mit `onGeometryChange`; die Ablage ruft die Tipp-Logik im Modell auf
// (Model/Drops.swift). Die angehobene Kachel zeichnet `DragPreview` über der ganzen Session.

@MainActor
@Observable
final class DragDrop {
    /// Haltezeit, bevor ein Element am Finger hängt
    static let hold = 0.2

    /// Gezogenes Element (ID der Quelle)
    private(set) var item: String?
    /// Text der angehobenen Kachel
    private(set) var label = ""
    private(set) var mono = false
    private(set) var width: CGFloat = 0
    /// Finger (global) und Abstand Finger → Mitte der Kachel beim Aufnehmen
    private(set) var point: CGPoint = .zero
    private(set) var grab: CGSize = .zero
    /// Mitte der Quelle (für den Rückweg, wenn nichts getroffen wurde)
    @ObservationIgnored private var origin: CGPoint = .zero
    /// Ziel unter dem Finger
    private(set) var over: String?
    /// Kachel fliegt nach einem Loslassen ohne Ziel zurück
    private(set) var returning = false

    private struct Target { var frame: CGRect; var accepts: (String) -> Bool }
    @ObservationIgnored private var targets: [String: Target] = [:]
    @ObservationIgnored private var endedAt = Date.distantPast

    /// Es wird gerade gezogen (nicht auf dem Rückweg)
    var dragging: Bool { item != nil && !returning }

    /// Kein Tipp während oder direkt nach dem Ziehen: Die Quelle ist meist ein Knopf, der beim Loslassen sonst auch auslöst.
    var tapAllowed: Bool { item == nil && Date().timeIntervalSince(endedAt) > 0.35 }

    func register(_ id: String, frame: CGRect, accepts: @escaping (String) -> Bool) {
        targets[id] = Target(frame: frame, accepts: accepts)
    }
    func unregister(_ id: String) { targets[id] = nil }

    /// Nimmt ein Element auf
    func begin(_ id: String, label: String, mono: Bool, frame: CGRect, at p: CGPoint) {
        guard item == nil else { return }
        item = id; self.label = label; self.mono = mono; width = frame.width
        origin = CGPoint(x: frame.midX, y: frame.midY)
        grab = CGSize(width: p.x - frame.midX, height: p.y - frame.midY)
        point = p; returning = false
        over = target(at: p)
    }

    func move(to p: CGPoint) {
        guard dragging else { return }
        point = p
        let t = target(at: p)
        if t != over {
            over = t
            if t != nil { Haptic.tap() }
        }
    }

    /// Loslassen: gibt das getroffene Ziel zurück. Ohne Ziel fliegt die Kachel zurück (ohne Flug bei „Bewegung reduzieren“).
    func end(reduceMotion: Bool) -> String? {
        guard let id = item, !returning else { return nil }
        let t = target(at: point)
        if t != nil || reduceMotion { clear(); return t }
        returning = true; over = nil
        withAnimation(.easeOut(duration: 0.2)) {
            point = CGPoint(x: origin.x + grab.width, y: origin.y + grab.height)
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(220))
            if self?.item == id { self?.clear() }
        }
        return nil
    }

    /// Geste abgebrochen (etwa vom System): nichts ändert sich
    func cancel() { if item != nil { clear() } }

    private func clear() {
        item = nil; over = nil; returning = false
        endedAt = Date()
    }

    /// Kleinstes annehmendes Ziel unter dem Punkt (Ziele können ineinander liegen)
    private func target(at p: CGPoint) -> String? {
        guard let id = item else { return nil }
        return targets
            .filter { $0.value.frame.contains(p) && $0.value.accepts(id) }
            .min { $0.value.frame.width * $0.value.frame.height < $1.value.frame.width * $1.value.frame.height }?
            .key
    }

    /// Nimmt das Ziel `id` das gerade gezogene Element an? (für die Hervorhebung)
    func highlights(_ id: String, accepts: (String) -> Bool) -> (live: Bool, over: Bool) {
        guard let it = item, !returning, accepts(it) else { return (false, false) }
        return (true, over == id)
    }
}

// MARK: Quelle

struct DragSource: ViewModifier {
    let id: String
    let label: String
    var mono = false
    let enabled: Bool
    /// Ablage auf Ziel `target`; ruft die Tipp-Logik des Modells
    let drop: (String) -> Void

    @Environment(DragDrop.self) private var dnd
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame: CGRect = .zero
    @GestureState private var pressing = false

    func body(content: Self.Content) -> some View {
        content
            .opacity(dnd.item == id ? 0.35 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .simultaneousGesture(gesture, including: enabled ? .all : .subviews)
            // Vom System abgebrochene Geste: Kachel zurück, nichts ändert sich
            .onChange(of: pressing) { _, now in
                if !now, dnd.item == id, !dnd.returning { dnd.cancel() }
            }
    }

    private var gesture: some Gesture {
        LongPressGesture(minimumDuration: DragDrop.hold, maximumDistance: 10)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .updating($pressing) { _, state, _ in state = true }
            .onChanged { value in
                guard case let .second(true, drag) = value else { return }
                if dnd.item == nil {
                    dnd.begin(id, label: label, mono: mono, frame: frame,
                              at: drag?.location ?? CGPoint(x: frame.midX, y: frame.midY))
                    Haptic.lift()
                }
                if let drag, dnd.item == id { dnd.move(to: drag.location) }
            }
            .onEnded { _ in
                guard dnd.item == id else { return }
                if let target = dnd.end(reduceMotion: reduceMotion) {
                    Haptic.drop()
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { drop(target) }
                }
            }
    }
}

// MARK: Ziel

struct DropTarget: ViewModifier {
    let id: String
    var corner: CGFloat = 10
    let color: Color
    let accepts: (String) -> Bool

    @Environment(DragDrop.self) private var dnd

    func body(content: Self.Content) -> some View {
        let h = dnd.highlights(id, accepts: accepts)
        return content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in
                dnd.register(id, frame: r, accepts: accepts)
            }
            .onDisappear { dnd.unregister(id) }
            .overlay {
                if h.live {
                    ZStack {
                        RoundedRectangle(cornerRadius: corner).fill(color.opacity(h.over ? 0.16 : 0.04))
                        RoundedRectangle(cornerRadius: corner)
                            .strokeBorder(color, style: StrokeStyle(lineWidth: h.over ? 3 : 1.5, dash: h.over ? [] : [5, 3]))
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }
}

extension View {
    /// Element lässt sich (nach kurzem Halten) ziehen; `drop` bekommt die ID des Ziels
    func dragSource(_ id: String, label: String, mono: Bool = false, enabled: Bool = true,
                    drop: @escaping (String) -> Void) -> some View {
        modifier(DragSource(id: id, label: label, mono: mono, enabled: enabled, drop: drop))
    }

    /// Ablageziel; `accepts` entscheidet je gezogenem Element
    func dropTarget(_ id: String, corner: CGFloat = 10, color: Color, accepts: @escaping (String) -> Bool) -> some View {
        modifier(DropTarget(id: id, corner: corner, color: color, accepts: accepts))
    }
}

// MARK: Angehobene Kachel

/// Folgt dem Finger über der ganzen Session: angehoben, mit leichtem Schatten
struct DragPreview: View {
    @Environment(DragDrop.self) private var dnd
    let color: Color

    var body: some View {
        GeometryReader { g in
            if dnd.item != nil {
                let o = g.frame(in: .global).origin
                Text(dnd.label)
                    .font(dnd.mono ? .code(.callout, .medium) : .ui(.body))
                    .foregroundStyle(K.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .frame(width: max(56, dnd.width), alignment: .leading)
                    .background(K.surface, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(color, lineWidth: 2))
                    .shadow(color: .black.opacity(dnd.returning ? 0.05 : 0.2), radius: dnd.returning ? 2 : 12, y: dnd.returning ? 1 : 6)
                    .scaleEffect(dnd.returning ? 1 : 1.04)
                    .position(x: dnd.point.x - dnd.grab.width - o.x, y: dnd.point.y - dnd.grab.height - o.y)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
