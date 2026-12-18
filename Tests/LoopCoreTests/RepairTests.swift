import Foundation
import Testing
@testable import LoopCore

// 사용자 요청(2026-12-18): 검토에서 재현한 다섯 가지를 고친다. 기존 저장의 이름·캐릭터·
// 모습·기록은 그대로여야 하고, 이전 형식과 경계값도 읽혀야 한다.

/// Saves exactly as the build committed as c229204 wrote them: before the
/// store, before growing could be switched off, before this fix.
private enum Earlier {
    static let day0 = Date(timeIntervalSince1970: 1_700_000_000)
    /// Ten days in, when each of them was written.
    static let saved = day0.addingTimeInterval(10 * 86_400)

    /// Played before there was a creator: no look, no desktop options, one
    /// goal kept, a day of care, an activity, two birthdays.
    static let firstRelease = #"""
        {"activities":[{"category":"rest","day":{"raw":20231125},"edited":false,
        "id":"668C1DEC-E221-40A9-AB06-8D4C201C1B01","label":"산책","seconds":1800}],"ancestors":[],
        "care":[{"day":{"raw":20231125},"interactions":1}],"companion":{"childName":"하루",
        "clock":{"anchor":721692800,"base":0.6666666666666666,"pace":"standard"},"grandchildName":"나리",
        "id":"C0156D96-FFD0-40AE-B474-812B2DBBF3AB","memories":[{"date":721692800,
        "id":"07715BFF-7D14-4FE4-B0AF-87BD606145A1","kind":{"birthday":{"_0":0}}},{"date":722038400,
        "id":"43A20856-BCED-46B1-AB4A-E16B4F18EDD2","kind":{"birthday":{"_0":1}}}],"metAt":721692800,
        "name":"다래"},"goals":[{"archived":false,"completed":[{"raw":20231115}],
        "created":{"raw":20231115},"habit":"exercise","id":"099C7DD6-0317-47E8-B63D-8A91215E2794",
        "minutes":0,"repeats":true,"title":"오늘의 산책"}],"monitoring":{"allowanceMinutes":60,
        "paused":false,"readGeometry":false,"recordTime":false,"rules":[]},
        "preferences":{"bubbles":false,"cheeky":false,"reduceMotion":false,"roaming":"wander",
        "showCompanion":true,"sitOnLeft":false,"size":132},"version":1}
        """#

    /// A look and a background chosen before the miniature existed, wearing
    /// the football player on the wall at size 96.
    static let beforeFeatures = #"""
        {"activities":[],"ancestors":[],"care":[{"day":{"raw":20231125},"interactions":1}],
        "companion":{"childName":"하루","clock":{"anchor":721692800,"base":0.6666666666666666,
        "pace":"seasons"},"grandchildName":"나리","id":"AA8E49DC-26EB-4F76-9E79-B2438FD0A1C2",
        "identity":{"look":2,"roots":["유럽계","한국계"]},"memories":[{"date":721692800,
        "id":"3789A802-8A0C-4BE5-9848-D372663D0BF8","kind":{"birthday":{"_0":0}}}],"metAt":721692800,
        "name":"하람"},"goals":[],"monitoring":{"allowanceMinutes":60,"paused":false,"readGeometry":false,
        "recordTime":false,"rules":[]},"preferences":{"bubbles":false,"cheeky":false,
        "reduceMotion":false,"roaming":"wander","showCompanion":true,"sitOnLeft":false,"size":96,
        "space":{"actor":"football","draggable":true,"pin":false,"snap":true,"sounds":false,
        "view":"wall"}},"version":1}
        """#

    /// Set up and growing at a year every three days, wearing the football
    /// player: the shape of a save in use when the store arrived.
    static let current = #"""
        {"activities":[],"ancestors":[],"care":[{"day":{"raw":20231125},"interactions":1}],
        "companion":{"childName":"하루","clock":{"anchor":721692800,"base":0.6666666666666666,
        "pace":"standard"},"grandchildName":"나리","id":"E17BBDAF-99FF-4B99-B162-64150B6657F8",
        "identity":{"features":{"hair":3,"iris":2,"pigment":2,"skin":4},"look":4,"roots":["라틴아메리카계"]},
        "memories":[{"date":721692800,"id":"BC51D78C-FAC7-4106-827A-68B0D6BBCA42",
        "kind":{"birthday":{"_0":0}}},{"date":722038400,"id":"BEEC44E3-AE2C-4BED-B0E9-0ED52047A9AE",
        "kind":{"birthday":{"_0":1}}}],"metAt":721692800,"name":"서준"},"goals":[],
        "monitoring":{"allowanceMinutes":60,"paused":false,"readGeometry":false,"recordTime":false,
        "rules":[]},"preferences":{"bubbles":false,"cheeky":false,"reduceMotion":false,
        "roaming":"wander","showCompanion":true,"sitOnLeft":false,"size":84,"space":{"actor":"football",
        "draggable":true,"pin":false,"snap":true,"sounds":false,"view":"wall"}},"version":1}
        """#

    /// The save as the app finds it on launch, in a folder of its own.
    static func open(_ text: String, at now: Date = saved, _ run: (LocalStore, Game) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "LilLoop-repair-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = LocalStore(directory: directory)
        try Data(text.utf8).write(to: store.file)
        try run(store, try store.load(now: now))
    }

    static func reads(_ text: String) -> Bool {
        (try? open(text) { _, _ in }) != nil
    }
}

/// 크기 48~56으로 저장하면 다음 실행에서 기록을 열 수 없었다.
@Suite struct SizeRepairTests {
    @Test func everySizeTheSliderOffersIsReadBack() throws {
        #expect(Preferences.readableSizes.lowerBound <= Preferences.sizes.lowerBound)
        #expect(Preferences.readableSizes.upperBound >= Preferences.sizes.upperBound)
        var size = Preferences.sizes.lowerBound
        while size <= Preferences.sizes.upperBound {
            let text = Earlier.current.replacingOccurrences(of: "\"size\":84", with: "\"size\":\(Int(size))")
            #expect(text != Earlier.current || size == 84)
            try Earlier.open(text) { store, game in
                #expect(game.preferences.size == size)
                try store.save(game)
                #expect(try store.load(now: Earlier.saved) == game)
            }
            size += Preferences.sizeStep
        }
    }

    @Test func theEdgesOfWhatASaveMayHold() {
        func reads(_ size: String) -> Bool {
            Earlier.reads(Earlier.current.replacingOccurrences(of: "\"size\":84", with: "\"size\":\(size)"))
        }
        // The smallest the slider goes, and what earlier versions allowed.
        #expect(reads("48") && reads("52") && reads("56") && reads("60") && reads("240") && reads("300"))
        #expect(!reads("47.9") && !reads("44") && !reads("0") && !reads("-48") && !reads("300.1") && !reads("304"))
    }
}

/// 다른 캐릭터를 쓰는 동안에도 아기의 나이가 키와 알림에 반영되었다.
@Suite struct GrowthRepairTests {
    @Test func onlyTheBabyIsScaledByItsAge() throws {
        try Earlier.open(Earlier.current) { _, loaded in
            var game = loaded
            let grown = Earlier.saved.addingTimeInterval(60 * 86_400)
            #expect(game.actor == .football && game.companion.clock.stage(grown) == .adult)
            #expect(game.companion.clock.stature(grown) > 1.3)
            #expect(game.stature(at: grown) == 1)
            game.acquire(.tabby)
            game.use(.tabby)
            #expect(game.stature(at: grown) == 1)
            game.use(.original)
            #expect(game.stature(at: grown) == game.companion.clock.stature(grown))
        }
    }

    @Test func aNewStageIsKeptButOnlyAnnouncedForTheBaby() throws {
        try Earlier.open(Earlier.current) { _, loaded in
            var game = loaded
            let grown = Earlier.saved.addingTimeInterval(60 * 86_400)
            #expect(!game.announcesGrowth)
            let added = game.companion.advance(to: grown)
            // The life goes on being recorded under any character.
            #expect(added.contains { $0.kind == .birthday(.adult) })
            game.use(.original)
            #expect(game.announcesGrowth)
        }
    }

    @Test func theSwitchIsOfferedForAsLongAsTheClockRuns() throws {
        var fresh = Game(now: Earlier.day0)
        fresh.begin(name: "나비", with: .tabby, look: .first, at: Earlier.day0, firstLaunch: true)
        #expect(!fresh.offersGrowth)
        fresh.acquire(.original)
        #expect(!fresh.offersGrowth)
        fresh.companion.setGrowing(true, at: Earlier.day0)
        #expect(fresh.offersGrowth && fresh.actor == .tabby)
        fresh.companion.setGrowing(false, at: Earlier.day0)
        fresh.use(.original)
        #expect(fresh.offersGrowth)
        // An earlier save was growing, whatever it wore.
        try Earlier.open(Earlier.current) { _, game in
            #expect(game.actor == .football && game.offersGrowth)
        }
    }

    /// Whether an earlier life should go on growing is the player's to say.
    /// Until they do, its clock, its age and its days are left alone.
    @Test func anEarlierLifeIsNeitherStoppedNorShortened() throws {
        for text in [Earlier.firstRelease, Earlier.beforeFeatures, Earlier.current] {
            try Earlier.open(text) { _, loaded in
                var game = loaded
                let clock = game.companion.clock, days = game.companion.memories
                #expect(clock.isGrowing)
                game.resume(name: game.companion.name)
                game.acquire(.tabby)
                game.use(.tabby)
                game.preferences.setRoams(false)
                #expect(game.companion.clock == clock && game.companion.memories == days)
            }
        }
    }
}

/// 첫 화면에서 메뉴를 만지면 ‘새 시작’이 아니게 되었다.
@Suite struct FreshStartRepairTests {
    private let day0 = Earlier.day0

    @Test func whatIsMovedOnTheFirstScreenDoesNotEndTheFreshStart() {
        let touches: [(String, (inout Game) -> Void)] = [
            ("size", { $0.preferences.size = 136 }),
            (
                "the baby picked in the menu",
                {
                    $0.use(.original)
                    $0.preferences.showCompanion = true
                }
            ),
            ("hidden", { $0.preferences.showCompanion = false }),
            ("told to stay", { $0.preferences.setRoams(false) }),
            ("looking down", { $0.preferences.desktop.view = .floor }),
            ("recognition", { $0.monitoring.automaticPlatforms = true }),
        ]
        for (what, touch) in touches {
            for starter in DesktopActor.starters {
                var game = Game(now: day0)
                touch(&game)
                let settings = game.preferences, consent = game.monitoring
                #expect(game.isUnlived, "\(what)")
                let start = day0.addingTimeInterval(90)
                game.begin(name: "서준", with: starter, look: .fifth, at: start, firstLaunch: true)
                #expect(game.owned == [starter], "\(what)")
                #expect(game.actor == starter && game.companion.name == "서준", "\(what)")
                #expect(!game.companion.clock.isGrowing && game.companion.metAt == start, "\(what)")
                #expect(game.companion.clock.stage(start.addingTimeInterval(5 * 365 * 86_400)) == .baby, "\(what)")
                #expect(game.preferences.desktop.view == .wall, "\(what)")
                // What was moved is a setting, and stays as it was put.
                #expect(game.preferences.size == settings.size && game.monitoring == consent, "\(what)")
                #expect(game.preferences.showCompanion == settings.showCompanion, "\(what)")
                #expect(game.preferences.roaming == settings.roaming, "\(what)")
                #expect(game.isSetUp)
            }
        }
    }

    @Test func aLifeAlreadyLivedIsNotStartedOver() {
        var game = Game(now: day0)
        game.interact(Day(day0))
        #expect(!game.isUnlived)
        let later = day0.addingTimeInterval(20 * 86_400)
        let age = game.companion.clock.age(later)
        game.begin(name: "서준", with: .tabby, look: .fifth, at: later, firstLaunch: true)
        #expect(game.companion.metAt == day0 && game.companion.clock.isGrowing)
        #expect(game.companion.clock.age(later) == age)
        #expect(game.owned == [.original, .tabby])
    }
}

/// 이전 저장은 실행할 때마다 첫 화면이 다시 뜨거나, ‘이어서 시작’에서 쓰던 캐릭터와
/// 모습이 바뀌었다.
@Suite struct EarlierSaveRepairTests {
    @Test func aSaveFromBeforeTheCreatorGoesOnAsItWas() throws {
        try Earlier.open(Earlier.firstRelease) { store, before in
            #expect(!before.isSetUp && before.hasPlayHistory && !before.isUnlived)
            #expect(before.goals.count == 1 && before.care.count == 1 && before.activities.count == 1)
            #expect(before.companion.memories.count == 2)
            var game = before
            game.resume(name: before.companion.name)
            // The one thing added is the look it had been shown with all along.
            var expected = before
            expected.companion.identity = CharacterIdentity(look: .classic, features: .preset(.classic))
            #expect(game == expected)
            #expect(game.isSetUp && game.companion.look == before.companion.look)
            #expect(game.actor == .original && game.owned == [.original])
            #expect(game.companion.name == "다래" && game.companion.clock.pace == .standard)
            #expect(game.companion.clock.age(Earlier.saved) == before.companion.clock.age(Earlier.saved))
            try store.save(game)
            let reopened = try store.load(now: Earlier.saved)
            #expect(reopened == game && reopened.isSetUp)
        }
    }

    @Test func aLookFromBeforeTheMiniatureIsCompletedOnce() throws {
        try Earlier.open(Earlier.beforeFeatures) { store, before in
            #expect(!before.isSetUp && before.companion.identity?.look == .third)
            var game = before
            game.resume(name: before.companion.name)
            var expected = before
            expected.companion.identity = CharacterIdentity(
                look: .third, roots: ["유럽계", "한국계"], features: .preset(.third))
            #expect(game == expected)
            #expect(game.actor == .football && game.owned == [.original, .football])
            #expect(game.preferences.size == 96 && game.preferences.desktop.view == .wall)
            try store.save(game)
            let reopened = try store.load(now: Earlier.saved)
            // The first screen is not shown a second time.
            #expect(reopened.isSetUp && reopened == game)
            var again = reopened
            again.resume(name: reopened.companion.name)
            #expect(again == reopened)
        }
    }

    @Test func onlyTheNameCanBeCorrectedOnTheWayIn() throws {
        try Earlier.open(Earlier.beforeFeatures) { _, before in
            var game = before
            game.resume(name: "   ")
            #expect(game == before)
            game.resume(name: "  새  이름 ")
            #expect(game.companion.name == "새 이름" && game.actor == .football)
            game.resume(name: "가나다라마바사아자차카타")
            #expect(game.companion.name.count == 10)
            #expect(game.companion.id == before.companion.id && game.companion.metAt == before.companion.metAt)
            #expect(game.care == before.care && game.preferences == before.preferences)
        }
    }

    /// Asking for a free character on the way in is still possible. It is
    /// added to what the save had, and the look is kept.
    @Test func aStarterChosenOnTheWayInKeepsTheLook() throws {
        try Earlier.open(Earlier.beforeFeatures) { _, before in
            var game = before
            game.begin(name: "하람", with: .tabby, look: .ninth, at: Earlier.saved, firstLaunch: false)
            let kept = CharacterIdentity(look: .third, roots: ["유럽계", "한국계"], features: .preset(.third))
            #expect(game.companion.identity == kept)
            #expect(game.isSetUp && game.owned == [.original, .tabby, .football])
            #expect(game.companion.memories == before.companion.memories && game.care == before.care)
        }
    }

    @Test func aSaveThatIsSetUpIsOpenedAndWrittenUnchanged() throws {
        try Earlier.open(Earlier.current) { store, game in
            #expect(game.isSetUp && game.actor == .football && game.owned == [.original, .football])
            #expect(game.companion.name == "서준" && game.companion.look == .fifth)
            #expect(game.companion.clock.isGrowing && game.preferences.roams)
            try store.save(game)
            let written = String(decoding: try Data(contentsOf: store.file), as: UTF8.self)
            // Nothing newer is written into a save that was only opened.
            #expect(written == Earlier.current.filter { !$0.isWhitespace })
        }
    }
}

/// ‘돌아다니기’ 스위치가 실제 움직임과 다르게 보이고, 켜면 다른 설정까지 바꿨다.
@Suite struct RoamingSwitchRepairTests {
    private func preferences(_ change: (inout Preferences) -> Void) -> Preferences {
        var value = Preferences()
        change(&value)
        return value
    }

    @Test func theSwitchSaysWhatTheCharacterDoes() {
        #expect(Preferences().roams && Preferences().explores)
        // It walks in one corner, across the whole floor or under clicks: it roams.
        let corner = preferences { $0.roaming = .corner }
        #expect(corner.roams && !corner.explores)
        let floor = preferences {
            $0.desktop.view = .floor
            $0.desktop.floorEdgeOnly = false
        }
        #expect(floor.desktop.usesWholeFloor && floor.roams && !floor.explores)
        let through = preferences { $0.desktop.draggable = false }
        #expect(through.roams && !through.explores)
        let hidden = preferences { $0.showCompanion = false }
        #expect(hidden.roams)
        // It stays where it is: it does not.
        let still = preferences { $0.roaming = .still }
        #expect(!still.roams && !still.explores)
        let pinned = preferences { $0.desktop.pin = true }
        #expect(!pinned.roams && !pinned.explores)
    }

    @Test func turningItOnChangesThatAndNothingElse() {
        let before = preferences {
            $0.roaming = .still
            $0.showCompanion = false
            $0.size = 88
            $0.desktop.view = .floor
            $0.desktop.floorEdgeOnly = false
            $0.desktop.draggable = false
            $0.desktop.snap = false
            $0.desktop.followsCursor = false
            $0.desktop.character = .robot
        }
        var after = before
        after.setRoams(true)
        var expected = before
        expected.roaming = .wander
        #expect(after == expected && after.roams)
        // A pinned character is let go, and that is all.
        var held = before
        held.roaming = .corner
        held.desktop.pin = true
        var released = held
        released.setRoams(true)
        var free = held
        free.desktop.pin = false
        #expect(released == free && released.roaming == .corner)
        // Asked for what it already is, nothing moves.
        var same = released
        same.setRoams(true)
        #expect(same == released)
        var stopped = before
        stopped.setRoams(false)
        #expect(stopped == before)
    }

    @Test func offAndOnGoesBackToWhereItRoamed() {
        var corner = preferences { $0.roaming = .corner }
        corner.setRoams(false)
        #expect(corner.roaming == .still && !corner.roams)
        corner.setRoams(true)
        #expect(corner.roaming == .corner && corner.resumes == nil)
        // The same when it was told to stay in the settings.
        corner.roaming = .still
        corner.setRoams(true)
        #expect(corner.roaming == .corner)
        var whole = Preferences()
        whole.setRoams(false)
        #expect(whole.roaming == .still && whole.resumes == nil)
        whole.setRoams(true)
        #expect(whole == Preferences())
        // A corner chosen long ago is not brought back after roaming freely.
        var later = preferences { $0.roaming = .corner }
        later.roaming = .still
        later.roaming = .wander
        later.roaming = .still
        later.setRoams(true)
        #expect(later.roaming == .wander)
    }

    @Test func theCornerIsRememberedAcrossASaveAndEarlierSavesHaveNone() throws {
        try Earlier.open(Earlier.beforeFeatures) { store, loaded in
            var game = loaded
            #expect(game.preferences.resumes == nil && game.preferences.roams)
            game.preferences.roaming = .corner
            game.preferences.setRoams(false)
            try store.save(game)
            var reopened = try store.load(now: Earlier.saved)
            #expect(reopened == game && !reopened.preferences.roams)
            reopened.preferences.setRoams(true)
            #expect(reopened.preferences.roaming == .corner)
            try store.save(reopened)
            let written = String(decoding: try Data(contentsOf: store.file), as: UTF8.self)
            #expect(!written.contains("resumes"))
        }
        // A value this version would not write is read as the whole screen.
        var odd = preferences { $0.roaming = .still }
        odd.resumes = .still
        odd.setRoams(true)
        #expect(odd.roaming == .wander)
    }
}
