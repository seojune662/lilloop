import Foundation

package enum Disposition: String, Sendable {
    case weary, uneasy, calm, bright
    package var title: String {
        switch self {
        case .weary: "기운 없음"
        case .uneasy: "조금 지침"
        case .calm: "안정"
        case .bright: "활기참"
        }
    }
    package var isTired: Bool { self == .weary || self == .uneasy }
}

/// All scores are projections of editable source records. No additive side
/// effects: undoing a completion or reclassifying time always works in reverse.
package struct Growth: Equatable, Sendable {
    package let bond: Int
    package let mood: Int
    package let disposition: Disposition
    package let completions: Int
    package let learning: [Habit: Int]
    package let effortToday: Int
    package let restToday: Int
    package let excessToday: Int
    package let consecutiveExcess: Int
    package let direction: DirectionOfGrowth
    package let character: String
    package let reflection: String
    package var strongest: Habit? {
        Habit.allCases.filter { learning[$0, default: 0] > 0 }.max {
            learning[$0, default: 0] < learning[$1, default: 0]
        }
    }

    package init(game: Game, today: Day) {
        let firstDay = Day(game.companion.metAt)
        var lessons: [Habit: Int] = [:]
        var checks: [Day: Int] = [:]
        for goal in game.goals {
            for day in goal.completed where day >= firstDay && day <= today {
                if day == firstDay && game.companion.previousChecks?.contains(goal.id) == true { continue }
                checks[day, default: 0] += 1
                lessons[goal.habit, default: 0] += 1
            }
        }
        learning = lessons
        completions = checks.values.reduce(0, +)
        let care = game.care.filter { $0.day >= firstDay && $0.day <= today }
        let bonding = care.reduce(0) { $0 + $1.interactions * 2 }
        bond = min(100, 15 + bonding + checks.values.reduce(0) { $0 + min(3, $1) * 5 })

        var totals: [Day: DailyTotals] = [:]
        for entry in game.activities where entry.day >= firstDay && entry.day <= today {
            totals[entry.day, default: DailyTotals()].add(entry)
        }
        let allowance = Double(max(0, game.monitoring.allowanceMinutes)) * 60
        let now = totals[today] ?? DailyTotals()
        effortToday = min(8, Int(now.focus / 900) * 2)
        restToday = min(4, Int(now.rest / 900))
        excessToday = Int(max(0, now.leisure - allowance) / 60)

        var streak = 0
        var cursor = today
        while let value = totals[cursor], value.leisure >= allowance + 600, streak < Game.retentionDays {
            streak += 1
            cursor = cursor.shifted(-1)
        }
        consecutiveExcess = streak

        var emotion = 72.0
        for d in 0..<7 {
            let date = today.shifted(-d)
            let t = totals[date] ?? DailyTotals()
            let over = Int(max(0, t.leisure - allowance) / 600)
            let strain = min(32, over * 4)
            let work = min(8, Int(t.focus / 900) * 2)
            let rest = min(4, Int(t.rest / 900))
            let goals = min(3, checks[date, default: 0]) * 6
            let kindness = care.first { $0.day == date }?.interactions ?? 0
            emotion += Double(work + rest + goals + kindness - strain) * pow(0.68, Double(d))
        }
        mood = min(100, max(0, Int(emotion.rounded())))
        switch mood {
        case ..<32: disposition = .weary
        case ..<57: disposition = .uneasy
        case ..<80: disposition = .calm
        default: disposition = .bright
        }

        // Longer-lived character direction is intentionally slower than mood.
        let hardDays = totals.values.filter { $0.leisure >= allowance + 1_800 }.count
        let focusedDays = totals.values.filter { $0.focus >= 1_800 }.count
        let cutoff = today.shifted(1 - Game.retentionDays)
        let practiced = checks.keys.filter { $0 >= cutoff }.count + focusedDays
        let strength = Habit.allCases.filter { lessons[$0, default: 0] > 0 }.max {
            lessons[$0, default: 0] < lessons[$1, default: 0]
        }
        if hardDays >= 3 && hardDays > practiced {
            direction = .withdrawn
            character = "마음을 닫는 중"
            reflection = "오락 한도를 크게 넘긴 날이 누적되었습니다. 목표를 지키는 날이 늘면 회복됩니다."
        } else if let strength {
            direction = .learning(strength)
            character = "\(strength.lesson.object) 배우는 중"
            reflection =
                "가장 자주 지킨 \(strength.label) 목표에서 \(strength.lesson.object) 얻었습니다. 지금까지 완료한 목표는 \(completions)회입니다."
        } else if focusedDays > 0 {
            direction = .learning(.work)
            character = "집중하는 힘을 키우는 중"
            reflection = "기록된 집중 시간이 한 가지에 오래 몰두하는 성향으로 이어지고 있습니다."
        } else {
            direction = .curious
            character = "세상을 알아가는 중"
            reflection = "아직 뚜렷한 성향이 없습니다. 지킨 목표의 종류에 따라 성향이 정해집니다."
        }
    }
}
