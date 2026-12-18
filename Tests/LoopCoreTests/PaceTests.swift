import Foundation
import Testing
import LoopCore

@Suite struct PaceTests {
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    let day = 86_400.0

    @Test func recommendedCalendars() {
        #expect(Game(now: start).companion.clock.pace == .seasons)
        #expect(Pace.suggested == [.seasons, .chapter, .real])
        for (pace, days) in [
            (Pace.seasons, [14, 35, 63, 90, 126, 150, 210, 240, 365, 584]),
            (.chapter, [7, 14, 22, 30, 40, 48, 60, 68, 90, 132]),
        ] {
            let clock = LifeClock(start: start, pace: pace)
            for (age, offset) in zip([2, 6, 13, 19, 26, 31, 40, 45, 65, 100], days) {
                let date = start.addingTimeInterval(Double(offset) * day)
                #expect(clock.date(at: age) == date)
                #expect(clock.age(date) == Double(age))
                #expect(clock.age(date.addingTimeInterval(-0.1)) < Double(age))
                #expect(clock.age(date.addingTimeInterval(0.1)) >= Double(age))
            }
            var person = Companion(now: start, pace: pace)
            let later = clock.date(at: 65)
            #expect(person.advance(to: later).count == 10)
            #expect(
                person.memories.map(\.date) == [start]
                    + days.dropLast(2).map { start.addingTimeInterval(day * Double($0)) } + [later, later])
            #expect(person.advance(to: later).isEmpty)
            #expect(person.relatives(at: later).map(\.age) == [34, 0])
        }
    }

    @Test func everyPaceIsContinuousAndInvertible() {
        for pace in Pace.allCases {
            let startAge = LifeClock.firstAge
            var previous = 0.0
            for month in 8...1200 {
                let age = Double(month) / 12
                let delta = pace.interval(from: startAge, to: age)
                let measured = pace.age(from: startAge, elapsed: delta)
                #expect(abs(age - measured) < 1e-9)
                #expect(measured > previous)
                previous = measured
            }
            #expect(pace.age(from: 16, elapsed: -1) == 16)
            #expect(pace.age(from: 49, elapsed: 1e13) == 100)
        }
    }

    @Test func changingSpeedsDoesNotResetOrSkipBirthdays() {
        for from in Pace.allCases {
            for to in Pace.allCases {
                var person = Companion(now: start, pace: from)
                let moment = start.addingTimeInterval(from.interval(to: 30.5))
                person.advance(to: moment)
                let before = person.memories
                let age = person.clock.age(moment)
                person.changePace(to, at: moment)
                #expect(person.clock.age(moment) == age)
                #expect(person.memories == before)
                #expect(!person.has(.birth))
                let birth = person.clock.date(at: 31)
                #expect(abs(birth.timeIntervalSince(moment) - to.interval(from: age, to: 31)) < 0.001)
                #expect(person.advance(to: birth).count == 1)
                #expect(person.has(.birth))
                #expect(person.memories.last?.date == birth)
            }
        }
    }

    @Test func previousRatesAndRealTimeRemainAvailable() {
        let durations: [Pace: Double] = [
            .quick: 3600, .daily: day, .standard: day * 3, .slow: day * 7, .real: 365.2425 * day,
        ]
        for (rate, year) in durations {
            #expect(abs(rate.interval(from: 23, to: 24) - year) < 0.01)
            #expect(rate.age(from: 23.5, elapsed: year) == 24.5)
        }
        #expect(Set(Pace.suggested + Pace.fixed) == Set(Pace.allCases))
    }

    @Test func earlyMilestonesAndFamilyPreviewsFollowEachClock() throws {
        for pace in Pace.allCases {
            var clock = LifeClock(start: start, pace: pace)
            for beat in FirstMoment.allCases {
                let date = clock.date(for: beat)
                #expect(clock.month(date) == beat.rawValue)
                #expect(clock.firstMoment(date) == beat)
                #expect(clock.label(date) == "생후 \(beat.id)개월")
                if beat != .hello {
                    let justBefore = date.addingTimeInterval(-0.1)
                    #expect(clock.firstMoment(justBefore) != beat)
                    #expect(clock.comingUp(justBefore)?.title == beat.title)
                    #expect(clock.comingUp(justBefore)?.date == date)
                }
            }
            #expect(clock.comingUp(clock.date(at: 19))?.date == clock.date(at: 26))
            #expect(clock.comingUp(clock.date(at: 26))?.date == clock.date(at: 31))
            #expect(clock.comingUp(clock.date(at: 65)) == nil)
            let atBirthday = clock.date(for: .candle)
            clock.change(.seasons, at: atBirthday)
            #expect(clock.firstMoment(atBirthday) == .candle)
            #expect(clock.comingUp(atBirthday)?.date == atBirthday.addingTimeInterval(day * 3.5))
        }
    }
}
