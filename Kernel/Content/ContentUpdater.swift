import Foundation
import CryptoKit
import Observation

/// Lädt neue Inhaltspakete von einem statischen Host (CDN, Object Storage, GitHub Pages).
///
/// Ablauf:
/// 1. `manifest.json` holen. Nur weiter, wenn Format lesbar und Version neuer als die aktuelle.
/// 2. Pakete laden, die sich geändert haben (Version oder sha256). Unveränderte werden kopiert.
/// 3. Jedes Paket gegen sha256 und Größe prüfen und probeweise dekodieren.
/// 4. Alles in einen Staging-Ordner schreiben, den kompletten Inhalt probeweise laden,
///    erst dann den Ordner atomar gegen den alten tauschen.
/// Schlägt ein Schritt fehl, bleibt der bisherige Inhalt unverändert.
@MainActor
@Observable
final class ContentUpdater {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case downloading(String)       // Quelle und Version, etwa „core v3“
        case installed(String)
        case failed(String)
        case notConfigured
    }

    private(set) var status: Status = .idle
    private(set) var lastCheck: Date? = UserDefaults.standard.object(forKey: "content.lastCheck") as? Date

    /// Basis-URL aus der Info.plist (`ContentBaseURL`), etwa https://cdn.example.com/content
    let baseURL: URL? = (Bundle.main.object(forInfoDictionaryKey: "ContentBaseURL") as? String)
        .flatMap { $0.isEmpty ? nil : URL(string: $0) }

    /// Mindestabstand zwischen automatischen Prüfungen
    var interval: TimeInterval = 6 * 3600

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c)
    }()

    /// Prüft automatisch, wenn die letzte Prüfung lange genug her ist.
    func checkIfDue(onInstalled: @escaping () -> Void) {
        if let last = lastCheck, Date().timeIntervalSince(last) < interval { return }
        Task { await check(onInstalled: onInstalled) }
    }

    func check(onInstalled: @escaping () -> Void) async {
        guard let baseURL else { status = .notConfigured; return }
        if status == .checking { return }
        if case .downloading = status { return }
        status = .checking
        var installed: [String] = [], problems: [String] = [], reached = 0
        for id in Self.sourceIds() {
            do {
                if let label = try await update(id, from: baseURL.appendingPathComponent(id)) { installed.append(label) }
                reached += 1
            } catch is NotHosted {
                continue   // diese Quelle liegt nicht auf dem Server
            } catch let e as UpdateError {
                reached += 1
                problems.append("\(id): \(e.message)")
            } catch let e as URLError {
                problems.append(e.code == .notConnectedToInternet ? "Keine Verbindung" : "Server nicht erreichbar")
                break
            } catch {
                problems.append("\(id): Inhalte konnten nicht gelesen werden")
            }
        }
        if reached > 0 {
            lastCheck = Date()
            UserDefaults.standard.set(lastCheck, forKey: "content.lastCheck")
        }
        if !installed.isEmpty { onInstalled() }
        if let p = problems.first { status = .failed(p) }
        else if reached == 0 { status = .failed("Keine Inhalte auf dem Server") }
        else { status = installed.isEmpty ? .upToDate : .installed(installed.joined(separator: ", ")) }
    }

    /// Quellen, nach denen gefragt wird: die geladenen (Lernpfade zuerst), dazu `ContentSources` aus der Info.plist
    private static func sourceIds() -> [String] {
        let loaded = Content.shared.sources.filter { !$0.isSample }.map(\.id)
        let extra = (Bundle.main.object(forInfoDictionaryKey: "ContentSources") as? [String] ?? [])
        let known = loaded + Content.sourceIds(in: Content.bundleDir) + Content.sourceIds(in: Content.downloadDir)
        var seen = Set(Content.shared.sources.filter(\.isSample).map(\.id) + ["sample"])
        return (extra + known).filter { ContentSource.isValidId($0) && seen.insert($0).inserted }
    }

    /// Lädt eine Quelle, falls der Server einen neueren Stand hat. Gibt dann „quelle vN“ zurück.
    private func update(_ id: String, from base: URL) async throws -> String? {
        let mData = try await fetch(base.appendingPathComponent("manifest.json"), manifest: true)
        let manifest = try JSONDecoder().decode(Manifest.self, from: mData)
        guard manifest.id == id else { throw UpdateError("Kennung \(manifest.id) passt nicht") }
        guard manifest.sample != true else { return nil }
        guard manifest.format <= Manifest.supportedFormat else { throw UpdateError("Neue Inhalte brauchen eine neuere App-Version") }
        // Älteres Format (etwa ein liegengebliebenes Release): ignorieren
        guard manifest.format == Manifest.supportedFormat else { return nil }
        if let current = Content.shared.source(id), manifest.version <= current.version { return nil }
        if let min = manifest.minApp, AppInfo.isOlder(than: min) { throw UpdateError("Neue Inhalte brauchen App \(min) oder neuer") }

        let label = "\(id) v\(manifest.version)"
        status = .downloading(label)
        let fm = FileManager.default
        let target = Content.downloadDir.appendingPathComponent(id)
        let staging = Content.downloadDir.deletingLastPathComponent().appendingPathComponent("Content.staging")
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        let previous = try? JSONDecoder().decode(Manifest.self, from: Data(contentsOf: target.appendingPathComponent("manifest.json")))
        for ref in manifest.packs {
            guard ContentSource.isPlainFile(ref.file) else { throw UpdateError("Dateiname \(ref.file) ungültig") }
            guard let sha = ref.sha256 else { throw UpdateError("Paket \(ref.file) ohne Prüfsumme") }
            let dest = staging.appendingPathComponent(ref.file)
            // Unverändertes Paket aus dem vorigen Download übernehmen
            if let old = previous?.packs.first(where: { $0.file == ref.file }), old.sha256 == sha,
               let data = try? Data(contentsOf: target.appendingPathComponent(ref.file)), Self.sha256(data) == sha {
                try data.write(to: dest); continue
            }
            let data = try await fetch(base.appendingPathComponent(ref.file))
            if let bytes = ref.bytes, bytes != data.count { throw UpdateError("Größe von \(ref.file) stimmt nicht") }
            guard Self.sha256(data) == sha else { throw UpdateError("Prüfsumme von \(ref.file) stimmt nicht") }
            try data.write(to: dest, options: .atomic)
        }
        try mData.write(to: staging.appendingPathComponent("manifest.json"), options: .atomic)

        // Alles probeweise zusammensetzen, bevor der neue Stand aktiv wird
        let probe = Content(candidates: Content.candidates(staged: (id, staging)))
        guard let s = probe.source(id), s.version == manifest.version, s.origin == .download else {
            throw UpdateError(probe.rejected[id] ?? "Inhalt unvollständig")
        }
        let lost = Content.shared.sources.filter { !$0.isSample && probe.source($0.id) == nil }.map(\.id)
        if let l = lost.first { throw UpdateError("passt nicht zu \(l)") }

        try fm.createDirectory(at: Content.downloadDir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: target.path) {
            _ = try fm.replaceItemAt(target, withItemAt: staging)
        } else {
            try fm.moveItem(at: staging, to: target)
        }
        return label
    }

    /// Entfernt heruntergeladene Inhalte; die App nutzt dann wieder das Bundle.
    func removeDownloads() {
        try? FileManager.default.removeItem(at: Content.downloadDir)
        status = .idle
    }

    private func fetch(_ url: URL, manifest: Bool = false) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        if manifest, (response as? HTTPURLResponse)?.statusCode == 404 { throw NotHosted() }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw UpdateError("Server antwortet mit Fehler (\((response as? HTTPURLResponse)?.statusCode ?? 0))")
        }
        return data
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private struct NotHosted: Error {}
    struct UpdateError: Error { let message: String; init(_ m: String) { message = m } }
}
