import CoreGraphics

/// The tuxedo cat's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Tuxedo.swift. See Antics.swift.
extension Repertoire {
    static let tuxedo = Repertoire(
        [
            Antic("box", title: "상자 뚜껑을 열고 앞발을 넣는 중", seconds: 7.0...8.0, room: 1.9, headroom: 1.1, energy: 0.15...1),
            // Sat up on its haunches, facing the viewer, the head about one body height up.
            Antic(
                "groom", title: "앞가슴 털을 고르는 중", seconds: 5.8...6.6, weight: 1.2, facesViewer: true, room: 0.7,
                headroom: 1.25),
            Antic("nod", title: "앉은 채로 조는 중", seconds: 6.6...7.6, weight: 1.6, room: 0.8, energy: 0...0.45),
            Antic("zoomies", title: "제자리에서 마구 달리는 중", seconds: 3.7...4.3, room: 1.2, energy: 0.6...1),
            Antic("chatter", title: "보이지 않는 새를 노려보는 중", seconds: 4.7...5.4, room: 0.9),
            Antic("bow", title: "정중하게 인사하는 중", seconds: 3.9...4.5, weight: 1.2, room: 1.1),
            // Up on its hind legs at the end, forepaws out.
            Antic(
                "softshoe", title: "앞발로 스텝을 밟는 중", seconds: 4.8...5.4, room: 1.0, headroom: 1.3,
                energy: 0.5...1),
            // Half a body height off the ground, the tail straight up above that.
            Antic(
                "startle", title: "놀라서 뛰어오르는 중", seconds: 2.5...2.9, occasion: .poked, room: 0.9,
                headroom: 1.6),
            Antic("huff", title: "등을 돌리고 꼬리를 치는 중", seconds: 3.9...4.5, occasion: .poked, room: 0.9),
            // Sideways hops, there and back, the tail straight up.
            Antic(
                "crab", title: "등을 세우고 옆으로 뛰는 중", seconds: 3.3...3.7, occasion: .poked, room: 1.3,
                headroom: 1.4),
        ], eagerness: 0.65, lull: 6...13, answers: 0.8)
}
