import CoreGraphics

/// The player's own character's turns, at each time of its life: what it
/// does with a moment to itself, and how often. How each one looks is in
/// Artwork/Cast/Original.swift. See Antics.swift.
extension Repertoire {
    static func original(_ stage: Stage) -> Repertoire {
        let small = stage == .baby || stage == .toddler
        let tall: CGFloat = stage == .baby ? 0.88 : 1.15
        let games = [
            Antic(
                "greeting", title: "손을 흔들며 인사하는 중", seconds: 3.2...4.2, occasion: .poked,
                facesViewer: true, room: 1, headroom: tall, energy: 0...1),
            Antic(
                "sleepyEyes", title: "눈을 비비며 꾸벅꾸벅 조는 중", seconds: 4.9...6.3,
                room: 1, headroom: tall, energy: 0...0.45),
            Antic(
                "bubbles", title: "비눗방울을 손끝으로 터뜨리는 중", seconds: 5.7...6.6,
                room: 1.6, headroom: tall + 0.12, energy: 0.25...1),
            Antic(
                "pinwheel", title: "바람개비를 빙글빙글 돌리는 중", seconds: 5.1...6.4,
                room: 1.5, headroom: tall + 0.1, energy: 0.1...1),
            small
                ? Antic("toyCar", title: "장난감 자동차를 굴리는 중", seconds: 5.6...6.8, room: 1.7, headroom: tall)
                : Antic(
                    "glider", title: "종이비행기를 날려 받는 중", seconds: 5.1...6.1,
                    room: 2.1, headroom: 1.45, energy: 0.35...1),
        ]
        return switch stage {
        case .baby:
            Repertoire(
                [
                    Antic(
                        "peekaboo", title: "한 손으로 얼굴을 가렸다 빼꼼 보는 중", seconds: 3.8...4.6, occasion: .poked, room: 1.0,
                        headroom: 0.85, energy: 0...1),
                    Antic(
                        "rattle", title: "딸랑이를 손으로 굴리는 중", seconds: 5.4...6.4,
                        room: 1.1, headroom: 0.85, energy: 0.1...1),
                ] + games)
        case .toddler:
            Repertoire(
                [
                    Antic(
                        "blockHug", title: "블록을 품에 꼭 안고 지키는 중", seconds: 5.0...5.8, occasion: .poked, room: 1.2,
                        headroom: 1.15, energy: 0...1),
                    Antic(
                        "blocks", title: "블록을 차곡차곡 쌓는 중", seconds: 6.6...7.4,
                        room: 1.2, headroom: 1.15, energy: 0.15...1),
                ] + games)
        case .child, .teen, .adult, .midlife, .senior:
            Repertoire(
                [
                    Antic(
                        "pageMark", title: "책갈피를 꽂고 수첩을 덮는 중", seconds: 5.0...5.8, occasion: .poked, room: 1.0,
                        headroom: 1.15, energy: 0...1),
                    Antic(
                        "sketch", title: "수첩에 작은 그림을 그리는 중", seconds: 6.4...7.6,
                        room: 0.9, headroom: 1.15, energy: 0...0.85),
                ] + games)
        }
    }
}
