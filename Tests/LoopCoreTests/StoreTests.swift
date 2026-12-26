import Foundation
import Testing
@testable import LoopCore

/// 사용자 결정(2026-12-18): 이름과 무료 캐릭터 하나로 시작하고, 성장은 켜야 흐른다.
@Suite struct StoreTests {
    private let day0 = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func aNewGameStartsWithOneFreeCharacterAndDoesNotGrow() {
        var game = Game(now: day0)
        game.begin(name: "  서준  ", with: .tabby, look: .fifth, at: day0, firstLaunch: true)
        #expect(game.companion.name == "서준")
        #expect(game.owned == [.tabby])
        #expect(game.preferences.desktop.character == .tabby)
        #expect(game.preferences.desktop.view == .wall)
        #expect(game.companion.identity?.look == .fifth)
        #expect(game.companion.identity?.features != nil)
        #expect(!game.companion.clock.isGrowing)
        let later = day0.addingTimeInterval(5 * 365 * 86_400)
        #expect(game.companion.clock.stage(later) == .baby)
        let added = game.companion.advance(to: later)
        #expect(added.isEmpty)
    }

    @Test func onlyTheTwoFreeCharactersCanStartAGame() {
        var game = Game(now: day0)
        let untouched = game
        game.begin(name: "서준", with: .football, look: .first, at: day0, firstLaunch: true)
        #expect(game == untouched)
        game.begin(name: " ", with: .tabby, look: .first, at: day0, firstLaunch: true)
        #expect(game == untouched)
        game.begin(name: "서준", with: .original, look: .first, at: day0, firstLaunch: true)
        #expect(game.owned == [.original])
    }

    @Test func anEarlierSaveKeepsItsAgeAndWhatItHad() {
        var game = Game(now: day0)
        game.companion.name = "다래"
        game.preferences.desktop.character = .football
        let later = day0.addingTimeInterval(40 * 86_400)
        let age = game.companion.clock.age(later)
        #expect(game.owned == [.original, .football])
        game.begin(name: "다래", with: .tabby, look: .first, at: later, firstLaunch: false)
        #expect(game.owned == [.original, .tabby, .football])
        #expect(game.companion.clock.isGrowing)
        #expect(game.companion.clock.age(later) == age)
        #expect(game.companion.metAt == day0)
    }

    @Test func acquiringAndUsing() {
        var game = Game(now: day0)
        game.begin(name: "서준", with: .tabby, look: .first, at: day0, firstLaunch: true)
        let refused = game.use(.robot)
        #expect(!refused)
        #expect(game.preferences.desktop.character == .tabby)
        let got = game.acquire(.robot), again = game.acquire(.robot)
        #expect(got && again)
        #expect(game.owned == [.tabby, .robot])
        let used = game.use(.robot)
        #expect(used)
        #expect(game.preferences.desktop.character == .robot)
    }

    /// 사용자 결정(2026-12-22): 감스트는 앱에 무료로 들어 있고, 코드 GAMST를 입력해야 나타난다.
    @Test func hisCodeIsWhatBringsGamst() {
        for typed in ["GAMST", "gamst", " Gamst\n", "G-A-M-S-T", "gam st", "GAM\u{2014}ST", "ＧＡＭＳＴ", "g.a.m.s.t"] {
            #expect(DesktopActor(code: typed) == .gamst, "\(typed)")
        }
        for typed in ["", " ", "-", "GAMS", "GAMSTT", "감스트", "TABBY", "tabby", "original", "GAMST2026", "GÄMST"] {
            #expect(DesktopActor(code: typed) == nil, "\(typed)")
        }
        #expect(DesktopActor.allCases.filter { $0.code != nil } == [.gamst])
        #expect(DesktopActor.offered == DesktopActor.allCases.filter { $0 != .gamst })
        #expect(!DesktopActor.starters.contains(.gamst) && DesktopActor.gamst.price == nil)
    }

    @Test func theStoreShowsHimOnceThePlayerHasHim() throws {
        var game = Game(now: day0)
        game.begin(name: "서준", with: .tabby, look: .first, at: day0, firstLaunch: true)
        #expect(game.shown == DesktopActor.offered && !game.use(.gamst))
        // For nothing also where a store charges for the others, which has
        // no price for him and does not count him among what it sells.
        #expect(!game.acquire(.robot, in: .closed) && !game.acquire(.gamst, in: .closed) && game.acquire(.gamst))
        #expect(game.shown == DesktopActor.allCases && game.owned == [.tabby, .gamst])
        #expect(game.use(.gamst) && game.preferences.desktop.character == .gamst)
        // He is there after a relaunch, a refund and a new beginning.
        var back = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(game))
        #expect(back == game && back.shown.contains(.gamst))
        back.license([.fox])
        back.license([])
        #expect(back.preferences.desktop.character == .gamst)
        back.begin(name: "서준", with: .original, look: .first, at: day0, firstLaunch: false)
        #expect(back.owned == [.original, .tabby, .gamst])
    }

    @Test func growingStopsAndContinuesFromTheSameAge() {
        var person = Companion(name: "서준", now: day0, pace: .daily, growing: false)
        let week = day0.addingTimeInterval(7 * 86_400)
        #expect(person.clock.age(week) == LifeClock.firstAge)
        person.setGrowing(true, at: week)
        let grown = week.addingTimeInterval(3 * 86_400)
        #expect(abs(person.clock.age(grown) - LifeClock.firstAge - 3) < 1e-9)
        person.setGrowing(false, at: grown)
        let frozen = person.clock.age(grown)
        #expect(person.clock.age(grown.addingTimeInterval(50 * 86_400)) == frozen)
        #expect(person.clock.stage(grown.addingTimeInterval(50 * 86_400)) == .toddler)
        // A pace chosen while stopped applies once it grows again.
        person.changePace(.quick, at: grown.addingTimeInterval(60 * 86_400))
        #expect(person.clock.age(grown.addingTimeInterval(61 * 86_400)) == frozen)
        let again = grown.addingTimeInterval(70 * 86_400)
        person.setGrowing(true, at: again)
        #expect(abs(person.clock.age(again.addingTimeInterval(2 * 3600)) - frozen - 2) < 1e-9)
        person.startOver(at: again)
        #expect(person.clock.age(again) == LifeClock.firstAge)
        #expect(person.memories.count == 1)
    }

    @Test func aStoppedClockSurvivesSavingAndOldSavesStillGrow() throws {
        var game = Game(now: day0)
        game.begin(name: "서준", with: .original, look: .first, at: day0, firstLaunch: true)
        let data = try JSONEncoder().encode(game)
        let read = try JSONDecoder().decode(Game.self, from: data)
        #expect(read == game)
        #expect(!read.companion.clock.isGrowing)
        // A save written before growth could be switched off has no such key.
        let old = try JSONEncoder().encode(Game(now: day0))
        #expect(String(decoding: old, as: UTF8.self).contains("stopped") == false)
        #expect(try JSONDecoder().decode(Game.self, from: old).companion.clock.isGrowing)
    }

    @Test func everyCharacterHasItsOwnThreeThingsToDo() {
        for actor in DesktopActor.allCases {
            let actions = actor.actions(stage: .baby)
            #expect(actions.count == 3)
            #expect(Set(actions.map(\.title)).count == 3)
            #expect(actions.allSatisfy { $0.effect != .talk })
        }
        #expect(DesktopActor.original.actions(stage: .child).contains { $0.effect == .talk })
        #expect(DesktopActor.tabby.actions().map(\.title) == ["쓰다듬기", "놀아 주기", "부르기"])
        #expect(!DesktopActor.football.actions().contains { $0.title == "쓰다듬기" })
        #expect(!DesktopActor.robot.actions().contains { $0.title == "쓰다듬기" })
        #expect(DesktopActor.starters == [.tabby, .original])
        #expect(DesktopActor.allCases.allSatisfy { $0.price == nil })
    }
}

extension StoreTests {
    /// Switching away from what an earlier save wore must not lose it.
    @Test func anEarlierSaveKeepsWhatItWoreAfterSwitching() {
        var game = Game(now: day0)
        game.preferences.desktop.character = .football
        let switched = game.use(.original)
        #expect(switched)
        #expect(game.owned == [.original, .football])
    }
}
