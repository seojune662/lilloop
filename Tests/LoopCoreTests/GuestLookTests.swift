import CoreGraphics
import Foundation
import ImageIO
import Testing
import simd

@testable import LoopArt
@testable import LoopCore

/// Characters received with a code, as drawn (Artwork/Cast/GuestFigure.swift).
/// The models here are the app's own under other names. Pictures are drawn
/// straight to files, and only when GUEST_LOOK names a folder.
@Suite(.serialized) struct GuestLookTests {
    static let models = GamstScooter.bundle.resourceURL!.appendingPathComponent("Media/Cast")

    /// Gone with the test.
    private final class Scratch: Sendable {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lilloop-guest-\(UUID().uuidString)")
        deinit { try? FileManager.default.removeItem(at: url) }
    }
    private let scratch = Scratch()

    /// A folder as the app keeps one for a received character.
    private func folder(_ files: [String: Data]) throws -> URL {
        let url = scratch.url.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (name, data) in files { try data.write(to: url.appendingPathComponent(name)) }
        return url
    }
    private func model(_ name: String) throws -> Data {
        try Data(contentsOf: Self.models.appendingPathComponent(name + ".glb"))
    }
    private func pixels(_ figure: RenderedFigure?) -> Data? {
        figure.flatMap { $0.image.dataProvider?.data as Data? }
    }
    /// The share of two pictures' pixels that differ to the eye, all of them
    /// when they are not even the same size. A body drawn again after others
    /// is the same but for some tens of points along its outline.
    private func changed(_ a: Data, _ b: Data) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 1 }
        let a = [UInt8](a), b = [UInt8](b)
        var count = 0
        for i in stride(from: 0, to: a.count, by: 4)
        where (0..<4).contains(where: { abs(Int(a[i + $0]) - Int(b[i + $0])) > 8 }) { count += 1 }
        return Double(count) * 4 / Double(a.count)
    }

    /// The poses compared: standing, walking, sitting, in the air, and a
    /// moment of every turn of the body.
    static func moments(_ body: DesktopActor) -> [(name: String, motion: LiveMotion)] {
        var all = [(String, LiveMotion)]()
        var m = LiveMotion()
        m.seconds = 1.3
        all.append(("still", m))
        m.pace = 1; m.speed = 1; m.stride = 0.3; m.heading = 0.4
        all.append(("walk", m))
        m = LiveMotion(); m.seconds = 2; m.sit = 1
        all.append(("sit", m))
        m = LiveMotion(); m.seconds = 2; m.air = 1; m.vertical = 1; m.lift = body.isBird ? 1 : 0
        all.append(("air", m))
        for (index, antic) in Repertoire.of(body).antics.enumerated() {
            let length = (antic.seconds.lowerBound + antic.seconds.upperBound) / 2
            m = LiveMotion()
            m.seconds = 4 + length * 0.45
            m.heading = antic.facesViewer ? .pi / 2 : 0
            m.act = Act(index: index, name: antic.name, time: length * 0.45, length: length, seed: 0.3, presence: 1)
            all.append((antic.name, m))
        }
        return all
    }

    /// A body's own model, received, stands and moves on it as it does in
    /// the app: every bone, contact and turn is measured on it. Its colours
    /// may differ (a model that is not known is all plain cloth).
    @Test(arguments: Guest.bodies.filter { !$0.isBird && !$0.wearsGear })
    func aReceivedModelMovesAsTheAnimalsOwn(_ body: DesktopActor) throws { try movesAsItsOwn(body) }
    @Test(arguments: Guest.bodies.filter(\.isBird))
    func aReceivedModelMovesAsTheBirdsOwn(_ body: DesktopActor) throws { try movesAsItsOwn(body) }
    @Test(arguments: Guest.bodies.filter(\.wearsGear))
    func aReceivedModelMovesAsThePersonsOwn(_ body: DesktopActor) throws { try movesAsItsOwn(body) }

    private func movesAsItsOwn(_ body: DesktopActor) throws {
        let guest = try #require(Guest(id: "same\(body.rawValue)".lowercased(), body: body))
        GuestMedia.keep(guest.id, in: try folder([GuestMedia.model: try model(body.rawValue)]))
        defer { GuestMedia.keep(guest.id, in: nil) }
        // But the rope artist's sash, which is part of his costume.
        for (name, motion) in Self.moments(body) where body != .silk || name.hasPrefix("ribbon") {
            let own = try #require(Kinetic.shared.draw(motion, actor: body, pixels: 120), "\(body) \(name)")
            let received = try #require(
                Kinetic.shared.draw(motion, actor: body, pixels: 120, kit: guest.attire), "\(body) \(name)")
            #expect(own.rect == received.rect, "\(body) \(name): \(own.rect) and \(received.rect)")
            #expect(own.alpha.count == received.alpha.count, "\(body) \(name)")
            // As in `changed`, some tens of points along the outline.
            let moved = zip(own.alpha, received.alpha).count { abs(Int($0) - Int($1)) > 8 }
            #expect(Double(moved) < 0.01 * Double(own.alpha.count), "\(body) \(name): \(moved) of \(own.alpha.count)")
        }
    }

    /// Someone else's model is drawn and the body's own goes on being drawn
    /// as before, whichever comes first.
    @Test func eachKeepsItsOwnLooks() throws {
        for (body, other) in [(DesktopActor.corgi, "raccoon"), (.panda, "fox"), (.penguin, "chick"), (.ninja, "knight")] {
            let moments = Self.moments(body)
            func own() throws -> [Data] {
                try moments.map { try #require(pixels(Kinetic.shared.draw($0.motion, actor: body, pixels: 120))) }
            }
            let before = try own()
            let guest = try #require(Guest(id: "other" + body.rawValue, body: body))
            GuestMedia.keep(guest.id, in: try folder([GuestMedia.model: try model(other)]))
            defer { GuestMedia.keep(guest.id, in: nil) }
            #expect(GuestMedia.canDraw(guest))
            // In one turn the ninja is gone and only a log is left.
            for (k, moment) in moments.enumerated() where moment.name != "log" {
                let drawn = try #require(
                    pixels(Kinetic.shared.draw(moment.motion, actor: body, pixels: 120, kit: guest.attire)))
                #expect(changed(drawn, before[k]) > 0.1, "\(body) as \(other): \(moment.name)")
            }
            for (k, after) in try own().enumerated() {
                let share = changed(after, before[k])
                #expect(share < 0.02, "\(body) after \(other): \(moments[k].name), \(share) of it changed")
            }
        }
    }

    /// The still pictures (the lists, the walk along the bottom) are of the
    /// model too, never the photographs of the body it borrows.
    @Test func itsPicturesAreOfIt() throws {
        let guest = try #require(Guest(id: "pictured", body: .corgi))
        let pose = PortraitPose(.adult, .wall, .still)
        let corgi = try #require(Studio.shared.draw(pose, actor: .corgi, pixels: 160, kit: SportsKit()))
        #expect(Studio.shared.draw(pose, actor: .corgi, pixels: 160, kit: guest.attire) == nil, "drawn without its files")
        GuestMedia.keep(guest.id, in: try folder([GuestMedia.model: try model("raccoon")]))
        defer { GuestMedia.keep(guest.id, in: nil) }
        let received = try #require(Studio.shared.draw(pose, actor: .corgi, pixels: 160, kit: guest.attire))
        #expect(changed(try #require(pixels(received)), try #require(pixels(corgi))) > 0.1)
        #expect(pixels(Studio.shared.draw(pose, actor: .corgi, pixels: 160, kit: SportsKit())) == pixels(corgi))
    }

    /// Files that are missing, cut short or of another kind of body draw
    /// nothing, and the same character is drawn once they are right.
    @Test func aFileThatIsNotRightIsNotDrawn() throws {
        let raccoon = try model("raccoon")
        let guest = try #require(Guest(id: "broken", body: .corgi))
        defer { GuestMedia.keep(guest.id, in: nil) }
        #expect(!GuestMedia.canDraw(guest))
        let wrong: [(String, [String: Data])] = [
            ("nothing", [:]), ("another name", ["raccoon.glb": raccoon]), ("empty", [GuestMedia.model: Data()]),
            ("not a model", [GuestMedia.model: Data("hello, this is not a model at all".utf8)]),
            ("cut short", [GuestMedia.model: raccoon.prefix(raccoon.count / 2)]),
            ("a person", [GuestMedia.model: try model("knight")]), ("a bird", [GuestMedia.model: try model("chick")]),
        ]
        for (what, files) in wrong {
            GuestMedia.keep(guest.id, in: try folder(files))
            #expect(!GuestMedia.canDraw(guest), "\(what)")
            #expect(Kinetic.shared.draw(LiveMotion(), actor: .corgi, pixels: 80, kit: guest.attire) == nil, "\(what)")
        }
        GuestMedia.keep(guest.id, in: try folder([GuestMedia.model: raccoon]))
        #expect(GuestMedia.canDraw(guest))
    }

    /// GUEST_LOOK=folder: what other models look like on each kind of body,
    /// as a sheet of `moments` for each. GUEST_LOOK_MODELS="ninja=knight,…"
    /// chooses them (a name in Media/Cast, or a file).
    @Test func sheets() throws {
        let env = ProcessInfo.processInfo.environment
        guard let out = env["GUEST_LOOK"].map({ URL(fileURLWithPath: $0) }) else { return }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let pairs = env["GUEST_LOOK_MODELS"] ?? "corgi=raccoon,siamese=fox,rabbit=corgi,penguin=chick,owl=parrot,ninja=knight,firefighter=knight,astronaut=knight,silk=knight"
        for pair in pairs.split(separator: ",").map({ $0.split(separator: "=").map(String.init) }) where pair.count == 2 {
            let body = try #require(DesktopActor(rawValue: pair[0]))
            let file = pair[1].contains("/") ? try Data(contentsOf: URL(fileURLWithPath: pair[1])) : try model(pair[1])
            let guest = try #require(Guest(id: "sheet" + body.rawValue, body: body))
            GuestMedia.keep(guest.id, in: try folder([GuestMedia.model: file]))
            let name = "\(body.rawValue)-\((pair[1] as NSString).lastPathComponent)"
            let shots = Self.moments(body)
            let cell = CGSize(width: 260, height: 260), columns = 6, rows = (shots.count + columns - 1) / columns
            let c = try #require(CGContext(
                data: nil, width: Int(cell.width) * columns, height: Int(cell.height) * rows, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            c.setFillColor(CGColor(gray: 0.93, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
            for (k, shot) in shots.enumerated() {
                let figure = try #require(Kinetic.shared.draw(shot.motion, actor: body, pixels: 300, kit: guest.attire))
                let h: CGFloat = 190
                let foot = CGPoint(
                    x: (CGFloat(k % columns) + 0.5) * cell.width, y: CGFloat(rows - 1 - k / columns) * cell.height + 30)
                c.setFillColor(CGColor(gray: 0.8, alpha: 1))
                c.fill(CGRect(x: foot.x - 120, y: foot.y - 1, width: 240, height: 1))
                c.draw(figure.image, in: CGRect(
                    x: foot.x + figure.rect.minX * h, y: foot.y + figure.rect.minY * h,
                    width: figure.rect.width * h, height: figure.rect.height * h))
            }
            let to = out.appendingPathComponent(name + ".png")
            let image = try #require(c.makeImage())
            let file2 = try #require(CGImageDestinationCreateWithURL(to as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(file2, image, nil)
            CGImageDestinationFinalize(file2)
        }
    }
}
