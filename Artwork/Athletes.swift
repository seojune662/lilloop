import Foundation
import LoopCore
import simd

/// A right-handed skeleton in centimetre-like units. The wall lies at z = 0
/// below y = 0. Its lip is the origin throughout a pull-up, including the
/// stretch when the hands stop moving and the rest of the body passes them.
private struct AthleteRig {
    let pose: PortraitPose
    let jump: Bool
    let climbing: Bool
    let running: Bool
    let held: Bool
    let seated: Bool
    let overhead: Bool
    let progress: Float
    let grip: Float
    let scene: Frame3
    let waist: Frame3
    let chest: Frame3
    let head: Frame3

    private static func ease(_ start: Float, _ end: Float, _ time: Float) -> Float {
        let x = max(0, min(1, (time - start) / (end - start)))
        return x * x * (3 - 2 * x)
    }

    // While airborne the origin is still at the feet. The last approach
    // and the first wall frame share the same targets in different bases.
    private static let corner = V(0, 72, 30)
    private static let hang = V(0, -29, -24)
    private static func planted(_ s: Float) -> V { V(16 * s, 2.5, s < 0 ? 0 : 4) }
    private static func dangling(_ s: Float) -> V { V(9.3 * s, s < 0 ? -58 : -61, s < 0 ? -18 : -31) }

    init(_ pose: PortraitPose, jump: Bool) {
        self.pose = pose
        self.jump = jump
        climbing = pose.motion == .climb
        running = pose.motion == .travel
        held = pose.motion == .lift && !jump
        seated = pose.motion == .sit
        overhead = pose.view == .floor && !held && !jump && !climbing
        let u = Float(pose.tick) / 23
        progress = u
        grip = jump && pose.motion == .reach ? Self.ease(0.26, 1, u) : 0
        let t = pose.t + grip * .pi / 12
        var yaw: Float = pose.motion == .reach ? 0.84 : 0.34
        let spin = Float(pose.yaw) * .pi / 180
        var lean: Float = 0.025, twist: Float = 0, sway = 0.012 * cos(t)
        var nod: Float = pose.motion == .sleepy ? 0.32 : -0.045
        var turn = 0.13 * Float(pose.glance) - 0.07
        let hips: V
        if climbing {
            yaw = .pi / 2
            let push = Self.ease(0, 0.60, u)
            let mount = Self.ease(0.40, 0.95, u)
            let stand = Self.ease(0.58, 1, u)
            hips = Self.hang + V(0, 43 * push + 27 * stand, 56 * mount)
            lean = 0.14 + 0.85 * push - 0.96 * stand
            twist = 0.10 * sin(t)
            nod = -0.36 + 0.72 * push - 0.40 * stand
            turn = -0.21
        } else if jump {
            let arch = sin(u * .pi)
            yaw = 1.34 + grip * (.pi / 2 - 1.34)
            hips = blend(V(0, 32 + 6 * arch, -4), Self.hang + Self.corner, grip)
            lean = (0.43 - 0.20 * arch) * (1 - grip) + 0.14 * grip
            nod = (-0.23 + 0.47 * u) * (1 - grip) - 0.36 * grip
            twist = 0.18 * arch * (1 - grip)
            turn = -0.25 + 0.04 * grip
        } else if running {
            yaw = 1.27
            hips = V(sin(t) * 1.2, 37 - 2 * cos(2 * t), 0)
            lean = 0.25 + 0.026 * cos(2 * t)
            twist = 0.18 * sin(t)
            sway = 0.038 * cos(t)
            turn = -0.21
        } else if seated {
            hips = V(0, 6.5, -1.5)
            lean = 0.07
        } else if held {
            hips = V(2.6 * sin(t), 40, 0)
            sway = 0.11 * sin(t)
            nod = -0.16
        } else {
            hips = V(0, 41, 0)
            if pose.motion == .delighted { sway = 0.075 * sin(t); nod = -0.14 }
            if pose.motion == .tease { twist = 0.21 * cos(t); lean = 0.16 }
        }
        if overhead {
            nod = pose.motion == .lookUp || pose.motion == .smile || pose.motion == .delighted ? -1.19 : -0.16
        }
        let basis = overhead ? rx(.pi / 2) * ry(spin) : rx(climbing ? 0 : 0.057 * (1 - grip)) * ry(yaw + spin)
        scene = Frame3(.zero, basis)
        waist = Frame3(hips, ry(-0.52 * twist))
        chest = Frame3(hips, rz(sway) * rx(lean) * ry(twist))
        let neck = chest.at(V(0, 24.5 + 0.45 * sin(t), 0))
        let crown = neck + V(0, 16.9 - 5 * lean, 1.4 + 9 * lean)
        head = Frame3(crown, ry(turn) * rx(nod + 0.026 * cos(t)) * rz(sway - 0.035))
    }

    /// Solve a pair of equal-length links in the plane of their bend.
    /// The target (boot or glove) is independent of shoulder/hip rotation.
    private func joint(from start: V, to end: V, length: Float, bend: V) -> V {
        let vector = end - start
        let d = max(0.01, simd_length(vector))
        let axis = vector / d
        let pole = bend - simd_dot(bend, axis) * axis
        let reach = sqrt(max(0, length * length - 0.25 * d * d))
        return (start + end) * 0.5 + pole * (reach / max(0.01, simd_length(pole)))
    }

    func leg(_ s: Float) -> (hip: V, knee: V, boot: Frame3) {
        let u = progress, hip = waist.at(V(7.2 * s, 0, 0))
        var ankle = V(9.3 * s, 4.7, -2.8 * s)
        var pitch: Float = 0
        let phase = pose.t + (s > 0 ? .pi : 0)
        if climbing {
            // The near knee folds as the far foot braces against the
            // vertical face. Bring each toe above the rim before crossing it.
            ankle = Self.dangling(s)
            if s < 0 {
                let lift = Self.ease(0.03, 0.58, u)
                ankle.y += 69 * lift - 6 * Self.ease(0.57, 0.75, u)
                ankle.z += 8 * lift + 47 * Self.ease(0.50, 0.76, u)
                pitch = 0.88 * (1 - Self.ease(0.38, 0.64, u))
            } else {
                let brace = Self.ease(0, 0.52, u)
                let release = Self.ease(0.46, 0.78, u)
                let plant = Self.ease(0.75, 0.97, u)
                ankle.y += 40 * brace + 34 * release - 8 * plant
                ankle.z += 18 * brace + 40 * plant
                pitch = 0.88 * (1 - Self.ease(0.66, 0.91, u))
            }
        } else if jump {
            let arc = sin(.pi * u)
            ankle.y += (s < 0 ? 14 : 10) * arc
            ankle.z = s < 0 ? 7 + 12 * arc : -10 - 17 * arc
            ankle = blend(ankle, Self.dangling(s) + Self.corner, grip)
            pitch = (s < 0 ? -0.25 : 0.94) * arc * (1 - grip) + 0.88 * grip
        } else if running {
            let swing = max(0, cos(phase))
            ankle.z = 19 * sin(phase) - 9 * swing
            ankle.y += 15 * swing + 3 * max(0, -sin(phase))
            pitch = swing * (0.38 - 0.83 * sin(phase)) + 0.24 * max(0, -sin(phase))
        } else if seated {
            ankle.y = -13.7
            ankle.z = 18 + 4 * sin(phase)
            pitch = 0.25 + 0.21 * sin(phase)
        } else if held {
            ankle.y += 1 + 3.4 * sin(phase)
            ankle.z += 9.5 * sin(phase)
            pitch = 0.71 + 0.15 * cos(phase)
        }
        let pole = V((climbing ? 0.74 : 0.14 + 0.60 * grip) * s, 0, 1)
        var knee = joint(from: hip, to: ankle, length: 18.8, bend: pole)
        if climbing && knee.y < 4 { knee.z = min(-6, knee.z) }
        let boot = Frame3(ankle, ry(s * (running || climbing ? 0.02 : 0.15 - 0.13 * grip)) * rx(pitch))
        return (hip, knee, boot)
    }

    func arm(_ s: Float, carrying: Bool) -> (shoulder: V, elbow: V, hand: Frame3, flat: Bool) {
        let shoulder = chest.at(V(s * 14.3, 21.6, 0))
        let t = pose.t, u = progress
        let stride = s * sin(t)
        var hand = shoulder + V(s * 4.1, -27.1, 6.2)
        var pole = V(s * 0.58, -0.4, -1)
        var flat = false
        if carrying {
            hand = chest.at(blend(V(-15, 8, 17), V(-17, 6, 7), climbing ? 1 : grip))
            pole = V(-1, -1, -0.4)
        } else if climbing {
            let release = s < 0 ? Self.ease(0.58, 0.87, u) : Self.ease(0.60, 0.90, u)
            hand = blend(Self.planted(s), hand, release)
            hand.y += 9 * sin(release * .pi)
            flat = release < 0.15
            pole = V(s * 0.58, -0.6, -1)
        } else if jump {
            let rise = sin(.pi * u)
            hand = shoulder + (s > 0 ? V(7, -10 + 21 * rise, 23) : V(-8, -19, -18 * rise))
            hand = blend(hand, Self.planted(s) + Self.corner, grip)
            pole.y -= 0.2 * grip
            flat = grip > 0.85
        } else if running {
            hand = shoulder + V(4 * s, -15 + 11 * stride, 10 + 17 * stride)
        } else if held || pose.motion == .delighted || (pose.motion == .smile && s > 0) {
            let wave = sin(2 * t + s)
            hand = shoulder + V(s * (14.3 + 5.4 * wave), 19 + 3 * cos(t), 5)
            pole = V(s, -0.66, 0.2)
        } else if pose.motion == .reach && s > 0 {
            hand = shoulder + V(6, 1, 30)
        } else if pose.motion == .balance {
            hand = shoulder + V(27 * s, -7.4, 7)
        } else if pose.motion == .tease {
            hand = shoulder + V(1.5 * s, -20, 7)
            pole = V(s, 0, -0.5)
        } else if seated {
            hand = shoulder + V(-2 * s, -14, 16)
        }
        let elbow = joint(from: shoulder, to: hand, length: 14.5, bend: pole)
        let basis = flat ? eye3 : axes(along: hand - elbow, facing: front3) * rx(-.pi / 2)
        return (shoulder, elbow, Frame3(hand, basis), flat)
    }
}

private struct Kit {
    let role: DesktopActor
    let jersey: V
    let trousers: V
    let accent: V
    let shell: V
    let gloves: V
    let ink = tint(0x152238)
    let white = tint(0xFFFAEB)
    var hard: Bool { role == .robot || role == .knight }
    var finish: Finish { hard ? .gloss : .cloth }

    init(_ role: DesktopActor) {
        self.role = role
        let colors: (Int, Int, Int, Int, Int)
        switch role {
        case .astronaut: colors = (0xF2F1E9, 0xDAE1E9, 0xFF7834, 0xFFFAE8, 0xAAC7D7)
        case .robot: colors = (0x34C4BA, 0x385771, 0xFFBA36, 0x53DACC, 0x36628C)
        case .knight: colors = (0x3463B4, 0x41455E, 0xFFBD43, 0xAFC5DB, 0x758DAA)
        case .ninja: colors = (0x343354, 0x302D4D, 0xF04448, 0x24314A, 0x1A223A)
        case .firefighter: colors = (0xCE7131, 0x594E48, 0xF4FB65, 0xEF3730, 0x343C4A)
        default: colors = (0x1250BA, 0xF7F7EB, 0xFFB619, 0xFFB619, 0xF6F6EE)
        }
        jersey = tint(colors.0)
        trousers = tint(colors.1)
        accent = tint(colors.2)
        shell = tint(colors.3)
        gloves = tint(colors.4)
    }
}

extension Sculpture {
    mutating func athlete(_ actor: DesktopActor, _ pose: PortraitPose, jump: Bool) {
        let rig = AthleteRig(pose, jump: jump)
        let kit = Kit(actor)
        let camera = rig.scene
        let hip = camera.child(rig.waist.p, rig.waist.r)
        let body = camera.child(rig.chest.p, rig.chest.r)
        let mask = camera.child(rig.head.p, rig.head.r)
        let carrying = actor == .football
        unit = rig.overhead ? 82 : 100
        centerAnchor = rig.overhead || rig.seated || rig.held || rig.climbing
        field = rig.overhead ? 109 : 126
        focus = SIMD2(0, rig.overhead ? 0 : (rig.seated ? 19 : 49))
        if rig.climbing {
            field = 148
            focus = SIMD2(rig.waist.p.z + 5, rig.waist.p.y + 7)
        }

        orb(hip, .zero, V(13.7, 7, 9.6), kit.trousers, kit.finish, round: 0.49, shadow: 6.4)
        orb(body, V(0, 14, 0), V(13.3, 14.1, 9.7), kit.jersey, kit.finish, round: 0.38, taper: 0.13, shadow: 8.2)
        orb(body, V(0, 24, 0), V(9, 5, 8.7), kit.ink, .cloth)
        orb(body, V(0, 2.5, 0), V(13, 2.4, 9.8), kit.ink, .matte, round: 0.35)
        orb(body, V(0, 2.5, 9.6), V(3.3, 1.9, 0.65), kit.accent, .gloss, round: 0.22)
        let speed: Float = rig.running || rig.jump ? 1 - rig.grip : 0
        uniform(body, kit, speed: speed, phase: pose.t + rig.grip * .pi / 12)
        for s: Float in [-1, 1] {
            leg(camera, rig.leg(s), kit, side: s)
            arm(camera, rig.arm(s, carrying: carrying && s < 0), kit, side: s)
        }
        if carrying {
            let active = rig.running || rig.jump
            let tilt = active ? ry(-0.32) * rx(-0.36) : ry(0.36) * rx(-0.77)
            let tuck: Float = rig.climbing ? 1 : rig.grip
            let hold = blend(V(-15, 12.7, 12), V(-18, 13, 4), tuck)
            let roll = simd_slerp(simd_quatf(tilt), simd_quatf(rx(-1.28)), tuck)
            football(body.child(hold, Rotation(roll)))
        }
        helmet(mask, kit, pose)
    }
}

private extension Sculpture {
    func composite(_ outer: Frame3, _ inner: Frame3) -> Frame3 {
        outer.child(inner.p, inner.r, inner.scale)
    }

    mutating func leg(_ f: Frame3, _ limb: (hip: V, knee: V, boot: Frame3), _ k: Kit, side: Float) {
        let hip = limb.hip, knee = limb.knee, ankle = limb.boot.p
        let sport = k.role == .football
        let boot = composite(f, limb.boot)
        let shinColor = sport ? k.jersey : (k.hard ? k.shell : k.trousers)
        let toe = sport ? k.jersey : k.gloves
        let sole = sport ? k.white : k.ink
        span(f, hip, knee, 6.7, k.trousers, k.finish, to: 5.7, round: 0.33, shadow: true)
        if sport {
            let inset = V(side * 5.9, 0, 0)
            span(f, hip + inset, knee + inset * 0.92, 1.4, k.jersey, .cloth, to: 1, round: 0.23)
        }
        orb(f, knee, V(5.7, 5.7, 5.7), k.hard ? k.ink : k.trousers, k.finish)
        span(f, knee, ankle, 5.3, shinColor, k.finish, to: 4.2, round: k.hard ? 0.19 : 0.49, shadow: true)
        let calf = f.child(knee, axes(along: ankle - knee))
        if k.hard {
            orb(calf, V(0, 1, 4), V(5.4, 6.3, 3.2), k.shell, .gloss, round: 0.55)
            orb(calf, V(0, 5.3, 0), V(5.6, 1, 5.6), k.accent, .gloss, round: 0.22)
        } else {
            orb(calf, V(0, 7, 0), V(5.3, 1.5, 5.3), k.accent, .cloth, round: 0.23)
            if sport || k.role == .firefighter {
                orb(calf, V(0, 4.9, 0), V(5.5, 0.88, 5.5), k.white, .cloth, round: 0.29)
            }
        }
        orb(boot, V(0, 1.6, -0.4), V(5.1, 4, 5.2), toe, k.finish, round: 0.32)
        orb(boot, V(0, -0.7, 2.3), V(5.2, 3.7, 8.6), toe, k.finish, round: 0.52, shadow: 3.6)
        orb(boot, V(0, -3, 2.3), V(5.35, 1.34, 8.9), sole, .matte, round: 0.23)
        if sport {
            for i in 0..<3 {
                let n = Float(i)
                orb(boot, V(0, 3 - 0.3 * n, 3.9 + 1.55 * n), V(3.1, 0.52, 0.5), k.white, .cloth)
                for x: Float in [-2.9, 2.9] {
                    orb(boot, V(x, -4.25, 5.2 * n - 2.6), V(0.8, 0.87, 0.92), k.ink, .matte)
                }
            }
        }
    }

    mutating func arm(
        _ f: Frame3, _ limb: (shoulder: V, elbow: V, hand: Frame3, flat: Bool), _ k: Kit, side: Float
    ) {
        let start = limb.shoulder, elbow = limb.elbow, end = limb.hand.p
        let sport = k.role == .football
        let pad = k.hard ? k.shell : k.jersey
        let hand = composite(f, limb.hand)
        span(f, start, elbow, 5.6, pad, k.finish, to: 4.4, round: 0.34, shadow: true)
        orb(f, elbow, V(4.5, 4.5, 4.5), k.hard ? k.ink : pad * 0.84, k.finish)
        let arm = f.child(start, axes(along: elbow - start))
        let width: Float = sport ? 8.8 : (k.hard ? 7.4 : 6.1)
        orb(arm, V(0, 0.7, 0), V(width, 7.4, width + 0.65), pad, k.finish, round: 0.49, shadow: 5.5)
        orb(arm, V(0, 5, 0), V(width, 1.24, width + 0.51), k.accent, k.finish, round: 0.21)
        if sport {
            orb(arm, V(0, 2.8, 0), V(9, 0.87, 9.65), k.white, .cloth, round: 0.25)
        }
        span(f, elbow, end, 4.7, sport ? k.ink : pad, k.finish, to: 3.4, round: 0.44, shadow: true)
        let cuff = f.child(blend(elbow, end, 0.70), axes(along: end - elbow))
        orb(cuff, .zero, V(4.5, 1.57, 4.5), k.accent, k.finish, round: 0.24)
        orb(hand, .zero, V(4.2, limb.flat ? 2.5 : 3.9, 4.3), k.gloves, k.finish, round: 0.65, shadow: 2.3)
        for n in -1...1 {
            let a = V(2.1 * Float(n), -0.25, 1.2)
            span(hand, a, a + V(0, -0.34, limb.flat ? 4.9 : 2.3), 1.32, k.gloves, k.finish)
        }
        orb(hand, V(-side * 3.2, 0, 1.95), V(1.86, 1.8, 2.8), k.gloves, k.finish)
    }

    mutating func uniform(_ f: Frame3, _ k: Kit, speed: Float, phase: Float) {
        switch k.role {
        case .football:
            // Double one, outlined rib-knit collar and shoulder stripes.
            for s: Float in [-1, 1] {
                span(f, V(2.9 * s, 7.2, 9.37), V(2.9 * s, 18, 9.91), 1.49, k.white, .cloth, round: 0.14)
                span(f, V(2.9 * s, 17.7, 9.91), V(2.9 * s - 1.8, 16.6, 9.75), 1.15, k.white, .cloth)
                span(f, V(0, 21.3, 9.7), V(s * 8, 26, 6.1), 1.34, k.accent, .cloth)
            }
        case .robot:
            orb(f, V(0, 14, 9.5), V(9, 6.2, 2.1), k.ink, .matte, round: 0.21)
            for i in -1...1 {
                orb(
                    f, V(Float(i) * 4.7, 14, 11.6), V(1.65, 3.5, 0.42), i == 1 ? k.accent : tint(0x6FFFC3), .glint,
                    round: 0.26)
            }
        case .astronaut:
            orb(f, V(0, 14, -11.6), V(13, 16, 6.6), k.gloves, .matte, round: 0.28, shadow: 6)
            orb(f, V(0, 13, 9.7), V(8.9, 7.5, 3), k.ink, .gloss, round: 0.28)
            orb(f, V(0, 15.8, 12.42), V(6.2, 2.4, 0.47), tint(0x5FE0F0), .glint, round: 0.24)
            for i in -1...1 {
                orb(f, V(Float(i) * 4.7, 10.6, 12.54), V(1.4, 1.4, 0.59), i > 0 ? k.white : k.accent, .gloss)
            }
            for s: Float in [-1, 1] {
                orb(f, V(11.4 * s, 15.7, -12), V(4, 14.1, 6), k.white, .gloss, round: 0.37)
                orb(f, V(11.4 * s, 9, -12), V(4.2, 1.8, 6.3), k.accent, .matte, round: 0.21)
            }
        case .firefighter:
            orb(f, V(0, 7.1, 0), V(13.5, 1.66, 9.94), k.accent, .cloth, round: 0.27)
            for s: Float in [-1, 1] {
                orb(f, V(5.6 * s, 15, -12), V(5.5, 13, 5.6), tint(0x53667E), .gloss, round: 0.5)
                span(f, V(8 * s, 24.8, 7.5), V(7 * s, 4, 8.45), 1.56, k.ink, .cloth)
            }
            span(f, V(0, 21, 10), V(0, 3, 9.5), 0.72, k.ink, .cloth)
            orb(f, V(-6.5, 15.4, 9.8), V(3.1, 4, 1.88), k.ink, .gloss, round: 0.21)
            for i in 0..<3 { orb(f, V(-6.5, 14 + 1.5 * Float(i), 11.59), V(1.7, 0.35, 0.33), k.white) }
        case .ninja:
            span(f, V(-9.2, 24.6, 6.3), V(7.8, 3.2, 8.3), 2.32, k.ink, .cloth, arc: 3)
            span(f, V(9.2, 24.6, 6.3), V(-7.8, 3.2, 8.3), 1.86, tint(0x8D5352), .cloth, arc: 3.65)
            orb(f, V(0, 24.8, 0.7), V(13, 4.6, 12), k.accent, .cloth, round: 0.72)
            let wind = 7 + 17 * speed
            for s: Float in [-1, 1] {
                let tail = V(-6 + s * 4, 2 + wind * 0.91 + 4 * sin(phase + s), -19 - wind + s * 4)
                stroke(f, V(-4, 25, -7), V(-8, 27 + 6 * s, -24), tail, 2.97, k.accent, .cloth, end: 0.41, depth: 0.56)
            }
        case .knight:
            let red = tint(0xCC3149)
            let lift = 0.22 + 0.54 * speed
            let cape = f.child(V(0, 24, -8), rx(lift + 0.06 * sin(phase)))
            orb(cape, V(0, -19, 0), V(15.8, 19.4, 2.6), red, .cloth, round: 0.42, taper: -0.23)
            for s: Float in [-1, 1] {
                span(f, V(0, 9.1, 10), V(s * 6, 15.8, 9.6), 1.54, k.accent, .gloss)
                span(f, V(0, 22, 9.6), V(s * 6, 15.8, 9.6), 1.54, k.accent, .gloss)
            }
        default: break
        }
    }

    mutating func football(_ f: Frame3) {
        let ivory = tint(0xFFF2DC)
        let leather = tint(0xAB4921)
        let axis = rx(.pi / 2)
        orb(f, .zero, V(6.4, 11.5, 6.4), leather, .cloth, rotation: axis, round: 1.45, shadow: 5.3)
        for z: Float in [-6.9, 6.9] {
            orb(
                f, V(0, 0, z), V(4.92, 0.88, 4.92), ivory, .cloth, rotation: axis, round: 0.36,
                taper: z > 0 ? -0.11 : 0.11)
        }
        let seam = f.child(.zero, rz(0.94))
        stroke(seam, V(0, 5.5, -4.7), V(0, 7.62, 0), V(0, 5.5, 4.7), 0.47, ivory, .cloth)
        for i in -2...2 {
            let n = Float(i)
            orb(seam, V(0, 6.44 - n * n * 0.105, n * 1.59), V(1.7, 0.46, 0.4), ivory, .cloth, round: 0.39)
        }
    }
}

private extension Sculpture {
    mutating func helmet(_ f: Frame3, _ k: Kit, _ pose: PortraitPose) {
        let bright = tint(0xA5FAF8)
        let red = tint(0xD63848)
        let brass = tint(0xFFC44C)
        let steel = tint(0x8A9EB5)
        let skin = tint(0xCD845B)
        let asleep = pose.motion == .sleepy || (pose.motion == .still && pose.tick == 18)
        switch k.role {
        case .football:
            orb(f, V(0, -1, -0.5), V(15.7, 15, 15.3), k.ink, .matte, shadow: 11)
            orb(f, V(0, -3, 6.2), V(13.6, 11.6, 10), skin, .skin)
            orb(f, V(0, 6, -1), V(17.9, 11.9, 18.3), k.shell, .gloss, round: 0.91, shadow: 10.4)
            orb(f, V(0, 1, -6.9), V(16.2, 14.1, 10.6), k.shell, .gloss, round: 0.72)
            orb(f, V(0, 5.7, -1), V(3.2, 12.6, 18.64), k.jersey, .gloss, round: 0.91)
            orb(f, V(0, 5.7, -1), V(1, 12.81, 18.87), k.white, .gloss, round: 0.91)
            orb(f, V(0, -1.6, 10.1), V(14.8, 5, 7.8), k.ink, .gloss, round: 0.71)
            eyes(f.child(V(0, -1.2, 17)), asleep: asleep, color: bright)
            for s: Float in [-1, 1] {
                let ear = f.child(V(s * 14.8, -2, 0.3), ry(s * .pi / 2))
                orb(ear, .zero, V(9, 10.6, 3.8), k.shell, .gloss, round: 0.59)
                orb(ear, V(0, 0.7, 3.5), V(5.7, 5.7, 0.54), k.jersey, .gloss)
                orb(ear, V(0, 0.7, 4), V(3.4, 3.4, 0.58), k.ink, .matte)
                orb(ear, V(0, 0.7, 4.4), V(1.3, 1.3, 0.38), k.white)
                span(f, V(s * 16.6, -6, 4.7), V(s * 6, -14.6, 14), 1.28, k.white, .cloth)
                orb(f, V(s * 17.5, -3.7, 6.6), V(1.6, 2.3, 2.1), steel, .gloss)
                span(f, V(s * 17.4, -3.7, 6.6), V(s * 15.6, -5.6, 17.7), 1.04, k.ink, .matte)
                span(f, V(s * 16.5, -8.5, 5.1), V(s * 13.7, -11.5, 17.4), 0.95, k.ink, .matte)
                span(f, V(s * 11.5, -5, 19.3), V(s * 10.1, -11.8, 19.1), 0.85, k.ink, .matte)
            }
            stroke(f, V(-15.7, -5.6, 17.7), V(0, -4.7, 24.1), V(15.7, -5.6, 17.7), 1, k.ink, .matte, end: 1)
            stroke(f, V(-13.7, -11.5, 17.4), V(0, -12.2, 24.6), V(13.7, -11.5, 17.4), 0.96, k.ink, .matte, end: 1)
            orb(f, V(0, -14.4, 14), V(7.7, 2.4, 2.8), k.white, .matte, round: 0.59)
        case .astronaut:
            orb(f, .zero, V(18, 18.3, 17.8), k.shell, .gloss, shadow: 14)
            orb(f, V(0, -1.5, 6), V(17, 14.5, 14.3), k.ink, .matte)
            orb(f, V(0, -1.3, 7.9), V(15.9, 13.1, 13.3), tint(0xB36826), .gloss)
            orb(f, V(0, 1, 9.3), V(15.2, 11, 12.6), tint(0x182D48), .gloss)
            stroke(f, V(-11, 6.8, 15.5), V(-7, 10, 18), V(1.2, 8.4, 18.6), 1.3, tint(0x8DC9FF), .glint)
            for s: Float in [-1, 1] {
                orb(f, V(17.3 * s, 0, 0), V(3, 7.4, 7.4), k.gloves, .gloss)
                orb(f, V(19.7 * s, 0, 0), V(1.1, 5, 5), k.accent, .gloss)
            }
        case .robot:
            orb(f, .zero, V(19, 14.9, 13.9), k.shell, .gloss, round: 0.33, shadow: 11)
            orb(f, V(0, -0.6, 10.3), V(16.7, 11.1, 6), k.ink, .gloss, round: 0.38)
            eyes(f.child(V(0, 0.7, 16.1), eye3, 1.15), asleep: asleep, color: bright)
            for s: Float in [-1, 1] {
                orb(f, V(18.9 * s, -0.6, 0), V(3.4, 7.4, 7.4), k.ink, .gloss, round: 0.51)
                orb(f, V(21.4 * s, -0.6, 0), V(1.6, 4.3, 4.3), k.accent, .gloss)
            }
            let aerial = V(1.6 * sin(pose.t), 21.5, -1.7)
            span(f, V(0, 12, 0), aerial, 1.12, k.ink, .gloss)
            orb(f, aerial, V(3.2, 3.2, 3.2), k.accent, .gloss)
            stroke(f, V(-3, -4, 16.3), V(0, -7.3, 16.9), V(3, -4, 16.3), 0.64, bright, .glint, end: 1)
        case .knight:
            orb(f, .zero, V(16.4, 16, 16), k.shell, .gloss, round: 0.74, shadow: 11)
            orb(f, V(0, -1, 8), V(16, 6.1, 11.5), k.ink, .matte, round: 0.7)
            orb(f, V(0, -8.6, 6), V(15, 8.4, 14.7), steel, .gloss, round: 0.51, taper: 0.21)
            orb(f, V(0, 4, 0), V(17.4, 1.7, 19.8), k.accent, .gloss, round: 0.51)
            for i in -2...2 {
                let n = Float(i)
                orb(f, V(4 * n, -8.5, 20.66 - 0.57 * n * n), V(0.86, 4.36, 0.6), k.ink, .matte, round: 0.3)
            }
            stroke(f, V(0, 14.7, -1), V(0, 25.3, -10), V(0, 10.5 + 2 * cos(pose.t), -22), 5.1, red, .cloth, end: 0.61)
            orb(f, V(0, 14, -1), V(6.3, 4.5, 5.3), k.accent, .gloss)
        case .ninja:
            orb(f, .zero, V(17.3, 17.1, 16.4), k.shell, .cloth, shadow: 12)
            orb(f, V(0, -1.4, 8.2), V(15.6, 6.3, 9.8), tint(0xF3BC8F), .skin, round: 0.64)
            eyes(f.child(V(0, -1.4, 17.1)), asleep: asleep, color: k.ink)
            orb(f, V(0, -9.2, 8), V(14, 6.1, 9.8), k.ink, .cloth, round: 0.57, taper: 0.31)
            orb(f, V(0, 6, 0), V(17.7, 3.9, 17.83), k.accent, .cloth, round: 0.27, taper: -0.073)
            orb(f, V(0, 6, 17.1), V(7, 3.8, 1.3), steel, .gloss, round: 0.31)
            orb(f, V(0, 6, 18.4), V(2.4, 2.4, 0.6), k.ink, .matte)
        case .firefighter:
            orb(f, .zero, V(16.3, 15.2, 15.9), k.ink, .cloth, shadow: 12)
            orb(f, V(0, -3.7, 4.7), V(14.7, 12.3, 12.9), skin, .skin)
            orb(f, V(0, -2, 10.3), V(15.1, 6.3, 8.9), k.ink, .gloss, round: 0.53)
            eyes(f.child(V(0, -2, 18.4)), asleep: asleep, color: brass)
            orb(f, V(0, -10.6, 14.3), V(8.5, 6.7, 5.8), tint(0x4E5A66), .matte, round: 0.61)
            orb(f, V(0, -11, 19.2), V(4.4, 4, 2), k.ink, .gloss)
            stroke(f, V(0, -13.2, 19), V(-19, -23, 15), V(-14, -11, -3), 2.2, k.ink, .matte)
            orb(f, V(0, 5, -2.7), V(21.1, 2.3, 23), k.shell, .gloss)
            orb(f, V(0, 9, -1), V(17.7, 11.2, 17.9), k.shell, .gloss)
            orb(f, V(0, 9, -1), V(18, 1.57, 18.3), k.accent, .matte, round: 0.22)
            orb(f, V(0, 13.2, -1), V(2.8, 8.2, 17.2), k.shell, .gloss)
            orb(f, V(0, 11.2, 16.8), V(5.8, 6.8, 2.1), brass, .gloss, round: 0.56, taper: 0.16)
            orb(f, V(0, 11.4, 18.7), V(3.1, 3.8, 0.74), k.shell, .gloss, taper: -0.47)
        default: break
        }
    }

    mutating func eyes(_ f: Frame3, asleep: Bool, color: V) {
        for s: Float in [-1, 1] {
            let position = V(5.8 * s, 0, 0)
            let size = asleep ? V(2.6, 0.45, 0.95) : V(1.66, 2.5, 1)
            orb(f, position, size, color, .glint)
        }
    }
}
