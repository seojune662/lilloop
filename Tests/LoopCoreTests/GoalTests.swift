import Foundation
import Testing
import LoopCore

@Suite struct GoalTests {
    let now = Day(Date()).noon
    private var day: Day { Day(now) }

    @Test func deadlinesAndStreaks() {
        var game = Game(now: now)
        let daily = Goal(title: "매일", habit: .work, created: day)
        let once = Goal(title: "한 번", habit: .dream, repeats: false, created: day)
        game.saveGoal(daily)
        game.saveGoal(once)
        #expect(game.todaysGoals(day).count == 2)
        game.toggleGoal(once.id, day: day)
        game.toggleGoal(daily.id, day: day)
        #expect(game.todaysGoals(day).count == 2)
        #expect(game.todaysGoals(day.shifted(1)).count == 1)
        #expect(game.goals[0].streak(day.shifted(1)) == 1)
        game.toggleGoal(daily.id, day: day.shifted(1))
        #expect(game.goals[0].streak(day.shifted(1)) == 2)
        #expect(game.goals[0].streak(day.shifted(3)) == 0)
        #expect(game.toggleGoal(once.id, day: day.shifted(1)) == false)
        #expect(game.goals[1].completed.count == 1)
    }

    @Test func validationAndEditing() {
        var game = Game(now: now)
        game.saveGoal(Goal(title: "\n ", habit: .work, created: day))
        #expect(game.goals.isEmpty)
        var goal = Goal(title: "  집중   ", habit: .work, minutes: 600, created: day)
        game.saveGoal(goal)
        #expect(game.goals[0].title == "집중")
        #expect(game.goals[0].minutes == 180)
        game.toggleGoal(goal.id, day: day)
        goal.title = "기초 공부"
        goal.habit = .study
        goal.archived = true
        game.saveGoal(goal)
        #expect(game.goals[0].completed == [day])
        #expect(game.todaysGoals(day).isEmpty)
        #expect(game.growth(on: day).strongest == .study)
        game.deleteGoal(goal.id)
        #expect(game.growth(on: day).completions == 0)
    }

    @Test func timerPauseResumeAndOnlyOneCompletion() throws {
        var game = Game(now: now)
        let goal = Goal(title: "집중", habit: .work, minutes: 2, created: day)
        let other = Goal(title: "공부", habit: .study, minutes: 10, created: day)
        game.saveGoal(goal)
        game.saveGoal(other)
        #expect(game.startTimer(for: goal.id, at: now) == true)
        #expect(game.startTimer(for: other.id, at: now) == false)
        game.timer?.toggle(at: now.addingTimeInterval(80))
        #expect(game.timer?.remaining(now.addingTimeInterval(3000)) == 40)
        game.timer?.toggle(at: now.addingTimeInterval(3000))
        #expect(game.resolveTimer(at: now.addingTimeInterval(3039)) == nil)
        #expect(game.resolveTimer(at: now.addingTimeInterval(3040))?.id == goal.id)
        #expect(game.resolveTimer(at: now.addingTimeInterval(4000)) == nil)
        #expect(game.goals[0].completed.count == 1)
        #expect(game.timer == nil)
        #expect(game.activities.isEmpty)
    }

    @Test func timerAtMidnightIsAppliedToScheduledDay() {
        let start = Calendar.current.startOfDay(for: now).addingTimeInterval(-30)
        var game = Game(now: start)
        let goal = Goal(title: "늦게 읽기", habit: .study, minutes: 1, created: Day(start))
        game.saveGoal(goal)
        game.startTimer(for: goal.id, at: start)
        game.resolveTimer(at: day.shifted(2).noon)
        #expect(game.goals[0].completed == [day])
        #expect(!game.goals[0].isDone(day.shifted(2)))
    }

    @Test func manualCheckOrDeletionCancelsTimer() {
        var game = Game(now: now)
        let goal = Goal(title: "명상", habit: .rest, minutes: 5, created: day)
        game.saveGoal(goal)
        game.startTimer(for: goal.id, at: now)
        game.toggleGoal(goal.id, day: day)
        #expect(game.timer == nil)
        game.toggleGoal(goal.id, day: day)
        game.startTimer(for: goal.id, at: now)
        game.deleteGoal(goal.id)
        #expect(game.timer == nil)
        #expect(game.resolveTimer(at: now.addingTimeInterval(9999)) == nil)
    }
}
