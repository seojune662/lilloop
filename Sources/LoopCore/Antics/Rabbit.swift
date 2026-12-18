import CoreGraphics

/// The rabbit's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Rabbit.swift. See Antics.swift.
extension Repertoire {
    static let rabbit = Repertoire(
        [
            Antic(
                "grassNest", title: "풀을 물어 작은 둥지를 엮는 중", seconds: 6.8...7.8, room: 1.4, headroom: 1.1, energy: 0.1...0.9
            ),
            // Up on its hind legs, ears to about one body height.
            Antic("periscope", title: "뒷발로 서서 주위를 살피는 중", seconds: 4.2...5.6, weight: 1.2, room: 0.7, headroom: 1.1),
            // Two leaps, the second 0.6 of a body height and right round.
            Antic(
                "binky", title: "신이 나서 뛰어오르는 중", seconds: 2.25...2.45, weight: 1.1, room: 1.1, headroom: 1.5,
                energy: 0.5...1),
            Antic("wash", title: "앞발로 얼굴과 귀를 닦는 중", seconds: 5.6...7.0, room: 0.7, headroom: 1.0),
            Antic("carrot", title: "당근을 갉아 먹는 중", seconds: 6.4...7.6, room: 0.8, headroom: 1.0),
            Antic(
                "yawn", title: "하품하고 웅크려 조는 중", seconds: 7.5...9.5, weight: 1.4, room: 0.9, headroom: 0.95,
                energy: 0...0.45),
            Antic("thump", title: "뒷발로 바닥을 구르는 중", seconds: 2.5...3.0, occasion: .poked, room: 0.8, headroom: 1.1),
            Antic("flop", title: "옆으로 털썩 드러눕는 중", seconds: 5.2...6.8, room: 1.0, headroom: 0.95, energy: 0...0.8),
            Antic(
                "nudge", title: "코를 벌름거리며 살피는 중", seconds: 2.6...3.2, occasion: .poked, facesViewer: true, room: 0.7,
                headroom: 1.05),
            // Rude: its back to whoever poked it, and earth kicked at them.
            Antic(
                "flick", title: "등을 돌리고 뒷발질하는 중", seconds: 3.3...3.7, weight: 0.8, occasion: .poked, facesViewer: true,
                room: 0.9, headroom: 1.1, cheeky: true),
        ], eagerness: 0.65, lull: 6...13, answers: 0.75)
}
