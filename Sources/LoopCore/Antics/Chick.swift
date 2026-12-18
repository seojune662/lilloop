import CoreGraphics

/// The chick's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Chick.swift. See Antics.swift.
extension Repertoire {
    static let chick = Repertoire(
        [
            Antic(
                "shellHelmet", title: "빈 알껍데기를 뒤집어쓰고 빼꼼 보는 중", seconds: 4.4...5.2, occasion: .poked, room: 1.1,
                headroom: 1.0, energy: 0...1),
            Antic("wormTug", title: "지렁이를 잡아당겼다 놓치는 중", seconds: 6.2...7.0, room: 1.2, headroom: 1.0, energy: 0.3...1),
            Antic(
                "eggshell", title: "빈 알껍데기를 발로 흔드는 중", seconds: 5.6...6.4, room: 1.1, headroom: 1.0, energy: 0.15...1),
            // Crumbs drop in from half a body height and lie within a step ahead.
            Antic("peck", title: "모이를 하나씩 쪼아 먹는 중", seconds: 4.5...5.4, weight: 1.3, room: 0.9, headroom: 0.9),
            // A hand's breadth off the ground, wings above the head.
            Antic(
                "flap", title: "날아 보려고 날갯짓하는 중", seconds: 4.3...4.9, room: 0.8, headroom: 1.1,
                energy: 0.55...1),
            Antic(
                "cheep", title: "고개를 들고 삐약삐약 우는 중", seconds: 3.8...4.2, facesViewer: true, room: 0.7,
                headroom: 0.95),
            Antic("dandelion", title: "민들레 씨앗을 후 불어 날리는 중", seconds: 4.8...5.6,
                  occasion: .poked, room: 1.3, headroom: 1.15, energy: 0...1),
            Antic("leafNest", title: "낙엽 이불에 몸을 포개고 쉬는 중", seconds: 6.5...7.8,
                  weight: 1.5, room: 0.85, headroom: 0.95, energy: 0...0.45),
        ], eagerness: 0.7, lull: 6...12, answers: 0.8)
}
