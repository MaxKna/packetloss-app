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
    /// Nur für Dekoration (Linien, Punkte, deaktiviert), nie für lesbaren Text: zu wenig Kontrast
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

/// Semantische Schriftstufen. Alle wachsen mit Dynamic Type (`relativeTo:`), nichts Lesbares liegt unter 13 pt.
enum TypeStyle {
    /// Seitentitel (30)
    case largeTitle
    /// Überschriften in Lektionen und Abschnitten (22)
    case title
    /// Hervorgehobener Fließtext, Zeilentitel (17, meist halbfett)
    case headline
    /// Fließtext, Antwortoptionen, Knöpfe (17)
    case body
    /// Zweitrangiger Text, Erklärungen unter Überschriften (15)
    case callout
    /// Metadaten, Zähler, kleine Hinweise (13)
    case footnote

    var sans: CGFloat {
        switch self {
        case .largeTitle: return 30
        case .title: return 22
        case .headline, .body: return 17
        case .callout: return 15
        case .footnote: return 13
        }
    }
    /// Mono läuft breiter, darum je Stufe etwas kleiner (nie unter 13)
    var mono: CGFloat {
        switch self {
        case .largeTitle: return 28
        case .title: return 22
        case .headline, .body: return 16
        case .callout: return 14
        case .footnote: return 13
        }
    }
    var textStyle: Font.TextStyle {
        switch self {
        case .largeTitle: return .largeTitle
        case .title: return .title2
        case .headline: return .headline
        case .body: return .body
        case .callout: return .callout
        case .footnote: return .footnote
        }
    }
}

extension Font {
    /// Text in IBM Plex Sans auf einer Stufe der Skala
    static func ui(_ s: TypeStyle, _ w: Font.Weight = .regular) -> Font {
        Fonts.hasPlex ? .custom(Fonts.plexName("IBMPlexSans", w), size: s.sans, relativeTo: s.textStyle)
            : .system(s.textStyle).weight(w)
    }
    /// Code, Zahlen und Kennungen in IBM Plex Mono auf einer Stufe der Skala
    static func code(_ s: TypeStyle, _ w: Font.Weight = .regular) -> Font {
        Fonts.hasPlex ? .custom(Fonts.plexName("IBMPlexMono", w), size: s.mono, relativeTo: s.textStyle)
            : .system(s.textStyle, design: .monospaced).weight(w)
    }

    /// Freie Größe für Grafik (Zahlen in Spielen, Beschriftungen in Diagrammen). Wächst mit Dynamic Type mit;
    /// für Text die Stufen `ui`/`code` nehmen.
    static func sans(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font {
        Fonts.hasPlex ? .custom(Fonts.plexName("IBMPlexSans", w), size: size, relativeTo: Self.style(for: size))
            : .system(size: size, weight: w)
    }
    static func mono(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font {
        Fonts.hasPlex ? .custom(Fonts.plexName("IBMPlexMono", w), size: size, relativeTo: Self.style(for: size))
            : .system(size: size, weight: w, design: .monospaced)
    }
    /// Beschriftung in Zeichnungen mit fester Geometrie (Netzplan, Git-Graph): wächst nicht mit
    static func diagram(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font {
        Fonts.hasPlex ? .custom(Fonts.plexName("IBMPlexMono", w), fixedSize: size) : .system(size: size, weight: w, design: .monospaced)
    }
    private static func style(for size: CGFloat) -> Font.TextStyle {
        size >= 26 ? .largeTitle : size >= 20 ? .title2 : size >= 16 ? .body : size >= 14 ? .callout : .footnote
    }
}

// MARK: Bausteine

struct Hairline: View {
    var color = K.line
    var body: some View { Rectangle().fill(color).frame(height: 1) }
}

extension String {
    /// Erster Buchstabe groß („lernziele“ → „Lernziele“)
    /// Großschreibung am Satzanfang (erster Buchstabe, Zeichen wie „✓ “ davor bleiben). Nomen müssen im Text schon groß stehen.
    var sentenceCased: String {
        guard let i = firstIndex(where: \.isLetter) else { return self }
        return self[..<i] + self[i].uppercased() + self[index(after: i)...]
    }
}

/// Abschnittsüberschrift einer Seite: Satzanfang groß, ohne Linie
struct Label2: View {
    let text: String
    var body: some View {
        Text(text.sentenceCased).font(.ui(.headline, .semibold)).foregroundStyle(K.ink)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Kleine Zeile über einem Titel (Umfang, Status)
struct Eyebrow: View {
    let text: String
    var color = K.muted
    var body: some View { Text(text.sentenceCased).font(.ui(.footnote, .medium)).foregroundStyle(color) }
}

struct Note: View {
    let text: String
    var mono = false
    var body: some View {
        Text(text).font(mono ? .code(.footnote) : .ui(.callout)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(K.line))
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
            .font(.ui(small ? .callout : .body, .semibold))
            .foregroundStyle(fg)
            .multilineTextAlignment(.center)
            .padding(.vertical, small ? 8 : 13)
            .padding(.horizontal, small ? 14 : 18)
            .frame(maxWidth: full ? .infinity : nil, minHeight: 44)
            .background(bg, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(border))
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.88 : 1)
            .offset(y: configuration.isPressed ? 1 : 0)
    }
}

extension View {
    func kButton(_ s: BtnStyle = .primary, small: Bool = false, full: Bool = true) -> some View {
        buttonStyle(KButtonStyle(style: s, small: small, full: full))
    }
}

/// Textlink in Akzentfarbe, mit voller Tippfläche
struct MonoLink: View {
    let text: String
    var color = K.accent
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text.sentenceCased).font(.ui(.callout, .medium)).foregroundStyle(color)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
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
    /// Ziehen: Element aufgenommen
    static func lift() { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7) }
    /// Ziehen: Element abgelegt
    static func drop() { UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.5) }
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
