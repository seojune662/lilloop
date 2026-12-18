import Foundation

/// Where the store's server is, and which of its two sides is spoken to.
/// Sandbox money is not money: the two never share an address, a file or
/// a save.
package struct StoreSite: Equatable, Sendable {
    package enum Environment: String, Codable, Sendable { case live, sandbox }

    /// Scheme, host and port only.
    package let origin: URL
    package let environment: Environment

    /// The published site. Real money.
    package static let production = StoreSite(origin: "https://www.lilloop.app", environment: .live)!

    package init?(origin text: String, environment: Environment) {
        guard let parts = URLComponents(string: text), parts.scheme == "https", let host = parts.host, !host.isEmpty,
            parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
            parts.path.isEmpty || parts.path == "/"
        else { return nil }
        var clean = URLComponents()
        clean.scheme = "https"
        clean.host = host.lowercased()
        clean.port = parts.port == 443 ? nil : parts.port
        guard let url = clean.url else { return nil }
        origin = url
        self.environment = environment
    }

    package func endpoint(_ name: String) -> URL {
        origin.appendingPathComponent("api").appendingPathComponent(environment.rawValue).appendingPathComponent(name)
    }

    /// Only a page of the store's own site is handed to the browser.
    package func trusts(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.scheme == "https",
            parts.user == nil, parts.password == nil, let host = parts.host
        else { return false }
        return host.lowercased() == origin.host && (parts.port == 443 ? nil : parts.port) == origin.port
    }

    /// The switch. Off unless the build was made to sell (`LLStoreSales` in
    /// Info.plist): then nothing here is used and no request is ever made.
    /// A development build can be pointed at a sandbox server instead.
    package static func resolve(salesFlag: Bool, variables: [String: String]) -> StoreSite? {
        #if DEBUG
        if let mode = variables["LILLOOP_STORE"] {
            // A run that asked for the sandbox never falls through to real money.
            guard mode == "sandbox", let origin = variables["LILLOOP_STORE_ORIGIN"] else { return nil }
            return StoreSite(origin: origin, environment: .sandbox)
        }
        #endif
        return salesFlag ? .production : nil
    }

    /// A sandbox run keeps its own save, beside the real one.
    package func saveDirectory(beside live: URL) -> URL {
        environment == .live
            ? live : live.deletingLastPathComponent().appendingPathComponent("LilLoop-Sandbox", isDirectory: true)
    }
}
