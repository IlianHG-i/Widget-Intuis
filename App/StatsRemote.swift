import Foundation

/// Serveur de stats facultatif (dossier server/ du depot) : s'il est configure, l'app y lit l'historique
/// au lieu du CSV local. Adresse et cle sont gardees dans les reglages de l'app, jamais dans le code ni git.
enum StatsRemote {
    enum RemoteError: LocalizedError {
        case notConfigured, http(Int)
        var errorDescription: String? {
            switch self {
            case .notConfigured: return "Serveur non configuré"
            case .http(401): return "Clé refusée par le serveur"
            case .http(let c): return "Erreur serveur \(c)"
            }
        }
    }

    static let urlKey = "statsServerURL"
    static let keyKey = "statsServerKey"

    static var baseURL: String {
        get { (UserDefaults.standard.string(forKey: urlKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        set { UserDefaults.standard.set(newValue, forKey: urlKey) }
    }
    static var apiKey: String {
        get { (UserDefaults.standard.string(forKey: keyKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        set { UserDefaults.standard.set(newValue, forKey: keyKey) }
    }
    static var isConfigured: Bool { !baseURL.isEmpty && !apiKey.isEmpty }

    private static func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil) throws -> URLRequest {
        guard isConfigured, var c = URLComponents(string: baseURL) else { throw RemoteError.notConfigured }
        c.path = (c.path.hasSuffix("/") ? String(c.path.dropLast()) : c.path) + path
        c.queryItems = query.isEmpty ? nil : query
        guard let url = c.url else { throw RemoteError.notConfigured }
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.timeoutInterval = 15
        r.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        r.httpBody = body
        return r
    }

    private static func run(_ r: URLRequest) async throws -> Data {
        let (data, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw RemoteError.http(code) }
        return data
    }

    /// Releves du serveur depuis `since`.
    static func load(since: Date) async throws -> [Sample] {
        let r = try request("/history.csv", query: [URLQueryItem(name: "since", value: String(Int(since.timeIntervalSince1970)))])
        let data = try await run(r)
        // Analyse hors du fil principal
        return await Task.detached(priority: .userInitiated) {
            StatsLog.samples(fromCSV: String(decoding: data, as: UTF8.self), since: since)
        }.value
    }

    /// Verifie l'adresse et la cle (appel authentifie).
    static func test() async throws {
        let r = try request("/history.csv", query: [URLQueryItem(name: "since", value: String(Int(Date().timeIntervalSince1970)))])
        _ = try await run(r)
    }

    /// Envoie le CSV local au serveur (les doublons sont ignores). Renvoie (lignes lues, lignes ajoutees).
    static func uploadLocalCSV() async throws -> (read: Int, added: Int) {
        let body = try Data(contentsOf: StatsLog.fileURL)
        let data = try await run(try request("/import", method: "POST", body: body))
        let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Int] ?? [:]
        return (j["read"] ?? 0, j["added"] ?? 0)
    }
}
