import CoreGraphics
import Foundation
import ImageIO
import Testing
import simd

@testable import LoopArt
@testable import LoopCore

/// The soccer player with the ball at his feet, as the motor drives him:
/// walking, running, stopping, turning, jumping, kicking and receiving.
/// The posed skeleton is measured on every frame (the ball against the
/// floor and both boots, and how far it moves between frames), and film
/// strips are drawn to files when DRIBBLE_FILM names a folder. Nothing
/// here opens a window.
@Suite(.serialized) struct DribbleFilmTests {
    struct Sample {
        var motion: LiveMotion
        var x: CGFloat
        var label: String
    }

    /// The soccer rig exactly as Kinetic builds it, for measuring.
    nonisolated(unsafe) static let rig: any Rigging = {
        let member = SoccerCast(kit: SportsKit())
        let rig = Performer(base: Biped(.soccer), member: member, paint: 0)
        var mesh = Skin(Textiles(member.pages())!)
        rig.build(&mesh)
        return rig.fitted(to: mesh)
    }()

    /// One motor, stepped at the simulation rate, sampled at 60 Hz. Each
    /// part of a script says for how long, how fast (body lengths a second,
    /// signed to the right), whether in the air and what else to set.
    struct Part {
        var seconds: Double
        var speed: CGFloat
        var air = false
        var rise: CGFloat = 0
        var face: CGFloat? = nil
        var label: String
        var dress: ((inout LiveMotion, Double) -> Void)? = nil
    }

    static func film(_ parts: [Part], right: Bool = true) -> [Sample] {
        var motor = MotorControl(right: right)
        let body = Ability(.soccer, stage: .adult)
        let dt = PlaySimulation.step
        var x: CGFloat = 0, height: CGFloat = 0, rise: CGFloat = 0, v: CGFloat = 0
        var out = [Sample]()
        var tick = 0
        for part in parts {
            let steps = Int((part.seconds / dt).rounded())
            if part.air { rise = part.rise }
            for i in 0..<steps {
                // Speeding up and slowing down on the ground as PlaySimulation does.
                let desired = part.speed
                let decel = desired == 0 || desired * v <= 0 || abs(desired) < abs(v)
                let by = (decel ? 12.8 : 6.5) * CGFloat(dt)
                v = part.air ? v : v + max(-by, min(by, desired - v))
                if abs(desired) > 0.01 { motor.face = desired > 0 ? 1 : -1 }
                if let face = part.face { motor.face = face }
                var vy: CGFloat = 0
                if part.air {
                    vy = rise
                    rise -= 9.8 * CGFloat(dt)
                    height = max(0, height + vy * CGFloat(dt))
                } else {
                    height = 0
                }
                motor.step(
                    CGFloat(dt), body: body, velocity: CGPoint(x: v, y: vy), traveled: abs(v) * CGFloat(dt),
                    gap: height, windup: 0, climbing: false, hold: nil, second: nil, air: part.air && height > 0,
                    flight: false, energy: 1, attention: 0.33, footing: 1)
                x += v * CGFloat(dt)
                part.dress?(&motor.pose, Double(i) * dt)
                if tick % 2 == 0 { out.append(Sample(motion: motor.pose, x: x, label: part.label)) }
                tick += 1
            }
        }
        return out
    }

    /// Points on the outside of the cleat, in its bone's axes.
    static let boot: [V] = {
        let shoe = Footwear(.cleat)
        var points = [V]()
        for j in 0...16 {
            let v = Float(j) / 16
            for i in 0...12 { points.append(shoe.point(v, (Float(i) / 12 - 0.5) * .pi)) }
            for s: Float in [-1, 1] {
                points.append(V(mixf(shoe.heel, shoe.toe, v), shoe.floor, s * shoe.width * 0.8))
            }
        }
        return points
    }()

    struct Measure {
        var ball: V
        var gapL: Float
        var gapR: Float
        var floor: Float
        var hidden: Bool
        var footL: V
        var footR: V
    }

    static func measure(_ m: LiveMotion) -> Measure {
        let sk = rig.pose(m, view: .wall)
        let ball = sk.origin(.ball)
        let r: Float = 0.071
        func gap(_ bone: Bone) -> Float {
            let o = sk.origin(bone), b = sk.basis(bone)
            return boot.map { simd_length(o + b * $0 - ball) }.min()! - r
        }
        let hidden = m.hasLooseBall && !(m.gather?.attached ?? false)
        return Measure(ball: ball, gapL: gap(.footL), gapR: gap(.footR), floor: ball.y - r, hidden: hidden,
                       footL: sk.origin(.footL), footR: sk.origin(.footR))
    }

    // MARK: Pictures

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    /// Frames side by side, twelve to a row. Ticks on the ground every 0.25
    /// body lengths are fixed to the world, so the body and ball travel.
    private func strip(_ samples: [Sample], every: Int, pixels: CGFloat, cell: CGFloat = 1.5,
                       high: CGFloat = 1.1, low: CGFloat = -0.08, columns: Int = 12) -> CGImage? {
        let picked = stride(from: 0, to: samples.count, by: every).map { samples[$0] }
        let rows = (picked.count + columns - 1) / columns
        let cw = ceil(cell * pixels), rh = ceil((high - low) * pixels)
        let w = Int(cw) * min(columns, picked.count), h = Int(rh) * rows
        guard let c = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.setFillColor(CGColor(gray: 0.95, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for (i, s) in picked.enumerated() {
            let left = CGFloat(i % columns) * cw
            let bottom = CGFloat(rows - 1 - i / columns) * rh
            let floor = bottom - low * pixels
            let center = left + cell * pixels * 0.5
            c.saveGState()
            c.clip(to: CGRect(x: left, y: bottom, width: cw, height: rh))
            c.setFillColor(CGColor(gray: 0.86, alpha: 1)); c.fill(CGRect(x: left, y: bottom, width: cw, height: floor - bottom))
            c.setFillColor(CGColor(gray: 0.55, alpha: 1))
            var tick = (s.x / 0.25).rounded(.down) * 0.25 - 1
            while tick < s.x + 1 {
                let px = center + (tick - s.x) * pixels
                c.fill(CGRect(x: px - 1, y: floor - 6, width: 2, height: 6))
                tick += 0.25
            }
            if let f = Kinetic.shared.draw(s.motion, actor: .soccer, stage: .adult, pixels: Int(pixels), kit: SportsKit()) {
                c.draw(f.image, in: CGRect(x: center + f.rect.minX * pixels, y: floor + f.rect.minY * pixels,
                                           width: f.rect.width * pixels, height: f.rect.height * pixels))
            }
            c.restoreGState()
            c.setFillColor(CGColor(gray: 0.75, alpha: 1))
            c.fill(CGRect(x: left, y: bottom, width: 1, height: rh))
            c.fill(CGRect(x: left, y: bottom, width: cw, height: 1))
        }
        return c.makeImage()
    }

    /// Every frame laid over one long ground at its world position, faint,
    /// with the ball's centre as a dot: the path of the ball against the feet.
    private func chrono(_ samples: [Sample], every: Int, pixels: CGFloat) -> CGImage? {
        let xs = samples.map(\.x)
        let minX = xs.min()! - 0.6, maxX = xs.max()! + 0.9
        let w = Int(ceil((maxX - minX) * pixels)), h = Int(ceil(1.18 * pixels))
        guard let c = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.setFillColor(CGColor(gray: 0.97, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let floor = 0.08 * pixels
        c.setFillColor(CGColor(gray: 0.86, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: CGFloat(w), height: floor))
        for (i, s) in samples.enumerated() where i % every == 0 {
            if let f = Kinetic.shared.draw(s.motion, actor: .soccer, stage: .adult, pixels: Int(pixels), kit: SportsKit()) {
                let left = (s.x - minX) * pixels
                c.setAlpha(i % (every * 4) == 0 ? 0.9 : 0.22)
                c.draw(f.image, in: CGRect(x: left + f.rect.minX * pixels, y: floor + f.rect.minY * pixels,
                                           width: f.rect.width * pixels, height: f.rect.height * pixels))
            }
        }
        c.setAlpha(1)
        for s in samples {
            let m = Self.measure(s.motion)
            if m.hidden { continue }
            let h = CGFloat(s.motion.heading)
            let screen = CGFloat(m.ball.x) * cos(h) + CGFloat(m.ball.z) * sin(h)
            let p = CGPoint(x: (s.x + screen - minX) * pixels, y: floor + CGFloat(m.ball.y) * pixels)
            c.setFillColor(CGColor(srgbRed: 0.9, green: 0.1, blue: 0.1, alpha: 0.8))
            c.fillEllipse(in: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4))
        }
        return c.makeImage()
    }

    // MARK: Scripts

    static var walk: [Sample] { film([Part(seconds: 0.4, speed: 0, label: "stand"), Part(seconds: 3.6, speed: 0.9, label: "walk")]) }
    static var run: [Sample] { film([Part(seconds: 0.3, speed: 0, label: "stand"), Part(seconds: 2.4, speed: 3.0, label: "run")]) }
    static var stopStart: [Sample] {
        film([Part(seconds: 0.4, speed: 0, label: "stand"), Part(seconds: 1.6, speed: 1.9, label: "jog"),
              Part(seconds: 1.4, speed: 0, label: "stop"), Part(seconds: 1.2, speed: 1.2, label: "go")])
    }
    static var turn: [Sample] {
        film([Part(seconds: 0.3, speed: 0, label: "stand"), Part(seconds: 1.4, speed: 1.0, label: "walk"),
              Part(seconds: 1.8, speed: -1.0, label: "back")])
    }
    static var standTurn: [Sample] {
        film([Part(seconds: 0.6, speed: 0, label: "stand"), Part(seconds: 1.4, speed: 0, face: -1, label: "turned")])
    }
    static var jump: [Sample] {
        film([Part(seconds: 0.3, speed: 0, label: "stand"), Part(seconds: 0.7, speed: 1.6, label: "run"),
              Part(seconds: 0.62, speed: 1.6, air: true, rise: 3.0, label: "air"),
              Part(seconds: 0.9, speed: 1.0, label: "land")])
    }
    /// A pass as PlaySimulation drives it: the gesture rises to the
    /// release, the ball leaves, the leg follows through and comes back.
    static var kick: [Sample] {
        let windup = 0.42
        return film([
            Part(seconds: 0.4, speed: 0, label: "stand"),
            Part(seconds: 1.2, speed: 0, label: "kick") { m, t in
                let f = t / windup
                let reach = f < 1 ? max(0, (f - 0.26) / 0.74) : max(0, 1 - (f - 1) * 1.71)
                m.ballGesture = reach * reach * (3 - 2 * reach)
                m.hasLooseBall = f >= 1
                if f < 1 { m.load = max(m.load, 0.51 * sin(.pi * f)) }
            },
        ])
    }
    static var shot: [Sample] {
        let windup = 0.42
        return film([
            Part(seconds: 0.4, speed: 0, label: "stand"),
            Part(seconds: 1.2, speed: 0, label: "shot") { m, t in
                let f = t / windup
                let reach = f < 1 ? max(0, (f - 0.26) / 0.74) : max(0, 1 - (f - 1) * 1.71)
                m.ballGesture = reach * reach * (3 - 2 * reach)
                m.strike = 1
                m.hasLooseBall = f >= 1
                if f < 1 { m.load = max(m.load, 0.51 * sin(.pi * f)) }
            },
        ])
    }
    /// A ball arriving along the ground and trapped, as in a wall pass.
    static var receive: [Sample] {
        let expected = 0.7
        return film([
            Part(seconds: 0.3, speed: 0, label: "stand"),
            Part(seconds: 1.5, speed: 0, label: "receive") { m, t in
                let ballAge = t
                if t < expected + 0.02 {
                    m.hasLooseBall = true
                    m.catching = max(0, min(1, (ballAge - expected + 0.33) / 0.26, (expected + 0.18 - ballAge) * 6))
                    m.ballGesture = -m.catching * m.catching * (3 - 2 * m.catching)
                } else {
                    let pick = expected + 0.02
                    let phase = CGFloat(min(1, (t - pick) / 0.5))
                    m.hasLooseBall = true
                    m.gather = BallGather(center: CGPoint(x: 0.27 - 0.03 * phase, y: 0.071), phase: phase, caught: true)
                    let settle = min(1, max(0, (t - pick - 0.19) / 0.27))
                    m.catching = 1 - settle * settle * (3 - 2 * settle)
                    m.ballGesture = -m.catching
                }
            },
        ])
    }

    /// One turn from the soccer repertoire as the motor plays it, standing,
    /// with half a second either side.
    static func antic(_ name: String, seconds: Double, front: Bool = false) -> [Sample] {
        var motor = MotorControl(right: true)
        let body = Ability(.soccer, stage: .adult)
        let dt = PlaySimulation.step
        var out = [Sample]()
        var tick = 0
        let index = Repertoire.soccer.antics.firstIndex { $0.name == name } ?? 0
        for i in 0..<Int(((seconds + 1.0) / dt).rounded()) {
            let t = Double(i) * dt
            motor.show = t >= 0.5 && t < 0.5 + seconds
                ? Act(index: index, name: name, length: CGFloat(seconds), seed: 0.4) : nil
            motor.front = front
            motor.step(
                CGFloat(dt), body: body, velocity: .zero, traveled: 0, gap: 0, windup: 0, climbing: false,
                hold: nil, second: nil, air: false, flight: false, energy: 1, attention: 0.33, footing: 1)
            if tick % 2 == 0 { out.append(Sample(motion: motor.pose, x: 0, label: name)) }
            tick += 1
        }
        return out
    }

    static let antics: [(String, Double, Bool)] = [
        ("keepups", 5.8, false), ("thigh", 5.0, false), ("sole", 4.9, false), ("chip", 4.3, false),
        ("balance", 5.1, false), ("around", 3.9, false), ("goal", 4.8, false), ("salute", 3.4, true),
        ("wave", 3.6, true), ("breather", 5.9, false),
    ]

    // MARK: Tests

    /// The ball never sinks into the floor or a boot, and never jumps.
    @Test func ballStaysOnTheGroundAndOutOfTheBoots() {
        for (name, samples) in [("walk", Self.walk), ("run", Self.run), ("stop", Self.stopStart),
                                ("turn", Self.turn), ("stand turn", Self.standTurn), ("jump", Self.jump)] {
            var worst: Float = 0, deepest: Float = 0, jump: Float = 0, lastX: CGFloat?, at = 0
            var last: V?
            for (i, s) in samples.enumerated() {
                let m = Self.measure(s.motion)
                if m.hidden { last = nil; lastX = nil; continue }
                worst = min(worst, m.gapL, m.gapR)
                deepest = min(deepest, m.floor)
                let h = Float(s.motion.heading)
                let world = V(Float(s.x) + m.ball.x * cos(h) + m.ball.z * sin(h), m.ball.y, -m.ball.x * sin(h) + m.ball.z * cos(h))
                // Beyond the body's own travel in a frame.
                if let last, let lastX {
                    let step = simd_length(world - last) - Float(abs(s.x - lastX))
                    if step > jump { jump = step; at = i }
                }
                last = world; lastX = s.x
            }
            print("\(name): boot overlap \(String(format: "%.3f", -worst)), floor \(String(format: "%.3f", -deepest)), largest step \(String(format: "%.3f", jump)) at \(at)")
            #expect(worst > -0.03, "\(name): the ball is \(-worst) inside a boot")
            #expect(deepest > -0.012, "\(name): the ball is \(-deepest) below the floor")
            // Turning round on the move the motor swings him through half a
            // turn in about 0.4 s, and the ball has to come round from one
            // side of him to the other in that time.
            let most: Float = name == "turn" ? 0.11 : 0.08
            #expect(jump < most, "\(name): the ball moved \(jump) body lengths in one frame")
        }
    }

    /// Every turn of the repertoire: the ball rests on a boot or the grass
    /// at most a centimetre and a half deep, never under the floor.
    @Test func anticsKeepTheBallOutOfTheBoots() {
        for (name, seconds, front) in Self.antics {
            var worst: Float = 0, deepest: Float = 0, at = 0
            for (i, s) in Self.antic(name, seconds: seconds, front: front).enumerated() {
                let m = Self.measure(s.motion)
                if min(m.gapL, m.gapR) < worst { worst = min(m.gapL, m.gapR); at = i }
                deepest = min(deepest, m.floor)
            }
            print("\(name): boot overlap \(String(format: "%.3f", -worst)) at \(at), floor \(String(format: "%.3f", -deepest))")
            #expect(worst > -0.015, "\(name): the ball is \(-worst) inside a boot")
            #expect(deepest > -0.005, "\(name): the ball is \(-deepest) below the floor")
        }
    }

    /// One moment of a script, close, from several sides:
    /// DRIBBLE_CLOSE="<scene>:<seconds>" with DRIBBLE_FILM set.
    @Test func closeUp() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["DRIBBLE_FILM"], let spec = env["DRIBBLE_CLOSE"] else { return }
        let parts = spec.split(separator: ":")
        guard parts.count == 2, let at = Double(parts[1]) else { return }
        let scenes: [String: [Sample]] = ["walk": Self.walk, "run": Self.run, "stop": Self.stopStart, "turn": Self.turn,
                                          "standturn": Self.standTurn, "jump": Self.jump, "kick": Self.kick,
                                          "receive": Self.receive, "shot": Self.shot]
        let named = Self.antics.first { "antic-\($0.0)" == parts[0] }.map { Self.antic($0.0, seconds: $0.1, front: $0.2) }
        var posed: [Sample]?
        if parts[0] == "sit" || parts[0] == "hang" {
            // Seated, or hanging by the hands, still with the ball.
            var m = Self.walk[0].motion
            m.seconds = at
            if parts[0] == "sit" { m.sit = 1 } else { m.grip = 1; m.air = 1 }
            posed = [Sample(motion: m, x: 0, label: String(parts[0]))]
        }
        guard let samples = scenes[String(parts[0])] ?? named ?? posed else { return }
        let sample = samples[min(samples.count - 1, Int(at * 60))]
        let px: CGFloat = 900
        let headings: [CGFloat] = [0, 0.5, 1.1, 1.5707]
        let cw = 0.9 * px, h = 0.75 * px
        guard let c = CGContext(
            data: nil, width: Int(cw) * headings.count, height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return }
        c.setFillColor(CGColor(gray: 0.95, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: cw * CGFloat(headings.count), height: h))
        for (i, heading) in headings.enumerated() {
            var m = sample.motion
            m.heading = heading
            if let f = Kinetic.shared.draw(m, actor: .soccer, stage: .adult, pixels: Int(px), kit: SportsKit()) {
                let floor = 0.05 * px
                c.draw(f.image, in: CGRect(x: CGFloat(i) * cw + cw * 0.4 + f.rect.minX * px, y: floor + f.rect.minY * px,
                                           width: f.rect.width * px, height: f.rect.height * px))
            }
        }
        if let image = c.makeImage() {
            save(image, URL(fileURLWithPath: folder).appendingPathComponent("close-\(parts[0])-\(parts[1]).png"))
        }
    }

    @Test func pictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["DRIBBLE_FILM"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let px: CGFloat = 220
        func window(_ s: [Sample], _ from: Double, _ to: Double) -> [Sample] {
            Array(s[min(s.count, Int(from * 60))..<min(s.count, Int(to * 60))])
        }
        let scenes: [(String, [Sample], Int)] = [
            ("walk", window(Self.walk, 0.2, 3.0), 3), ("run", window(Self.run, 0.1, 2.0), 2),
            ("stop", window(Self.stopStart, 0.3, 4.6), 6), ("turn", window(Self.turn, 1.1, 2.6), 3),
            ("standturn", window(Self.standTurn, 0.5, 1.3), 2), ("jump", window(Self.jump, 0.8, 2.3), 3),
            ("kick", window(Self.kick, 0.3, 1.6), 2), ("shot", window(Self.shot, 0.3, 1.6), 2),
            ("receive", window(Self.receive, 0.6, 1.8), 2),
        ] + (ProcessInfo.processInfo.environment["DRIBBLE_ANTICS"] == nil ? [] : Self.antics.map {
            ("antic-\($0.0)", Self.antic($0.0, seconds: $0.1, front: $0.2), 4)
        })
        for (name, samples, every) in scenes {
            if let image = strip(samples, every: every, pixels: px) { save(image, out.appendingPathComponent("\(name).png")) }
            if let image = chrono(samples, every: every, pixels: px * 0.8) {
                save(image, out.appendingPathComponent("\(name)-path.png"))
            }
        }
        // Gaps per frame, for reading alongside the strips.
        var lines = [String]()
        for (name, samples, _) in scenes {
            for (i, s) in samples.enumerated() {
                let m = Self.measure(s.motion)
                lines.append(String(format: "%@ %3d %@ x %.4f h %.2f stride %.3f pace %.2f speed %.2f air %.2f  ball %.3f %.3f %.3f  gapL %.3f gapR %.3f  L %.3f %.3f  R %.3f %.3f%@",
                                    name, i, s.label, Double(s.x), Double(s.motion.heading), Double(s.motion.stride), Double(s.motion.pace), Double(s.motion.speed),
                                    Double(s.motion.air), m.ball.x, m.ball.y, m.ball.z, m.gapL, m.gapR, m.footL.x, m.footL.y, m.footR.x, m.footR.y,
                                    m.hidden ? " hidden" : ""))
            }
        }
        try lines.joined(separator: "\n").write(to: out.appendingPathComponent("frames.txt"), atomically: true, encoding: .utf8)
    }
}

