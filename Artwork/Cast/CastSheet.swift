import CoreGraphics
import CoreText
import Foundation
import ImageIO
import LoopCore

extension RenderedFigure {
    /// Lowest visible row below the soles in body lengths. The conservative
    /// mesh bounds include transparent fur, rotated joints and image padding.
    /// Ignore isolated samples left by antialiasing.
    var visibleOverhang: CGFloat {
        let width = image.width, height = image.height
        guard rect.minY < 0, rect.height > 0, height > 0, alpha.count >= width * height else { return 0 }
        let step = rect.height / CGFloat(height)
        return alpha.withUnsafeBytes { (pixels: UnsafeRawBufferPointer) in
            for y in 0..<height {
                let distance = -rect.minY - CGFloat(y) * step
                if distance <= 0 { break }
                let row = (height - 1 - y) * width
                var count = 0
                for x in 0..<width where pixels[row + x] > 64 {
                    count += 1
                    if count >= 2 { return distance }
                }
            }
            return 0
        }
    }
}

/// Pictures of one character for whoever works on it: every turn of its
/// repertoire as a strip of frames, one moment of a turn large, or the body
/// from all sides. The turns run in the real simulation, so a strip shows
/// what the desktop will. Nothing here opens a window or reads a save.
///
///     LilLoop --cast-sheet <character> [--list] [--act <name>] [--at <seconds>]
///             [--poses] [--portrait <degrees>] [--frames N] [--pixels N]
///             [--left] [--seed N] [--stage adult] [--look 0] [--dark] [--out file.png]
///     LilLoop --cast-sheet <character> --audit [--stage adult] [--look 0]
///
/// `--audit` draws nothing to a file. It measures every turn instead, sixty
/// times a second, and says what it finds. See `audit`.
package enum CastSheet {
    private struct Shot {
        let figure: RenderedFigure?
        let caption: String
    }

    package static func run(_ args: [String]) -> Int32 {
        var values = [String: String]()
        var flags = Set<String>()
        var name: String?
        var i = 0
        let valued: Set<String> = ["--act", "--at", "--portrait", "--frames", "--pixels", "--seed", "--stage", "--look", "--out"]
        while i < args.count {
            let a = args[i]
            if valued.contains(a), i + 1 < args.count {
                values[a] = args[i + 1]
                i += 2
            } else if a.hasPrefix("--") {
                flags.insert(a)
                i += 1
            } else {
                name = name ?? a
                i += 1
            }
        }
        guard let name, let actor = DesktopActor(rawValue: name) else {
            print("Which character? One of: " + DesktopActor.allCases.map(\.rawValue).joined(separator: " "))
            return 2
        }
        let stage = values["--stage"].flatMap { key in Stage.allCases.first { "\($0)" == key } } ?? .adult
        let look = values["--look"].flatMap { Int($0) }.flatMap(Look.init(rawValue:)) ?? .first
        let repertoire = Repertoire.of(actor, stage: stage)
        if flags.contains("--list") {
            print("\(actor.rawValue): eagerness \(repertoire.eagerness), lull \(repertoire.lull), answers \(repertoire.answers)")
            for antic in repertoire.antics {
                print(
                    "  \(antic.name)  \"\(antic.title)\"  \(antic.seconds) s  weight \(antic.weight)  \(antic.occasion)"
                        + (antic.seated ? "  seated" : "") + (antic.facesViewer ? "  facesViewer" : "")
                        + "  room \(antic.room)  headroom \(antic.headroom)  energy \(antic.energy)"
                        + (antic.cheeky ? "  cheeky" : ""))
            }
            return 0
        }
        guard Kinetic.shared.available else {
            print("No Metal device to draw with.")
            return 1
        }
        let right = !flags.contains("--left")
        let seed = values["--seed"].flatMap { UInt64($0) } ?? 7
        if flags.contains("--audit") {
            return audit(actor, stage: stage, look: look, seed: seed)
        }
        let out = URL(fileURLWithPath: values["--out"] ?? "cast-\(actor.rawValue).png")
        var rows = [(String, [Shot])]()
        var pixels = values["--pixels"].flatMap { Int($0) }
        func draw(_ m: LiveMotion, _ size: Int) -> RenderedFigure? {
            Kinetic.shared.draw(m, actor: actor, stage: stage, look: look, pixels: size)
        }
        if let degrees = values["--portrait"].flatMap({ Double($0) }) {
            let size = pixels ?? 560
            pixels = size
            var m = LiveMotion()
            m.seconds = 1.3
            m.heading = CGFloat(degrees) * .pi / 180
            rows.append(("standing, turned \(Int(degrees)) degrees", [Shot(figure: draw(m, size), caption: "")]))
        } else if flags.contains("--poses") || (values["--act"] == nil && repertoire.antics.isEmpty) {
            let size = pixels ?? 200
            pixels = size
            rows = poses(actor).map { row in
                (row.0, row.1.map { Shot(figure: draw($0.1, size), caption: $0.0) })
            }
        } else {
            let wanted = values["--act"]
            let turns = repertoire.antics.filter { wanted == nil || $0.name == wanted }
            guard !turns.isEmpty else {
                print("No turn named \(wanted ?? "") for \(actor.rawValue). It has: " + repertoire.antics.map(\.name).joined(separator: " "))
                return 2
            }
            let moment = values["--at"].flatMap { Double($0) }
            let frames = max(2, values["--frames"].flatMap { Int($0) } ?? (wanted == nil ? 6 : 10))
            let size = pixels ?? (moment != nil ? 480 : wanted == nil ? 130 : 170)
            pixels = size
            for antic in turns {
                guard var sim = rehearsal(actor, stage, right: right, seed: seed, raised: antic.seated),
                    sim.perform(antic.name)
                else {
                    print("\(antic.name) would not begin.")
                    return 1
                }
                let length = (sim.motion.act.map { Double($0.length) }) ?? antic.seconds.lowerBound
                let times: [Double] =
                    moment.map { [$0] } ?? (0..<frames).map { Double($0) / Double(frames - 1) * (length + 0.45) }
                var shots = [Shot]()
                var clock = 0.0
                for t in times {
                    while clock + PlaySimulation.step <= t + 1e-9 {
                        sim.advance(by: PlaySimulation.step)
                        clock += PlaySimulation.step
                    }
                    shots.append(Shot(figure: draw(sim.sample.motion, size), caption: String(format: "%.2f s", t)))
                }
                rows.append(("\(antic.name)  (\(String(format: "%.1f", length)) s)", shots))
            }
        }
        guard let image = compose(rows, pixels: CGFloat(pixels ?? 170), dark: flags.contains("--dark")) else {
            print("Nothing could be drawn.")
            return 1
        }
        guard let file = CGImageDestinationCreateWithURL(out as CFURL, "public.png" as CFString, 1, nil) else {
            print("Cannot write \(out.path)")
            return 1
        }
        CGImageDestinationAddImage(file, image, nil)
        guard CGImageDestinationFinalize(file) else {
            print("Cannot write \(out.path)")
            return 1
        }
        print("\(out.path)  \(image.width)x\(image.height)")
        return 0
    }

    /// A body standing in the middle of an empty floor, or, for a turn
    /// done sitting, on top of a wide box with room for legs to hang.
    private static func rehearsal(
        _ actor: DesktopActor, _ stage: Stage, right: Bool, seed: UInt64, raised: Bool, lively: Bool = false
    ) -> PlaySimulation? {
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 2400, height: 1500), height: 200)
        let floor = yard.limits.minY
        let box = CGRect(x: 700, y: floor, width: 1000, height: 420)
        // With a second, lower box beside it when it is left to itself, so
        // that there is somewhere to go and something to get tired on.
        let step = CGRect(x: 1900, y: floor, width: 380, height: 190)
        var sim = PlaySimulation(
            in: Terrain(yard: yard, maps: raised ? [Landmarks(window: box)] + (lively ? [Landmarks(window: step)] : []) : []),
            from: CGPoint(x: 1200, y: raised ? box.maxY + 2 : floor), actor: actor, stage: stage, right: right,
            seed: seed)
        sim.isCheeky = true
        sim.isPlayful = lively
        // Long enough to have come to rest, not long enough for it to
        // have decided to go anywhere.
        var waited = 0.0
        repeat {
            sim.advance(by: 0.05)
            waited += 0.05
        } while sim.support == nil && waited < 1.5
        return sim.support == nil ? nil : sim
    }

    // MARK: Audit

    /// What one run of one turn showed.
    private struct Run {
        var began = false
        var frames = 0, blank = 0
        var overhang: CGFloat = 0
        var low = CGPoint(x: CGFloat.infinity, y: CGFloat.infinity)
        var high = CGPoint(x: -CGFloat.infinity, y: -CGFloat.infinity)
        /// Frames that differ from the one before by far more than the
        /// frames on either side do: a pose or a prop that was cut to.
        var cuts = [(at: Double, by: Double)]()
        var milliseconds = 0.0
        var note = ""
    }

    /// The outline of a figure on a fixed grid about the feet, forty cells
    /// to a body height, so that one frame can be laid over the next.
    private static let grid = (w: 144, h: 100, scale: CGFloat(40), x: CGFloat(-1.8), y: CGFloat(-0.35))

    private static func outline(_ figure: RenderedFigure) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: grid.w * grid.h)
        let r = figure.rect, iw = figure.image.width, ih = figure.image.height
        guard r.width > 0, r.height > 0, figure.alpha.count >= iw * ih else { return out }
        figure.alpha.withUnsafeBytes { (alpha: UnsafeRawBufferPointer) in
            for gy in 0..<grid.h {
                let v = (grid.y + (CGFloat(gy) + 0.5) / grid.scale - r.minY) / r.height
                guard v >= 0, v < 1 else { continue }
                let row = (ih - 1 - Int(v * CGFloat(ih))) * iw
                for gx in 0..<grid.w {
                    let u = (grid.x + (CGFloat(gx) + 0.5) / grid.scale - r.minX) / r.width
                    guard u >= 0, u < 1 else { continue }
                    out[gy * grid.w + gx] = alpha[row + Int(u * CGFloat(iw))]
                }
            }
        }
        return out
    }

    /// One turn from its first frame to a little after its last, sixty
    /// frames a second. `broken`: the player makes it jump part way through.
    private static func run(
        _ antic: Antic, _ actor: DesktopActor, _ stage: Stage, _ look: Look, right: Bool, seed: UInt64, broken: Bool
    ) -> Run {
        var result = Run()
        guard var sim = rehearsal(actor, stage, right: right, seed: seed, raised: antic.seated),
            sim.perform(antic.name)
        else { return result }
        result.began = true
        let length = (sim.motion.act.map { Double($0.length) }) ?? antic.seconds.lowerBound
        let frame = 2 * PlaySimulation.step
        var last: [UInt8]?
        var change = [Double]()
        var t = 0.0, jumped = false, spent = 0.0
        while t < length + (broken ? 1.3 : 0.7) {
            if broken, !jumped, t >= 0.45 * length {
                jumped = true
                if !sim.jump() {
                    result.note = "could not be made to jump"
                    break
                }
            }
            let began = DispatchTime.now().uptimeNanoseconds
            let figure = Kinetic.shared.draw(sim.sample.motion, actor: actor, stage: stage, look: look, pixels: 96)
            spent += Double(DispatchTime.now().uptimeNanoseconds - began) / 1e6
            result.frames += 1
            if let figure, figure.rect.width.isFinite, figure.rect.height.isFinite {
                // What the simulation itself does to the body after the jump
                // is not the turn's reach.
                if !jumped {
                    // The post-turn recovery includes the next takeoff.
                    // A wing below the moving ankle is still clear of the
                    // floor if the character has already left the ledge.
                    let sample = sim.sample
                    let clearance = max(0, sample.foot.y - (sample.shadow ?? sample.foot.y)) / sample.height
                    result.overhang = max(result.overhang, figure.visibleOverhang - clearance)
                    result.low.x = min(result.low.x, figure.rect.minX)
                    result.low.y = min(result.low.y, figure.rect.minY + clearance)
                    result.high.x = max(result.high.x, figure.rect.maxX); result.high.y = max(result.high.y, figure.rect.maxY)
                }
                let now = outline(figure)
                if let last {
                    var differs = 0, mass = 0
                    for i in now.indices {
                        let a = Int(last[i]), b = Int(now[i])
                        differs += abs(a - b); mass += max(a, b)
                    }
                    change.append(mass > 0 ? Double(differs) / Double(mass) : 0)
                }
                last = now
            } else {
                result.blank += 1
                last = nil
                change.append(0)
            }
            sim.advance(by: PlaySimulation.step)
            sim.advance(by: PlaySimulation.step)
            t += frame
        }
        if change.count > 2 {
            for i in 1..<(change.count - 1)
            where change[i] > 0.12 && change[i] > 3 * max(change[i - 1], change[i + 1], 0.01) {
                result.cuts.append((Double(i + 1) * frame, change[i]))
            }
        }
        result.milliseconds = result.frames > 0 ? spent / Double(result.frames) : 0
        return result
    }

    /// Every turn of the repertoire, measured. Says what is wrong with each
    /// and returns 1 when something is.
    private static func audit(_ actor: DesktopActor, stage: Stage, look: Look, seed: UInt64) -> Int32 {
        let repertoire = Repertoire.of(actor, stage: stage)
        var faults = [String](), notes = [String]()
        func number(_ x: CGFloat) -> String { String(format: "%.2f", Double(x)) }
        let antics = repertoire.antics
        print("\(actor.rawValue) (\(stage)): \(antics.count) turns, eagerness \(repertoire.eagerness), lull \(repertoire.lull), answers \(repertoire.answers)")
        // What the list itself says.
        if antics.count < 7 { notes.append("\(antics.count) turns, fewer than the seven asked for") }
        if Set(antics.map(\.name)).count != antics.count { faults.append("two turns share a name") }
        let poked = antics.filter { $0.occasion == .poked }.count
        if poked == 0 { faults.append("no turn answers a poke") } else if poked < 2 { notes.append("one turn answers a poke") }
        if antics.count == poked, !antics.isEmpty { faults.append("no turn for an idle moment") }
        if !antics.contains(where: \.facesViewer) { notes.append("no turn faces the viewer") }
        if !antics.contains(where: { $0.energy.upperBound <= 0.5 }) { notes.append("no turn for a tired body") }
        let rude = antics.filter(\.cheeky).map(\.name)
        if rude.count > 2 { notes.append("\(rude.count) rude turns") }
        for antic in antics {
            let title = antic.title.trimmingCharacters(in: .whitespaces)
            if !title.hasSuffix("중") { notes.append("\(antic.name): the title \"\(antic.title)\" does not end in 중") }
            if title.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) {
                faults.append("\(antic.name): an emoji in the title")
            }
            if antic.headroom > 1.9 { faults.append("\(antic.name): headroom \(number(antic.headroom)) is above the panel") }
            if antic.seconds.lowerBound < 0.8 || antic.seconds.upperBound > 24 {
                notes.append("\(antic.name): lasts \(antic.seconds) seconds")
            }
        }
        // What each one does.
        for antic in antics {
            var tags = [String]()
            tags.append(antic.occasion == .poked ? "poked" : "idle")
            if antic.seated { tags.append("seated") }
            if antic.facesViewer { tags.append("to the viewer") }
            if antic.cheeky { tags.append("rude") }
            print("  \(antic.name)  \"\(antic.title)\"  \(tags.joined(separator: ", "))  \(antic.seconds) s  energy \(antic.energy)")
            var up: CGFloat = 0, left: CGFloat = 0, rightmost: CGFloat = 0, down: CGFloat = 0
            var overhang: CGFloat = 0
            for (label, right, broken) in [("right ", true, false), ("left  ", false, false), ("broken", true, true)] {
                let r = run(antic, actor, stage, look, right: right, seed: seed, broken: broken)
                guard r.began else {
                    faults.append("\(antic.name) (\(label.trimmingCharacters(in: .whitespaces))): would not begin")
                    print("    \(label)  would not begin")
                    continue
                }
                if r.blank > 0 { faults.append("\(antic.name): \(r.blank) of \(r.frames) frames could not be drawn") }
                if r.high.y.isFinite {
                    overhang = max(overhang, r.overhang)
                    up = max(up, r.high.y); down = min(down, r.low.y)
                    left = min(left, r.low.x); rightmost = max(rightmost, r.high.x)
                }
                let cuts = r.cuts.prefix(4).map { String(format: "%.2f s (%.0f%%)", $0.at, $0.by * 100) }.joined(separator: ", ")
                for cut in r.cuts.prefix(4) {
                    faults.append(
                        "\(antic.name) (\(label.trimmingCharacters(in: .whitespaces))): cut at "
                            + String(format: "%.2f s, %.0f%% of the outline in one frame", cut.at, cut.by * 100))
                }
                print(
                    "    \(label)  \(r.frames) frames  up \(number(r.high.y))  x \(number(r.low.x))…\(number(r.high.x))"
                        + "  below \(number(min(0, r.low.y)))  visible \(number(-r.overhang))"
                        + "  \(String(format: "%.1f", r.milliseconds)) ms"
                        + (r.cuts.isEmpty ? "" : "  CUTS \(cuts)") + (r.note.isEmpty ? "" : "  (\(r.note))"))
            }
            if up > antic.headroom + 0.06 {
                faults.append("\(antic.name): reaches \(number(up)) above the soles, declared headroom \(number(antic.headroom))")
            }
            if up > 1.9 { faults.append("\(antic.name): reaches \(number(up)) above the soles, the panel ends at 1.9") }
            if left < -1.4 || rightmost > 1.4 {
                faults.append("\(antic.name): reaches \(number(left))…\(number(rightmost)) to the sides, the panel ends at 1.4")
            }
            if !antic.seated {
                if overhang > 0.05 {
                    notes.append("\(antic.name): visible pixels extend \(number(overhang)) below the ground")
                } else if down < -0.2 {
                    notes.append("\(antic.name): mesh extends \(number(-down)) below the ground")
                }
            }
        }
        // Left to itself for a quarter of an hour, poked now and then.
        if !antics.isEmpty, var sim = rehearsal(actor, stage, right: true, seed: seed, raised: true, lively: true) {
            sim.isCurious = true
            var counts = [String: Int](), current: String?, inTurn = 0.0, tired = 0.0, clock = 0.0, nextPoke = 31.0
            let whole = 900.0
            while clock < whole {
                sim.advance(by: PlaySimulation.step)
                clock += PlaySimulation.step
                if clock >= nextPoke {
                    sim.acknowledge(1, touch: true)
                    nextPoke += 37
                }
                let name = sim.antic?.name
                if name != current, let name { counts[name, default: 0] += 1 }
                current = name
                if name != nil { inTurn += PlaySimulation.step }
                if sim.energy < 0.45 { tired += PlaySimulation.step }
            }
            let total = counts.values.reduce(0, +)
            print(
                "  left to itself for 15 minutes, poked 24 times: \(total) turns ("
                    + String(format: "%.1f a minute, %.0f%% of the time", Double(total) / 15, 100 * inTurn / whole)
                    + String(format: "), energy under 0.45 for %.0f%% of it", 100 * tired / whole))
            print("    " + antics.map { "\($0.name) \(counts[$0.name] ?? 0)" }.joined(separator: "  "))
            let never = antics.filter { counts[$0.name] == nil && !$0.cheeky }.map(\.name)
            if !never.isEmpty { notes.append("never chosen by itself in 15 minutes: " + never.joined(separator: ", ")) }
            if total == 0 { faults.append("did no turn by itself in 15 minutes") }
        } else if !antics.isEmpty {
            faults.append("the simulation would not start")
        }
        for note in notes { print("  note: \(note)") }
        for fault in faults { print("  FAULT: \(fault)") }
        print("\(actor.rawValue): \(faults.isEmpty ? "no faults" : "\(faults.count) faults"), \(notes.count) notes")
        return faults.isEmpty ? 0 : 1
    }

    private static func poses(_ actor: DesktopActor) -> [(String, [(String, LiveMotion)])] {
        func standing(_ degrees: CGFloat) -> LiveMotion {
            var m = LiveMotion()
            m.seconds = 1.3
            m.heading = degrees * .pi / 180
            return m
        }
        func moving(_ speed: CGFloat, _ part: CGFloat) -> LiveMotion {
            var m = LiveMotion()
            m.seconds = 1 + part
            m.pace = 1; m.speed = speed; m.stride = part; m.lean = speed * 0.12
            return m
        }
        var special = [(String, LiveMotion)]()
        var sit = standing(0); sit.sit = 1
        special.append(("sitting", sit))
        var touch = standing(0); touch.touch = 1; touch.touchAt = CGPoint(x: 0.42, y: 0.5)
        special.append(("reaching", touch))
        var crouch = standing(0); crouch.load = 0.9
        special.append(("crouched", crouch))
        var up = standing(0); up.air = 1; up.vertical = 2; up.speed = 1.4
        special.append(("rising", up))
        var down = standing(0); down.air = 1; down.vertical = -2.4; down.speed = 1.4
        special.append(("falling", down))
        if actor.isBird {
            var fly = standing(0); fly.air = 1; fly.lift = 1; fly.flutter = 0.2; fly.speed = 2
            special.append(("flying", fly))
        }
        return [
            ("standing, from 0, 45, 90 (to the viewer), 135 and 180 degrees",
                [0, 45, 90, 135, 180].map { ("\(Int($0))", standing($0)) }),
            ("walking", (0..<5).map { ("", moving(0.8, CGFloat($0) / 5)) }),
            ("running", (0..<5).map { ("", moving(2.4, CGFloat($0) / 5)) }),
            ("other", special),
        ]
    }

    private static func compose(_ rows: [(String, [Shot])], pixels: CGFloat, dark: Bool) -> CGImage? {
        // One cell size for the sheet: whatever holds the widest reach of
        // any frame, so that a ball thrown high is not cut off.
        var low = CGPoint(x: -0.45, y: -0.08), high = CGPoint(x: 0.45, y: 1.08)
        for shot in rows.flatMap(\.1) {
            guard let r = shot.figure?.rect else { continue }
            low.x = min(low.x, r.minX); low.y = min(low.y, r.minY)
            high.x = max(high.x, r.maxX); high.y = max(high.y, r.maxY)
        }
        let pad: CGFloat = 8, title: CGFloat = 20
        let cell = CGSize(width: ceil((high.x - low.x) * pixels) + 2 * pad, height: ceil((high.y - low.y) * pixels) + 2 * pad)
        let columns = rows.map(\.1.count).max() ?? 1
        let width = Int(cell.width) * columns, height = rows.count * Int(cell.height + title)
        guard width > 0, height > 0, width < 16000, height < 16000,
            let c = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        let paper: CGFloat = dark ? 0.16 : 0.93, ink: CGFloat = dark ? 0.82 : 0.22
        c.setFillColor(CGColor(gray: paper, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        func write(_ text: String, at p: CGPoint) {
            guard !text.isEmpty else { return }
            let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: CGColor(gray: ink, alpha: 1)] as CFDictionary
            guard let string = CFAttributedStringCreate(nil, text as CFString, attributes) else { return }
            c.textPosition = p
            CTLineDraw(CTLineCreateWithAttributedString(string), c)
        }
        for (index, row) in rows.enumerated() {
            let top = CGFloat(height) - CGFloat(index) * (cell.height + title)
            write(row.0, at: CGPoint(x: 6, y: top - 14))
            let floor = top - title - cell.height + pad - low.y * pixels
            c.setFillColor(CGColor(gray: dark ? 0.4 : 0.62, alpha: 1))
            c.fill(CGRect(x: 0, y: floor - 1, width: CGFloat(width), height: 1))
            for (column, shot) in row.1.enumerated() {
                let x = CGFloat(column) * cell.width + pad - low.x * pixels
                if let figure = shot.figure {
                    c.draw(
                        figure.image,
                        in: CGRect(
                            x: x + figure.rect.minX * pixels, y: floor + figure.rect.minY * pixels,
                            width: figure.rect.width * pixels, height: figure.rect.height * pixels))
                } else {
                    write("not drawn", at: CGPoint(x: x - 20, y: floor + 20))
                }
                write(shot.caption, at: CGPoint(x: CGFloat(column) * cell.width + 6, y: top - title - 12))
            }
        }
        return c.makeImage()
    }
}
