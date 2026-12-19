import CoreGraphics
import Foundation
import Testing
import LoopCore

@Suite struct ScreenElementTests {
    let yard = Playground(visible: CGRect(x: -1220, y: 26, width: 1220, height: 900), height: 110)
    let pane = CGRect(x: -1140, y: 95, width: 970, height: 700)
    let text = CGRect(x: -955, y: 464, width: 170, height: 15)
    let box = CGRect(x: -985, y: 416, width: 330, height: 110)
    func map(_ parts: [ScreenElement], covers: [CGRect] = [], cards: [CGRect] = []) -> Landmarks {
        Landmarks(window: pane, boxes: cards, source: 42, number: 93, covers: covers, elements: parts)
    }
    func direct(_ p: CGPoint, on map: Landmarks) -> Perch? {
        Terrain(yard: yard, maps: [map]).direct(pointer: p, grip: yard.grip(p))
    }

    @Test func directHitDistinguishesTextFromSurfaceAndNestedControl() throws {
        let label = ScreenElement(.text, text)
        let card = map([label], cards: [box])
        let p = CGPoint(x: text.midX, y: text.midY)
        let line = try #require(direct(p, on: card))
        #expect(line.detail == .text && line.foot == CGPoint(x: p.x, y: text.maxY))
        let other = try #require(direct(CGPoint(x: box.maxX - 45, y: text.midY), on: card))
        #expect(other.detail == nil && other.foot.y == box.maxY)
        let button = text.insetBy(dx: -15, dy: -9)
        for kind in [VisibleObject.Kind.field, .button] {
            let control = map([label, ScreenElement(kind, button)])
            let seat = try #require(direct(p, on: control))
            #expect(seat.detail == kind && seat.foot.y == button.maxY)
            #expect(Terrain(yard: yard, maps: [control]).below(CGPoint(x: p.x, y: text.maxY + 3)) == nil)
        }
    }

    @Test func aFastFallFindsIndividualLinesSmallSymbolsAndHairlines() throws {
        for kind in [VisibleObject.Kind.icon, .text, .button, .slider, .field, .separator] {
            let r = CGRect(x: -812, y: 370, width: kind == .icon ? 16 : 105, height: kind == .separator ? 1 : 15)
            let stage = Terrain(yard: yard, maps: [map([ScreenElement(kind, r)])])
            var flight = Gravity(from: CGPoint(x: r.midX, y: 640), start: 0, height: yard.height)
            guard case let .landed(hit) = flight.advance(to: 4, in: stage) else {
                Issue.record("Missed the measured edge of \(kind.rawValue)"); continue
            }
            #expect(hit.detail == kind && hit.foot.y == r.maxY)
            #expect(hit.frame == r && hit.foot.x == r.midX)
        }
    }

    @Test func geometryMovesWithoutDriftingOntoOtherLinesOrIcons() throws {
        let a = map([ScreenElement(.text, text)])
        let contact = try #require(direct(CGPoint(x: text.midX, y: text.midY), on: a))
        let moved = try #require(a.aligned(to: a.window.offsetBy(dx: 78, dy: 44)))
        let next = try #require(Terrain(yard: yard, maps: [moved]).follow(contact))
        #expect(next.foot == CGPoint(x: contact.foot.x + 78, y: contact.foot.y + 44))
        #expect(a.aligned(to: a.window.insetBy(dx: 4, dy: 0)) == nil)
        let changed = map([ScreenElement(.text, text.offsetBy(dx: 0, dy: -21)), ScreenElement(.icon, text)])
        #expect(Terrain(yard: yard, maps: [changed]).follow(contact) == nil)
        #expect(a.inAppKit(primaryTop: 982).inAppKit(primaryTop: 982) == a)
    }

    @Test func hiddenElementsNeverBecomePlatforms() throws {
        let p = CGPoint(x: text.midX, y: text.midY)
        let cover = CGRect(x: p.x - 32, y: p.y - 30, width: 64, height: 141)
        let covered = map([ScreenElement(.text, text)], covers: [cover])
        #expect(direct(p, on: covered) == nil)
        #expect(Terrain(yard: yard, maps: [covered]).below(CGPoint(x: p.x, y: 545)) == nil)
        let partial = try #require(WindowExposure(frame: pane, display: yard.visible, covers: [cover]))
        let rectangles = partial.regions.map { $0.offsetBy(dx: pane.minX, dy: pane.minY) }
        #expect(!rectangles.contains { $0.contains(p) })
        #expect(
            rectangles.reduce(0.0) { $0 + $1.width * $1.height } == pane.width * pane.height - cover.width
                * cover.height)
        let front = CGRect(x: pane.minX - 10, y: pane.minY, width: pane.width / 2 + 14, height: pane.height)
        let rest = front.offsetBy(dx: pane.width / 2, dy: 0)
        #expect(WindowExposure(frame: pane, display: yard.visible, covers: [front, rest]) == nil)
    }

    @Test func rejectStaleMapsAndAccelerateUpdatesOnlyWhenUseful() throws {
        let layout = map([ScreenElement(.text, text)])
        let view = try #require(WindowExposure(frame: pane, display: yard.visible, covers: []))
        let sample = ScreenSample(map: layout, exposure: view, time: 5)
        let moved = Pane(number: 93, source: 42, frame: pane.offsetBy(dx: 50, dy: -10))
        #expect(sample.valid(for: moved))
        #expect(!sample.valid(for: Pane(number: 93, source: 41, frame: pane)))
        #expect(!sample.valid(for: Pane(number: 94, source: 42, frame: pane)))
        #expect(!sample.valid(for: Pane(number: 93, source: 42, frame: pane.insetBy(dx: 7, dy: 0))))
        let shifted = try #require(WindowExposure(frame: pane, display: yard.visible, covers: [box]))
        func due(
            _ age: Double, held: Bool = false, moved: Bool = false, touched: Bool = false, seated: Bool = false
        ) -> Bool {
            sample.due(
                at: 5 + age, exposure: moved ? shifted : view, held: held, seated: seated, touched: touched, front: true)
        }
        #expect(!due(0.05, held: true))
        #expect(due(0.05, held: true, moved: true))
        #expect(!due(0.05, moved: true))
        #expect(due(0.7, moved: true))
        #expect(due(0.5, held: true))
        // Typing in a window is not a reason to photograph it three times a second.
        #expect(!due(0.4, touched: true))
        #expect(due(2.1, touched: true))
        #expect(due(0.7, touched: true, seated: true))
        #expect(!due(2, seated: true))
        #expect(due(2.6, seated: true))
        #expect(!due(5))
        #expect(due(8.1))
    }

    @Test func oldProfilesNeverGainAccessButAnExplicitChoiceSurvivesRestart() throws {
        var policy = Monitoring()
        policy.readGeometry = true
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        let legacy = try encoder.encode(policy)
        #expect(!String(decoding: legacy, as: UTF8.self).contains("automaticPlatforms"))
        #expect(try decoder.decode(Monitoring.self, from: legacy).automaticPlatforms == nil)
        policy.automaticPlatforms = true
        policy.readGeometry = false
        let restored = try decoder.decode(Monitoring.self, from: encoder.encode(policy))
        #expect(restored.automaticPlatforms == true && !restored.wantsTime && !restored.wantsGeometry)
    }
}
