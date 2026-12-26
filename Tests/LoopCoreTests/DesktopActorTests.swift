import CoreGraphics
import Foundation
@testable import LoopArt
import LoopCore
import Testing

@Suite struct DesktopActorTests {
    private static let cast = DesktopActor.allCases.filter { $0 != .original }
    /// A rider on a scooter does not leap and pull himself up (startParkour).
    private static let climbers = cast.filter { !$0.onWheels }

    @Test func oldDesktopPreferencesKeepTheirIdentityAndPlacement() throws {
        let json = """
            {
              "showCompanion": true, "size": 110, "roaming": "corner", "bubbles": false, "cheeky": false,
              "sitOnLeft": true, "reduceMotion": false, "displayID": 8,
              "space": {
                "view": "wall", "snap": true, "draggable": true, "sounds": false, "pin": true,
                "position": {"x": 0.25, "y": 0.5, "display": 8}
              }
            }
            """
        let decoder = JSONDecoder(), encoder = JSONEncoder()
        let old = try decoder.decode(Preferences.self, from: Data(json.utf8))
        #expect(old.desktop.character == .original)
        #expect(old.desktop.position == SavedPlace(x: 0.25, y: 0.5, display: 8))
        var prefs = old
        for actor in Self.cast {
            prefs.desktop.character = actor
            let restored = try decoder.decode(Preferences.self, from: encoder.encode(prefs))
            #expect(restored.desktop.character == actor)
            #expect(restored == prefs)
        }
        prefs.desktop.character = .original
        #expect(prefs == old)
        let reset = try encoder.encode(prefs)
        #expect(!String(decoding: reset, as: UTF8.self).contains("\"actor\""))
    }

    @Test func everyMenuChoiceHasItsOwnPortrait() throws {
        #expect(Studio.shared.draw(.init(), actor: .original) == nil)
        #expect(Self.cast.count >= 20)
        #expect(Set(Self.cast.map(\.title)).count == Self.cast.count)
        var images = Set<Data>()
        for actor in Self.cast {
            let still = try #require(Studio.shared.draw(.init(), actor: actor, pixels: 128))
            let bytes = try #require(still.image.dataProvider?.data)
            let inserted = images.insert(bytes as Data).inserted
            #expect(inserted, "Duplicate miniature for \(actor)")
        }
    }

    /// What a release is asked before it goes out (`--verify-resources` in
    /// Entry.swift), of everyone it has.
    @Test func theReleaseCheckFindsEveryone() {
        #expect(GamstMedia.missing.isEmpty)
        for actor in DesktopActor.allCases {
            if actor != .original {
                let portrait = Studio.shared.draw(.init(.adult, .wall, .climb, tick: 7), actor: actor, pixels: 144)
                #expect(portrait != nil, "\(actor)")
            }
            var movement = LiveMotion()
            movement.speed = 1.4; movement.pace = 0.8; movement.stride = 0.34; movement.heading = 0.388
            let size = Kinetic.shared.draw(movement, actor: actor, pixels: 142)?.rect.size ?? .zero
            #expect(size.width > 0.1 && size.height > 0.25, "\(actor)")
        }
    }

    @Test func allMotionPhasesHaveMeasuredPhotographs() throws {
        let photos = ActionPhotos.shared
        try #require(photos.checkPhotos())
        #expect(photos.frame(.original, .init(), jump: false) == nil)
        let sequences: [(SurfaceView, Motion, Bool)] = [
            (.floor, .travel, false), (.floor, .lookUp, false), (.wall, .travel, false),
            (.wall, .travel, true), (.wall, .lift, true), (.wall, .lift, false),
            (.wall, .reach, true), (.wall, .reach, false), (.wall, .climb, false),
            (.wall, .still, false), (.wall, .delighted, false), (.wall, .sit, false),
            (.wall, .sleepy, false), (.wall, .balance, false),
        ]
        for actor in Self.cast {
            for (view, motion, jump) in sequences {
                var silhouettes = Set<Data>()
                for tick in 0..<24 {
                    let pose = PortraitPose(.adult, view, motion, tick: tick)
                    let shot = try #require(photos.frame(actor, pose, jump: jump), "Missing \(actor) \(pose)")
                    let image = shot.image
                    #expect(shot.alpha.count == image.width * image.height)
                    #expect(shot.rect.height.isFinite && shot.rect.width.isFinite)
                    #expect(
                        abs(shot.rect.width / shot.rect.height - CGFloat(image.width) / CGFloat(image.height)) < 1e-6)
                    if motion == .climb || (motion == .lift && jump) { silhouettes.insert(shot.alpha) }
                }
                if motion == .climb || (motion == .lift && jump) {
                    #expect(silhouettes.count >= 4, "Too few distinct \(motion) poses for \(actor)")
                }
            }
        }
    }

    @Test(arguments: cast)
    func renderedMasksMatchTheVisibleFigure(_ actor: DesktopActor) throws {
        let poses: [(PortraitPose, Bool)] = [
            (.init(.adult, .wall, .travel, tick: 5), false),
            (.init(.adult, .floor, .travel, tick: 5), false),
            (.init(.adult, .wall, .sit), false),
            (.init(.adult, .wall, .lift, tick: 12), false),
            (.init(.adult, .wall, .lift, tick: 12), true),
        ]
        var seen = Set<Data>()
        for (pose, jump) in poses {
            let figure = try #require(Studio.shared.draw(pose, actor: actor, jump: jump, pixels: 128))
            #expect(figure.rect.width > 0.15 && figure.rect.height > 0.15)
            let image = figure.image
            let bytes = try #require(image.dataProvider?.data)
            let pixels = bytes as Data
            // A held and jumping actor share the lift pose but not its rendering.
            let unique = seen.insert(pixels).inserted
            #expect(unique, "Unexpected repeated frame for \(pose), jump \(jump)")
            try #require(image.bitsPerPixel == 32 && pixels.count >= image.bytesPerRow * image.height)
            // Hit testing uses a bottom-left origin. The RGBA bitmap starts at the top.
            var hits = 0, mismatch = 0
            for row in stride(from: 0, to: image.height, by: 3) {
                for col in stride(from: 0, to: image.width, by: 3) {
                    let u = (Double(col) + 0.5) / Double(image.width)
                    let v = 1 - (Double(row) + 0.5) / Double(image.height)
                    let hit = figure.opaque(u: u, v: v)
                    if hit { hits += 1 }
                    let alpha = pixels[row * image.bytesPerRow + 4 * col + 3]
                    if (alpha == 255 && !hit) || (alpha == 0 && hit) { mismatch += 1 }
                }
            }
            #expect(hits > 10 && mismatch == 0)
            #expect(!figure.opaque(u: -0.01, v: 0.5) && !figure.opaque(u: 0.5, v: 1))
            if jump { #expect(figure.rect.minY == 0) }
        }
    }

    @Test(arguments: climbers)
    func leapConnectsToTheActualCornerAndFeetFinishOnTop(_ actor: DesktopActor) throws {
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 900, height: 550), height: 100)
        let wall = CGRect(x: 350, y: 6, width: 160, height: 125)
        let terrain = Terrain(yard: yard, maps: [Landmarks(window: wall)])
        let route = try #require(terrain.obstacle(from: yard.ground(at: 140), support: nil, direction: 1, range: 300))
        #expect(!route.vault)
        func frame(_ motion: Motion, _ tick: Int) throws -> RenderedFigure {
            let pose = PortraitPose(.adult, .wall, motion, tick: tick)
            return try #require(Studio.shared.draw(pose, actor: actor, jump: motion == .reach, pixels: 160))
        }
        let airborne = try frame(.reach, 23), grip = try frame(.climb, 0), pull = try frame(.climb, 7)
        let top = try frame(.climb, 23)
        let offset = route.point(1, for: actor)
        let dx = (offset.x - route.corner.x) / yard.height, dy = (offset.y - route.corner.y) / yard.height
        // Compare silhouettes in the same world coordinates on either side
        // of the change from a moving foot anchor to a stationary hand.
        var shared = 0, occupied = 0
        for iy in -40...40 {
            for ix in -40...40 {
                let x = CGFloat(ix) / 40, y = CGFloat(iy) / 40
                let before = airborne.covers(x - dx, y - dy)
                let after = grip.covers(x, y)
                if before && after { shared += 1 }
                if before || after { occupied += 1 }
            }
        }
        let overlap = Double(shared) / Double(max(1, occupied))
        #expect(overlap > 0.80)
        // The thin robot fingers fit entirely below the centre line
        // of a glove. Probe the actual loaded edge at the same X.
        for hold in [grip, pull] {
            #expect(stride(from: 0.002, through: 0.03, by: 0.002).contains { hold.covers(0.04, $0) })
        }
        if !actor.isBird {
            for tick in 0...12 {
                let pose = try frame(.climb, tick)
                let supported = stride(from: 0.01, through: 0.20, by: 0.01).contains { x in
                    stride(from: 0.001, through: 0.012, by: 0.001).contains { pose.covers(x, $0) }
                }
                #expect(supported, "Lost contact at \(actor) climb frame \(tick)")
            }
        }
        if actor.isBird {
            // Feet, not hands, catch the top. A macaw's tail remains
            // below the foot contact until the wings fold.
            #expect(offset == route.corner)
            #expect((-0.25...0.01).contains(grip.rect.minY))
            #expect(abs(pull.rect.minY) < 0.05)
            #expect(grip.rect.maxY > 0.4)
        } else {
            #expect(pull.rect.minY > grip.rect.minY + 0.10)
            #expect(abs(grip.rect.minY - dy) < 0.05)
        }
        // The lowest point drawn, not the picture's edge: a whole bound
        // model's picture keeps a clear margin round it (SkinBinding).
        #expect(abs(top.lowestDrawn) < 0.04)
        let end = (route.end.x - route.corner.x) / yard.height
        #expect(stride(from: end - 0.2, through: end + 0.2, by: 0.02).contains { top.covers($0, 0.03) })
    }
}

private extension RenderedFigure {
    func covers(_ x: CGFloat, _ y: CGFloat) -> Bool {
        opaque(u: (x - rect.minX) / rect.width, v: (y - rect.minY) / rect.height)
    }

    /// The height of the lowest opaque pixel, in the same units as `rect`.
    var lowestDrawn: CGFloat {
        for row in 0..<image.height {
            let v = (Double(row) + 0.5) / Double(image.height)
            for col in 0..<image.width where opaque(u: (Double(col) + 0.5) / Double(image.width), v: v) {
                return rect.minY + CGFloat(v) * rect.height
            }
        }
        return rect.minY
    }
}
