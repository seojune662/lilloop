import Foundation
import LoopCore
import simd

/// The animal's forward axis is Z. Each model uses the same paw, hip and
/// shoulder landmarks, with a separate neck so it can look around in motion.
private struct AnimalPose {
    var hips = V(0, 15, -10)
    var shoulders = V(0, 34, 7)
    var neck = V(0, 18, 4)
    var yaw: Float = 0.54
    var headTurn: Float = -0.42
    var nod: Float = 0
    var tilt: Float = 0
    var stride: Float = 0
    var front = V(9, 4, 13)
    var rear = V(15, 4, 1)
    var walking = false
    var bounding = false
    var waving = false
    var hanging = false
    var progress: Float = 0
    var climbing = false
    var jumping = false
    var reach: Float = 0
    var sitting = false
    var overhead = false

    init(_ kind: DesktopActor, _ pose: PortraitPose, jump: Bool) {
        let t = pose.t
        let u = Float(pose.tick) / 23
        let breathe = sin(t)
        progress = u
        stride = t
        overhead = pose.view == .floor && pose.motion != .lift
        climbing = pose.motion == .climb
        jumping = jump
        hanging = pose.motion == .lift && !jump
        walking = pose.motion == .travel
        bounding = walking && kind == .rabbit
        let up = pose.motion == .lookUp || pose.motion == .smile || pose.motion == .delighted
        let quiet = pose.motion == .sleepy
        waving = !jump && (pose.motion == .reach || pose.motion == .delighted || pose.motion == .tease)
        let short: Float = kind == .corgi ? 6 : (kind == .rabbit || kind == .panda ? 3 : 0)
        if climbing {
            // Keep the forepaws on the lip through the pull. The pelvis
            // stays clear of the vertical face until the hind legs tuck.
            let pull = simd_smoothstep(0, 0.51, u)
            let vault = simd_smoothstep(0.36, 0.91, u)
            let land = simd_smoothstep(0.82, 1, u)
            yaw = .pi / 2
            shoulders = V(0, -9, -21) + V(0, 31, 19) * pull
            shoulders += V(0, 10 - short, 47) * vault - V(0, 5, 0) * land
            hips = V(0, -44, -30) + V(0, 41, 11) * pull
            hips += V(0, 39 - short, 37) * vault - V(0, 9, 0) * land
            neck = V(0, 25 - 7 * pull - 4 * vault, 3 + 2 * pull + 4 * vault)
            headTurn = -0.49
            nod = -0.43 + 0.60 * pull - 0.19 * land
        } else if jump || walking || (overhead && !up) || pose.motion == .balance {
            let body: Float = 27 - short
            let bounce: Float = bounding ? 2.7 * cos(t) : (walking ? 1.4 * cos(2 * t) : 0)
            let sway: Float = walking ? 1.1 * breathe : 0
            hips = V(sway, body + bounce, -14)
            shoulders = V(-sway, body + 1 - bounce, 14)
            neck = V(0, 14 + bounce * 0.58, 9)
            yaw = 1.34
            headTurn = -0.43
            nod = quiet ? 0.36 : 0.03 + 0.04 * cos(t)
            if jump {
                let arc = sin(.pi * u)
                let pitch = sin(2 * .pi * u)
                hips.y += -6 * pitch - (8 - short) * arc
                shoulders.y += 6 * pitch - (7 - short) * arc
                yaw = 1.44
                nod = -0.34 * pitch
                rear = V(9, 4 + max(0, -4 * pitch), -15 - 16 * arc)
                front = V(9, 4 + max(0, 7 * pitch), 15 + 14 * arc * arc)
                if pose.motion == .reach {
                    // Uncoil before arrival. The last airborne frame is the
                    // hanging pose in foot coordinates, 30 back and 72 down.
                    reach = simd_smoothstep(0.31, 1, u)
                    hips = blend(hips, V(0, 28, 0), reach)
                    shoulders = blend(shoulders, V(0, 63, 9), reach)
                    neck = blend(neck, V(0, 25, 3), reach)
                    rear = blend(rear, V(9, 4, -1), reach)
                    front = blend(front, V(9, 76, 34), reach)
                    nod += (-0.43 - nod) * reach
                    yaw += (.pi / 2 - yaw) * reach
                    headTurn += (-0.49 - headTurn) * reach
                }
            } else if !walking {
                rear = V(9, 4, -15)
                front = V(9, 4, 16)
            }
        } else if hanging {
            hips = V(0, 27, -2)
            shoulders = V(0, 55, 0)
            neck = V(0, 17, 3)
            rear = V(12, 5, 3)
            front = V(15, 33, 10)
            yaw = 0.23
            headTurn = -0.17
            nod = -0.14
        } else {
            sitting = true
            shoulders.y += 0.8 * breathe - short * 0.5
            if quiet {
                shoulders.y -= 5
                neck = V(0, 13, 9)
                nod = 0.33
            } else {
                nod = up ? -0.26 : -0.04 + 0.055 * cos(t)
            }
            if pose.motion == .sit { yaw = 0.84; headTurn = -0.53 }
            if pose.motion == .reach { yaw = 1.01; headTurn = -0.23 }
            tilt = (up ? 0.17 : 0.05) * cos(t)
        }
        headTurn += 0.12 * Float(pose.glance)
        if overhead {
            yaw = 0
            headTurn = 0.08 * Float(pose.glance)
            if up { nod = -1.36; neck.z += 6 }
        }
    }

    func paw(side: Float, fore: Bool) -> V {
        var point = fore ? front : rear
        point.x *= side
        let phase = stride + (side < 0 ? .pi : 0)
        if climbing {
            let t = progress
            if fore {
                // The near paw plants again before the far one releases.
                let start: Float = side < 0 ? 0.39 : 0.67
                let reach = simd_smoothstep(start, start + 0.28, t)
                point = V(9 * side, 4 + 9 * sin(.pi * reach), 4 + (41 + side * 4) * reach)
            } else {
                let kick = simd_smoothstep(0, 0.52, t)
                let tuck = simd_smoothstep(0.43 + side * 0.04, 0.78 + side * 0.04, t)
                let over = simd_smoothstep(0.72 + side * 0.04, 0.96 + side * 0.04, t)
                point = V(9 * side, -68 + 44 * kick + 31 * tuck - 3 * over, -31 + 24 * kick + 23 * over)
            }
        } else if bounding {
            let a = stride + (fore ? 0 : .pi)
            point = V(9 * side, 4 + 8 * max(0, 0.22 + cos(a)), (fore ? 16 : -15) + 9 * sin(a))
        } else if walking {
            // Each paw stays at floor level throughout its stance. The
            // diagonal pair starts swinging shortly after the first paw.
            let a = phase + (fore ? 0 : 2.54)
            let swing = max(0, cos(a))
            point = V(9 * side, 4 + swing * (fore ? 7 : 8), (fore ? 16 : -15) + 11 * sin(a))
        } else if hanging {
            point.z += 6 * sin(phase)
            point.y += 2.2 * cos(phase)
        } else if waving && fore && side < 0 {
            point = V(-13, 27 + 5 * sin(phase), 30 + 3 * cos(phase))
        }
        return point
    }
}

private struct Coat {
    let back: V
    let spots: V
    let chest: V
    let eyes: V
    let feet: V
    init(_ kind: DesktopActor) {
        let colors: (Int, Int, Int, Int)
        switch kind {
        case .tuxedo: colors = (0x343440, 0x252331, 0xFFF8E7, 0xBEDA6E)
        case .siamese: colors = (0xF4DBBE, 0x66463D, 0xFFF0D6, 0x5CC6FF)
        case .corgi: colors = (0xEFA352, 0xA55B29, 0xFFF8E9, 0x915022)
        case .fox: colors = (0xF56826, 0x432B32, 0xFFF0D2, 0xF49926)
        case .rabbit: colors = (0xF7F1ED, 0xC19B88, 0xFFFCF1, 0x884243)
        case .panda: colors = (0xFFF9EB, 0x393641, 0xFFF8E5, 0xDEA557)
        case .raccoon: colors = (0x968A7D, 0x39343D, 0xFDF3DA, 0xD48A34)
        default: colors = (0xFFAA42, 0xB85319, 0xFFF1D4, 0x77C19A)
        }
        back = tint(colors.0)
        spots = tint(colors.1)
        chest = tint(colors.2)
        eyes = tint(colors.3)
        switch kind {
        case .fox, .panda, .raccoon, .siamese: feet = spots
        default: feet = chest
        }
    }
}

extension Sculpture {
    mutating func animal(_ actor: DesktopActor, _ pose: PortraitPose, jump: Bool) {
        let body = AnimalPose(actor, pose, jump: jump)
        let coat = Coat(actor)
        let spin = Float(pose.yaw) * .pi / 180
        let camera = rx(body.overhead ? .pi / 2 : 0) * ry(body.yaw + spin)
        let base = Frame3(.zero, camera)
        unit = 100
        centerAnchor = body.overhead || body.climbing || body.hanging
        if body.climbing {
            field = 155
            focus = SIMD2(body.hips.z + 5, body.hips.y + 32)
        } else {
            field = 132
            focus = SIMD2(0, body.overhead ? 0 : (body.hanging ? 55 : 41 + 21 * body.reach))
        }
        let spine = body.shoulders - body.hips
        // Local +Z points toward the belly in both standing and running poses.
        let trunk = base.child((body.hips + body.shoulders) * 0.5, axes(along: spine, facing: front3 - up3))
        let width: Float = actor == .panda ? 17 : 14
        let length = simd_length(spine) * 0.5
        let depth = width - 1
        orb(trunk, .zero, V(width, length + 11, depth), coat.back, .hair, round: 0.74, taper: -0.07, shadow: 12)
        orb(trunk, V(0, 3, depth * 0.55), V(width - 3, length + 6, 6.7), coat.chest, .hair, taper: 0.13)
        if actor == .tabby {
            // Trace the back at a constant depth, including as the spine
            // lengthens. A flat stripe would vanish on a twisting torso.
            for i: Float in [-1, 0, 1] {
                let y = i * 7, u = y / (length + 11)
                let scale = pow(1 - u * u, 0.37) * (1 - 0.07 * u)
                for side: Float in [-1, 1] {
                    var start = V(0, y, -depth * scale)
                    for j in 1...7 {
                        let a = Float(j) * 0.25
                        let end = V(side * width * scale * sin(a), y + 1 - cos(a), -depth * scale * cos(a))
                        let r = 1.72 - 0.42 * a * a
                        span(
                            trunk, start, end, r, coat.spots, .hair, to: r - 0.25, depth: 0.43,
                            facing: V(side * sin(a), 0, -cos(a)))
                        start = end
                    }
                }
            }
        } else if actor == .panda {
            orb(trunk, V(0, length - 3, 0), V(width, 8, depth + 1.3), coat.spots, .hair, round: 0.37, taper: -0.12)
        }
        animalTail(base, actor, coat, body)
        for side: Float in [-1, 1] {
            for fore in [true, false] {
                let root = (fore ? body.shoulders : body.hips) + V(side * (width - 5), 0, 0)
                let paw = body.paw(side: side, fore: fore)
                let leg = actor == .panda ? coat.spots : coat.back
                let bend: Float = fore ? -4 : (body.sitting ? 7 : 5)
                let knee = blend(root, paw, 0.49) + V(side, 0, bend)
                let radius: Float = fore ? 5.6 : (body.sitting ? 9 : 7.7)
                span(base, root, knee, radius, leg, .hair, to: radius * 0.88, round: 0.82, shadow: true)
                orb(base, knee, V(radius * 0.82, radius * 0.81, radius * 0.84), leg, .hair)
                let cuff = actor == .fox || actor == .siamese || actor == .raccoon ? coat.spots : leg
                span(base, knee, paw, 4.7, cuff, .hair, to: 3.65, round: 0.47)
                orb(base, paw, V(4.9, 4, 6.4), coat.feet, .hair, taper: -0.19, shadow: 3.2)
            }
        }
        let center = body.shoulders + body.neck
        let collar = base.child(blend(body.shoulders, center, 0.24), rx(0.30))
        orb(collar, .zero, V(11.8, 10, 11), coat.back, .hair)
        if actor == .tabby || actor == .tuxedo || actor == .siamese || actor == .corgi {
            let trim = tint(actor == .tabby ? 0x109F91 : (actor == .corgi ? 0x448CCC : 0xDC4344))
            orb(collar, V(0, -2.6, 0), V(13.4, 3.6, 14.9), trim, .cloth, round: 0.34)
            orb(collar, V(0, -6.4, 13.3), V(3, 3.2, 2.8), tint(0xFFBD35), .gloss)
            orb(collar, V(0, -7.6, 15.8), V(0.73, 0.82, 0.32), tint(0x744337))
        }
        let face = base.child(center, ry(body.headTurn) * rx(body.nod) * rz(body.tilt))
        animalFace(face, actor, coat, pose)
    }

    private mutating func animalTail(_ f: Frame3, _ actor: DesktopActor, _ coat: Coat, _ body: AnimalPose) {
        let hip = body.hips
        let t = body.stride
        if actor == .rabbit || actor == .corgi || actor == .panda {
            let point = hip + V(2.4 * sin(t * 2), 5, -11)
            orb(f, point, V(7.7, 7.5, 7.5), coat.chest, .hair, shadow: 4)
            return
        }
        let thick = actor == .fox || actor == .raccoon
        let start = hip + V(0, 3, -7)
        let mid: V, end: V
        if body.sitting {
            mid = V(-27, thick ? 11 : 5, -47)
            end = V(-38 + 3 * cos(t), thick ? 11 : 6, 13 + 3 * sin(t))
        } else if body.hanging || body.climbing || thick || body.jumping {
            let drag: Float = body.hanging || body.climbing ? 1 : body.reach
            mid = hip + blend(V(5 * sin(t), 3, -24), V(-4, -12, -29), drag)
            end = hip + blend(V(10 * cos(t), 19 + 5 * sin(t), -41), V(-15, -16 + 7 * sin(t), -36), drag)
        } else {
            mid = hip + V(3 * sin(t), 5, -41)
            end = hip + V(9 * sin(t), 37 + 2 * cos(t), -28 + 5 * cos(t))
        }
        var point = start
        for i in 1...12 {
            let u = Float(i) / 12
            let next = blend(blend(start, mid, u), blend(mid, end, u), u)
            let radius: Float = thick ? 4 + 6 * sin(.pi * u) : 3.8
            let color: V
            switch actor {
            case .raccoon: color = (i / 2).isMultiple(of: 2) ? coat.spots : coat.back
            case .siamese: color = coat.spots
            case .tabby: color = i.isMultiple(of: 3) ? coat.spots : coat.back
            default: color = i > 9 ? coat.chest : coat.back
            }
            span(f, point, next, radius, color, .hair, round: i == 12 ? 0.85 : 0.53)
            point = next
        }
    }
}

private extension Sculpture {
    mutating func animalFace(_ f: Frame3, _ actor: DesktopActor, _ coat: Coat, _ pose: PortraitPose) {
        let cat = actor == .tabby || actor == .tuxedo || actor == .siamese
        let dog = actor == .fox || actor == .corgi
        let masked = actor == .panda || actor == .raccoon
        let ink = tint(0x251D29)
        let pink = tint(0xF08E94)
        let muzzle = actor == .siamese ? tint(0x947060) : coat.chest
        let height: Float = actor == .rabbit ? 19.5 : 18
        let width: Float = actor == .panda ? 23 : 21.5
        orb(f, .zero, V(width, height, 17.4), coat.back, .hair, round: 0.92, taper: -0.085, shadow: 14)
        if actor == .siamese {
            orb(f, V(0, -2, 10), V(17.3, 14.4, 9.7), coat.spots, .hair, taper: -0.18)
        } else if actor == .tabby {
            for side: Float in [-1, 0, 1] {
                let stripe = f.child(.zero, ry(side * 0.32))
                orb(
                    stripe, V(0, 11.2 + abs(side), 11.1), V(1.55, 7.1, 2.6), coat.spots, .hair,
                    rotation: rx(-0.74), taper: 0.18)
            }
        } else if actor == .corgi || actor == .tuxedo {
            let blaze: Float = actor == .corgi ? 5.2 : 3.8
            orb(f, V(0, -2, 14.2), V(blaze, 14.2, 3.8), coat.chest, .hair, taper: -0.52)
        }
        let grin = pose.motion == .delighted || pose.motion == .smile
        let quiet = pose.motion == .sleepy
        let blink = pose.motion == .still && pose.tick == 18
        let closed = blink || quiet || grin
        let cheekDepth: Float = actor == .siamese ? 15.5 : 12.6
        for side: Float in [-1, 1] {
            animalEar(f, actor, coat, side: side, tick: pose.t, sleepy: quiet)
            let cheek = f.child(V(10.4 * side, -8, cheekDepth), ry(side * 0.51) * rz(side * 0.16))
            if actor != .panda && actor != .rabbit {
                orb(cheek, .zero, V(10.2, 6.4, 3.8), muzzle, .hair, taper: -0.12)
            }
            if actor == .tabby {
                for k: Float in [-1, 1] {
                    let stripe = f.child(.zero, ry(side * 1.34))
                    orb(
                        stripe, V(0, k * 2 - 1.5, 20.4), V(7, 1.21, 1.39), coat.spots, .hair,
                        rotation: rz(side * 0.14))
                }
            }
            let eyeDistance: Float = dog ? 9.1 : 8.4
            let eye = f.child(V(side * eyeDistance, 0, actor == .siamese ? 18 : 15.8), ry(side * 0.36))
            if masked {
                if actor == .raccoon {
                    orb(
                        eye, V(side * 2, 3.6, -1.3), V(10, 4.3, 2.3), coat.chest, .hair,
                        rotation: rz(-side * 0.19))
                }
                let mask = actor == .panda ? V(6.5, 8.3, 3.5) : V(11.6, 6, 3.5)
                orb(eye, V(1.5 * side, -1, -1.35), mask, coat.spots, .hair, rotation: rz(side * 0.49))
            } else if dog {
                orb(eye, V(0, 5.7, -0.5), V(2.5, 1.45, 1.05), coat.chest, .hair, rotation: rz(side * 0.2))
            }
            let z: Float = masked ? 2.15 : 0.52
            if closed {
                let y: Float = grin ? 3.4 : -2.5
                let color = masked || actor == .tuxedo ? coat.chest : ink
                stroke(eye, V(-3.5, 0, z), V(0, y, z + 1.15), V(3.5, 0, z), 0.64, color, .hair)
            } else {
                let radius: Float = cat ? 4.15 : 3.44
                let iris = eye.child(V(0, 0, z), ry(-side * 0.10 + Float(pose.glance) * 0.04))
                orb(iris, .zero, V(radius, radius * 1.09, 1.64), coat.eyes, .iris)
                orb(iris, V(-1.06, 1.34, 1.51), V(0.97, 1.01, 0.36), tint(0xFFFFFF), .glint)
                orb(iris, V(0.93, -1.11, 1.56), V(0.34, 0.34, 0.16), tint(0xFFFFFF), .glint)
            }
            if cat || actor == .rabbit {
                let hair = actor == .tuxedo || actor == .siamese ? coat.chest : tint(0x72463B)
                for k: Float in [-1, 1] {
                    stroke(
                        cheek, V(side, k, 4), V(8 * side, 1.4 * k, 4.3),
                        V(16 * side, 3 * k, 0), 0.32, hair, .hair, end: 0.47, segments: 4)
                }
            }
        }
        let muzzleZ: Float = dog ? 21.2 : (actor == .siamese ? 20 : 17.8)
        let nose = f.child(V(0, -5.6, muzzleZ))
        let dark = actor == .siamese || dog || masked
        let size: Float = dog || masked ? 1.28 : 0.95
        orb(nose, V(0, -1.2, -3.1), V(9.5, 7.35, 5.35), muzzle, .hair, shadow: 3)
        if pose.motion == .tease || actor == .corgi || grin {
            orb(nose, V(0, -3.5, 2.22), V(3.5, 2.6, 0.93), ink, .matte, taper: 0.23)
            orb(nose, V(0, -5.36, 2.96), V(2.36, 2.23, 0.89), pink, .lips, taper: 0.14)
        }
        for side: Float in [-1, 1] {
            orb(nose, V(side * 2.42, -1.16, 0), V(3.83, 3, 3.32), muzzle, .hair)
            stroke(
                nose, V(0, -1.35, 3.03), V(side * 1.12, -3.91, 3.09),
                V(side * 3.31, -2.2, 3.10), 0.39, ink, .hair, segments: 5)
        }
        orb(nose, V(0, 0.28, 3.05), V(2.21, 1.56, 1.45) * size, dark ? ink : pink, .gloss, taper: 0.29)
    }

    mutating func animalEar(
        _ f: Frame3, _ actor: DesktopActor, _ coat: Coat, side: Float, tick: Float, sleepy: Bool
    ) {
        let twitch = 0.06 * sin(2 * tick + side)
        let tilt: Float = sleepy ? 0.43 : 0
        if actor == .panda || actor == .raccoon {
            let ear = f.child(V(side * 15.7, 13, -0.28), ry(side * 0.29) * rz(-side * 0.46))
            let fur = actor == .panda ? coat.spots : coat.chest
            orb(ear, .zero, V(7.86, 8.3, 4.41), fur, .hair)
            orb(ear, V(0, 0.3, 2.51), V(5.28, 5.86, 2.32), blend(coat.spots, tint(0x201B25), 0.46), .hair)
        } else if actor == .rabbit {
            let ear = f.child(V(side * 8, 13, -2), rz(-side * (0.28 + twitch + tilt)) * rx(-0.22 + twitch))
            orb(ear, V(0, 11, 0), V(6.36, 17.7, 4.2), coat.back, .hair, round: 0.81)
            orb(ear, V(0, 11, 2.46), V(3.95, 14.3, 2), tint(0xFDA3A9), .hair)
        } else {
            let wide = actor == .corgi || actor == .fox
            let ear = f.child(V(side * 13, 11, 0), ry(side * 0.40) * rz(-side * (0.32 + twitch + tilt)))
            let size: Float = wide ? 1.27 : 1
            let edge = actor == .siamese || actor == .fox ? coat.spots : coat.back
            orb(
                ear, V(0, 4 * size, 0), V(7, 10.89 * size, 4.75), edge, .hair,
                round: 0.68, taper: -0.46, shadow: 3)
            orb(
                ear, V(0, 4 * size, 2.86), V(4.72, 7.9 * size, 2.19), tint(0xF8948E), .hair,
                round: 0.72, taper: -0.47)
        }
    }
}
