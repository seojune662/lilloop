import Foundation

/// Gallery illustrations are editable starting points, never constraints on a
/// person's appearance. Free-form and multiple selections use the same model.
package struct OriginChoice: Identifiable, Sendable {
    package let title: String
    package let sample: Look
    package let color: Int
    package var id: String { title }
    init(_ title: String, _ sample: Look, _ color: Int) {
        self.title = title; self.sample = sample; self.color = color
    }
    package static let gallery: [OriginChoice] = [
        .init("아프리카계", .second, 0xF8CD7C),
        .init("유럽계", .ninth, 0xC1D8E9),
        .init("남아시아계", .fourth, 0xEDB297),
        .init("동아시아계", .first, 0xC2DBB7),
        .init("라틴아메리카계", .fifth, 0xD9C5E9),
        .init("서아시아계", .seventh, 0xF5D29F),
        .init("아메리카 원주민", .sixth, 0xE5B9B3),
        .init("북아프리카계", .twelfth, 0xD7DAAE),
        .init("동남아시아계", .tenth, 0xE8C6A3),
        .init("태평양 제도계", .eighth, 0xB0D9D1),
        .init("중앙아시아계", .third, 0xC1CDE0),
        .init("오세아니아 원주민", .eleventh, 0xE8BBA8),
    ]
    package static let more = CharacterIdentity.suggestions.filter { label in !gallery.contains { $0.title == label } }
}
package extension ProfileDraft {
    var hasRoots: Bool {
        var copy = self
        copy.acceptPending()
        return !copy.roots.isEmpty
    }
    var canBegin: Bool { hasRoots && !cleanName.isEmpty }
    mutating func startWith(_ choice: OriginChoice) {
        let wasEmpty = roots.isEmpty
        toggle(choice.title)
        if wasEmpty {
            look = choice.sample
            features = .preset(choice.sample)
        }
    }
    mutating func chooseRandomFeatures() {
        features = Features(
            Features.Skin.allCases.randomElement()!, Features.Hair.allCases.randomElement()!,
            Features.Pigment.allCases.randomElement()!, Features.Iris.allCases.randomElement()!)
    }
}
package extension Game {
    /// A 0.1 auto-save could be written before anyone had touched the game.
    /// Preserve elapsed time and every entry when a player has done anything.
    var hasPlayHistory: Bool {
        let p = companion
        return p.identity != nil || p.name != "루미" || p.memories.count > 1 || !goals.isEmpty || !activities.isEmpty
            || !ancestors.isEmpty || !care.isEmpty || timer != nil || monitoring != Monitoring()
            || preferences != Preferences() || portraits != nil
            || (p.clock.pace != .standard && p.clock.pace != .seasons)
    }
}
