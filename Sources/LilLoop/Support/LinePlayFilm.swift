#if DEBUG
import AppKit
import LoopCore
import LoopArt

/// A repeatable preview from the real Store layers. No screen capture,
/// player profile, or external windows are involved.
@MainActor enum LinePlayFilm {
    private struct Scene {
        let actor: DesktopActor
        let course: Course
        let command: PlayRequest
        let caption: String
        let duration: Double
        let close: Bool

        init(
            _ actor: DesktopActor, _ course: Course, _ command: PlayRequest, _ caption: String,
            _ duration: Double, close: Bool = false
        ) {
            self.actor = actor
            self.course = course
            self.command = command
            self.caption = caption
            self.duration = duration
            self.close = close
        }

        var kit: SportsKit {
            var result = SportsKit()
            if actor == .football {
                result.teamID = command == .bank ? "nfl-buf" : "nfl-kc"
                result.number = command == .bank ? 17 : 28
                result.away = command == .toss
                result.tone = command == .bank ? .deep : .warm
            } else if actor == .soccer {
                result.teamID = command == .bank ? "soccer-kor" : "soccer-arg"
                result.number = command == .bank ? 7 : 19
                result.tone = command == .bank ? .warm : .brown
                result.hair = command == .bank ? .tied : .curls
            }
            return result
        }
    }

    private static let scenes = [
        Scene(.football, .track, .bank, "버펄로 빌스  #17   ·   벽에 튕겨 두 손으로 받기", 2.30, close: true),
        Scene(.football, .track, .toss, "캔자스시티 치프스  #28   ·   멀리 던지고 주워 오기", 4.52, close: true),
        Scene(.soccer, .track, .turn("keepups"), "아르헨티나  #19   ·   양발 리프팅", 3.6, close: true),
        Scene(.soccer, .track, .bank, "대한민국  #7   ·   벽 패스와 발바닥 트래핑", 2.38, close: true),
        Scene(.firefighter, .desk, .pole, "폴에 매달려 올라간 뒤 미끄러져 내려오기", 7.12, close: true),
        Scene(.corgi, .woods, .toss, "테니스공 물어 오기", 5.32, close: true),
        Scene(.tabby, .desk, .bank, "실뭉치를 튕겨 앞발로 붙잡기", 4.48, close: true),
        Scene(.mallard, .woods, .toss, "굴러가는 모이를 따라가서 쪼기", 4.36, close: true),
        Scene(.puffin, .harbor, .turn("fishOffer"), "물고기를 건네며 인사하기", 4.8, close: true),
        Scene(.silk, .harbor, .swing, "줄을 타고 건너기", 2.4, close: true),
        Scene(.jet, .snow, .boost, "추진 비행", 2.56, close: true),
    ]

    typealias Selection = (actor: DesktopActor, action: String, caption: String, progress: CGFloat)
    private static let highlights: [(DesktopActor, String, CGFloat)] = [
        (.football, "spin", 0.53), (.soccer, "keepups", 0.35),
        (.silk, "inversion", 0.54), (.jet, "hover", 0.53),
        (.firefighter, "rescue", 0.58), (.astronaut, "sample", 0.56),
        (.knight, "whetstone", 0.54), (.ninja, "fanGuard", 0.49),
        (.tabby, "yarn", 0.55), (.tuxedo, "box", 0.46),
        (.siamese, "serviceBell", 0.42), (.corgi, "slipperGuard", 0.52),
        (.fox, "cache", 0.48), (.rabbit, "carrot", 0.51),
        (.panda, "bamboo", 0.57), (.raccoon, "rinse", 0.48),
        (.penguin, "guardEgg", 0.53), (.puffin, "sandEels", 0.66),
        (.mallard, "reedNest", 0.5), (.chick, "shellHelmet", 0.55),
        (.owl, "leafListen", 0.48), (.parrot, "perchBell", 0.58),
        (.robot, "service", 0.59), (.original, "toyCar", 0.46),
    ]
    static let selections: [Selection] = highlights.map { actor, name, progress in
        guard let title = TrickLabels.title(actor, name: name) else {
            preconditionFailure("Missing caption for \(actor).\(name)")
        }
        return (actor, name, title, progress)
    }

    /// Rehearse each selection with the same controls as the Store. A
    /// missing turn or a character without a sample is a broken catalog.
    static func tricks(to url: URL) throws {
        precondition(Set(selections.map { $0.0 }) == Set(DesktopActor.released))
        let width = 1920, height = 2376
        let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        c.setFillColor(CGColor(srgbRed: 0.927, green: 0.947, blue: 0.964, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.interpolationQuality = .high
        let dark = 0x13253b
        FreePlayFilm.label("LIL LOOP", 65, 2294, 34, .heavy, 0x147268)
        FreePlayFilm.label("캐릭터 24종의 개인기", 263, 2294, 53, .bold, dark)
        FreePlayFilm.label("스토어   ›   자유롭게   ›   개인기", 1856, 2294, 29, .medium, 0x475d77, align: 1)
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 1240, height: 760), height: 100)
        let land = Terrain(yard: yard, maps: [])
        for (index, pick) in selections.enumerated() {
            try autoreleasepool {
                let (actor, name, title, progress) = pick
                let age: Stage = actor == .original ? .baby : .adult
                var s = PlaySimulation(in: land, from: yard.ground(at: 600), actor: actor, stage: age, seed: 13)
                s.isPlayful = true; s.isCurious = true
                guard s.play(.turn(name)) else { throw CocoaError(.coderInvalidValue) }
                for _ in 0..<360 {
                    s.advance(by: 1 / 30.0)
                    if let turn = s.motion.act, turn.progress >= progress { break }
                }
                let kit = actor == .football ? scenes[0].kit : actor == .soccer ? scenes[3].kit : SportsKit()
                guard s.motion.act?.name == name,
                    let fig = Kinetic.shared.draw(s.motion, actor: actor, stage: age, pixels: 428, kit: kit)
                else { throw CocoaError(.coderInvalidValue) }
                let box = CGRect(x: 64 + (index % 4) * 453, y: 60 + (5 - index / 4) * 362, width: 433, height: 342)
                c.setFillColor(CGColor(gray: 1, alpha: 1))
                c.addPath(CGPath(roundedRect: box, cornerWidth: 22, cornerHeight: 22, transform: nil))
                c.fillPath()
                let k = min(335, 366 / fig.rect.width, 214 / fig.rect.height)
                let w = k * fig.rect.width, h = k * fig.rect.height
                let rect = CGRect(x: box.midX - w / 2, y: box.midY + 40 - h / 2, width: w, height: h)
                c.saveGState()
                c.setShadow(offset: CGSize(width: 0, height: -3), blur: 6, color: CGColor(gray: 0, alpha: 0.2))
                c.draw(fig.image, in: rect)
                c.restoreGState()
                FreePlayFilm.label(actor.title, box.midX, box.minY + 69, 32, .bold, dark, align: 0.5)
                FreePlayFilm.label(title, box.midX, box.minY + 31, 25, .medium, 0x47617d, align: 0.5)
            }
        }
        let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
        try rep.representation(using: .png, properties: [:])!.write(to: url, options: .atomic)
        print("Rendered", url.path)
    }

    /// Put home and away side by side, with a fixed player and number.
    /// This makes missing trim, a stale texture and flipped digits visible.
    static func uniforms(to url: URL) throws {
        let w = 2048, h = 1824
        let c = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        c.setFillColor(CGColor(srgbRed: 0.932, green: 0.945, blue: 0.958, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.interpolationQuality = .high
        let dark = 0x13253b
        for actor in [DesktopActor.football, .soccer] {
            let football = actor == .football
            let teams = SportsTeam.all(for: actor)
            let columns = football ? 8 : 5
            let unit = CGFloat(w - 96) / CGFloat(columns)
            let y: CGFloat = football ? 1752 : 630
            let title = football ? "미식축구    NFL" : "축구    국가대표"
            FreePlayFilm.label(title, 56, y, 43, .bold, dark)
            FreePlayFilm.label("\(teams.count)개 팀     ·     왼쪽 홈      오른쪽 원정", 1990, y, 27, .medium, 0x475d77, align: 1)
            for (index, team) in teams.enumerated() {
                try autoreleasepool {
                    let row = index / columns, col = index % columns
                    let box = CGRect(
                        x: 56 + CGFloat(col) * unit, y: y - 300 - 253 * CGFloat(row),
                        width: unit - 16, height: 237)
                    c.setFillColor(CGColor(gray: 1, alpha: 1))
                    c.addPath(CGPath(roundedRect: box, cornerWidth: 20, cornerHeight: 20, transform: nil))
                    c.fillPath()
                    FreePlayFilm.label(
                        team.title, box.midX, box.minY + 26, football ? 19 : 23, .semibold, dark, align: 0.5)
                    for road in [false, true] {
                        var kit = SportsKit()
                        kit.teamID = team.id
                        kit.number = football ? 27 : 8
                        kit.tone = football ? .brown : .warm
                        kit.hair = .curls
                        kit.away = road
                        var m = LiveMotion()
                        m.heading = road ? -1.34 : 1.34
                        m.stride = road ? 0.11 : 0.61
                        m.pace = 0.58
                        m.speed = 0.75
                        let x = box.midX + (road ? 1 : -1) * (football ? 52 : 69)
                        guard let figure = Kinetic.shared.draw(m, actor: actor, pixels: 370, kit: kit) else {
                            throw CocoaError(.coderInvalidValue)
                        }
                        let rect = figure.rect
                        let k = min(172, 178 / rect.height, (football ? 103 : 134) / rect.width)
                        c.saveGState()
                        c.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: CGColor(gray: 0, alpha: 0.17))
                        c.draw(
                            figure.image,
                            in: CGRect(
                                x: x - k * rect.width / 2, y: box.minY + 47, width: k * rect.width,
                                height: k * rect.height))
                        c.restoreGState()
                    }
                }
            }
        }
        let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
        try rep.representation(using: .png, properties: [:])!.write(to: url, options: .atomic)
        print("Rendered", url.path)
    }

    private static func label(_ title: String, _ caption: String, at i: Int, of frames: Int, in c: CGContext) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        FreePlayFilm.label(title, 44, 60, 36, .bold, 0xffffff)
        FreePlayFilm.label(caption, 345, 60, 31, .medium, 0xe7eff9)
        FreePlayFilm.label("LIL LOOP", 1476, 60, 27, .heavy, 0x9ec3d7, align: 1)
        NSGraphicsContext.restoreGraphicsState()
        c.setFillColor(CGColor(srgbRed: 0.95, green: 0.56, blue: 0.22, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: 1520 * (i + 1) / frames, height: 5))
    }

    /// Compare the same pole at the same scale and playback speed. Crop
    /// each stage around its divider, preserving its live costume and prop.
    private static func compareClimbs(_ movie: ReviewMovie, rate: Int) throws {
        let shots: [(DesktopActor, Course)] = [(.football, .track), (.tabby, .desk), (.soccer, .harbor)]
        let windows = shots.map { actor, course -> PracticeStage in
            let stage = PracticeStage(frame: CGRect(x: 0, y: 0, width: 1520, height: 584))
            var kit = SportsKit()
            if actor == .football {
                kit.teamID = "nfl-mia"
                kit.number = 23
                kit.tone = .deep
            } else if actor == .soccer {
                kit.teamID = "soccer-bra"
                kit.number = 10
                kit.tone = .brown
                kit.hair = .curls
            }
            stage.update(
                PracticeView(
                    course: course, run: course.run()!, actor: actor,
                    stage: .adult, look: .first, live: true, close: false, playing: false,
                    time: 0, reset: 0, kit: kit
                ) { _, _ in })
            // Show the arm that cradles the football from the outside.
            let right = actor != .football
            stage.showForInspection(at: 0, from: CGPoint(x: right ? 418 : 469, y: Course.start.y), right: right)
            return stage
        }
        defer { for stage in windows { stage.stop() } }
        let c = movie.context
        let frames = Int((4.12 * Double(rate)).rounded())
        let edges: [CGFloat] = [0, 506, 1014, 1520]
        for i in 0..<frames {
            try autoreleasepool {
                c.setFillColor(CGColor(srgbRed: 0.048, green: 0.09, blue: 0.15, alpha: 1))
                c.fill(CGRect(x: 0, y: 0, width: 1520, height: 704))
                for (id, stage) in windows.enumerated() {
                    stage.inspectStep(1 / Double(rate), command: i == rate / 6 ? .pole : nil)
                    guard let line = stage.inspectionState?.world.poles.first?.rect else {
                        throw CocoaError(.coderInvalidValue)
                    }
                    let x = edges[id] + (id == 0 ? 0 : 2), end = edges[id + 1] - (id == 2 ? 0 : 2)
                    let centre = (x + end) / 2
                    c.saveGState()
                    c.clip(to: CGRect(x: x, y: 120, width: end - x, height: 584))
                    let pole = (line.midX - stage.cameraRect.minX) * stage.bounds.width / stage.cameraRect.width
                    let offset: CGFloat = shots[id].0 == .football ? -44 : 44
                    c.translateBy(x: (centre + offset - pole).rounded(), y: 120)
                    stage.layer?.render(in: c)
                    c.restoreGState()
                }
                label("폴 타기", "공을 팔에 끼고   ·   네 발로 짚고   ·   공을 양발로 잡고", at: i, of: frames, in: c)
                try movie.writeFrame()
            }
        }
        for stage in windows {
            guard let s = stage.inspectionState, s.rides == 1, !s.isOnPole else {
                throw CocoaError(.coderInvalidValue)
            }
            print("Pole comparison", s.actor, s.rides, s.intent)
        }
    }

    static func record(to url: URL) throws {
        let rate = 60
        let w = 1520, h = 704
        let movie = try ReviewMovie(url: url, width: w, height: h, rate: rate)
        let context = movie.context
        let stage = PracticeStage(frame: CGRect(x: 0, y: 0, width: w, height: h - 120))
        defer { stage.stop() }
        for (index, scene) in scenes.enumerated() {
            let view = PracticeView(
                course: scene.course, run: scene.course.run()!, actor: scene.actor,
                stage: .adult, look: .first, live: true, close: scene.close, playing: false, time: 0,
                reset: index, kit: scene.kit
            ) { _, _ in }
            stage.update(view)
            stage.showForInspection(at: 0)
            // A fast pass can hit a one-point wall between display frames.
            // Show both athletic rebounds at half speed, one physics step
            // per frame, with no interpolation of the ball or limbs.
            let slow = scene.actor.playsBall && scene.command == .bank
            let interval = slow ? PlaySimulation.step : 1 / Double(rate)
            let frames = Int((scene.duration / interval).rounded())
            let cue = Int((1 / (6 * interval)).rounded())
            let caption = slow ? scene.caption + "   ·   0.5배속" : scene.caption
            var closest = CGFloat.infinity
            var prior = ""
            for i in 0..<frames {
                try autoreleasepool {
                    stage.inspectStep(interval, command: i == cue ? scene.command : nil)
                    if let state = stage.inspectionState {
                        if slow, let ball = state.looseBall, let pole = state.world.poles.first?.rect,
                            (pole.minY...pole.maxY).contains(ball.center.y)
                        {
                            let gap = abs(ball.center.x - pole.midX) - pole.width / 2 - ball.radius
                            closest = min(closest, abs(gap))
                        }
                        let status = state.trickTitle ?? state.antic?.title ?? state.intent.rawValue
                        if prior != status {
                            print(
                                scene.actor, i, status, Int(state.foot.x), Int(state.foot.y), state.banks, state.returns
                            )
                            prior = status
                        }
                    }
                    context.saveGState()
                    context.setFillColor(CGColor(srgbRed: 0.048, green: 0.09, blue: 0.15, alpha: 1))
                    context.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    context.translateBy(x: 0, y: 120)
                    stage.layer?.render(in: context)
                    context.restoreGState()
                    label(scene.actor.title, caption, at: i, of: frames, in: context)
                    try movie.writeFrame()
                }
            }
            if slow {
                print("Closest filmed contact", scene.actor, closest)
                guard closest < 0.01, let result = stage.inspectionState, result.banks == 1, result.returns == 1 else {
                    throw CocoaError(.coderInvalidValue)
                }
            }
            if scene.actor == .firefighter { try compareClimbs(movie, rate: rate) }
        }
        try movie.finish()
    }
}
#endif
