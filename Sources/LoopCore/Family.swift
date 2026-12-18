import Foundation

package enum FamilyMoment: Int, Codable, CaseIterable, Sendable, Identifiable {
    case partner, birth, picnic, grandchild
    package var id: Int { rawValue }
    package var age: Int { [26, 31, 45, 65][rawValue] }
    package var title: String {
        ["소중한 사람을 만난 날", "딸이 태어난 날", "가족 소풍", "손주를 만난 날"][rawValue]
    }
    package var caption: String {
        switch self {
        case .partner: "함께 걷던 사람과 앞으로도 같이 걷기로 했습니다."
        case .birth: "딸이 태어났습니다. 작은 손을 처음 잡은 날입니다."
        case .picnic: "딸이 열네 살이 된 해, 셋이서 가을 소풍을 다녀왔습니다."
        case .grandchild: "간직해 둔 인형을 손주에게 물려주었습니다."
        }
    }
}

package struct Memory: Codable, Equatable, Sendable, Identifiable {
    package enum Kind: Codable, Equatable, Sendable {
        case birthday(Stage)
        case family(FamilyMoment)
    }
    package var id = UUID()
    package let date: Date
    package let kind: Kind
}

/// Family ages share the same clock, including pace changes and offline time.
/// Only their names and birthday milestones need storage.
package struct FamilyMember: Identifiable, Equatable, Sendable {
    package let id: FamilyMoment
    package let name: String
    package let age: Double
    package var relationship: String { id == .birth ? "딸" : "손주" }
    package var stage: Stage { Stage.at(age) }
    package var ageLabel: String {
        age < 2 ? "생후 \(Int(age * 12))개월" : "\(Int(age))세"
    }
    package var proportion: Double {
        switch stage {
        case .baby: 0.40
        case .toddler: 0.55
        case .child: 0.73
        case .teen: 0.90
        case .adult, .midlife, .senior: 0.98
        }
    }
    package var greeting: String {
        if age < 6 { return "\(name.calling), 인사하자!" }
        return "\(name.and) 같이 놀자!"
    }
}

package struct Companion: Codable, Equatable, Sendable, Identifiable {
    package var id = UUID()
    package var name: String
    // Absent in the first release. Existing saves open once in the editor.
    package var identity: CharacterIdentity?
    package let metAt: Date
    package var clock: LifeClock
    package private(set) var memories: [Memory]
    package var childName = "하루"
    package var grandchildName = "나리"
    // Goals belong to the player. An earlier generation gets credit for
    // completions made before the handover on the very same calendar day.
    package var previousChecks: Set<UUID>?

    package init(name: String = "루미", now: Date, pace: Pace = .seasons, growing: Bool = true) {
        self.name = name
        metAt = now
        clock = LifeClock(start: now, pace: pace, growing: growing)
        memories = [Memory(date: now, kind: .birthday(.baby))]
    }

    package func has(_ event: FamilyMoment) -> Bool { memories.contains { $0.kind == .family(event) } }

    package func relatives(at date: Date) -> [FamilyMember] {
        let years = clock.age(date)
        return [FamilyMoment.birth, .grandchild].compactMap { event in
            guard has(event), years >= Double(event.age) else { return nil }
            return FamilyMember(
                id: event, name: event == .birth ? childName : grandchildName,
                age: years - Double(event.age))
        }
    }
    /// Filling in all milestones on launch avoids skipped birthdays when offline.
    @discardableResult
    package mutating func advance(to now: Date) -> [Memory] {
        let years = clock.age(now)
        var added: [Memory] = []
        for stage in Stage.allCases where Double(stage.firstYear) <= years {
            if !memories.contains(where: { $0.kind == .birthday(stage) }) {
                added.append(Memory(date: clock.date(at: stage.firstYear), kind: .birthday(stage)))
            }
        }
        for event in FamilyMoment.allCases where Double(event.age) <= years && !has(event) {
            added.append(Memory(date: clock.date(at: event.age), kind: .family(event)))
        }
        added.sort { $0.date < $1.date }
        memories += added
        return added
    }

    package mutating func changePace(_ pace: Pace, at now: Date) {
        advance(to: now)
        clock.change(pace, at: now)
    }

    /// Milestones reached so far are recorded before the clock stops.
    package mutating func setGrowing(_ on: Bool, at now: Date) {
        advance(to: now)
        clock.setGrowing(on, at: now)
    }

    /// A baby again. Birthdays and family days of the life so far go with it.
    package mutating func startOver(at now: Date) {
        clock.restart(at: now)
        memories = [Memory(date: now, kind: .birthday(.baby))]
    }
}
