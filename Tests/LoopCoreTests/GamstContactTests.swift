import CoreGraphics
import Foundation
import simd
import Testing
@testable import LoopArt
@testable import LoopCore

/// Where he touches things in his turns, on the models as Kinetic draws
/// them (skinned here as Kinetic.metal does it), for a viewer on his right
/// and on his left: the peach goes in between his lips and is in whole
/// before the fork comes away, and in "shotgun" he sits on the chair with
/// his back against its back and both fists come down on its arms at each
/// thump of the clip, the striking one up beside his head between.
@Suite struct GamstContactTests {
    /// An outfit skinned on the CPU, on the spare bones it is dressed on.
    struct Skinned {
        let model: RiggedModel
        let page: CGImage
        let shares: [[(bone: Bone, weight: Float)]]
        let binds: [Bone: BindFrame]
        let spare: [Bone: Bone]

        /// Each finger's bone (GamstWardrobe.Finger) and the hand it goes
        /// with, for the rest pose, where only the hand is posed.
        let fingers: [Bone: Bone]

        init?(_ outfit: GamstWardrobe.Outfit) {
            guard let bound = GamstWardrobe.binding(outfit, rest: GamstRide.rest.skeleton) else { return nil }
            let follow = bound.follow, place = bound.place
            let model = bound.whole.model
            self.model = model
            page = bound.whole.page
            binds = place.mapValues(\.bind)
            spare = bound.onto
            fingers = Dictionary(uniqueKeysWithValues: GamstWardrobe.fingers(outfit).map { ($0.bone, $0.hand) })
            shares = model.positions.indices.map { i in
                var share = [Bone: Float]()
                for k in 0..<4 where model.weights[i][k] > 0.001 {
                    let j = model.joints[i][k]
                    guard j < follow.count, let b = follow[j], place[b] != nil else { continue }
                    share[b, default: 0] += model.weights[i][k]
                }
                if share.isEmpty { share[.trunk] = 1 }
                let top = share.sorted { $0.value > $1.value }.prefix(4)
                let total = top.reduce(0) { $0 + $1.value }
                return top.map { (bone: $0.key, weight: $0.value / total) }
            }
        }

        /// The bone that moves a point most.
        func main(_ i: Int) -> Bone { shares[i][0].bone }
        func points(_ bones: Set<Bone>) -> [Int] { model.positions.indices.filter { bones.contains(main($0)) } }
        /// A hand's points, its fingers' with them.
        func hand(_ bone: Bone) -> [Int] { points(Set([bone] + fingers.filter { $0.value == bone }.map(\.key))) }

        /// `world` for many points (dressed), what does not change from one
        /// pose to the next worked out once: for a turn's every frame.
        func worlds(_ points: [Int]) -> (Skeleton) -> [V] {
            let parts = points.map { i in
                shares[i].map { (bone: (spare[$0.bone] ?? $0.bone).rawValue, weight: $0.weight, at: binds[$0.bone]!.local(model.positions[i])) }
            }
            return { sk in
                let origins = Bone.allCases.map { sk.origin($0) }, bases = Bone.allCases.map { sk.basis($0) }
                return parts.map { $0.reduce(V.zero) { $0 + $1.weight * (origins[$1.bone] + bases[$1.bone] * $1.at) } }
            }
        }

        /// A point where it is drawn; `dressed: false` on the body's own
        /// bones (for the rest pose).
        func world(_ i: Int, _ sk: Skeleton, dressed: Bool = true) -> V {
            var p = V.zero
            for (b, w) in shares[i] {
                // Undressed, a finger is where its hand has it.
                let own = dressed ? b : fingers[b] ?? b
                let bone = dressed ? spare[b] ?? b : own
                p += w * (sk.origin(bone) + sk.basis(bone) * binds[own]!.local(model.positions[i]))
            }
            return p
        }
    }

    static let ways: [(String, CGFloat)] = [("viewer on his right", 0), ("viewer on his left", .pi)]

    static func pose(_ act: GamstActs.Act, _ t: Float, _ heading: CGFloat) throws -> Skeleton {
        let index = try #require(Repertoire.of(.gamst).antics.firstIndex { $0.name == act.rawValue })
        var m = LiveMotion()
        m.seconds = 10 + CGFloat(t)
        m.heading = heading
        m.act = Act(index: index, name: act.rawValue, time: CGFloat(t), length: CGFloat(act.script.length), seed: 0.4, presence: 1)
        return Performer(base: Biped(.gamst), member: GamstCast(), paint: 0).pose(m, view: .wall)
    }

    /// Whether a ray from `o` along `d` meets the triangle abc.
    static func meets(_ o: V, _ d: V, _ a: V, _ b: V, _ c: V) -> Bool {
        let e1 = b - a, e2 = c - a, p = simd_cross(d, e2), det = simd_dot(e1, p)
        if abs(det) < 1e-9 { return false }
        let inv = 1 / det, s = o - a, u = simd_dot(s, p) * inv
        if u < 0 || u > 1 { return false }
        let q = simd_cross(s, e1), v = simd_dot(d, q) * inv
        if v < 0 || u + v > 1 { return false }
        return simd_dot(e2, q) * inv > 1e-5
    }

    // MARK: The peach

    @Test func theLipsAreWhereTheModelHasThem() throws {
        let body = try #require(Skinned(.barcelona))
        let albedo = CastFigure.albedo(body.model, body.page)
        let rest = GamstRide.rest.skeleton
        let crown = rest.origin(.head)
        // Down the middle of his face, the frontmost point every 4
        // thousandths and how red it is: the lips are the reddest between
        // his nose and his chin.
        var rows: [Int: (x: Float, red: Float)] = [:]
        for i in body.points([.head]) where body.shares[i][0].weight > 0.6 {
            let o = body.world(i, rest, dressed: false) - crown
            guard abs(o.z) < 0.012 else { continue }
            let r = Int((o.y / 0.004).rounded(.down))
            let c = albedo[i]
            if rows[r].map({ o.x > $0.x }) ?? true { rows[r] = (o.x, c.x - (c.y + c.z) / 2) }
        }
        let face = rows.filter { (-6...6).contains($0.key) }
        let reddest = try #require(face.max { $0.value.red < $1.value.red })
        #expect(abs(Float(reddest.key) * 0.004 + 0.002 - GamstActs.lips.y) < 0.012, "lips at \(reddest.key)")
        let row = try #require(rows[Int((GamstActs.lips.y / 0.004).rounded(.down))])
        #expect(abs(row.x - GamstActs.lips.x) < 0.01, "face front \(row.x) at the lips")
    }

    @Test func thePeachGoesInBetweenHisLipsAndIsInWholeBeforeTheForkComesAway() throws {
        let body = try #require(Skinned(.barcelona))
        let fork = try #require(GamstWardrobe.fork)
        let rest = GamstRide.rest.skeleton
        let crown = rest.origin(.head)
        let head = body.points([.head]).filter { body.shares[$0][0].weight > 0.6 }
        let atRest = Dictionary(uniqueKeysWithValues: head.map { ($0, body.world($0, rest, dressed: false) - crown) })
        let mouth = try #require(head.min { simd_distance(atRest[$0]!, GamstActs.lips) < simd_distance(atRest[$1]!, GamstActs.lips) })
        let isHead = Set(head)
        let faces = stride(from: 0, to: body.model.indices.count - 2, by: 3).filter { t in
            (0..<3).allSatisfy { isHead.contains(Int(body.model.indices[t + $0])) }
        }
        let peach = fork.model.positions.indices.filter { fork.model.joints[$0][0] >= 1 }
        let sample = stride(from: 0, to: peach.count, by: max(1, peach.count / 100)).map { peach[$0] }
        let pivot = fork.pivots[1] * GamstWardrobe.peachScale
        let part = GamstWardrobe.Part.peach
        let bite = GamstActs.bite

        /// Whether the peach is drawn, how near the lips it comes, how much
        /// of it his face hides, and its middle from his lips (head's axes).
        func look(_ t: Float, _ heading: CGFloat) throws -> (shown: Bool, nearest: Float, hidden: Float, middle: V) {
            let sk = try Self.pose(.peach, t, heading)
            guard simd_length(sk.basis(part).columns.0) > 0.01 else { return (false, 9, 1, .zero) }
            let lips = body.world(mouth, sk)
            let turn = sk.turn(body.spare[.head]!) * rest.turn(.head).transpose
            let points = sample.map { sk.origin(part) + sk.basis(part) * (fork.model.positions[$0] * GamstWardrobe.peachScale - pivot) }
            let triangles = faces.map { t in (0..<3).map { body.world(Int(body.model.indices[t + $0]), sk) } }
            let toViewer = simd_normalize(sk.toViewer)
            let hidden = points.filter { p in triangles.contains { Self.meets(p, toViewer, $0[0], $0[1], $0[2]) } }.count
            let middle = turn.transpose * (points.reduce(V.zero, +) / Float(points.count) - lips)
            return (true, points.map { simd_distance($0, lips) }.min()!, Float(hidden) / Float(points.count), middle)
        }

        for (way, heading) in Self.ways {
            // Brought up to his lips.
            let touch = try look(bite.touch, heading)
            #expect(touch.shown && touch.nearest < 0.012 && touch.hidden < 0.15, "\(way) touch: \(touch)")
            // Held there half in his mouth, at his mouth and not below it.
            for t in [bite.held, 6.3] {
                let held = try look(t, heading)
                #expect(held.shown && held.hidden > 0.25 && held.hidden < 0.65, "\(way) \(t): \(held)")
                #expect(abs(held.middle.y) < 0.015, "\(way) \(t): \(held)")
            }
            // In whole before it is taken away; then gone.
            let whole = try look(bite.gone - 0.04, heading)
            #expect(whole.hidden > 0.97, "\(way) in: \(whole)")
            #expect(try !look(bite.gone + 0.02, heading).shown, "\(way): the peach is still drawn")
        }
    }

    // MARK: The chair

    /// The chair's points where they are drawn, and their normals.
    static func chair(_ sk: Skeleton) throws -> (points: [V], normals: [V]) {
        let chair = try #require(GamstWardrobe.chair)
        let parts = [GamstWardrobe.Part.base, GamstWardrobe.Part.seat]
        let pivots = chair.pivots.prefix(2).map { GamstWardrobe.chairPoint($0).0 }
        var points: [V] = [], normals: [V] = []
        for i in chair.model.positions.indices {
            let k = min(1, max(0, chair.model.joints[i][0]))
            let (p, scale) = GamstWardrobe.chairPoint(chair.model.positions[i])
            points.append(sk.origin(parts[k]) + sk.basis(parts[k]) * (p - pivots[k]))
            normals.append(simd_normalize(sk.turn(parts[k]) * simd_normalize(chair.model.normals[i] * scale)))
        }
        return (points, normals)
    }

    /// The chair's points in cells of 0.02, to find the nearest quickly.
    struct Near {
        let points: [V], normals: [V]
        let cells: [SIMD3<Int32>: [Int]]
        init(_ chair: (points: [V], normals: [V])) {
            points = chair.points
            normals = chair.normals
            var cells: [SIMD3<Int32>: [Int]] = [:]
            for (i, q) in points.enumerated() { cells[SIMD3<Int32>((q / 0.02).rounded(.down)), default: []].append(i) }
            self.cells = cells
        }

        /// The chair's nearest point to `p` within 0.02, if any.
        func nearest(_ p: V) -> (index: Int, distance: Float)? {
            let c = SIMD3<Int32>((p / 0.02).rounded(.down))
            var best: Float = 0.02, q = -1
            for dx in Int32(-1)...1 { for dy in Int32(-1)...1 { for dz in Int32(-1)...1 {
                for j in cells[c &+ SIMD3(dx, dy, dz)] ?? [] {
                    let d = simd_distance(p, points[j])
                    if d < best { best = d; q = j }
                }
            } } }
            return q >= 0 ? (q, best) : nil
        }

        /// For points near the chair: how far the deepest is inside its
        /// surface (negative), by the side its nearest point's normal faces,
        /// and how near the nearest comes.
        func against(_ others: [V]) -> (depth: Float, nearest: Float) {
            var depth: Float = 9, nearest: Float = 9
            for p in others {
                guard let (q, d) = self.nearest(p) else { continue }
                nearest = min(nearest, d)
                depth = min(depth, simd_dot(p - points[q], normals[q]))
            }
            return (depth, nearest)
        }
    }

    // MARK: The arms of the chair

    /// The chair's arms (GamstWardrobe.armLift) in the chair's own space as
    /// drawn, on each side (+1, -1): the pad, a box from its underside to
    /// its top, and the post under it.
    struct Arms {
        struct Box {
            var low = V(repeating: .infinity), high = V(repeating: -.infinity)
            mutating func add(_ p: V) { low = simd_min(low, p); high = simd_max(high, p) }
            /// Inside it by more than `margin` every way.
            func holds(_ p: V, margin: Float = 0.002) -> Bool {
                p.x > low.x + margin && p.x < high.x - margin && p.y > low.y + margin && p.y < high.y - margin
                    && p.z > low.z + margin && p.z < high.z - margin
            }
            /// Over its top's footprint.
            func covers(_ p: V, margin: Float = 0.002) -> Bool {
                p.x > low.x + margin && p.x < high.x - margin && p.z > low.z + margin && p.z < high.z - margin
            }
        }
        var pads: [Float: Box] = [:], posts: [Float: Box] = [:]
        /// The arms' points, by their place in the model.
        var region = Set<Int>()
        let pivot: V

        init() throws {
            let chair = try #require(GamstWardrobe.chair)
            pivot = GamstWardrobe.chairPoint(chair.pivots[1]).0
            var drawn: [(index: Int, p: V, up: Float, side: Float)] = []
            for i in chair.model.positions.indices {
                let (p, scale) = GamstWardrobe.chairPoint(chair.model.positions[i])
                guard p.x > -0.04, abs(p.z) > 0.17, p.y > GamstWardrobe.seatTop + 0.07 else { continue }
                region.insert(i)
                drawn.append((i, p, simd_normalize(chair.model.normals[i] * scale).y, p.z > 0 ? 1 : -1))
            }
            for side: Float in [1, -1] {
                let mine = drawn.filter { $0.side == side }
                let top = try #require(mine.map(\.p.y).max())
                let bottom = try #require(mine.filter { $0.up < -0.7 && $0.p.y > top - 0.05 }.map(\.p.y).min())
                var pad = Box(), post = Box()
                for q in mine { if q.p.y >= bottom - 0.001 { pad.add(q.p) } else { post.add(q.p) } }
                pads[side] = pad
                posts[side] = post
            }
        }

        /// A point where it is drawn, in the chair's own space (its seat's).
        func local(_ p: V, _ sk: Skeleton) -> V {
            let seat = GamstWardrobe.Part.seat
            return sk.basis(seat).inverse * (p - sk.origin(seat)) + pivot
        }
    }

    @Test func heSitsInTheChairAndHisFistsComeDownOnItsArmsAtEachThump() throws {
        let body = try #require(Skinned(.korea))
        let seat = body.points([.pelvis, .thighL, .thighR])
        let trunk = body.points([.trunk])
        let hands: [Bone: [Int]] = [.handL: body.hand(.handL), .handR: body.hand(.handR)]
        let arms = try Arms()
        let strikes = GamstCues.shotgunThumps.map { Float(GamstCues.shotgunLine + $0) }
        for (way, heading) in Self.ways {
            // The striking hand is the one the script has on +z, mirrored
            // with everything else when the viewer is on his other side.
            let big: Bone = heading == 0 ? .handL : .handR, small: Bone = heading == 0 ? .handR : .handL
            let points = { (bone: Bone, sk: Skeleton) in hands[bone]!.map { body.world($0, sk) } }
            for (k, t) in strikes.enumerated() {
                let sk = try Self.pose(.shotgun, t, heading)
                let whole = try Self.chair(sk)
                let chair = Near(whole)
                // The rest of the chair without its arms, whose thin pads
                // are measured as boxes below.
                let rest = whole.points.indices.filter { !arms.region.contains($0) }
                let frame = Near((rest.map { whole.points[$0] }, rest.map { whole.normals[$0] }))
                // On the cushion, not in it.
                let sitting = chair.against(seat.map { body.world($0, sk) })
                #expect(sitting.depth > -0.005 && sitting.nearest < 0.015, "\(way) \(t): seat \(sitting)")
                // His back against the chair's.
                let back = trunk.map { body.world($0, sk) }.filter { $0.y > 0.35 && $0.y < 0.75 }
                let leaning = chair.against(back)
                #expect(leaning.depth > -0.005 && leaning.nearest < 0.02, "\(way) \(t): back \(leaning)")
                // Both fists down on the pads of the chair's arms, at his
                // sides, as in the clip: across the middle of each pad,
                // lying on its top (not touching it with a corner: at least
                // 18 cells of 5 mm of the fist within 6 mm of it), nothing
                // of either in a pad, a post or the rest of it.
                for hand in [big, small] {
                    let fist = points(hand, sk).map { arms.local($0, sk) }
                    let side: Float = fist.map(\.z).reduce(0, +) > 0 ? 1 : -1
                    let pad = try #require(arms.pads[side]), post = try #require(arms.posts[side])
                    let across = (fist.map(\.z).min()! + fist.map(\.z).max()!) / 2 - (pad.low.z + pad.high.z) / 2
                    #expect(abs(across) < 0.012, "\(way) \(t): \(hand) \(across) off the middle of the arm")
                    let over = fist.filter { pad.covers($0) }
                    let gap = (over.map(\.y).min() ?? 9) - pad.high.y
                    #expect(gap > -0.004 && gap < 0.008, "\(way) \(t): \(hand) \(gap) over the arm's pad")
                    var bottom: [SIMD2<Int32>: Float] = [:]
                    for q in over {
                        let cell = SIMD2<Int32>(Int32((q.x / 0.005).rounded(.down)), Int32((q.z / 0.005).rounded(.down)))
                        bottom[cell] = min(bottom[cell] ?? 9, q.y)
                    }
                    let lying = bottom.values.filter { $0 - pad.high.y < 0.006 }.count
                    if ProcessInfo.processInfo.environment["GAMST_CONTACT_LOG"] != nil {
                        print("CONTACT \(way) \(t) \(hand) across \(across) gap \(gap) lying \(lying)")
                    }
                    #expect(lying >= 18, "\(way) \(t): \(hand) touches the arm in \(lying) cells")
                    #expect(!fist.contains { pad.holds($0, margin: 0.003) || post.holds($0) }, "\(way) \(t): \(hand) in the arm")
                }
                #expect(frame.against(points(.handL, sk) + points(.handR, sk)).depth > -0.005, "\(way) \(t): a hand in the chair")
                guard k < strikes.count - 1 else { continue }
                // Between: the striking fist waits on the arm after its
                // bounce while the other goes up to the front of his chest,
                // then goes up beside his head.
                let span = strikes[k + 1] - t
                let wait = try Self.pose(.shotgun, t + 0.2 * span, heading)
                let waiting = points(big, wait).map { arms.local($0, wait) }
                let side: Float = waiting.map(\.z).reduce(0, +) > 0 ? 1 : -1
                let pad = try #require(arms.pads[side])
                let resting = (waiting.filter { pad.covers($0) }.map(\.y).min() ?? 9) - pad.high.y
                #expect(resting > -0.004 && resting < 0.008, "\(way) \(t): the striking fist \(resting) over the arm as it waits")
                let pump = try Self.pose(.shotgun, t + 0.42 * span, heading)
                let chest = points(small, pump)
                let middle = chest.reduce(V.zero, +) / Float(chest.count)
                #expect(middle.y > 0.4 && middle.y < 0.6, "\(way) \(t): the other fist at \(middle), not at his chest")
                let high = try Self.pose(.shotgun, t + 0.78 * span, heading)
                #expect(points(big, high).map(\.y).min()! > 0.6, "\(way) \(t): the striking fist is not up")
            }
        }
    }

    /// Through the whole turn, from when the chair is all there until it
    /// shrinks away again in the smoke (it grows and shrinks around him
    /// there), none of him is in its arms, raised beside him as they are:
    /// it is still before he has turned round in front of it, and as he
    /// gets up it rolls back out of his way before it spins away.
    @Test func noneOfHimIsInTheArmsOfTheChairThroughTheTurn() throws {
        let body = try #require(Skinned(.korea))
        let arms = try Arms()
        let all = Array(body.model.positions.indices)
        let worlds = body.worlds(all)
        let length = GamstActs.shotgun.length
        for (way, heading) in Self.ways {
            var checked = 0
            for i in 0...Int(length * 30) {
                let t = Float(i) / 30
                guard GamstActs.scene(.shotgun, t).chair > 0.97 else { continue }
                checked += 1
                let sk = try Self.pose(.shotgun, t, heading)
                let points = worlds(sk)
                var inArms: [Bone: Int] = [:]
                for (k, p) in points.enumerated() {
                    let q = arms.local(p, sk)
                    for side: Float in [1, -1] where arms.pads[side]!.holds(q) || arms.posts[side]!.holds(q) {
                        inArms[body.main(all[k]), default: 0] += 1
                    }
                }
                #expect(inArms.isEmpty, "\(way) \(t): in the chair's arms \(inArms)")
            }
            #expect(checked > 200, "\(way): \(checked) frames with the chair")
        }
    }

    // MARK: His feet, the ground and the scooter

    /// The scooter's three pieces (frame and wheels), each in its own space
    /// as drawn (scaled, from its pivot): their faces, which way each faces,
    /// and cells of 0.01 across (x z) to look along a piece's up through a
    /// point quickly.
    struct Scooter {
        struct Piece {
            let bone: Bone, pivot: V
            var faces: [(a: V, b: V, c: V, n: V)] = []
            var cells: [SIMD2<Int32>: [Int]] = [:]
            var low = V(repeating: .infinity), high = V(repeating: -.infinity)
        }
        var pieces = [
            Piece(bone: GamstCast.Part.frame, pivot: .zero), Piece(bone: GamstCast.Part.front, pivot: GamstScooter.frontAxle),
            Piece(bone: GamstCast.Part.rear, pivot: GamstScooter.rearAxle),
        ]

        init() throws {
            let m = try #require(GamstScooter.loaded).model
            for t in stride(from: 0, to: m.indices.count - 2, by: 3) {
                let i = (0..<3).map { Int(m.indices[t + $0]) }
                let k = min(2, max(0, m.joints[i[0]][0]))
                let p = i.map { (m.positions[$0] - pieces[k].pivot) * GamstScooter.scale }
                var n = simd_cross(p[1] - p[0], p[2] - p[0])
                guard simd_length(n) > 1e-12 else { continue }
                n = simd_normalize(n)
                // Wound as the file has it; turned to agree with its normals.
                if simd_dot(n, m.normals[i[0]] + m.normals[i[1]] + m.normals[i[2]]) < 0 { n = -n }
                let lo = simd_min(p[0], simd_min(p[1], p[2])) / 0.01, hi = simd_max(p[0], simd_max(p[1], p[2])) / 0.01
                let f = pieces[k].faces.count
                pieces[k].faces.append((p[0], p[1], p[2], n))
                pieces[k].low = simd_min(pieces[k].low, simd_min(p[0], simd_min(p[1], p[2])))
                pieces[k].high = simd_max(pieces[k].high, simd_max(p[0], simd_max(p[1], p[2])))
                for x in Int32(lo.x.rounded(.down))...Int32(hi.x.rounded(.down)) {
                    for z in Int32(lo.z.rounded(.down))...Int32(hi.z.rounded(.down)) {
                        pieces[k].cells[SIMD2(x, z), default: []].append(f)
                    }
                }
            }
        }

        /// Where a line along a piece's up through `q` (its own space)
        /// meets it: the heights, and how far up each face met faces.
        static func crossings(_ piece: Piece, _ q: V) -> [(y: Float, up: Float)] {
            var out: [(Float, Float)] = []
            for f in piece.cells[SIMD2(Int32((q.x / 0.01).rounded(.down)), Int32((q.z / 0.01).rounded(.down)))] ?? [] {
                let (a, b, c, n) = piece.faces[f]
                let d = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
                guard abs(d) > 1e-14 else { continue }
                let u = ((b.z - c.z) * (q.x - c.x) + (c.x - b.x) * (q.z - c.z)) / d
                let v = ((c.z - a.z) * (q.x - c.x) + (a.x - c.x) * (q.z - c.z)) / d
                guard u >= 0, v >= 0, 1 - u - v >= 0 else { continue }
                out.append((u * a.y + v * b.y + (1 - u - v) * c.y, n.y))
            }
            return out
        }

        /// How far each point (his skeleton's space) is inside the scooter
        /// as `sk` has it, the deepest: in a piece, between a face under it
        /// that faces down and one over it that faces up, by the nearer.
        func deepest(_ points: [V], _ sk: Skeleton) -> Float {
            var most: Float = 0
            for piece in pieces {
                let o = sk.origin(piece.bone), back = simd_inverse(sk.basis(piece.bone))
                for p in points {
                    let q = back * (p - o)
                    guard all(q .> piece.low) && all(q .< piece.high) else { continue }
                    let x = Self.crossings(piece, q)
                    guard let over = x.filter({ $0.y > q.y }).min(by: { $0.y < $1.y }),
                        let under = x.filter({ $0.y <= q.y }).max(by: { $0.y < $1.y }),
                        over.up > 0.05, under.up < -0.05
                    else { continue }
                    most = max(most, min(over.y - q.y, q.y - under.y))
                }
            }
            return most
        }

        /// How high `p` (his skeleton's space) is over the top of the
        /// frame under it, if any of it is under it.
        func over(_ p: V, _ sk: Skeleton) -> Float? {
            let piece = pieces[0], o = sk.origin(piece.bone), basis = sk.basis(piece.bone)
            let q = simd_inverse(basis) * (p - o)
            guard let top = Self.crossings(piece, q).filter({ $0.y <= q.y + 1e-5 && $0.up > 0.3 }).map(\.y).max() else { return nil }
            return p.y - (o + basis * V(q.x, top, q.z)).y
        }
    }

    /// His shoes are bound toes down, the heel 1.1 to 1.5 cm over the ball.
    /// In every outfit, turned toes up by `GamstActs.flat` as the turns put
    /// a foot on the ground, heel and ball are both down to within 3 mm and
    /// the ankle is `GamstActs.ankle` over the lowest point to within 2.5 mm.
    @Test func hisShoesLieFlatWhereTheTurnsPutThem() throws {
        let rest = GamstRide.rest.skeleton
        let c = cos(GamstActs.flat), s = sin(GamstActs.flat)
        for outfit in GamstWardrobe.Outfit.allCases {
            let body = try #require(Skinned(outfit))
            for bone in [Bone.footL, .footR] {
                let o = rest.origin(bone), r = rest.turn(bone)
                let shoe = body.points([bone]).map { r.transpose * (body.world($0, rest, dressed: false) - o) }
                    .map { V($0.x * c - $0.y * s, $0.x * s + $0.y * c, $0.z) }
                let lowest = try #require(shoe.map(\.y).min())
                func low(_ x0: Float, _ x1: Float) -> Float { shoe.filter { $0.x >= x0 && $0.x < x1 }.map(\.y).min() ?? 9 }
                let heel = low(-0.06, -0.01) - lowest, ball = low(0.07, 0.12) - lowest
                #expect(heel < 0.003 && ball < 0.003, "\(outfit) \(bone): heel \(heel), ball \(ball) over the lowest")
                #expect(abs(-lowest - GamstActs.ankle) < 0.0025, "\(outfit) \(bone): ankle \(-lowest) over the ground")
            }
        }
    }

    /// The foot bar across the deck in front of the seat is where
    /// GamstScooter has it: the top of what faces up there either side of
    /// the deck, and how far out it goes, as the scooter stands upright
    /// under him.
    @Test func theFootBarIsWhereHisFeetRestOnIt() throws {
        let scooter = try Scooter()
        let sk = try Self.pose(.dismount, 0, 0)
        let frame = scooter.pieces[0], o = sk.origin(frame.bone), basis = sk.basis(frame.bone)
        #expect(abs(simd_length(basis.columns.0) - 1) < 0.001 && abs(simd_length(basis.columns.1) - 1) < 0.001)
        let bar = frame.faces.map { f in (points: [f.a, f.b, f.c].map { o + basis * $0 }, up: (basis * f.n).y) }.filter { f in
            let m = f.points.reduce(V.zero, +) / 3
            return f.up > 0.5 && m.x > 0.05 && m.x < 0.16 && m.y > 0.08 && m.y < 0.125 && abs(m.z) > 0.025
        }.flatMap(\.points)
        let top = try #require(bar.map(\.y).max()), low = try #require(bar.map(\.y).min())
        #expect(abs(top - GamstScooter.pegTop) < 0.003 && abs(low - GamstScooter.pegTop) < 0.003, "the bar's top \(low)…\(top)")
        let near = try #require(bar.map(\.z).max()), far = try #require(bar.map(\.z).min())
        #expect(abs(near - GamstScooter.pegReach) < 0.004 && abs(-far - GamstScooter.pegReach) < 0.004, "the bar out to \(far)…\(near)")
    }

    /// A moment of a turn as `footing` finds it: how far the deepest of his
    /// legs and body is into the scooter, and for each shoe its sole (its
    /// lowest point), how high that is over the scooter if any of it is
    /// under it, and the middle of the sole.
    struct Footing {
        let t: Float, depth: Float, sk: Skeleton
        let feet: [Bone: (sole: Float, gap: Float?, middle: V)]
    }

    /// Him in his riding clothes through a turn at those moments.
    static func footing(_ act: GamstActs.Act, _ heading: CGFloat, at times: [Float]) throws -> [Footing] {
        let body = try #require(Skinned(.riding))
        let scooter = try Scooter()
        let shoes = Dictionary(uniqueKeysWithValues: [Bone.footL, .footR].map { ($0, body.worlds(body.points([$0]))) })
        let him = body.worlds(body.points([.footL, .calfL, .thighL, .footR, .calfR, .thighR, .pelvis, .trunk]))
        return try times.map { t in
            let sk = try Self.pose(act, t, heading)
            #expect(GamstActs.scene(act, t).outfit == .riding)
            var feet: [Bone: (sole: Float, gap: Float?, middle: V)] = [:]
            for (bone, placed) in shoes {
                let shoe = placed(sk)
                let sole = shoe.map(\.y).min()!
                let low = shoe.filter { $0.y < sole + 0.012 }
                feet[bone] = (sole, low.compactMap { scooter.over($0, sk) }.min(), low.reduce(V.zero, +) / Float(low.count))
            }
            return Footing(t: t, depth: scooter.deepest(him(sk), sk), sk: sk, feet: feet)
        }
    }

    /// Where a shoe stands still from one moment to the next (its sole and
    /// its middle move under 1 mm) more than 3 mm off both the floor and the
    /// scooter under it.
    static func standingOnNothing(_ frames: [Footing]) -> [String] {
        var out: [String] = []
        for (a, b) in zip(frames, frames.dropFirst()) {
            for (bone, foot) in b.feet {
                let before = a.feet[bone]!
                guard simd_distance(before.middle, foot.middle) < 0.001, abs(before.sole - foot.sole) < 0.001 else { continue }
                if min(abs(foot.sole), foot.gap.map(abs) ?? 9) >= 0.003 {
                    out.append("\(b.t): \(bone) \(foot.sole) over the floor, \(foot.gap.map { "\($0)" } ?? "-") over the scooter")
                }
            }
        }
        return out
    }

    /// Off the scooter and back on, both ways, every 1/30 s (every 1/10 s
    /// while he stands, stretches and asks the way between): no part of his
    /// legs or body more than 6 mm into it; every foot that stands still
    /// stands on the ground or on the frame under it, to within 3 mm;
    /// riding, before and after, both feet are on the foot bar either side
    /// of the deck; and getting off, the near foot is down by 0.64 s (19
    /// frames) while the other is still on the bar.
    @Test func offTheScooterAndBackOnHisFeetStandOnTheGroundOrTheBarAndNeverInIt() throws {
        let act = GamstActs.Act.dismount
        let off: [Float] = (0...45).map { Float($0) / 30 }
        let between: [Float] = (16...47).map { Float($0) / 10 }
        let on: [Float] = (144...Int(act.script.length * 30)).map { Float($0) / 30 }
        for (way, heading) in Self.ways {
            // The script's near foot is his left, mirrored with everything
            // else when the viewer is on his other side.
            let near: Bone = heading == 0 ? .footL : .footR, far: Bone = heading == 0 ? .footR : .footL
            let frames = try Self.footing(act, heading, at: off + between + on)
            for f in [frames.first!, frames.last!] {
                for (bone, foot) in f.feet {
                    let across = simd_inverse(f.sk.basis(GamstCast.Part.frame)) * (foot.middle - f.sk.origin(GamstCast.Part.frame))
                    #expect(foot.gap.map { abs($0) < 0.003 } ?? false && abs(across.z) > 0.04,
                            "\(way) \(f.t): riding, \(bone) \(foot.gap.map { "\($0)" } ?? "-") over the scooter, \(across.z) across")
                }
            }
            let down = try #require(frames.first { $0.t == Float(19) / 30 })
            #expect(abs(down.feet[near]!.sole) < 0.003, "\(way): the near foot is not down by \(down.t) s")
            #expect(down.feet[far]!.gap.map { abs($0) < 0.003 } ?? false, "\(way): the far foot is off the bar at \(down.t)")
            #expect(Self.standingOnNothing(frames).isEmpty, "\(way): \(Self.standingOnNothing(frames))")
            let deepest = try #require(frames.max { $0.depth < $1.depth })
            #expect(deepest.depth < 0.006, "\(way): \(deepest.depth) into the scooter at \(deepest.t)")
        }
    }

    /// Thrown over the bars, face down and up again, both ways, every 1/30 s
    /// to standing (every 1/10 s after): no shoe more than 5 mm into the
    /// floor; nothing of his legs or body more than 3 cm into the scooter as
    /// it throws him (his shins brush its seat and bars on the way over),
    /// and from 0.75 s, coming down beside it as it falls the other way and
    /// lying there, no more than 6 mm; and no foot standing still on
    /// nothing.
    @Test func overTheBarsHeComesDownBesideTheScooterNotThroughIt() throws {
        let act = GamstActs.Act.crash
        let fall: [Float] = (0...108).map { Float($0) / 30 }
        let after: [Float] = (37...Int(act.script.length * 10)).map { Float($0) / 10 }
        for (way, heading) in Self.ways {
            let frames = try Self.footing(act, heading, at: fall + after)
            let lowest = try #require(frames.flatMap { f in f.feet.values.map { (f.t, $0.sole) } }.min { $0.1 < $1.1 })
            #expect(lowest.1 > -0.005, "\(way): a shoe \(-lowest.1) into the floor at \(lowest.0)")
            let over = try #require(frames.filter { $0.t < 0.75 }.max { $0.depth < $1.depth })
            #expect(over.depth < 0.03, "\(way): \(over.depth) into the scooter at \(over.t)")
            let down = try #require(frames.filter { $0.t >= 0.75 }.max { $0.depth < $1.depth })
            #expect(down.depth < 0.006, "\(way): \(down.depth) into the scooter at \(down.t)")
            #expect(Self.standingOnNothing(frames).isEmpty, "\(way): \(Self.standingOnNothing(frames))")
        }
    }

    /// Turned round to face the viewer, his limbs keep their own fronts
    /// (`GamstActs.apply`), so his thighs lie alike on the cushion.
    @Test func hisThighsLieAlikeInTheChair() throws {
        let body = try #require(Skinned(.korea))
        let left = body.points([.thighL]), right = body.points([.thighR])
        for (way, heading) in Self.ways {
            for t: Float in [6.03, 9.6] {
                let sk = try Self.pose(.shotgun, t, heading)
                let a = left.map { body.world($0, sk).y }.min()!, b = right.map { body.world($0, sk).y }.min()!
                #expect(abs(a - b) < 0.008, "\(way) \(t): thighs at \(a) and \(b)")
            }
        }
    }
}
