import SwiftUI
import UIKit
import CoreText

// Design-Tokens aus dem Prototyp (v9): hell/dunkel, feine Linien, Mono-Metadaten.

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
extension Color {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

enum K {
    static let bg = Color.dyn(0xF6F7F9, 0x0C0E12)
    static let surface = Color.dyn(0xFFFFFF, 0x14171D)
    static let sunk = Color.dyn(0xEEF0F3, 0x101318)
    static let ink = Color.dyn(0x0F1115, 0xE7E9EE)
    static let ink2 = Color.dyn(0x2B2F36, 0xC9CDD5)
    static let muted = Color.dyn(0x646B78, 0x8C93A1)
    static let faint = Color.dyn(0x9AA0AB, 0x5D6370)
    static let line = Color.dyn(0xE3E6EB, 0x21252D)
    static let line2 = Color.dyn(0xCDD2DA, 0x323843)
    static let ok = Color.dyn(0x1F7A4D, 0x4BBE7E)
    static let okSoft = Color.dyn(0xE3F2E9, 0x13261B)
    static let bad = Color.dyn(0xB4323A, 0xF0676E)
    static let badSoft = Color.dyn(0xFBE7E8, 0x2C1518)
    static let warn = Color.dyn(0x9A6208, 0xE0A445)
    static let warnSoft = Color.dyn(0xFAF0DC, 0x2A2113)
    static let accent = Color.dyn(0x4F5BD5, 0x8B95F2)
    static let codeBg = Color.dyn(0xF1F3F6, 0x101318)
    static let kw = Color.dyn(0x4F5BD5, 0x8B95F2)
    static let num = Color.dyn(0xA0560B, 0xE8A050)

    static func path(_ c: String) -> Color {
        switch c {
        case "algo": return .dyn(0x4F5BD5, 0x8B95F2)
        case "web": return .dyn(0x0E8579, 0x3CC1B2)
        case "db": return .dyn(0xB83A68, 0xE27AA1)
        case "sys": return .dyn(0xB0600A, 0xE8A050)
        case "tools": return .dyn(0x7448D0, 0xA98BF0)
        case "arch": return .dyn(0x3B7F4B, 0x6FC283)
        case "net": return .dyn(0x1D6FB8, 0x6CB2F0)
        default: return accent
        }
    }

    /// Markenfarbe eines Add-ons, mit eigener Variante für dunkel
    static func brand(_ b: Addon.Brand) -> Color {
        .dyn(UInt32(b.color, radix: 16) ?? 0x4F5BD5, UInt32(b.colorDark, radix: 16) ?? 0x8B95F2)
    }

    static let gutter: CGFloat = 16
}

// MARK: Schrift: IBM Plex, sonst SF / SF Mono

enum Fonts {
    /// Registriert IBM-Plex-Dateien aus Resources/Fonts, falls vorhanden.
    static func register() {
        guard let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) else { return }
        for u in urls where u.lastPathComponent.hasPrefix("IBMPlex") {
            CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil)
        }
    }
    static let hasPlex = UIFont(name: "IBMPlexSans", size: 12) != nil && UIFont(name: "IBMPlexMono", size: 12) != nil

    static func plexName(_ family: String, _ w: Font.Weight) -> String {
        // PostScript-Namen der IBM-Plex-TTFs (v2.005)
        switch w {
        case .bold, .heavy, .black: return "\(family)-Bold"
        case .semibold: return "\(family)-SmBld"
        case .medium: return "\(family)-Medm"
        default: return family
        }
    }
}

extension Font {
    static func sans(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font {
        Fonts.hasPlex ? .custom(Fonts.plexName("IBMPlexSans", w), size: size) : .system(size: size, weight: w)
    }
    static func mono(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font {
        Fonts.hasPlex ? .custom(Fonts.plexName("IBMPlexMono", w), size: size) : .system(size: size, weight: w, design: .monospaced)
    }
}

// MARK: Bausteine

struct Hairline: View {
    var color = K.line
    var body: some View { Rectangle().fill(color).frame(height: 1) }
}

/// Kleine Mono-Überschrift mit Linie darunter (`.label`).
struct Label2: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text.lowercased()).font(.mono(11.5)).foregroundStyle(K.muted).tracking(0.2)
            Hairline()
        }
    }
}

struct Eyebrow: View {
    let text: String
    var color = K.muted
    var body: some View { Text(text).font(.mono(11.5, .medium)).foregroundStyle(color).tracking(0.2) }
}

struct Note: View {
    let text: String
    var mono = false
    var body: some View {
        Text(text).font(mono ? .mono(12.5) : .sans(13)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(K.line))
    }
}

enum BtnStyle { case primary, outline, path(Color), ok, bad }

struct KButtonStyle: ButtonStyle {
    var style: BtnStyle = .primary
    var small = false
    var full = true
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let (bg, fg, border): (Color, Color, Color) = {
            if !enabled { return (K.sunk, K.faint, K.line) }
            switch style {
            case .primary: return (K.ink, K.bg, K.ink)
            case .outline: return (.clear, K.ink, K.line2)
            case .path(let c): return (c, K.surface, c)
            case .ok: return (K.ok, K.surface, K.ok)
            case .bad: return (K.bad, K.surface, K.bad)
            }
        }()
        return configuration.label
            .font(.sans(small ? 13.5 : 15, .semibold))
            .foregroundStyle(fg)
            .padding(.vertical, small ? 7 : 11)
            .padding(.horizontal, small ? 12 : 16)
            .frame(maxWidth: full ? .infinity : nil)
            .background(bg, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(border))
            .opacity(configuration.isPressed ? 0.88 : 1)
            .offset(y: configuration.isPressed ? 1 : 0)
    }
}

extension View {
    func kButton(_ s: BtnStyle = .primary, small: Bool = false, full: Bool = true) -> some View {
        buttonStyle(KButtonStyle(style: s, small: small, full: full))
    }
}

/// Mono-Link (`.link.mono`)
struct MonoLink: View {
    let text: String
    var color = K.accent
    let action: () -> Void
    var body: some View {
        Button(action: action) { Text(text).font(.mono(12.5, .medium)).foregroundStyle(color) }
            .buttonStyle(.plain)
    }
}

/// Fortschrittssegmente eines Pfads
struct Segs: View {
    @Environment(Engine.self) private var E
    let path: LearningPath
    var body: some View {
        let c = K.path(path.color)
        HStack(spacing: 3) {
            ForEach(path.sections, id: \.self) { id in
                let st = E.state.courses[id]
                if st == nil && E.C.section(id).soon {
                    RoundedRectangle(cornerRadius: 2).strokeBorder(K.line2, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                        .frame(height: 4)
                } else {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(st == "done" ? c : st == "active" ? c.opacity(0.45) : K.line2)
                        .frame(height: 4)
                }
            }
        }
    }
}

/// R-Balken mit 10 Segmenten
struct RBar: View {
    let r: Double?
    var body: some View {
        let on = r.map { Int(($0 * 10).rounded()) } ?? 0
        let c: Color = r == nil ? K.line2 : r! >= 0.9 ? K.ok : r! >= 0.75 ? K.warn : K.bad
        HStack(spacing: 2) {
            ForEach(0..<10, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1).fill(i < on ? c : K.line2).frame(height: 3)
            }
        }
        .accessibilityLabel("Erinnerung \(Int(((r ?? 0) * 100).rounded())) %")
    }
}

/// Flow-Layout für Chips/Tokens
struct Flow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > w { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); maxX = max(maxX, x - spacing)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowH)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX, y = b.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > b.minX && x + sz.width > b.maxX { x = b.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

/// Dezente Haptik
enum Haptic {
    static func tap() { UISelectionFeedbackGenerator().selectionChanged() }
    static func result(_ ok: Bool) {
        let g = UIImpactFeedbackGenerator(style: .soft); g.impactOccurred(intensity: ok ? 0.5 : 0.8)
    }
}

/// Wortmarke „packet loss“: Das „o“ in „loss“ ist das verlorene Bit, ein gestrichelter Ring wie im App-Icon.
struct Wordmark: View {
    var size: CGFloat = 15
    var body: some View {
        // Mono-Zeichenbreite ≈ 0,6 em, x-Höhe ≈ 0,52 em: Der Ring ist so groß wie das „o“ der IBM Plex Mono SemiBold
        let cell = size * 0.6, ring = size * 0.52
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("packet l")
            Circle()
                .strokeBorder(K.accent, style: StrokeStyle(lineWidth: max(1.2, size * 0.09), dash: [size * 0.1, size * 0.06]))
                .frame(width: ring, height: ring)
                .frame(width: cell)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - size * 0.01 }   // leicht unter der Grundlinie wie der Überhang des „o“
            Text("ss")
        }
        .font(.mono(size, .semibold))
        .foregroundStyle(K.ink)
        .fixedSize()
    }
}
