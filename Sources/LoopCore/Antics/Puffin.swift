import CoreGraphics

/// The puffin's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Puffin.swift. See Antics.swift.
extension Repertoire {
    static let puffin = Repertoire(
        [
            Antic(
                "fishOffer", title: "물고기를 내밀어 인사하는 중", seconds: 4.2...5.0, occasion: .poked, room: 1.3, headroom: 1.05,
                energy: 0...1),
            Antic(
                "billClean", title: "바닷돌에 부리를 천천히 닦는 중", seconds: 6.6...7.8, room: 1.2, headroom: 1.05, energy: 0...0.45
            ),
            Antic(
                "sandEels", title: "부리에 작은 물고기를 모으는 중", seconds: 6.4...7.0, room: 1.5, headroom: 1.05, energy: 0.3...1),
            Antic("burrow", title: "마른 풀로 둥지를 다듬는 중", seconds: 6.6...7.4, room: 1.5, headroom: 1.05, energy: 0.15...1),
            Antic("beakDrum", title: "속 빈 유목을 부리로 두드려 답하는 중", seconds: 4.5...5.2,
                  occasion: .poked, room: 1.1, headroom: 1.15, energy: 0...1),
            Antic("seaShell", title: "나선 조개껍데기를 굴려 살펴보는 중", seconds: 5.8...6.6,
                  room: 1.2, headroom: 1.1, energy: 0.15...1),
            Antic("windTest", title: "해초 바람깃을 세우고 바닷바람을 재는 중", seconds: 5.6...6.5,
                  facesViewer: true, room: 1.3, headroom: 1.2, energy: 0.3...1),
            // From the cast sandbox. Up half a body length on a blur of wings,
            // down onto its face, and up again as if nothing had happened.
            Antic(
                "crash", title: "날아올랐다가 고꾸라지는 중", seconds: 5.9...6.5, weight: 1.2, room: 1.6, headroom: 1.4,
                energy: 0.45...1),
            Antic(
                "billing", title: "화면에 부리를 비비는 중", seconds: 3.4...4.2, weight: 0.9, facesViewer: true, room: 0.9,
                headroom: 1.05),
            // The feather it pulls out floats down ahead of it.
            Antic("preen", title: "가슴 깃털을 다듬는 중", seconds: 5.0...5.6, weight: 1, room: 1.1, headroom: 1.05),
            // The tired one: a yawn, the head round onto its back.
            Antic(
                "nap", title: "하품하고 부리를 묻고 조는 중", seconds: 8.0...10.0, weight: 2, room: 0.9, headroom: 1.05,
                energy: 0...0.45),
            Antic("stamp", title: "제자리에서 발을 구르는 중", seconds: 3.4...4.4, weight: 1, room: 1.0, headroom: 1.05),
            Antic("gape", title: "부리를 크게 벌려 흔드는 중", seconds: 3.2...3.9, weight: 1, room: 1.15, headroom: 1.05),
            // The fresh one: the wings go a little above the head.
            Antic(
                "whirr", title: "날개를 빠르게 퍼덕이는 중", seconds: 3.0...3.8, weight: 1, room: 1.1, headroom: 1.1,
                energy: 0.5...1),
            Antic(
                "startle", title: "깜짝 놀라 퍼덕이는 중", seconds: 1.9...2.3, weight: 1.2, occasion: .poked, room: 1.1,
                headroom: 1.1, energy: 0...1),
            Antic(
                "stare", title: "서글픈 눈으로 바라보는 중", seconds: 3.6...4.6, weight: 1, occasion: .poked,
                facesViewer: true, room: 0.9, headroom: 1.05, energy: 0...1),
        ], eagerness: 0.7, lull: 6...12, answers: 0.8)
}
