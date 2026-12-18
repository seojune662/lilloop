import CoreGraphics
import Foundation
import Testing
import LoopCore

@Suite struct PlaySpaceTests {
    let wide = CGRect(x: -1600, y: 82, width: 1600, height: 900)
    let window = CGRect(x: 150, y: 145, width: 960, height: 640)
    let card = CGRect(x: 620, y: 240, width: 365, height: 108)
    let wall = Playground(visible: CGRect(x: 0, y: 55, width: 1450, height: 955), height: 140, view: .wall)
    let floor = Playground(visible: CGRect(x: 0, y: 55, width: 1450, height: 955), height: 140, view: .floor)
    let date = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func suggestedNamesReadNaturallyInKorean() {
        #expect("Sol".object == "Sol을")
        #expect("Alden".and == "Alden과")
        #expect("Ting".subject == "Ting이")
        #expect("Sol".possessive == "Sol의")
        #expect("Maya".calling == "Maya야")
        #expect("이든".possessive == "이든이의")
        #expect("아리".subject == "아리가")
    }

    @Test func chooseBeforePlaying() {
        var game = Game(now: date)
        #expect(!game.hasPlayHistory)
        var draft = ProfileDraft(game: game, firstLaunch: true)
        #expect(!draft.canBegin && draft.name.isEmpty && !draft.hasRoots)
        draft.name = "Ivy"
        draft.pending = "  ,、 "
        #expect(!draft.canBegin)
        draft.pending = "  Akan  、 Métis, métis"
        #expect(draft.canBegin && draft.roots.isEmpty)
        draft.acceptPending()
        #expect(draft.identity.roots == ["Akan", "Métis"])
        draft.clear()
        let list = OriginChoice.gallery
        #expect(Set(list.map(\.sample)) == Set(Look.natural))
        #expect(Set(list.map(\.title)).count == 12)
        draft.startWith(list[0])
        let first = draft.look
        draft.startWith(list[1])
        #expect(draft.canBegin && draft.look == first)
        draft.clear()
        #expect(!draft.canBegin)
        draft.startWith(list[2])
        #expect(draft.look == list[2].sample)
        #expect(game.companion.identity == nil)
        game.configure(draft.identity, name: draft.name, pace: draft.pace, at: date, firstLaunch: true)
        #expect(game.hasPlayHistory)
    }

    @Test func unplayedVersion01AndProgress() {
        var old = Game(now: date)
        old.companion.clock = LifeClock(start: date, pace: .standard)
        #expect(!old.hasPlayHistory)
        old.saveGoal(Goal(title: "Read", habit: .study, created: Day(date)))
        #expect(old.hasPlayHistory)
        let migrated = ProfileDraft(game: old, firstLaunch: false)
        #expect(migrated.pace == .standard)
    }

    @Test func desktopAndDisplaySurviveRestart() throws {
        var game = Game(now: date)
        let encoder = JSONEncoder()
        let raw = try encoder.encode(game)
        #expect(!String(decoding: raw, as: UTF8.self).contains("\"space\""))
        let old = try JSONDecoder().decode(Game.self, from: raw)
        #expect(old.preferences.desktop == DesktopOptions())
        #expect(old.preferences.desktop.draggable && old.preferences.desktop.snap && !old.preferences.desktop.sounds)
        #expect(old.preferences.desktop.view == .floor && !old.preferences.desktop.pin)
        #expect(old.preferences.desktop.followsCursor)
        var options = DesktopOptions(view: .wall)
        options.followsCursor = false
        options.pin = true
        options.snap = false
        options.draggable = false
        options.sounds = true
        options.position = SavedPlace(x: -8, y: 2, display: 8)
        #expect(options.position?.x == 0 && options.position?.y == 1)
        game.preferences.desktop = options
        let restored = try JSONDecoder().decode(Game.self, from: encoder.encode(game))
        #expect(restored.preferences.desktop == options && restored == game)
        #expect(!restored.preferences.desktop.followsCursor)
    }

    @Test func floorChoiceAndExactDropSurviveRelaunch() throws {
        let surface = Playground(visible: wide, height: 118, view: .floor)
        var options = DesktopOptions()
        let point = CGPoint(x: -425.25, y: 776.5)
        let edge = surface.ground(at: point.x)
        #expect(surface.unsupportedDrop(point, options: options) == edge)
        options.floorEdgeOnly = false
        let chosen = surface.unsupportedDrop(point, options: options)
        #expect(chosen == point)
        options.position = surface.saved(chosen, display: 27)
        let encoded = try JSONEncoder().encode(options)
        var restored = try JSONDecoder().decode(DesktopOptions.self, from: encoded)
        let position = try #require(restored.position)
        #expect(restored.usesWholeFloor && position.display == 27)
        #expect(surface.restore(position).distance(to: point) < 0.001)
        let outside = CGPoint(x: -2500, y: 1300)
        #expect(surface.unsupportedDrop(outside, options: restored) == surface.clamp(outside))
        restored.view = .wall
        #expect(!restored.usesWholeFloor)
        #expect(wall.unsupportedDrop(point, options: restored) == wall.ground(at: point.x))
        restored.view = .floor
        restored.floorEdgeOnly = true
        #expect(surface.unsupportedDrop(point, options: restored) == edge)
    }

    @Test func floorUsesAllQuadrantsOnSecondaryDisplay() {
        let field = Playground(visible: wide, height: 182, view: .floor)
        let mid = CGPoint(x: wide.midX, y: wide.midY)
        for x: CGFloat in [0, 0.14, 0.77, 1] {
            for y: CGFloat in [0, 0.11, 0.9, 1] {
                let p = field.nextFloor(from: mid, u: x, v: y)
                #expect(wide.contains(p) && p.x < 0)
                #expect((p.x < mid.x) == (x < 0.5))
                #expect((p.y < mid.y) == (y < 0.5))
                let saved = field.saved(p, display: 42)
                #expect(saved.display == 42 && p.distance(to: field.restore(saved)) < 0.001)
                let moved = floor.restore(saved)
                #expect(floor.visible.contains(moved))
                #expect(abs(floor.saved(moved, display: 8).x - saved.x) < 1e-6)
            }
        }
    }

    @Test func topCameraFacesTravelDirection() {
        let p = CGPoint(x: 300, y: 270)
        let positions = [
            CGPoint(x: 300, y: 260), CGPoint(x: 330, y: 270), CGPoint(x: 340, y: 350),
            CGPoint(x: 260, y: 380), CGPoint(x: 120, y: 220),
        ]
        for target in positions {
            let a = p.heading(to: target)
            let length = p.distance(to: target)
            let end = CGPoint(x: p.x + sin(a) * length, y: p.y - cos(a) * length)
            #expect(end.distance(to: target) < 1e-8)
        }
    }

    @Test func overheadTurnsAreShortAndEndUpright() {
        let a = CGFloat.pi - 0.1, b = -a
        let middle = FloorTurn.angle(from: a, to: b, elapsed: 0.14)
        #expect(abs(abs(middle) - .pi) < 0.02)
        for start in [-CGFloat.pi, -1.2, 0, 0.72, 1.9, .pi] {
            var previous = abs(start)
            for n in 0...30 {
                let rotation = FloorTurn.angle(from: start, to: 0, elapsed: Double(n) / 30)
                #expect(abs(rotation) <= previous + 0.0001)
                previous = abs(rotation)
            }
            #expect(previous == 0)
        }
    }

    @Test func dropNearWindowOrInsideCardButNotAcrossLargeEmptyArea() throws {
        let map = Landmarks(window: window, boxes: [card], source: 37)
        let p = CGPoint(x: card.midX, y: card.midY)
        let seat = try #require(wall.landing(pointer: p, grip: wall.grip(p), in: map))
        #expect(seat.frame == card && seat.foot.y == card.maxY && seat.foot.x == p.x)
        #expect(floor.landing(pointer: p, grip: floor.grip(p), in: map) == nil)
        #expect(wall.landing(pointer: p, grip: p, in: nil) == nil)
        let top = CGPoint(x: window.midX, y: window.maxY + 3)
        #expect(wall.landing(pointer: top, grip: wall.grip(top), in: map)?.isWindow == true)
        let free = CGPoint(x: 425, y: 480)
        #expect(wall.landing(pointer: free, grip: wall.grip(free), in: map) == nil)
        let near = CGPoint(x: card.midX, y: card.maxY + 71)
        #expect(wall.landing(pointer: near, grip: wall.grip(near), in: map)?.frame == card)
        let high = CGRect(x: 440, y: 865, width: 220, height: 75)
        #expect(wall.perch(on: high, in: map, x: high.midX) == nil)
    }

    @Test func closestChildAndMovingParent() throws {
        let parent = card.insetBy(dx: -24, dy: -36)
        let map = Landmarks(window: window, boxes: [parent, card], source: 187)
        let hand = CGPoint(x: card.midX - 23, y: card.maxY)
        let seat = try #require(wall.landing(pointer: hand, grip: wall.grip(hand), in: map))
        #expect(seat.frame == card)
        let nextCard = card.offsetBy(dx: 67, dy: -45)
        let other = Landmarks(window: window.offsetBy(dx: 67, dy: -45), boxes: [nextCard], source: 187)
        let moved = try #require(seat.following(other, in: wall))
        #expect(abs(moved.foot.x - 67 - seat.foot.x) < 0.01)
        #expect(abs(moved.foot.y + 45 - seat.foot.y) < 0.01)
        #expect(seat.following(other, in: floor) == nil)
        #expect(seat.following(Landmarks(window: window, boxes: [card], source: 188), in: wall) == nil)
        #expect(seat.following(Landmarks(window: window, source: 187), in: wall) == nil)
    }

    @Test func axConversionPreservesRelativeGeometry() {
        let geo = Landmarks(window: wide, buttons: [window], boxes: [card], source: 232)
        let app = geo.inAppKit(primaryTop: 1010)
        #expect(app.boxes[0].maxY == 1010 - card.minY && app.boxes[0].minY == 1010 - card.maxY)
        #expect(app.inAppKit(primaryTop: 1010) == geo)
    }

    @Test func landingTrajectoryEndsAtExactRim() {
        let a = CGPoint(x: 650, y: 311), b = CGPoint(x: 670, y: card.maxY)
        let move = Settle(from: a, to: b, start: 35, height: wall.height)
        #expect(move.point(34) == a && move.point(36) == b)
        #expect(move.point(35 + move.duration / 2).y > (a.y + b.y) / 2)
        let instant = Settle(from: a, to: b, start: 35, height: wall.height, reduce: true)
        #expect(instant.point(35) == b && instant.duration == 0)
    }
}
