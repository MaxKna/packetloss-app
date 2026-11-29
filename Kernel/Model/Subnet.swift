import Foundation

/// Rechnet ein IPv4-Netz für den Schritt „subnet“ aus: Adresse plus Präfix (8…30).
struct Subnet: Hashable {
    let prefix: Int
    let network: UInt32
    let mask: UInt32

    /// `address` wird auf das Netz des Präfixes abgerundet
    init?(address: String, prefix: Int) {
        guard let ip = Self.parse(address), (1...32).contains(prefix) else { return nil }
        self.prefix = prefix
        mask = prefix == 32 ? UInt32.max : ~(UInt32.max >> UInt32(prefix))
        network = ip & mask
    }

    var broadcast: UInt32 { network | ~mask }
    var firstHost: UInt32 { network &+ 1 }
    var lastHost: UInt32 { broadcast &- 1 }
    /// Nutzbare Geräteadressen: 2^(32 − p) − 2 (/31 und /32 kommen nicht vor)
    var usable: Int { Self.usable(prefix) }
    static func usable(_ p: Int) -> Int { (1 << (32 - p)) - 2 }

    var notation: String { "\(Self.text(network))/\(prefix)" }
    var maskText: String { Self.text(mask) }

    /// Bit i (0 = höchstes) der Netzadresse
    func bit(_ i: Int) -> Bool { (network >> UInt32(31 - i)) & 1 == 1 }

    static func parse(_ s: String) -> UInt32? {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var v: UInt32 = 0
        for p in parts {
            guard !p.isEmpty, p.count <= 3, p.allSatisfy({ $0.isASCII && $0.isNumber }), let n = UInt32(p), n <= 255 else { return nil }
            v = v << 8 | n
        }
        return v
    }

    static func text(_ v: UInt32) -> String {
        [24, 16, 8, 0].map { String((v >> UInt32($0)) & 0xFF) }.joined(separator: ".")
    }
}
