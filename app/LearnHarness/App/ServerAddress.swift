import Foundation

/// The LearnHarness server address. The app stores it in UserDefaults under
/// `serverURL`. The Settings app edits the same key through Settings.bundle,
/// so the stored text may be raw user input and is cleaned up on every read.
enum ServerAddress {
    static let key = "serverURL"

    static var current: URL? {
        normalize(UserDefaults.standard.string(forKey: key) ?? "")
    }

    static func save(_ url: URL) {
        UserDefaults.standard.set(url.absoluteString, forKey: key)
    }

    /// Accepts "macbook.example.ts.net", "https://host:8443/" and similar.
    /// A missing scheme means HTTPS. Returns nil for anything that isn't an
    /// http or https address with a host.
    static func normalize(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard var parts = URLComponents(string: text),
              let scheme = parts.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty
        else { return nil }
        parts.scheme = scheme
        parts.host = host.lowercased()
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        parts.query = nil
        parts.fragment = nil
        return parts.url
    }

    /// True when `url` points at the same host and port as `server`.
    static func sameServer(_ url: URL, _ server: URL) -> Bool {
        guard let host = url.host?.lowercased(), host == server.host?.lowercased() else { return false }
        return port(of: url) == port(of: server)
    }

    static func port(of url: URL) -> Int {
        if let port = url.port { return port }
        return url.scheme?.lowercased() == "http" ? 80 : 443
    }
}
