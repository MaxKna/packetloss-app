import Foundation
import CryptoKit
import Observation

/// Lädt neue Inhaltspakete von einem statischen Host (CDN, Object Storage, GitHub Pages).
///
/// Ablauf:
/// 1. `manifest.json` holen. Nur weiter, wenn Format lesbar und Version neuer als die aktuelle.
/// 2. Pakete laden, die sich geändert haben (Version oder sha256). Unveränderte werden kopiert.
/// 3. Jedes Paket gegen sha256 und Größe prüfen und probeweise dekodieren.
/// 4. Alle neuen Stände in einen Staging-Ordner schreiben und zusammen mit dem Rest probeweise laden,
///    erst dann je Quelle den Ordner atomar gegen den alten tauschen.
/// Schlägt ein Schritt fehl, bleibt der bisherige Inhalt unverändert.
///
/// sha256 belegt nur, dass die Pakete zum Manifest passen, nicht wer es geschrieben hat. Die Herkunft sichert bisher
/// allein https. Vor einem öffentlichen Inhalts-Host braucht das Manifest eine Signatur (siehe README).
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

    /// Läuft gerade eine Prüfung? Getrennt von `status`, der auch von außen zurückgesetzt wird.
    private var running: Task<Void, Never>?

    private static let stagingRoot = Content.downloadDir.deletingLastPathComponent().appendingPathComponent("Content.staging")

    init() {
        // Reste abgebrochener Läufe und die flach abgelegten Downloads aus App 0.3
        let fm = FileManager.default
        try? fm.removeItem(at: Self.stagingRoot)
        for f in (try? fm.contentsOfDirectory(at: Content.downloadDir, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "json" {
            try? fm.removeItem(at: f)
        }
    }

    /// Prüft automatisch, wenn die letzte Prüfung lange genug her ist.
    func checkIfDue(onInstalled: @escaping () -> Void) {
        if let last = lastCheck, Date().timeIntervalSince(last) < interval { return }
        Task { await check(onInstalled: onInstalled) }
    }

    func check(onInstalled: @escaping () -> Void) async {
        guard let baseURL else { status = .notConfigured; return }
        guard Fetch.isAllowed(baseURL) else { status = .failed("Inhalts-Server braucht https"); return }
        guard running == nil else { return }
        let t = Task { await run(baseURL, onInstalled) }
        running = t
        await t.value
        running = nil
    }

    private func run(_ baseURL: URL, _ onInstalled: () -> Void) async {
        status = .checking
        let fm = FileManager.default
        let staging = Self.stagingRoot.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: staging) }
        var staged: [Staged] = [], installed: [String] = [], problems: [String] = [], reached = 0
        let current = Content(candidates: Content.candidates())
        for id in Self.sourceIds() {
            do {
                try Task.checkCancellation()
                if let s = try await download(id, from: baseURL.appendingPathComponent(id), into: staging.appendingPathComponent(id), current: current) { staged.append(s) }
                reached += 1
            } catch is CancellationError {
                break
            } catch is NotHosted {
                continue   // diese Quelle liegt nicht auf dem Server
            } catch let e as UpdateError {
                reached += 1
                problems.append("\(id): \(e.message)")
            } catch let e as URLError {
                if e.code != .cancelled { problems.append(e.code == .notConnectedToInternet ? "Keine Verbindung" : "Server nicht erreichbar") }
                break
            } catch {
                reached += 1
                problems.append("\(id): Inhalte konnten nicht gelesen werden")
            }
        }
        // Ab hier ohne Unterbrechung: Ein Abbruch greift entweder vorher oder erst nach dem Tausch.
        if Task.isCancelled { status = .idle; return }
        // Zuerst alle zusammen, damit Abschnitte zwischen Quellen umziehen können; sonst einzeln, was passt
        do {
            installed = try install(staged)
        } catch {
            for s in staged {
                do { installed += try install([s]) }
                catch let e as UpdateError { problems.append("\(s.id): \(e.message)") }
                catch { problems.append("\(s.id): Inhalte konnten nicht gespeichert werden") }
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

    private struct Staged { let id: String; let version: Int; let dir: URL }

    /// Setzt die neuen Stände probeweise mit allem Übrigen zusammen und übernimmt sie nur, wenn nichts zurückfällt.
    private func install(_ new: [Staged]) throws -> [String] {
        guard !new.isEmpty else { return [] }
        let before = Content(candidates: Content.candidates())
        let probe = Content(candidates: Content.candidates(staged: Dictionary(uniqueKeysWithValues: new.map { ($0.id, $0.dir) })))
        for n in new {
            guard let s = probe.source(n.id), s.version == n.version, s.origin == .download else {
                throw UpdateError(probe.skipped[n.id]?[.download] ?? "Inhalt unvollständig")
            }
        }
        for old in before.sources where !old.isSample && !new.contains(where: { $0.id == old.id }) {
            guard let s = probe.source(old.id), s.version >= old.version else { throw UpdateError("passt nicht zu \(old.id)") }
        }
        let fm = FileManager.default
        try fm.createDirectory(at: Content.downloadDir, withIntermediateDirectories: true)
        for n in new {
            let target = Content.downloadDir.appendingPathComponent(n.id)
            if fm.fileExists(atPath: target.path) { _ = try fm.replaceItemAt(target, withItemAt: n.dir) }
            else { try fm.moveItem(at: n.dir, to: target) }
        }
        return new.map { "\($0.id) v\($0.version)" }
    }

    /// Quellen, nach denen gefragt wird: die geladenen (Lernpfade zuerst), dazu `ContentSources` aus der Info.plist
    private static func sourceIds() -> [String] {
        let loaded = Content.shared.sources.filter { !$0.isSample }.map(\.id)
        let extra = (Bundle.main.object(forInfoDictionaryKey: "ContentSources") as? [String] ?? [])
        let known = loaded + Content.sourceIds(in: Content.bundleDir) + Content.sourceIds(in: Content.downloadDir)
        var seen = Set(Content.shared.sources.filter(\.isSample).map(\.id) + ["sample"])
        return (extra + known).filter { ContentSource.isValidId($0) && seen.insert($0).inserted }
    }

    /// Lädt eine Quelle in den Staging-Ordner, falls der Server einen neueren Stand hat.
    private func download(_ id: String, from base: URL, into staging: URL, current: Content) async throws -> Staged? {
        let mData = try await Fetch.data(base.appendingPathComponent("manifest.json"), limit: Fetch.maxManifest, manifest: true)
        let manifest = try JSONDecoder().decode(Manifest.self, from: mData)
        guard manifest.id == id else { throw UpdateError("Kennung \(manifest.id) passt nicht") }
        guard manifest.sample != true else { return nil }
        guard manifest.format <= Manifest.supportedFormat else { throw UpdateError("Neue Inhalte brauchen eine neuere App-Version") }
        // Älteres Format (etwa ein liegengebliebenes Release): ignorieren
        guard manifest.format == Manifest.supportedFormat else { return nil }
        if let c = current.source(id), manifest.version <= c.version { return nil }
        if let min = manifest.minApp, AppInfo.isOlder(than: min) { throw UpdateError("Neue Inhalte brauchen App \(min) oder neuer") }

        status = .downloading("\(id) v\(manifest.version)")
        let fm = FileManager.default
        let target = Content.downloadDir.appendingPathComponent(id)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        guard manifest.packs.count <= Fetch.maxPacks else { throw UpdateError("zu viele Pakete") }

        let previous = try? JSONDecoder().decode(Manifest.self, from: Data(contentsOf: target.appendingPathComponent("manifest.json")))
        for ref in manifest.packs {
            guard ContentSource.isPlainFile(ref.file) else { throw UpdateError("Dateiname \(ref.file) ungültig") }
            guard let sha = ref.sha256 else { throw UpdateError("Paket \(ref.file) ohne Prüfsumme") }
            guard let bytes = ref.bytes, bytes > 0 else { throw UpdateError("Paket \(ref.file) ohne Größe") }
            guard bytes <= Fetch.maxPack else { throw UpdateError("Paket \(ref.file) ist zu groß") }
            let dest = staging.appendingPathComponent(ref.file)
            // Unverändertes Paket aus dem vorigen Download übernehmen
            if let old = previous?.packs.first(where: { $0.file == ref.file }), old.sha256 == sha,
               let data = try? Data(contentsOf: target.appendingPathComponent(ref.file)), Self.sha256(data) == sha {
                try data.write(to: dest); continue
            }
            let data = try await Fetch.data(base.appendingPathComponent(ref.file), limit: bytes)
            guard bytes == data.count else { throw UpdateError("Größe von \(ref.file) stimmt nicht") }
            guard Self.sha256(data) == sha else { throw UpdateError("Prüfsumme von \(ref.file) stimmt nicht") }
            try data.write(to: dest, options: .atomic)
        }
        try mData.write(to: staging.appendingPathComponent("manifest.json"), options: .atomic)
        return Staged(id: id, version: manifest.version, dir: staging)
    }

    /// Entfernt heruntergeladene Inhalte; die App nutzt dann wieder das Bundle. Bricht einen laufenden Download vorher ab.
    func removeDownloads() async {
        if let t = running { t.cancel(); await t.value }
        try? FileManager.default.removeItem(at: Content.downloadDir)
        status = .idle
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    struct NotHosted: Error {}
    struct UpdateError: Error { let message: String; init(_ m: String) { message = m } }
}

/// Abruf mit Größenlimit. Außerhalb von Debug nur https, Weiterleitungen nur auf denselben Host oder auf
/// Hosts aus `ContentRedirectHosts` (Info.plist).
private enum Fetch {
    static let maxManifest = 2_000_000, maxPack = 5_000_000, maxPacks = 500

    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c, delegate: RedirectGuard(), delegateQueue: nil)
    }()

    static func isAllowed(_ url: URL) -> Bool {
        if url.scheme == "https" { return true }
        #if DEBUG
        return url.scheme == "http"
        #else
        return false
        #endif
    }

    static func data(_ url: URL, limit: Int, manifest: Bool = false) async throws -> Data {
        let (bytes, response) = try await session.bytes(from: url)
        guard let http = response as? HTTPURLResponse else { throw ContentUpdater.UpdateError("Server antwortet nicht") }
        if manifest, http.statusCode == 404 { throw ContentUpdater.NotHosted() }
        guard (200..<300).contains(http.statusCode) else {
            throw ContentUpdater.UpdateError("Server antwortet mit Fehler (\(http.statusCode))")
        }
        guard response.expectedContentLength <= Int64(limit) else { throw ContentUpdater.UpdateError("Antwort ist zu groß") }
        var out = Data()
        for try await b in bytes {
            guard out.count < limit else { throw ContentUpdater.UpdateError("Antwort ist zu groß") }
            out.append(b)
        }
        return out
    }

    final class RedirectGuard: NSObject, URLSessionTaskDelegate {
        private let hosts = Set(Bundle.main.object(forInfoDictionaryKey: "ContentRedirectHosts") as? [String] ?? [])
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            guard let url = request.url, let host = url.host, Fetch.isAllowed(url),
                  host == task.originalRequest?.url?.host || hosts.contains(host) else { return completionHandler(nil) }
            completionHandler(request)   // nil: die 3xx-Antwort selbst kommt zurück und gilt als Fehler
        }
    }
}
