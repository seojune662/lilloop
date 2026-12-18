import Foundation

/// Rules describe the domains the user typed, never the addresses they visited.
/// Each rule covers that host and its subdomains. The most specific rule wins.
/// A nil category is an explicit exclusion, including under an allowed parent.
package struct SiteRule: Codable, Equatable, Sendable, Identifiable {
    package var id: String { domain }
    package let domain: String
    package var category: ActivityKind?

    package init?(_ input: String, category: ActivityKind?) {
        guard let domain = Self.normalize(input) else { return nil }
        self.domain = domain
        self.category = category
    }

    private static func normalize(_ input: String) -> String? {
        var candidate = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if candidate.last == "." { candidate.removeLast() }
        guard candidate.count <= 253, candidate.contains("."),
            candidate.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 })
        else { return nil }
        let parts = candidate.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.allSatisfy({ !$0.isEmpty && $0.count <= 63 && $0.first != "-" && $0.last != "-" }),
            let last = parts.last, last.count >= 2, last.contains(where: { $0.isLetter })
        else { return nil }
        return candidate
    }

    package static func classify(_ url: URL, rules: [SiteRule]) -> ActivityKind? {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
            let host = url.host, let normalized = normalize(host)
        else { return nil }
        let match = rules.filter { normalized == $0.domain || normalized.hasSuffix("." + $0.domain) }
            .max { $0.domain.count < $1.domain.count }
        return match?.category
    }
}

package extension AppRule {
    var supportsSites: Bool {
        [
            "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.google.Chrome",
            "com.google.Chrome.beta", "com.microsoft.edgemac", "com.brave.Browser",
            "company.thebrowser.Browser", "company.thebrowser.dia", "org.mozilla.firefox",
        ].contains(id)
    }
    var usesSites: Bool { supportsSites && !(sites ?? []).isEmpty }
}
