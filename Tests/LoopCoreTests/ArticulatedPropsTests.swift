import CoreGraphics
import Foundation
import Testing
import simd

@testable import LoopArt
@testable import LoopCore

/// Measure the posed joints in body coordinates. A rendered image at desktop
/// scale can conceal a detached tool when viewed from just one side.
struct ArticulatedPropsTests {
    private func pose(
        _ actor: DesktopActor, _ name: String, _ duration: CGFloat,
        _ heading: CGFloat, _ phase: CGFloat, presence: CGFloat = 1
    ) -> Skeleton {
        let base: any Rigging = actor == .tuxedo ? Quadruped(actor) : Biped(actor)
        let member = Cast.member(actor, stage: .adult, look: .first)
        var motion = LiveMotion()
        motion.heading = heading
        motion.seconds = phase * duration
        motion.act = Act(index: 0, name: name, time: motion.seconds, length: duration, seed: 0.551, presence: presence)
        return Performer(base: base, member: member, paint: 0).pose(motion, view: .wall)
    }

    private func on(_ sk: Skeleton, _ bone: Bone, _ local: V) -> V {
        sk.origin(bone) + sk.basis(bone) * local
    }

    @Test func freePassMatchesTheGloveAtReleaseAndFromContactThroughTheCarry() {
        let screen = CGRect(x: 0, y: 0, width: 760, height: 265)
        let yard = Playground(visible: screen, height: 90)
        let map = Landmarks(
            window: screen,
            boxes: [
                CGRect(x: 246, y: 6, width: 68, height: 43), CGRect(x: 560, y: 6, width: 118, height: 120),
            ], uprights: [CGRect(x: 440, y: 6, width: 7, height: 227)])
        let world = Terrain(yard: yard, maps: [map])
        let rig = Performer(base: Biped(.football), member: FootballCast(), paint: 6)
        let step = PlaySimulation.step
        func projected(_ point: V) -> UV { UV(point.x, point.y) }
        let ball = Bone.ball.rawValue
        for start: CGFloat in [96, 680] {
            // These runs include a half-turn before reaching down, a ball
            // tipping through vertical and a catch from each side of a wall.
            for seed: UInt64 in [1, 4, 26, 90] {
                for action in [PlayRequest.toss, .bank] {
                    var game = PlaySimulation(
                        in: world, from: yard.ground(at: start), actor: .football,
                        right: start < screen.midX, seed: seed)
                    game.isCurious = true
                    game.isPlayful = true
                    for _ in 0..<20 { game.advance(by: step) }
                    let started = game.play(action)
                    #expect(started)
                    var released = false, contacts = 0
                    var held: Skeleton?
                    for _ in 0..<1900 {
                        let old = game.sample
                        game.advance(by: step)
                        let s = game.sample
                        if let free = s.ball, old.ball == nil {
                            let origin = rig.pose(old.motion, view: .wall).joints[ball].position
                            let x = (free.center.x - free.speed.x * step - old.foot.x) / s.height
                            let y = (free.center.y - free.speed.y * step - old.foot.y) / s.height
                            #expect(simd_distance(projected(origin), UV(Float(x), Float(y))) < 0.01)
                            #expect(free.oval == (action == .toss))
                            released = true
                        }
                        if let gather = s.motion.gather, let free = s.ball {
                            let sk = rig.pose(s.motion, view: .wall)
                            #expect(gather.caught == (action == .bank))
                            let visible = simd_length(sk.basis(.ball).columns.0) > 0.99
                            #expect(visible == gather.attached)
                            guard visible else { continue }
                            let center = UV(
                                Float((free.center.x - s.foot.x) / s.height),
                                Float((free.center.y - s.foot.y) / s.height))
                            #expect(simd_distance(center, projected(sk.joints[ball].position)) < 0.00001)
                            let right = projected(sk.view * sk.point(.handR, V(0, -0.035, 0.026)))
                            let left = projected(sk.view * sk.point(.handL, V(0, -0.035, -0.026)))
                            #expect(min(simd_distance(center, left), simd_distance(center, right)) < 0.084)
                            if let held {
                                for axis in [right3, up3, front3] {
                                    let a = sk.view * sk.turn(.ball) * axis
                                    let b = held.view * held.turn(.ball) * axis
                                    #expect(simd_distance(a, b) < 0.35)
                                }
                            }
                            contacts += 1
                            held = sk
                        } else if let held {
                            let carried = rig.pose(s.motion, view: .wall)
                            #expect(simd_distance(carried.origin(.ball), held.origin(.ball)) < 0.025)
                            #expect(simd_distance(carried.origin(.handR), held.origin(.handR)) < 0.01)
                            break
                        }
                    }
                    #expect(released && contacts >= 30 && game.returns == 1)
                }
            }
        }
    }

    @Test func bothFootballGlovesTakeThePoleAndTheArmStillCradlesTheBall() {
        let view = CGRect(x: 0, y: 0, width: 760, height: 265)
        let yard = Playground(visible: view, height: 90)
        let line = CGRect(x: 443, y: 6, width: 1, height: 227)
        let map = Landmarks(
            window: view,
            boxes: [CGRect(x: 246, y: 6, width: 68, height: 43), CGRect(x: 560, y: 6, width: 118, height: 120)],
            uprights: [line])
        let rig = Performer(base: Biped(.football), member: FootballCast(), paint: 6)
        for right in [true, false] {
            var game = PlaySimulation(
                in: Terrain(yard: yard, maps: [map]), from: yard.ground(at: right ? 96 : 684),
                actor: .football, right: right, seed: 3)
            let started = game.play(.pole)
            #expect(started)
            var previous: Skeleton?
            var maxReach: Float = 0, maxJump: Float = 0, maxCarry: Float = 0
            var up = 0, down = 0
            for _ in 0..<1600 {
                game.advance(by: PlaySimulation.step)
                if game.rides == 0 { continue }
                let sample = game.sample, m = sample.motion
                let sk = rig.pose(m, view: .wall)
                // Off the top another way, the body is in a flip or a leap:
                // that is checked in PoleDismountTests.
                if let previous, game.dismounts == 0 {
                    for bone in [Bone.handL, .handR, .elbowL, .elbowR, .ball] {
                        maxJump = max(maxJump, simd_distance(previous.origin(bone), sk.origin(bone)))
                    }
                }
                previous = sk
                if !game.isOnPole && m.poleGrip < 0.01 { break }
                guard game.isOnPole, m.poleGrip >= 0.95, let other = m.otherHand else { continue }
                if game.velocity.y > 0 { up += 1 }
                if game.velocity.y < 0 { down += 1 }
                for (bone, target) in [(Bone.handL, m.hand), (Bone.handR, other)] {
                    let p = sk.joints[bone.rawValue].position
                    maxReach = max(maxReach, simd_distance(UV(p.x, p.y), UV(Float(target.x), Float(target.y))))
                }
                // The oval lies between the upper arm, the forearm and
                // the ribs. Use the nearest point along each arm segment.
                let ball = sk.origin(.ball)
                func distance(_ a: Bone, _ b: Bone) -> Float {
                    let start = sk.origin(a), span = sk.origin(b) - start
                    let u = simd_dot(ball - start, span) / simd_length_squared(span)
                    return simd_distance(start + span * min(1, max(0, u)), ball)
                }
                maxCarry = max(maxCarry, min(distance(.armR, .elbowR), distance(.elbowR, .handR)))
                #expect(simd_length(sk.basis(.ball).columns.0) > 0.99)
            }
            #expect(up > 50 && (down > 40 || game.dismounts == 1) && game.rides == 1 && !game.isOnPole)
            #expect(maxReach < 0.06)
            #expect(maxJump < 0.065)
            #expect(maxCarry < 0.105)
        }
    }

    @Test func aLooseSoccerBallMeetsTheSoleAfterTheLastBounce() throws {
        let screen = CGRect(x: 0, y: 0, width: 760, height: 265)
        let yard = Playground(visible: screen, height: 90)
        let map = Landmarks(
            window: screen,
            boxes: [CGRect(x: 246, y: 6, width: 68, height: 43), CGRect(x: 560, y: 6, width: 118, height: 120)],
            uprights: [CGRect(x: 440, y: 6, width: 7, height: 227)])
        let scene = Terrain(yard: yard, maps: [map])
        let player = SoccerCast(kit: SportsKit())
        let body = Performer(base: Biped(.soccer), member: player, paint: 0)
        var mesh = Skin(try #require(Textiles(player.pages())))
        body.build(&mesh)
        let rig = body.fitted(to: mesh)
        let boots = [Bone.footL, .footR].map { bone in
            (
                bone,
                Set(
                    mesh.indices.compactMap { index -> V? in
                        let p = mesh.vertices[Int(index)].point
                        return p.w == Float(bone.rawValue) ? V(p.x, p.y, p.z) : nil
                    // A whole model's boot is skinned (weighted points), not on one bone.
                    } + mesh.boundPoints(on: bone))
            )
        }
        for start: CGFloat in [96, 680] {
            // A high bounce, a turn at a boundary, and a running approach
            // all place the loose ball differently relative to the left foot.
            for seed: UInt64 in [15, 38, 75, 86, 98] {
                var game = PlaySimulation(
                    in: scene, from: yard.ground(at: start),
                    actor: .soccer, right: start < 400, seed: seed)
                game.isCurious = true
                game.isPlayful = true
                for _ in 0..<20 { game.advance(by: PlaySimulation.step) }
                let started = game.play(.toss)
                #expect(started)
                var closest = Float.infinity
                var spinStep: Float = 0
                var previous: Rotation?
                for _ in 0..<1800 {
                    game.advance(by: PlaySimulation.step)
                    if game.returns > 0 { break }
                    let m = game.motion
                    guard let b = m.gather, b.attached else { continue }
                    let sk = rig.pose(m, view: .wall)
                    let center = sk.origin(.ball)
                    let spin = sk.joints[Bone.ball.rawValue].rotation
                    if let old = previous {
                        for axis in [V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)] {
                            spinStep = max(spinStep, simd_distance(spin * axis, old * axis) * 0.083)
                        }
                    }
                    previous = spin
                    if b.phase > 0.6 { continue }
                    for (boot, points) in boots {
                        let offset = center - sk.origin(boot), rotation = sk.basis(boot)
                        for vertex in points {
                            closest = min(closest, simd_distance(rotation * vertex, offset))
                        }
                    }
                }
                #expect(game.returns == 1)
                #expect(abs(closest - Float(PlayToy.soccer.radius)) < 0.006, "seed \(seed), start \(start)")
                #expect(spinStep < 0.035)
            }
        }
    }

    /// Both clips can keep the wrist in its prescribed place and still
    /// jump, either at a straight hinge or when changing hand targets.
    @Test func danceHingesAndBlockReachesRemainContinuous() throws {
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 2400, height: 1500), height: 200)
        let photo = try #require(Art.photo(PortraitPose(.toddler, .wall, .travel, tick: 6), look: .first))
        let clips: [(DesktopActor, Stage, String, Biped)] = [
            (.robot, .adult, "dance", Biped(.robot)),
            (.original, .toddler, "blocks", Biped(age: .toddler, look: .first, side: photo.image)),
        ]
        for (actor, stage, name, base) in clips {
            let rig = Performer(
                base: base, member: Cast.member(actor, stage: stage, look: .first), paint: actor == .robot ? 0 : 4)
            for right in [true, false] {
                var game = PlaySimulation(
                    in: Terrain(yard: yard, maps: []), from: CGPoint(x: 1200, y: yard.limits.minY),
                    actor: actor, stage: stage, right: right, seed: 7)
                game.isCheeky = true
                game.isPlayful = false
                for _ in 0..<30 where game.support == nil { game.advance(by: 0.05) }
                let began = game.perform(name)
                try #require(began)
                var last: Skeleton?
                var peak: Float = 0
                var frames = 0
                for _ in 0..<480 {
                    game.advance(by: 1.0 / 60)
                    let motion = game.sample.motion
                    guard motion.act?.name == name else { continue }
                    let pose = rig.pose(motion, view: .wall)
                    if let last {
                        if actor == .robot {
                            for bone in [Bone.armL, .armR] {
                                peak = max(peak, simd_distance(last.turn(bone).columns.2, pose.turn(bone).columns.2))
                            }
                        } else {
                            for bone in [Bone.handL, .handR] {
                                peak = max(peak, simd_distance(last.origin(bone), pose.origin(bone)))
                            }
                        }
                    }
                    last = pose
                    frames += 1
                }
                #expect(frames > 300)
                #expect(peak < (actor == .robot ? 0.45 : 0.055), "\(name), right = \(right)")
            }
        }
    }

    @Test func inspectionPortAndRatchetFitWhileTheArmMoves() {
        for angle: CGFloat in [0, 0.915, 2.15, .pi] {
            for i in 30...70 {
                let sk = pose(.robot, "service", 8.1, angle, CGFloat(i) / 100)
                let hand: Bone = sk.toViewer.z >= 0 ? .handL : .handR
                let bolt = on(sk, .prop22, V(0, 0, 0.006))
                let handle = on(sk, .prop21, V(0, -0.112, 0))
                let grip = sk.point(hand, V(0, -0.057, 0))
                #expect(simd_distance(handle, grip) < 0.003)
                #expect(simd_distance(sk.origin(.prop21), bolt) < 0.00001)
                #expect(simd_distance(sk.origin(.prop20), on(sk, .prop23, V(0, 0.028, 0.021))) < 0.00001)
            }
        }
    }

    @Test func geologicalScoopReachesTheStoneAndStaysOnItsShaft() {
        for angle: CGFloat in [0, 0.85, 2.34, .pi] {
            for i in 18...74 {
                let sk = pose(.astronaut, "sample", 8.45, angle, CGFloat(i) / 100)
                let socket = on(sk, .prop19, V(-0.033, 0.012, 0))
                let hinge = on(sk, .prop16, V(0.042, 0.052, 0))
                #expect(simd_distance(socket, on(sk, .prop15, -up3)) < 0.00001)
                #expect(simd_length(sk.basis(.prop15).columns.1) > 0.065)
                #expect(simd_distance(hinge, on(sk, .prop17, V(0.042, 0, 0))) < 0.00001)
                if (32...40).contains(i) {
                    let contact = sk.origin(.prop19) - sk.origin(.prop14)
                    #expect(abs(contact.x) < 0.066 && abs(contact.z) < 0.036)
                    #expect(abs(contact.y - 0.04) < 0.005)
                }
                if i == 72 {
                    let inside = sk.origin(.prop18) - sk.origin(.prop16)
                    #expect(simd_length(inside) < 0.03)
                }
            }
        }
    }

    @Test func bothBoxAndLidScaleFromTheSameHingeDuringInterruption() {
        for angle: CGFloat in [0, 0.72, 2.41, .pi] {
            for i in 0...20 {
                let sk = pose(.tuxedo, "box", 7.5, angle, 0.17, presence: CGFloat(i) / 20)
                let side: Float = sk.toViewer.z >= 0 ? 1 : -1
                let hinge = on(sk, .prop10, V(0, 0.134, -0.115 * side))
                #expect(simd_distance(sk.origin(.prop11), hinge) < 0.00001)
            }
        }
    }

    @Test func invertedGreetingHasContinuousArmsAndTautUpperRope() {
        for angle: CGFloat in [0, .pi] {
            for seconds: CGFloat in [5.6, 6.2] {
                var old: Skeleton?
                var worst: Float = 0
                for frame in 0...420 {
                    let phase = CGFloat(frame) / 420
                    let sk = pose(.silk, "inversion", seconds, angle, phase)
                    if let old {
                        for bone in [Bone.elbowL, .elbowR, .handL, .handR] {
                            worst = max(worst, simd_distance(sk.origin(bone), old.origin(bone)))
                        }
                    }
                    if (0.05...0.95).contains(phase) {
                        let palm = sk.point(.handL, V(0, -0.044, 0.016))
                        #expect(simd_distance(palm, sk.origin(.prop0)) < 0.00001)
                        #expect(simd_distance(on(sk, .prop11, up3), sk.origin(.tail4)) < 0.00001)
                    }
                    old = sk
                }
                #expect(worst < 0.06, "An elbow or wrist moved \(worst) body lengths in one frame")
            }
        }
    }
}
