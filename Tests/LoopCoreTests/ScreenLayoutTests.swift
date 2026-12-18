import CoreGraphics
import Foundation
import LoopArt
import LoopCore
import Testing

@Suite struct ScreenLayoutTests {
    private let screen = CGRect(x: -1440, y: 920, width: 1440, height: 890)
    private let base = CGRect(x: -1140, y: 1070, width: 610, height: 92)
    private let image = CGRect(x: -960, y: 1170, width: 180, height: 208)
    private let body = ScreenLayout.Body(
        sitting: CGRect(x: -0.24, y: -0.26, width: 0.48, height: 1.0),
        pointing: CGRect(x: -0.3, y: 0, width: 0.79, height: 1), fingertip: CGPoint(x: 0.49, y: 0.65),
        waiting: CGRect(x: -0.26, y: 0, width: 0.52, height: 1))

    private func layout(objects: [VisibleObject]? = nil, avoid: [CGRect] = []) -> ScreenLayout {
        ScreenLayout(
            in: screen, objects: objects ?? [VisibleObject(.card, base), VisibleObject(.image, image)], protected: avoid
        )
    }
    private func visits(_ scene: ScreenLayout, pointer: CGPoint? = nil) -> [ScreenLayout.Visit] {
        scene.visits(body: body, size: 112, screen: screen, pointer: pointer)
    }

    @Test func neverInventASurface() {
        #expect(visits(layout(objects: [])).isEmpty)
        #expect(visits(layout(objects: [VisibleObject(.button, base)])).isEmpty)
        #expect(visits(layout(avoid: [screen])).isEmpty)
        #expect(visits(layout(objects: [VisibleObject(.card, base.offsetBy(dx: 2800, dy: 0))])).isEmpty)
        let vacant = ScreenLayout.Body(sitting: nil, pointing: nil, fingertip: nil)
        #expect(layout().visits(body: vacant, size: 112, screen: screen, pointer: nil).isEmpty)
        for size: CGFloat in [.nan, .infinity, -1, 0, 19, 421] {
            #expect(layout().visits(body: body, size: size, screen: screen, pointer: nil).isEmpty)
        }
    }

    @Test func roundObjectsAndCutoutsCannotFakeContact() {
        let noTop = VisibleObject.Edges(top: [false, false, true, false, false], left: [true], right: [true])
        let noSides = VisibleObject.Edges(top: [true], left: [false], right: [false])
        let round = VisibleObject(.image, CGRect(x: base.minX, y: base.minY, width: 90, height: 90), edges: noTop)
        #expect(visits(layout(objects: [round])).isEmpty)
        let hollow = VisibleObject(.image, image, edges: noSides)
        let choices = visits(layout(objects: [VisibleObject(.card, base), hollow]))
        #expect(!choices.isEmpty && choices.allSatisfy { $0.contact == nil })
    }

    @Test func touchesWithMeasuredHandFromSupportedSide() throws {
        let origin = CGPoint(x: image.midX, y: image.midY)
        let left = try #require(visits(layout(), pointer: origin).first)
        #expect(left.action == "reach" && left.nearPointer && left.flip)
        #expect(left.support.rect == base && left.focus.rect == image)
        #expect(left.waiting != nil && screen.contains(left.envelope))
        #expect(left.pivot.y == base.maxY)
        let touch = try #require(left.contact)
        #expect(abs(touch.x - image.maxX) < 0.001)
        #expect(abs(left.pivot.x - left.height * 0.49 - touch.x) < 0.001)
        #expect(abs(left.pivot.y + 0.65 * left.height - touch.y) < 0.001)
        let block = CGRect(x: image.maxX + 2, y: base.maxY + 4, width: 200, height: 136)
        let right = try #require(visits(layout(avoid: [block])).first { $0.contact != nil })
        let other = try #require(right.contact)
        #expect(!right.flip && other.x == image.minX && right.pivot.y == base.maxY)
        #expect(abs(right.pivot.x + right.height * 0.49 - other.x) < 0.001)
    }

    @Test func textAnotherControlAndCursorStayClear() throws {
        let first = try #require(visits(layout()).first)
        let occupied = first.silhouette
        let pointer = CGPoint(x: occupied.midX, y: occupied.midY)
        for candidate in visits(layout(), pointer: pointer) {
            #expect(!candidate.envelope.insetBy(dx: -8, dy: -8).contains(pointer))
        }
        for candidate in visits(layout(avoid: [occupied])) {
            #expect(!candidate.silhouette.intersects(occupied))
        }
        let other = VisibleObject(.button, occupied.insetBy(dx: 2, dy: 8))
        let withControl = visits(layout(objects: [VisibleObject(.card, base), VisibleObject(.image, image), other]))
        #expect(!withControl.contains { first.corresponds(to: $0) })
        let text = CGRect(x: base.minX, y: base.maxY - 37, width: base.width, height: 36)
        #expect(visits(layout(avoid: [text])).allSatisfy { $0.contact != nil || $0.support.rect != base })
    }

    @Test func movedRemovedAndReplacedTargetsInvalidateAnswer() throws {
        func first(_ r: CGRect, _ colors: [UInt8]) throws -> ScreenLayout.Visit {
            try #require(
                visits(layout(objects: [VisibleObject(.card, base), VisibleObject(.image, r, colors: colors)])).first)
        }
        let a = try first(image, [16, 185, 37])
        let jitter = try first(image.offsetBy(dx: 0.5, dy: -1), [17, 185, 39])
        let moved = try first(image.offsetBy(dx: 0, dy: 6), [16, 185, 37])
        let replacement = try first(image, [218, 4, 79])
        #expect(a.corresponds(to: jitter))
        #expect(!a.corresponds(to: moved))
        #expect(!a.corresponds(to: replacement))
        #expect(!visits(layout(objects: [VisibleObject(.card, base)])).contains { a.corresponds(to: $0) })
    }

    @Test func draggingDoesNotCoverFieldsOrButtons() throws {
        let yard = Playground(visible: screen, height: 112, view: .wall)
        let entry = CGRect(x: base.midX - 10, y: base.maxY + 4, width: 200, height: 43)
        let allowed = Landmarks(window: screen, boxes: [base])
        let seat = try #require(yard.perch(on: base, in: allowed, x: base.midX))
        let protected = Landmarks(window: screen, boxes: [base], blocked: [entry])
        #expect(seat.following(protected, in: yard) == nil)
        #expect(yard.perch(on: base, in: protected, x: base.midX) == nil)
        #expect(yard.perch(on: base, in: protected, x: base.minX + 55) != nil)
        let blocked = Landmarks(window: screen, buttons: [entry], boxes: [base])
        #expect(yard.perch(on: base, in: blocked, x: base.midX) == nil)
        #expect(protected.inAppKit(primaryTop: 920).blocked.first?.maxY == 920 - entry.minY)
    }

    @Test func oneCuePerDwell() {
        var cue = ContactCue()
        cue.sample(inside: true, age: 2)
        cue.sample(inside: true, age: 2.13)
        #expect(!cue.held && cue.began == 0)
        cue.sample(inside: true, age: 2.18)
        #expect(cue.held && cue.began == 2.18)
        cue.sample(inside: true, age: 3.65)
        #expect(cue.began == 2.18)
        cue.sample(inside: false, age: 3.72)
        #expect(!cue.held)
        cue.sample(inside: true, age: 3.8)
        cue.sample(inside: true, age: 4.03)
        #expect(cue.held && cue.began == 4.03)
    }

    @Test func allBuiltInHandsMeetRealEdges() throws {
        var count = 0
        for look in Look.natural {
            for stage in Stage.allCases {
                let pose = PortraitPose(stage, .wall, .reach)
                let shot = try #require(Art.photo(pose, look: look))
                let tip = try #require(shot.pointingTip(for: pose))
                #expect(shot.pointingTip(for: PortraitPose(stage, .wall, .sit)) == nil)
                let body = ScreenLayout.Body(sitting: nil, pointing: shot.rect, fingertip: tip)
                for size: CGFloat in [80, 132, 183] {
                    let all = layout().visits(body: body, size: size, screen: screen, pointer: nil)
                    let choice = try #require(all.first)
                    let touch = try #require(choice.contact)
                    let hand = CGPoint(
                        x: choice.pivot.x + (choice.flip ? -1 : 1) * tip.x * choice.height,
                        y: choice.pivot.y + tip.y * choice.height)
                    #expect(touch.distance(to: hand) < 1e-6)
                    #expect(choice.pivot.y == base.maxY && touch.x == (choice.flip ? image.maxX : image.minX))
                    count += 1
                }
            }
        }
        #expect(count == 252)
    }
}
