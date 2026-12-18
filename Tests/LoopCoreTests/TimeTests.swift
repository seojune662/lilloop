import Testing
import Foundation
import LoopCore

@Suite struct TimeTests {
    let start = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func offlineTimeAndChangingPace() {
        var person = Companion(now: start, pace: .daily)
        let change = start.addingTimeInterval(86_400 * 7)
        let before = person.clock.age(change)
        person.changePace(.quick, at: change)
        #expect(before == person.clock.age(change))
        #expect(person.memories.count == 3)
        #expect(person.clock.stage(change) == .child)
        let after = change.addingTimeInterval(60 * 3600)
        person.advance(to: after)
        #expect(person.has(.grandchild))
        #expect(person.clock.stage(after) == .senior)
        #expect(person.memories.count == Stage.allCases.count + FamilyMoment.allCases.count)
        #expect(person.memories.map(\.date) == person.memories.map(\.date).sorted())
        #expect(person.advance(to: after).isEmpty)
    }
}

extension TimeTests {
    @Test func transitionsOnExactBirthdays() {
        let clock = LifeClock(start: start, pace: .quick)
        #expect(clock.label(start) == "생후 8개월")
        #expect(clock.age(start.addingTimeInterval(-300)) == clock.age(start))
        for stage in Stage.allCases.dropFirst() {
            let date = clock.date(at: stage.firstYear)
            #expect(clock.stage(date) == stage)
            #expect(clock.stage(date.addingTimeInterval(-1)).next == stage)
        }
        #expect(clock.age(.distantFuture) == 100)
    }

    @Test func datesUseLocalCalendar() throws {
        let zoneA = try #require(TimeZone(identifier: "Asia/Seoul"))
        let zoneB = try #require(TimeZone(identifier: "America/Los_Angeles"))
        #expect(Day(start, timeZone: zoneA) != Day(start, timeZone: zoneB))
        let date = Day(start)
        #expect(date.distance(to: date.shifted(730)) == 730)
        #expect(date.shifted(3).shifted(-3) == date)
    }

    @Test func legacyRemembersFamilyAndResetsConsentToTease() {
        var game = Game(now: start)
        game.preferences.cheeky = true
        game.companion.changePace(.quick, at: start)
        game.companion.grandchildName = "시온"
        game.interact(Day(start))
        #expect(game.startNextGeneration(at: start) == false)
        let later = start.addingTimeInterval(66 * 3600)
        #expect(game.startNextGeneration(at: later) == true)
        #expect(game.companion.clock.stage(later) == .baby)
        #expect(game.companion.name == "시온")
        #expect(game.companion.clock.pace == .quick)
        #expect(game.ancestors.first?.memories.count == 11)
        #expect(game.ancestors.first?.has(.birth) == true)
        #expect(game.care.isEmpty)
        #expect(!game.preferences.cheeky)
    }

    @Test func handoverKeepsTodaysGoalsButResetsLearning() throws {
        var game = Game(now: start)
        game.companion.changePace(.quick, at: start)
        let later = start.addingTimeInterval(66 * 3600)
        let today = Day(later)
        let goal = Goal(title: "산책하기", habit: .exercise, created: today)
        game.saveGoal(goal)
        game.toggleGoal(goal.id, day: today)
        game.interact(today)
        #expect(game.growth(on: today).bond == 22)
        let changed = game.startNextGeneration(at: later)
        #expect(changed)
        let saved = try JSONEncoder().encode(game)
        game = try JSONDecoder().decode(Game.self, from: saved)
        #expect(game.todaysGoals(today).first?.isDone(today) == true)
        #expect(game.growth(on: today).bond == 15)
        #expect(game.growth(on: today).completions == 0)
        #expect(game.growth(on: today.shifted(1)).direction == .curious)
        game.toggleGoal(goal.id, day: today)
        game.toggleGoal(goal.id, day: today)
        #expect(game.growth(on: today).bond == 20)
        #expect(game.growth(on: today).direction == .learning(.exercise))
    }

    @Test func familyGrowsOnTheSameClock() throws {
        var person = Companion(now: start, pace: .quick)
        person.childName = "하늘"
        person.grandchildName = "하리"
        #expect(person.relatives(at: start).isEmpty)
        let birth = person.clock.date(at: 31)
        person.advance(to: birth)
        let newborn = try #require(person.relatives(at: birth).first)
        #expect(newborn.name == "하늘")
        #expect(newborn.ageLabel == "생후 0개월")
        #expect(newborn.greeting.hasPrefix("하늘아"))
        let picnic = person.clock.date(at: 45)
        person.changePace(.daily, at: picnic)
        #expect(person.relatives(at: picnic).first?.stage == .teen)
        let familyDate = picnic.addingTimeInterval(21 * 86_400)
        person.advance(to: familyDate)
        let members = person.relatives(at: familyDate)
        #expect(members.map(\.stage) == [.adult, .baby])
        #expect(members.map(\.ageLabel) == ["35세", "생후 12개월"])
        #expect(members.last?.greeting.hasPrefix("하리야") == true)
        #expect(person.relatives(at: person.clock.date(at: 67)).last?.stage == .toddler)
    }
}
