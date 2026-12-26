import CoreGraphics
import CoreText
import Foundation
import ImageIO
import simd
import Testing
@testable import LoopArt
@testable import LoopCore

/// 감스트's turns off the scooter (Artwork/Cast/GamstActs.swift): each lasts
/// exactly as long as its script, ends sitting on the scooter as riding
/// begins, and his fists come down on the thumps of the recording.
@Suite struct GamstActsTests {
    @Test func eachTurnLastsAsLongAsItsScript() throws {
        let list = Repertoire.of(.gamst)
        for act in GamstActs.Act.allCases {
            let antic = try #require(list.antics.first { $0.name == act.rawValue }, "\(act)")
            let length = Double(act.script.length)
            #expect(abs(antic.seconds.lowerBound - length) < 0.03, "\(act): \(antic.seconds) for \(length) s")
            #expect(antic.seconds.lowerBound == antic.seconds.upperBound, "\(act)")
            #expect(GamstCues.scripted.contains(act.rawValue))
        }
    }

    @Test func eachTurnEndsOnTheScooter() {
        let riding = GamstActs.riding.channels
        for act in GamstActs.Act.allCases {
            let end = act.script.stance(act.script.length + 1)
            var c = end.channels
            // Round as many times as it likes, but facing ahead.
            let yaw = c[3]
            #expect(abs(yaw - 2 * .pi * (yaw / (2 * .pi)).rounded()) < 0.001, "\(act): yaw \(yaw)")
            c[3] = 0
            for i in c.indices { #expect(abs(c[i] - riding[i]) < 0.001, "\(act): channel \(i)") }
            // And starts there too.
            let start = act.script.stance(0).channels
            for i in start.indices { #expect(abs(start[i] - riding[i]) < 0.001, "\(act): channel \(i) at 0") }
        }
    }

    @Test func theFistsComeDownOnTheThumps() {
        let strikes = GamstActs.strikes
        #expect(strikes.count == 12)
        for (i, strike) in strikes.enumerated() {
            // Both down on every thump: the right fist striking, the left
            // already back from his chest.
            #expect(GamstActs.fist(strike, big: true) < 0.02, "thump \(i)")
            #expect(GamstActs.fist(strike, big: false) < 0.02, "thump \(i), other fist")
            guard i < strikes.count - 1 else { continue }
            let span = strikes[i + 1] - strike
            // The right up to the top of its stroke between, the left at his
            // chest while the right waits low.
            #expect(GamstActs.fist(strike + 0.78 * span, big: true) > 0.99, "thump \(i): up between")
            #expect(GamstActs.fist(strike + 0.42 * span, big: false) > 0.99, "thump \(i): left at his chest")
            #expect(GamstActs.fist(strike + 0.42 * span, big: true) < 0.4, "thump \(i): right still low")
            // Up past half way for under half the time, as in the clip.
            let up = (0..<100).filter { GamstActs.fist(strike + Float($0) / 100 * span, big: true) > 0.5 }.count
            #expect(up < 50, "thump \(i): up \(up)% of the time")
        }
        // Never a jump from one place to another: at 480 steps a second no
        // step is more than the fastest fall gives (a fall of the whole
        // height in about 0.05 s).
        for big in [true, false] {
            var t = strikes[0] - 0.5, was = GamstActs.fist(t, big: big)
            while t < strikes[11] + 0.5 {
                t += 1.0 / 480
                let now = GamstActs.fist(t, big: big)
                #expect(abs(now - was) < 0.12, "\(big ? "right" : "left") fist jumps \(now - was) at \(t)")
                was = now
            }
        }
        // Up before the first and down again after the last.
        #expect(GamstActs.fist(strikes[0] - 0.3, big: true) > 0.95)
        #expect(GamstActs.fist(strikes[11] + 0.5, big: true) < 0.01)
        #expect(GamstActs.fist(strikes[11] + 0.5, big: false) < 0.01)
    }

    /// The recorded lines start where his turns have him say them.
    @Test func theLinesFitTheirMoments() throws {
        let gap = GamstCues.shotgunThumps.first ?? 0
        // The shotgun clip (6.02 s) is over before he gets up out of the chair.
        #expect(GamstCues.shotgunLine + 6.03 < Double(GamstActs.shotgunTimes.spinOut) + 0.6)
        #expect(gap > 1.5)
        // The peach is in whole, chewed and swallowed before "뽀또", and he
        // has turned back after it.
        #expect(GamstCues.peachLine > Double(GamstActs.bite.gone) + 1.5)
        #expect(GamstCues.peachLine + 1.51 < Double(GamstActs.peachTimes.spinOut) + 0.3)
        // "아유" on the ground, "아유 씨발" standing, before he walks back.
        #expect(GamstCues.crashGroan > 0.85 && GamstCues.crashGroan < 1.4)
        #expect(GamstCues.crashSwear > 3.5 && GamstCues.crashSwear + 1.21 < 5.2)
    }

    /// Each turn off the scooter is drawn within its `reach` ahead of his
    /// feet and behind them (GamstCues.reach), both ways round, which is
    /// what keeps it on what he stands on (GamstEdgeTests), and not much
    /// more than that.
    @Test func eachTurnIsDrawnWithinItsReach() throws {
        let list = Repertoire.of(.gamst)
        for act in GamstActs.Act.allCases {
            let index = try #require(list.antics.firstIndex { $0.name == act.rawValue })
            let reach = try #require(list.antics[index].reach, "\(act)")
            let length = Double(act.script.length)
            var ahead: CGFloat = 0, behind: CGFloat = 0
            for heading: CGFloat in [0, .pi] {
                for t in stride(from: 0.0, to: length, by: 0.15) {
                    var m = LiveMotion()
                    m.seconds = 10 + t
                    m.heading = heading
                    m.act = Act(index: index, name: act.rawValue, time: CGFloat(t), length: CGFloat(length), seed: 0.4, presence: 1)
                    let figure = try #require(Kinetic.shared.draw(m, actor: .gamst, pixels: 160))
                    let (left, right) = try #require(Self.span(figure.image), "\(act) at \(t)")
                    let r = figure.rect
                    let x0 = r.minX + left * r.width, x1 = r.minX + right * r.width
                    ahead = max(ahead, m.facesRight ? x1 : -x0)
                    behind = max(behind, m.facesRight ? -x0 : x1)
                }
            }
            #expect(ahead <= reach.ahead && behind <= reach.behind, "\(act): drawn \(ahead) ahead, \(behind) behind")
            #expect(reach.ahead - ahead < 0.15 && reach.behind - behind < 0.15, "\(act): \(ahead), \(behind) for \(reach)")
        }
    }

    /// Where the drawing is opaque, from its left (0) to its right (1).
    static func span(_ image: CGImage) -> (CGFloat, CGFloat)? {
        let w = image.width, h = image.height
        guard let c = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let data = c.data
        else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = data.assumingMemoryBound(to: UInt8.self)
        var low = w, high = -1
        for y in 0..<h { for x in 0..<w where p[(y * w + x) * 4 + 3] > 40 { low = min(low, x); high = max(high, x) } }
        return high < 0 ? nil : (CGFloat(low) / CGFloat(w), CGFloat(high + 1) / CGFloat(w))
    }

    /// Every turn can be drawn from start to end, both ways round.
    @Test func everyMomentCanBeDrawn() throws {
        let list = Repertoire.of(.gamst)
        for act in GamstActs.Act.allCases {
            let index = try #require(list.antics.firstIndex { $0.name == act.rawValue })
            let length = CGFloat(act.script.length)
            for at in stride(from: CGFloat(0.1), to: length, by: 1.7) {
                for heading: CGFloat in [0, .pi] {
                    var m = LiveMotion()
                    m.seconds = 10 + at
                    m.heading = heading
                    m.act = Act(index: index, name: act.rawValue, time: at, length: length, seed: 0.4, presence: 1)
                    let figure = try #require(Kinetic.shared.draw(m, actor: .gamst, pixels: 120), "\(act) at \(at)")
                    #expect(figure.image.width > 20)
                }
            }
        }
    }

    /// GAMST_ACTS=folder: each turn drawn every GAMST_ACTS_STEP seconds
    /// (0.5), or at GAMST_ACTS_AT ("5.9,6.0"), for a viewer on his right and
    /// on his left, to one sheet each. GAMST_ACTS_ONLY=shotgun for one turn,
    /// GAMST_ACTS_WAYS=right for one side, GAMST_ACTS_SPAN for a close-up.
    /// GAMST_ACTS_FRAMES="from,to,per second": every frame to its own file
    /// instead, for a film; GAMST_ACTS_MARKS="5.884,…" shows the frames
    /// nearest those moments in red; GAMST_ACTS_HEADING for one other way.
    /// Nothing on screen.
    @Test func sheets() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["GAMST_ACTS"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let step = CGFloat(Double(env["GAMST_ACTS_STEP"] ?? "") ?? 0.5)
        let given = env["GAMST_ACTS_AT"].map { $0.split(separator: ",").compactMap { Double($0) }.map { CGFloat($0) } }
        let only = env["GAMST_ACTS_ONLY"]
        var ways: [(String, CGFloat)] = env["GAMST_ACTS_WAYS"] == "right" ? [("right", 0)]
            : env["GAMST_ACTS_WAYS"] == "left" ? [("left", .pi)] : [("right", 0), ("left", .pi)]
        // GAMST_ACTS_HEADING=1.5708: him going that way instead (side on to a turn that faces the viewer).
        if let heading = env["GAMST_ACTS_HEADING"].flatMap(Double.init) { ways = [(String(format: "heading-%.2f", heading), CGFloat(heading))] }
        let scale = CGFloat(Double(env["GAMST_ACTS_SCALE"] ?? "") ?? 150)
        let pixels = Int(Double(env["GAMST_ACTS_PIXELS"] ?? "") ?? 360)
        let columns = Int(env["GAMST_ACTS_COLUMNS"] ?? "") ?? 6
        let list = Repertoire.of(.gamst)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        // GAMST_ACTS_SPAN="x0,y0,x1,y1": the part of each frame shown, in body heights from his foot.
        let wanted = (env["GAMST_ACTS_SPAN"] ?? "").split(separator: ",").compactMap { Double($0) }.map { CGFloat($0) }
        let span = wanted.count == 4 ? CGRect(x: wanted[0], y: wanted[1], width: wanted[2] - wanted[0], height: wanted[3] - wanted[1])
            : CGRect(x: -1.15, y: -0.06, width: 2.3, height: 1.42)
        let cell = CGSize(width: span.width * scale, height: span.height * scale + 22)
        func text(_ c: CGContext, _ value: String, at p: CGPoint, size: CGFloat) {
            let font = CTFontCreateWithName("Menlo" as CFString, size, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.15, alpha: 1),
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: attributes))
            c.textPosition = p
            CTLineDraw(line, c)
        }
        let filmed: [CGFloat] = (env["GAMST_ACTS_FRAMES"] ?? "").split(separator: ",").compactMap { Double($0) }.map { CGFloat($0) }
        let film: [CGFloat]? = filmed.count == 3 && filmed[2] > 0 ? filmed : nil
        let marks = (env["GAMST_ACTS_MARKS"] ?? "").split(separator: ",").compactMap { Double($0) }.map { CGFloat($0) }
        // One frame: the floor line, him, and the time (red at a marked moment).
        func frame(_ c: CGContext, at origin: CGPoint, index: Int, act: GamstActs.Act, length: CGFloat, t: CGFloat,
                   heading: CGFloat, marked: Bool) {
            let foot = CGPoint(x: origin.x - span.minX * scale, y: origin.y - span.minY * scale)
            c.setStrokeColor(CGColor(gray: 0.78, alpha: 1)); c.setLineWidth(1)
            c.stroke(CGRect(origin: origin, size: cell))
            c.setStrokeColor(CGColor(gray: 0.55, alpha: 1))
            c.move(to: CGPoint(x: origin.x + 4, y: foot.y)); c.addLine(to: CGPoint(x: origin.x + cell.width - 4, y: foot.y))
            c.strokePath()
            var m = LiveMotion()
            m.seconds = 10 + t
            m.heading = heading
            m.act = Act(index: index, name: act.rawValue, time: t, length: length, seed: 0.4, presence: 1)
            if let figure = Kinetic.shared.draw(m, actor: .gamst, pixels: pixels) {
                c.saveGState()
                c.clip(to: CGRect(origin: origin, size: CGSize(width: cell.width, height: cell.height - 20)))
                c.interpolationQuality = .high
                c.draw(figure.image, in: CGRect(
                    x: foot.x + figure.rect.minX * scale, y: foot.y + figure.rect.minY * scale,
                    width: figure.rect.width * scale, height: figure.rect.height * scale))
                c.restoreGState()
            }
            let label = CGPoint(x: origin.x + 6, y: origin.y + cell.height - 16)
            if marked {
                c.setFillColor(CGColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1))
                c.fill(CGRect(x: origin.x, y: origin.y + cell.height - 21, width: cell.width, height: 21))
                c.setFillColor(CGColor(gray: 1, alpha: 1))
                c.fill(CGRect(x: label.x - 2, y: label.y - 3, width: 66, height: 16))
            }
            text(c, String(format: "%.2f s", Double(t)), at: label, size: 13)
        }
        for act in GamstActs.Act.allCases where only == nil || only == act.rawValue {
            let index = try #require(list.antics.firstIndex { $0.name == act.rawValue })
            let length = CGFloat(act.script.length)
            var times = given ?? Array(stride(from: CGFloat(0), through: length + 0.001, by: step))
            if let film {
                let count = Int(((film[1] - film[0]) * film[2]).rounded(.down))
                times = (0...count).map { film[0] + CGFloat($0) / film[2] }
            }
            for (way, heading) in ways {
                if let film {
                    let w = Int(cell.width) / 2 * 2, h = Int(cell.height) / 2 * 2
                    for (i, t) in times.enumerated() {
                        guard let c = CGContext(
                            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                        else { continue }
                        c.setFillColor(CGColor(gray: 0.93, alpha: 1))
                        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
                        frame(c, at: .zero, index: index, act: act, length: length, t: t, heading: heading,
                              marked: marks.contains { abs($0 - t) <= 0.5 / film[2] })
                        guard let image = c.makeImage() else { continue }
                        let url = out.appendingPathComponent(String(format: "%@-%@-%04d.png", act.rawValue, way, i))
                        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { continue }
                        CGImageDestinationAddImage(file, image, nil)
                        CGImageDestinationFinalize(file)
                    }
                    continue
                }
                let rows = (times.count + columns - 1) / columns
                let w = Int(cell.width) * columns, h = Int(cell.height) * rows
                guard let c = CGContext(
                    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { continue }
                c.setFillColor(CGColor(gray: 0.93, alpha: 1))
                c.fill(CGRect(x: 0, y: 0, width: w, height: h))
                for (i, t) in times.enumerated() {
                    let col = i % columns, row = i / columns
                    let origin = CGPoint(x: CGFloat(col) * cell.width, y: CGFloat(rows - 1 - row) * cell.height)
                    frame(c, at: origin, index: index, act: act, length: length, t: t, heading: heading,
                          marked: marks.contains { abs($0 - t) < 0.0005 })
                }
                guard let image = c.makeImage() else { continue }
                let url = out.appendingPathComponent("\(act.rawValue)-\(way).png")
                guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { continue }
                CGImageDestinationAddImage(file, image, nil)
                CGImageDestinationFinalize(file)
            }
        }
        print("gamst acts: lengths", GamstActs.Act.allCases.map { ($0.rawValue, $0.script.length) },
              "shotgun", GamstActs.shotgunTimes, "peach", GamstActs.peachTimes, "crash", GamstActs.crashTimes)
    }
}
