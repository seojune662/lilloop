import Testing
import Foundation
import LoopCore

@Suite struct GrowthTests {
    let date = Day(Date()).noon
    var day: Day { Day(date) }
    var start: Date { day.shifted(-10).noon }

    @Test func habitsProduceDistinctLearning() {
        for habit in Habit.allCases {
            var game = Game(now: date)
            let goal = Goal(title: "오늘", habit: habit, created: day)
            let before = game.growth(on: day)
            game.saveGoal(goal)
            #expect(game.toggleGoal(goal.id, day: day) == true)
            let after = game.growth(on: day)
            #expect(after.mood == before.mood + 6)
            #expect(after.bond == before.bond + 5)
            #expect(after.strongest == habit)
            #expect(after.character.contains(habit.lesson))
            #expect(game.toggleGoal(goal.id, day: day) == false)
            #expect(game.growth(on: day) == before)
        }
    }

    @Test func dailyCapsAndReset() {
        var game = Game(now: date)
        for _ in 1...30 { game.interact(day) }
        #expect(game.growth(on: day).bond == 21)
        game.interact(day.shifted(1))
        #expect(game.growth(on: day.shifted(1)).bond == 23)
        #expect(game.growth(on: day).bond == 21)
    }

    @Test func leisureIsNotAutomaticallyBad() {
        var game = Game(now: start)
        game.monitoring.allowanceMinutes = 60
        let before = game.growth(on: day)
        let video = Activity(day: day, label: "영상", seconds: 3600, category: .leisure)
        game.record(video)
        #expect(game.growth(on: day) == before)
        game.correct(video.id, category: .leisure, seconds: 4200)
        #expect(game.growth(on: day).mood == before.mood - 4)
        game.correct(video.id, category: .leisure, seconds: 86_400)
        #expect(game.growth(on: day).mood == before.mood - 32)
        game.correct(video.id, category: .neutral, seconds: 86_400)
        #expect(game.growth(on: day) == before)
    }

    @Test func longPatternsAndRepair() {
        var game = Game(now: start)
        let untouched = game.growth(on: day)
        for past in 0...4 {
            game.record(Activity(day: day.shifted(-past), label: "게임", seconds: 10800, category: .leisure))
        }
        let tired = game.growth(on: day)
        #expect(tired.mood < 32)
        #expect(tired.consecutiveExcess == 5)
        #expect(tired.disposition == .weary)
        #expect(tired.character.contains("닫는"))
        for row in game.activities { game.correct(row.id, category: .focus, seconds: row.seconds) }
        let flourishing = game.growth(on: day)
        #expect(flourishing.mood > untouched.mood)
        #expect(flourishing.disposition == .bright)
        #expect(flourishing.consecutiveExcess == 0)
        game.eraseActivities()
        #expect(game.growth(on: day) == untouched)
    }

    @Test func moodRecoversOverTime() {
        var game = Game(now: start)
        game.record(Activity(day: day, label: "영화", seconds: 10000, category: .leisure))
        #expect(game.growth(on: day).mood < game.growth(on: day.shifted(1)).mood)
        #expect(game.growth(on: day.shifted(7)).mood == 72)
    }

    @Test func adultBanterRequiresAllThreeConditions() {
        var game = Game(now: date)
        game.companion.changePace(.quick, at: date)
        let later = date.addingTimeInterval(21 * 3600)
        game.preferences.cheeky = true
        #expect(!game.mayTease(at: later))
        for i in 0...14 { for _ in 1...3 { game.interact(day.shifted(i)) } }
        let adult = day.shifted(14).noon
        #expect(game.mayTease(at: adult))
        game.preferences.cheeky = false
        #expect(!game.mayTease(at: adult))
        game.preferences.cheeky = true
        game.companion = Companion(now: date, pace: .real)
        #expect(game.growth(on: day.shifted(14)).bond >= 70)
        #expect(!game.mayTease(at: adult))
        for choice in -4...4 {
            let line = Lines.say(.tease, game: game, at: adult, choice: choice)
            #expect(!line.contains("씨발") && !line.contains("존나"))
        }
    }
}

extension GrowthTests {
    @Test func babyReactsWithoutWords() {
        let game = Game(now: date)
        #expect(game.companion.clock.label(date).contains("8개월"))
        for action in Conversation.allCases {
            #expect(Lines.say(action, game: game, at: date, choice: 1).isEmpty)
        }
        for firstDay in [true, false] {
            #expect(Lines.greeting(stage: .baby, growth: game.growth(on: day), firstDay: firstDay).isEmpty)
        }
        for input in ["안녕", "오늘 목표", "몇 살", "이름", "고마워", "놀자", "잘 자", "아무 말"] {
            #expect(LocalReply.to(input, game: game, at: date, choice: 0).line.isEmpty)
        }
        #expect(LocalReply.to("놀자", game: game, at: date, choice: 0).action == .play)
    }

    @Test func chatStaysEphemeralAndAgeAppropriate() {
        var game = Game(now: date)
        game.companion.clock = LifeClock(start: date, pace: .real, age: 6)
        let goal = Goal(title: "책 읽기", habit: .study, created: day)
        game.saveGoal(goal)
        let immutable = game
        let replies = ["나 몇 살이야?", "좀 피곤해", "오늘 목표가 뭐야?", "장난치자", "잘 자", "안녕"].map {
            LocalReply.to($0, game: game, at: date, choice: 2)
        }
        #expect(replies[0].line.contains("6세"))
        #expect(replies[1].action == .cuddle)
        #expect(replies[2].line.contains("1개"))
        #expect(replies[3].action == .tease)
        #expect(replies[4].action == .cuddle)
        #expect(replies[5].action == .hello)
        #expect(game == immutable)
        game.toggleGoal(goal.id, day: day)
        let success = LocalReply.to("목표", game: game, at: date, choice: 2)
        #expect(success.line.contains("다 지켰"))
        #expect(game.growth(on: day).direction.story(.adult).contains("첫 책"))
        #expect(game.growth(on: day).direction.story(.senior).contains("동화"))
    }

    @Test func proportionsChangeGradually() {
        let clock = LifeClock(start: date, pace: .daily)
        #expect(clock.stature(date) == 1)
        #expect(clock.stature(clock.date(at: 8)) < clock.stature(clock.date(at: 12)))
        #expect(clock.stature(clock.date(at: 21)) > clock.stature(clock.date(at: 85)))
        for age in [2, 6, 13, 19, 40, 65] {
            let t = clock.date(at: age)
            #expect(abs(clock.stature(t) - clock.stature(t.addingTimeInterval(-1))) < 0.001)
        }
    }
}
