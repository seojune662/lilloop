import Foundation
import Testing
import LoopCore

@Suite struct IdentityTests {
    let start = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func profileCanHaveAnyCombinationIncludingNone() {
        #expect(CharacterIdentity(look: .first).roots.isEmpty)
        let game = Game(now: start)
        var draft = ProfileDraft(game: game, firstLaunch: true)
        #expect(draft.look == .first)
        #expect(draft.pace == .seasons)
        for option in CharacterIdentity.suggestions { draft.toggle(option) }
        draft.pending = " Māori , 마오리족 , 카보베르데계、한국계， MĀORI\n Māori   "
        draft.acceptPending()
        #expect(draft.custom == ["Māori", "마오리족", "카보베르데계", "한국계"])
        #expect(draft.roots.count == CharacterIdentity.suggestions.count + 4)
        #expect(draft.pending.isEmpty)
        draft.toggle("māori")
        #expect(draft.custom == ["마오리족", "카보베르데계", "한국계"])
        draft.clear()
        draft.pending = "   ,   \t "
        draft.acceptPending()
        #expect(draft.roots.isEmpty)
        #expect(game.companion.identity == nil)
    }

    @Test func duplicateWhitespaceUnicodeAndNameBoundaries() {
        let identity = CharacterIdentity(
            look: .sixth,
            roots: ["  한국   계  ", "한국 계", "\t", "Que\u{301}bec", "QUÉBEC", String(repeating: "界", count: 60)])
        #expect(identity.roots == ["한국 계", "Québec", String(repeating: "界", count: 48)])
        var game = Game(now: start)
        let copy = game
        game.configure(identity, name: "  ", pace: .quick, at: start, firstLaunch: true)
        #expect(copy == game)
        game.configure(identity, name: " ㄱㄴㄷㄹㅁㅂㅅㅇㅈㅊㅋㅌ ", pace: .real, at: start, firstLaunch: true)
        #expect(game.companion.name.count == 10)
        #expect(game.companion.identity == identity)
    }

    @Test func firstMeetingStartsExactlyWhenAccepted() {
        var game = Game(now: start)
        let later = start.addingTimeInterval(240 * 86400)
        let identity = CharacterIdentity(look: .fourth)
        game.configure(identity, name: "  설아 ", pace: .chapter, at: later, firstLaunch: true)
        #expect(game.companion.metAt == later)
        #expect(game.companion.clock.age(later) == LifeClock.firstAge)
        #expect(game.companion.name == "설아")
        #expect(game.companion.memories.map(\.date) == [later])
        #expect(game.companion.clock.pace == .chapter)
        #expect(game.companion.clock.date(at: 19) == later.addingTimeInterval(30 * 86400))
    }

    @Test func legacySavePreservesProgressAndAllChoices() throws {
        var game = Game(now: start)
        game.companion.clock = LifeClock(start: start, pace: .standard)
        #expect(ProfileDraft(game: game).look == .first)
        let goal = Goal(title: "오늘의 산책", habit: .exercise, created: Day(start))
        game.saveGoal(goal)
        game.toggleGoal(goal.id, day: Day(start))
        game.interact(Day(start))
        let date = start.addingTimeInterval(103.3 * 86400)
        game.companion.advance(to: date)
        let data = try JSONEncoder().encode(game)
        #expect(!String(decoding: data, as: UTF8.self).contains("\"identity\""))
        var read = try JSONDecoder().decode(Game.self, from: data)
        let draft = ProfileDraft(game: read)
        #expect(draft.look == .classic && draft.pace == .standard)
        let identity = CharacterIdentity(look: .eighth, roots: ["한국계", "사모아계"])
        read.configure(identity, name: "미소", pace: .seasons, at: date, firstLaunch: false)
        #expect(read.goals == game.goals && read.care == game.care)
        #expect(read.companion.clock.age(date) == game.companion.clock.age(date))
        #expect(read.companion.id == game.companion.id)
        #expect(read.companion.metAt == game.companion.metAt)
        #expect(read.companion.memories == game.companion.memories)
        #expect(read.companion.has(.birth))
        let reopened = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(read))
        #expect(read == reopened)
        let migrated = ProfileDraft(game: reopened).identity
        #expect(migrated.look == identity.look && migrated.roots == identity.roots)
        #expect(migrated.features == .preset(identity.look))
    }

    @Test func rootsAndAppearanceCannotChangeOutcomes() {
        var game = Game(now: start)
        let day = Day(start)
        game.interact(day)
        game.record(Activity(day: day, label: "영상", seconds: 13_000, category: .leisure))
        let goal = Goal(title: "기록하기", habit: .study, created: day)
        game.saveGoal(goal)
        game.toggleGoal(goal.id, day: day)
        let growth = game.growth(on: day)
        for look in Look.allCases {
            let identity = CharacterIdentity(look: look, roots: Array(CharacterIdentity.suggestions.prefix(look.id)))
            game.configure(identity, name: "로아", pace: .seasons, at: start, firstLaunch: false)
            #expect(game.companion.look == look)
            #expect(game.growth(on: day) == growth)
            #expect(!game.mayTease(at: start))
        }
    }

    @Test func descendantsCanEditTheirOwnIdentity() throws {
        var game = Game(now: start)
        let initial = CharacterIdentity(look: .twelfth, roots: ["콜롬비아계", "한국계"])
        game.configure(initial, name: "로아", pace: .chapter, at: start, firstLaunch: true)
        let handover = game.companion.clock.date(at: 65)
        let changed = game.startNextGeneration(at: handover)
        #expect(changed)
        #expect(game.companion.identity == initial)
        let next = CharacterIdentity(look: .second, roots: ["한국계", "감비아계"])
        game.configure(next, name: "하늘", pace: .seasons, at: handover, firstLaunch: false)
        #expect(game.companion.identity == next)
        #expect(game.ancestors.first?.identity == initial)
        #expect(game.companion.clock.pace == .seasons && game.ancestors.first?.clock.pace == .chapter)
    }
}
