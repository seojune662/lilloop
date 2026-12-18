import Foundation

package enum Habit: String, CaseIterable, Codable, Sendable {
    case study, exercise, work, kindness, rest, dream
    package var label: String {
        switch self {
        case .study: "공부"
        case .exercise: "운동"
        case .work: "몰입"
        case .kindness: "관계"
        case .rest: "회복"
        case .dream: "도전"
        }
    }
    package var lesson: String {
        switch self {
        case .study: "호기심"
        case .exercise: "활력"
        case .work: "끈기"
        case .kindness: "다정함"
        case .rest: "여유"
        case .dream: "용기"
        }
    }
}

package struct Goal: Codable, Equatable, Sendable, Identifiable {
    package let id: UUID
    package var title: String
    package var habit: Habit
    package var repeats: Bool
    package var minutes: Int
    package let created: Day
    package var archived = false
    package var completed: [Day] = []

    package init(title: String, habit: Habit, repeats: Bool = true, minutes: Int = 0, created: Day) {
        id = UUID()
        self.title = title
        self.habit = habit
        self.repeats = repeats
        self.minutes = minutes
        self.created = created
    }

    package func isDone(_ day: Day) -> Bool {
        repeats ? completed.contains(day) : completed.contains(where: { $0 <= day })
    }
    package func visible(on day: Day) -> Bool {
        !archived && created <= day && (repeats || !isDone(day) || completed.contains(day))
    }
    package func streak(_ day: Day) -> Int {
        guard repeats else { return isDone(day) ? 1 : 0 }
        let dates = Set(completed)
        var cursor = dates.contains(day) ? day : day.shifted(-1)
        var count = 0
        while dates.contains(cursor) && count < dates.count {
            count += 1
            cursor = cursor.shifted(-1)
        }
        return count
    }
}

package struct FocusTimer: Codable, Equatable, Sendable {
    package let goalID: UUID
    package let total: TimeInterval
    package private(set) var started: Date?
    private var remainingOnStart: TimeInterval
    package var running: Bool { started != nil }

    package init(goal: Goal, now: Date) {
        goalID = goal.id
        total = TimeInterval(max(1, goal.minutes)) * 60
        remainingOnStart = total
        started = now
    }
    package var finishDate: Date? { started?.addingTimeInterval(remainingOnStart) }
    package func remaining(_ now: Date) -> TimeInterval {
        guard let started else { return remainingOnStart }
        return max(0, remainingOnStart - max(0, now.timeIntervalSince(started)))
    }
    package mutating func toggle(at now: Date) {
        if running {
            remainingOnStart = remaining(now)
            started = nil
        } else {
            started = now
        }
    }
}
