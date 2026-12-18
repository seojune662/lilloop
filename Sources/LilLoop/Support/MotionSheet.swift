#if DEBUG
import AppKit
import LoopCore
import LoopArt

/// `--inspect-ui --motion [name ...]`: every body is put through the same
/// rehearsal by the motor the desktop uses, then laid out as rows of
/// frames and measured. Nothing here is a clip; a change to the motor or
/// to a rig shows up in the next sheet.
@MainActor enum MotionSheet {
    struct Shot {
        var time: Double
        var motion: LiveMotion
        var x: CGFloat, y: CGFloat
    }
    struct Passage {
        let name: String
        var shots: [Shot] = []
    }

    /// One body length is `1`. The floor is `y == 0`.
    struct Rehearsal {
        let actor: DesktopActor
        let stage: Stage
        let limits: (run: CGFloat, jump: CGFloat, gravity: CGFloat, stride: CGFloat)
        var guide: MotionGuide
        var time = 0.0
        var x: CGFloat = 0, y: CGFloat = 0, vx: CGFloat = 0, vy: CGFloat = 0
        var right = true
        var passages: [Passage] = []
        init(_ actor: DesktopActor, stage: Stage) {
            self.actor = actor; self.stage = stage
            limits = actor.limits(at: stage)
            guide = MotionGuide(actor: actor, stage: stage, facingRight: true, at: 0, from: nil)
        }
        mutating func open(_ name: String) { passages.append(Passage(name: name)) }
        mutating func ground(_ seconds: Double, toward speed: CGFloat, pressure: CGFloat = 0, impact: CGFloat = 0) {
            let dt = PlaySimulation.step
            var reaction = impact
            for _ in 0..<Int((seconds / dt).rounded()) {
                let slowing = speed == 0 || speed * vx <= 0 || abs(speed) < abs(vx)
                let change = CGFloat(dt) * (slowing ? 12.8 : 6.5)
                vx += min(change, max(-change, speed - vx))
                x += vx * CGFloat(dt)
                time += dt
                let m = guide.follow(
                    at: time, facingRight: right, velocity: CGPoint(x: vx, y: 0), airborne: false, gap: 0,
                    pressure: pressure, reaction: reaction)
                reaction = 0
                passages[passages.count - 1].shots.append(Shot(time: time, motion: m, x: x, y: 0))
            }
        }
        /// Leave the floor and come back to it. Returns the landing speed.
        mutating func flight(up: CGFloat, along: CGFloat) -> CGFloat {
            let dt = PlaySimulation.step
            vy = up; vx = along
            y = 0
            while true {
                vy -= limits.gravity * CGFloat(dt)
                x += vx * CGFloat(dt); y += vy * CGFloat(dt)
                time += dt
                if y <= 0 && vy < 0 { y = 0; break }
                let m = guide.follow(
                    at: time, facingRight: right, velocity: CGPoint(x: vx, y: vy), airborne: true, gap: y,
                    gaze: min(0.7, max(-0.87, 0.17 * vy)))
                passages[passages.count - 1].shots.append(Shot(time: time, motion: m, x: x, y: y))
            }
            let force = abs(vy)
            vy = 0
            return force
        }
        static func run(_ actor: DesktopActor, stage: Stage = .adult) -> Rehearsal {
            var r = Rehearsal(actor, stage: stage)
            let top = r.limits.run
            r.open("warm"); r.ground(0.5, toward: 0)
            r.open("걷기"); r.ground(2.6, toward: 0.4 * top)
            r.open("달리기"); r.ground(2.2, toward: top)
            r.open("멈춤"); r.ground(1.0, toward: 0)
            r.open("점프")
            r.ground(0.16, toward: 0, pressure: 1)
            let force = r.flight(up: sqrt(2 * r.limits.gravity * 0.8 * r.limits.jump), along: 0.45 * top)
            r.ground(0.9, toward: 0, impact: force)
            r.open("돌아서기")
            r.right = false
            r.ground(0.8, toward: 0)
            r.open("가만히"); r.ground(2.4, toward: 0)
            return r
        }
        subscript(_ name: String) -> [Shot] { passages.first { $0.name == name }?.shots ?? [] }
        /// The last whole stride of a passage.
        func cycle(_ name: String) -> [Shot] {
            let all = self[name]
            guard let end = all.last else { return [] }
            let whole = floor(end.motion.stride)
            return all.filter { $0.motion.stride >= whole - 1 && $0.motion.stride < whole }
        }
    }

    struct Measure {
        var slip = 0.0  // planted foot travel over the floor, as a part of the stride
        var peak = 0.0  // fastest joint against the body, body lengths per second
        var kick = 0.0  // largest change of joint velocity between two ticks, body lengths per second
        var where_ = ""
    }

    static func measure(_ r: Rehearsal) -> [String: Measure] {
        guard let anatomy = GaitProbe(r.actor) else { return [:] }
        var out = [String: Measure]()
        for name in ["걷기", "달리기"] {
            let shots = r.cycle(name)
            guard shots.count > 4 else { continue }
            let readings = shots.map { anatomy.read($0.motion) }
            let feet = readings[0].feet.count
            var worst = 0.0
            for foot in 0..<feet {
                let lows = readings.map { $0.feet[foot].y }
                guard let floor = lows.min() else { continue }
                var slid = 0.0
                for i in 1..<shots.count where lows[i] <= floor + 0.002 && lows[i - 1] <= floor + 0.002 {
                    let a = shots[i - 1].x + readings[i - 1].feet[foot].x
                    let b = shots[i].x + readings[i].feet[foot].x
                    slid += abs(Double(b - a))
                }
                worst = max(worst, slid)
            }
            let travelled = Double(shots.last!.x - shots.first!.x)
            out[name, default: Measure()].slip = worst / max(0.001, travelled)
        }
        for passage in r.passages where passage.name != "warm" {
            var last: [CGPoint]?, lastSpeed: [CGPoint]?
            var m = out[passage.name] ?? Measure()
            let dt = PlaySimulation.step
            for shot in passage.shots {
                let now = anatomy.read(shot.motion).joints
                if let before = last {
                    var speeds = [CGPoint]()
                    for (a, b) in zip(before, now) {
                        let v = CGPoint(x: (b.x - a.x) / dt, y: (b.y - a.y) / dt)
                        speeds.append(v)
                        m.peak = max(m.peak, Double(hypot(v.x, v.y)))
                    }
                    if let old = lastSpeed {
                        for (index, (a, b)) in zip(old, speeds).enumerated() {
                            let change = Double(hypot(b.x - a.x, b.y - a.y))
                            if change > m.kick {
                                m.kick = change
                                m.where_ = String(format: "%.2f", shot.time - passage.shots[0].time)
                                    + " " + GaitProbe.names[index]
                            }
                        }
                    }
                    lastSpeed = speeds
                }
                last = now
            }
            out[passage.name] = m
        }
        return out
    }

    static func rows(_ r: Rehearsal) -> [(String, [Shot])] {
        func spread(_ shots: [Shot], _ count: Int) -> [Shot] {
            guard shots.count > 1 else { return shots }
            return (0..<count).map { shots[min(shots.count - 1, $0 * (shots.count - 1) / max(1, count - 1))] }
        }
        func window(_ shots: [Shot], from a: Double, to b: Double) -> [Shot] {
            guard let first = shots.first else { return [] }
            return shots.filter { $0.time - first.time >= a && $0.time - first.time <= b }
        }
        let stop = Array(r["달리기"].suffix(12)) + window(r["멈춤"], from: 0, to: 0.72)
        return [
            ("걷기", spread(r.cycle("걷기"), 10)),
            ("달리기", spread(r.cycle("달리기"), 10)),
            ("출발", spread(window(r["걷기"], from: 0, to: 0.8), 10)),
            ("멈춤", spread(stop, 10)),
            ("점프", spread(window(r["점프"], from: 0, to: 1.25), 12)),
            ("돌아서기 · 가만히", spread(window(r["돌아서기"], from: 0, to: 0.6), 6) + spread(window(r["가만히"], from: 0.2, to: 2.2), 4)),
        ]
    }

    static func render(to folder: URL, names: [String]) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var cast = DesktopActor.allCases.filter { $0 != .original }
        let wanted = names.compactMap { DesktopActor(rawValue: $0) }
        if !wanted.isEmpty { cast = wanted }
        let detail = ProcessInfo.processInfo.arguments.contains("--large")
        for actor in cast {
            let stages: [Stage] = actor == .original ? [.baby, .toddler, .child, .adult, .senior] : [.adult]
            for stage in stages {
                let r = Rehearsal.run(actor, stage: stage)
                let name = actor == .original ? "original-\(stage.id)" : actor.rawValue
                let numbers = measure(r)
                let line = ["걷기", "달리기", "멈춤", "점프", "돌아서기", "가만히"].map { key -> String in
                    guard let m = numbers[key] else { return "" }
                    let slip = m.slip > 0 ? String(format: " slip %.3f", m.slip) : ""
                    return String(format: "%@%@ peak %.1f kick %.2f@%@", key, slip, m.peak, m.kick, m.where_)
                }.joined(separator: " | ")
                print(name, line)
                try draw(r, name: name, to: folder.appendingPathComponent(name + ".png"), scale: detail ? 190 : 118)
            }
        }
    }

    static func draw(_ r: Rehearsal, name: String, to url: URL, scale: CGFloat) throws {
        let strips = rows(r)
        let cell = scale * 1.34, base = scale * 0.2, margin: CGFloat = 12
        let heights = strips.map { row -> CGFloat in
            let rise = row.1.map(\.y).max() ?? 0
            return scale * 1.32 + rise * scale + base
        }
        let columns = strips.map(\.1.count).max() ?? 1
        let width = Int(cell * CGFloat(columns) + margin * 2), height = Int(heights.reduce(0, +) + margin * 2)
        guard
            let c = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        c.interpolationQuality = .high
        c.setFillColor(CGColor(srgbRed: 0.93, green: 0.93, blue: 0.92, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        var top = CGFloat(height) - margin
        for (index, row) in strips.enumerated() {
            let floor = top - heights[index] + base
            c.setFillColor(CGColor(gray: 0.55, alpha: 1))
            c.fill(CGRect(x: margin, y: floor - 1, width: CGFloat(width) - 2 * margin, height: 1))
            for (i, shot) in row.1.enumerated() {
                guard
                    let figure = Kinetic.shared.draw(
                        shot.motion, actor: r.actor, stage: r.stage, pixels: Int(scale * 2))
                else { continue }
                let x = margin + cell * (CGFloat(i) + 0.5), y = floor + shot.y * scale
                c.draw(
                    figure.image,
                    in: CGRect(
                        x: x + figure.rect.minX * scale, y: y + figure.rect.minY * scale,
                        width: figure.rect.width * scale, height: figure.rect.height * scale))
            }
            NSAttributedString(
                string: index == 0 ? "\(name)  \(row.0)" : row.0,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: NSColor(white: 0.25, alpha: 1),
                ]
            ).draw(at: CGPoint(x: margin, y: top - 15))
            top -= heights[index]
        }
        guard let image = c.makeImage(),
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url, options: .atomic)
    }
}
#endif
