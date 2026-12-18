import Foundation

/// A release number such as 0.4.0. Tags are written "v0.4.0"; a tag with a
/// suffix ("v0.5.0-beta") is not a release anyone is offered.
package struct AppVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    package let parts: [Int]

    package init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespaces)
        if text.first == "v" || text.first == "V" { text.removeFirst() }
        let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(pieces.count) else { return nil }
        var parts: [Int] = []
        for piece in pieces {
            guard !piece.isEmpty, piece.allSatisfy(\.isASCII), piece.allSatisfy(\.isNumber),
                let number = Int(piece)
            else { return nil }
            parts.append(number)
        }
        self.parts = parts
    }

    package var description: String { parts.map(String.init).joined(separator: ".") }

    /// 0.4 and 0.4.0 are the same release.
    package static func == (a: AppVersion, b: AppVersion) -> Bool { a.padded(to: b) == b.padded(to: a) }
    package func hash(into hasher: inout Hasher) {
        var trimmed = parts
        while trimmed.count > 1, trimmed.last == 0 { trimmed.removeLast() }
        hasher.combine(trimmed)
    }
    package static func < (a: AppVersion, b: AppVersion) -> Bool {
        a.padded(to: b).lexicographicallyPrecedes(b.padded(to: a))
    }
    private func padded(to other: AppVersion) -> [Int] {
        parts + Array(repeating: 0, count: max(0, other.parts.count - parts.count))
    }
}

/// The newest published release, as GitHub describes it.
package struct UpdateRelease: Equatable, Sendable {
    package var version: AppVersion
    package var tag: String
    package var page: URL?
    package var download: URL
    package var name: String
    package var size: Int
    /// Lowercase hex, when GitHub lists one for the file.
    package var sha256: String?
}

/// The update check asks one public address and reads one answer. Nothing
/// about the person or the Mac goes with the question.
package enum UpdateFeed {
    package static let owner = "seojune662"
    package static let repository = "lilloop"
    package static let latest = URL(string: "https://api.github.com/repos/\(owner)/\(repository)/releases/latest")!

    private struct Payload: Decodable {
        var tag_name: String
        var draft: Bool?
        var prerelease: Bool?
        var html_url: String?
        var assets: [Asset]
    }
    private struct Asset: Decodable {
        var name: String
        var size: Int
        var browser_download_url: String
        var digest: String?
        var state: String?
    }

    /// The release, or nil when the answer offers nothing installable: a
    /// draft, a prerelease, a tag that is not a version, or no disk image
    /// stored on the project's own release page.
    package static func release(from data: Data) throws -> UpdateRelease? {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard payload.draft != true, payload.prerelease != true,
            let version = AppVersion(payload.tag_name)
        else { return nil }
        let prefix = "/\(owner)/\(repository)/releases/download/"
        let images = payload.assets.filter { asset in
            guard asset.name.lowercased().hasSuffix(".dmg"), asset.state.map({ $0 == "uploaded" }) ?? true,
                asset.size > 0, let url = URL(string: asset.browser_download_url)
            else { return false }
            return url.scheme == "https" && url.host == "github.com" && url.path.hasPrefix(prefix)
        }
        // One image is the rule; with several, the universal one.
        guard let asset = images.first(where: { $0.name.lowercased().contains("universal") }) ?? images.first,
            let download = URL(string: asset.browser_download_url)
        else { return nil }
        var sha256: String?
        if let digest = asset.digest?.lowercased(), digest.hasPrefix("sha256:") {
            let hex = String(digest.dropFirst("sha256:".count))
            if hex.count == 64, hex.allSatisfy(\.isHexDigit) { sha256 = hex }
        }
        let page = payload.html_url.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" && $0.host == "github.com" ? $0 : nil }
        return UpdateRelease(
            version: version, tag: payload.tag_name, page: page, download: download, name: asset.name,
            size: asset.size, sha256: sha256)
    }

    /// Whether a check that last ran at `last` is due again at `now`.
    package static func due(last: Date?, now: Date, every interval: TimeInterval) -> Bool {
        guard let last else { return true }
        // A clock set back must not stop the checks for good.
        return now.timeIntervalSince(last) >= interval || last > now.addingTimeInterval(60)
    }
}
