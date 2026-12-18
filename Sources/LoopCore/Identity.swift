import Foundation

/// Art keys and the words chosen for the character's background are independent.
/// A portrait must never imply a particular heritage or a gameplay attribute.
package enum Look: Int, CaseIterable, Identifiable, Codable, Sendable {
    case first, second, third, fourth, fifth, sixth
    case seventh, eighth, ninth, tenth, eleventh, twelfth
    case classic
    package var id: Int { rawValue }
    package var prefersPlaySuit: Bool { (7...11).contains(id) }
    package static let natural = Array(allCases.dropLast())

    package var description: String {
        switch self {
        case .first: "검은 잔머리와 호기심 어린 눈빛"
        case .second: "짧은 곱슬머리와 보조개"
        case .third: "붉은빛 금발과 발끝을 보는 눈"
        case .fourth: "부드러운 검은 웨이브와 기울인 고개"
        case .fifth: "밤색 곱슬머리와 수줍은 미소"
        case .sixth: "짙은 흑발과 동그란 볼"
        case .seventh: "이마를 덮은 갈색 곱슬머리"
        case .eighth: "가르마를 탄 검은 머리와 옅은 미소"
        case .ninth: "연한 금발과 들고 있는 작은 손"
        case .tenth: "가지런한 앞머리와 옆을 보는 눈"
        case .eleventh: "양쪽에 풍성한 곱슬머리"
        case .twelfth: "밝은 갈색 웨이브와 내려다보는 미소"
        case .classic: "니트 모자와 토끼 인형"
        }
    }
}

package struct CharacterIdentity: Codable, Equatable, Sendable {
    package let look: Look
    package let roots: [String]
    /// Older saves have no miniature yet. They always visit the new creator once.
    package let features: Features?
    package static let suggestions = [
        "동아시아계", "동남아시아계", "남아시아계", "중앙아시아계",
        "서아시아계", "아프리카계", "북아프리카계", "유럽계",
        "라틴아메리카계", "아메리카 원주민", "태평양 제도계", "오세아니아 원주민",
        "흑인", "백인", "아시아인", "복합 배경",
    ]

    package init(look: Look, roots: [String] = [], features: Features? = nil) {
        self.look = look
        self.features = features
        var seen = Set<String>()
        self.roots = roots.compactMap { input in
            let value = Self.clean(input)
            guard !value.isEmpty, seen.insert(value.lowercased()).inserted else { return nil }
            return value
        }
    }

    package static func clean(_ input: String) -> String {
        let parts = input.precomposedStringWithCanonicalMapping.split(whereSeparator: { $0.isWhitespace })
        return String(parts.joined(separator: " ").prefix(48))
    }
}

package extension Companion {
    var look: Look { identity?.look ?? .classic }
    var features: Features { identity?.features ?? Features.preset(look) }
}

/// All three setup pages edit a copy. The game only sees the accepted draft.
package struct ProfileDraft: Equatable, Sendable {
    package var name: String
    package var look: Look
    package var features: Features
    package var pace: Pace
    package private(set) var roots: [String]
    package var pending = ""
    package var identity: CharacterIdentity { CharacterIdentity(look: look, roots: roots, features: features) }
    package var cleanName: String { String(CharacterIdentity.clean(name).prefix(10)) }
    package var custom: [String] { roots.filter { !CharacterIdentity.suggestions.contains($0) } }

    package init(game: Game, firstLaunch: Bool = false) {
        let person = game.companion
        let unplayed =
            person.identity == nil && game.ancestors.isEmpty && game.goals.isEmpty && game.activities.isEmpty
            && game.care.isEmpty && game.timer == nil && person.memories.count == 1 && game.preferences == Preferences()
            && game.monitoring == Monitoring() && person.name == "루미" && person.clock.pace == .standard
        name = firstLaunch && !game.hasPlayHistory ? "" : person.name
        look = person.identity?.look ?? (firstLaunch || unplayed ? .first : .classic)
        features = person.identity?.features ?? Features.preset(look)
        pace = unplayed ? .seasons : person.clock.pace
        roots = person.identity?.roots ?? []
    }

    package mutating func toggle(_ value: String) {
        let value = CharacterIdentity.clean(value)
        guard !value.isEmpty else { return }
        if let index = roots.firstIndex(where: { $0.lowercased() == value.lowercased() }) {
            roots.remove(at: index)
        } else {
            roots.append(value)
        }
    }

    package mutating func acceptPending() {
        let additions = pending.components(separatedBy: CharacterSet(charactersIn: ",，、\n"))
        roots = CharacterIdentity(look: look, roots: roots + additions).roots
        pending = ""
    }

    package mutating func clear() {
        pending = ""
        roots = []
    }
}

package extension Game {
    /// 사용자 결정(2026-12-18): 처음에는 이름만 적는다. 고양이와 아기 중 하나로 시작하고,
    /// 성장은 원하는 사람이 나중에 켠다. A save that was already played keeps its
    /// age, its clock and everything it had.
    mutating func begin(name: String, with starter: DesktopActor, look: Look, at now: Date, firstLaunch: Bool) {
        let clean = String(CharacterIdentity.clean(name).prefix(10))
        guard !clean.isEmpty, DesktopActor.starters.contains(starter) else { return }
        // Nobody has lived here yet. A size or a switch moved while the first
        // screen was up is a setting, not a life to carry on.
        let fresh = firstLaunch && isUnlived
        // What was bought is kept apart, in `licensed`.
        let kept = fresh ? [] : free
        configure(completed(look), name: clean, pace: companion.clock.pace, at: now, firstLaunch: firstLaunch)
        if fresh {
            companion.clock = LifeClock(start: now, pace: .seasons, growing: false)
            preferences.desktop.view = .wall
        }
        collection = DesktopActor.allCases.filter { $0 == starter || kept.contains($0) }
        preferences.desktop.character = starter
    }

    /// An earlier save goes on as it was. Only the name can be corrected on
    /// the way in: the character it wore, its look, its age, its clock and
    /// every record stay, and a look from before the miniature is completed
    /// so that this is asked once.
    mutating func resume(name: String) {
        let clean = String(CharacterIdentity.clean(name).prefix(10))
        guard !clean.isEmpty else { return }
        companion.name = clean
        companion.identity = completed(.classic)
    }

    /// Whether the character has been met. Until then the window opens on
    /// the first screen.
    var isSetUp: Bool { companion.identity?.features != nil }

    /// The look this save has, with what later versions added to it. A save
    /// with no look at all gets `fallback`.
    private func completed(_ fallback: Look) -> CharacterIdentity {
        guard let old = companion.identity else {
            return CharacterIdentity(look: fallback, features: .preset(fallback))
        }
        return CharacterIdentity(look: old.look, roots: old.roots, features: old.features ?? .preset(old.look))
    }

    /// No look was chosen and nothing was recorded: there is no life here
    /// whose age, days or goals would have to be kept.
    var isUnlived: Bool {
        companion.identity == nil && ancestors.isEmpty && goals.isEmpty && activities.isEmpty && care.isEmpty
            && timer == nil && companion.memories.count == 1
    }

    /// Reopening a previous install must preserve every milestone, day and goal.
    /// Only a fresh, not-yet-saved character starts its clock on confirmation.
    mutating func configure(_ identity: CharacterIdentity, name: String, pace: Pace, at now: Date, firstLaunch: Bool) {
        let clean = String(CharacterIdentity.clean(name).prefix(10))
        guard !clean.isEmpty else { return }
        if firstLaunch && isUnlived {
            companion = Companion(name: clean, now: now, pace: pace)
        } else {
            companion.name = clean
            companion.changePace(pace, at: now)
        }
        companion.identity = identity
    }
}
