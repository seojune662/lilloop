import CoreGraphics

/// The owl's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Owl.swift. See Antics.swift.
extension Repertoire {
    static let owl = Repertoire(
        [
            Antic(
                "leafListen", title: "낙엽 아래 벌레 소리를 듣는 중", seconds: 7.0...8.0, room: 1.4, headroom: 1.1, energy: 0.1...1),
            Antic("swivel", title: "고개를 뒤로 돌려 보는 중", seconds: 6.7...7.2, weight: 1.3),
            Antic("gauge", title: "고개를 움직여 거리를 재는 중", seconds: 6.7...7.2, facesViewer: true),
            Antic("tilt", title: "고개를 기울여 빤히 보는 중", seconds: 5.8...6.4, weight: 1.2, facesViewer: true),
            Antic("wink", title: "한쪽 눈씩 천천히 감는 중", seconds: 4.6...5.0, weight: 0.7, facesViewer: true),
            // Twice as wide as it is, and fresh enough to bother.
            Antic(
                "fluff", title: "깃털을 부풀렸다 터는 중", seconds: 5.0...5.6, room: 0.9, headroom: 1.3, energy: 0.55...1),
            // The marks of the call go most of a body length ahead.
            Antic("hoot", title: "부엉부엉 우는 중", seconds: 4.4...5.0, room: 0.8, headroom: 1.2),
            // The pellet lands and rolls on the ground ahead of it.
            Antic("pellet", title: "펠릿을 토해 내는 중", seconds: 5.8...6.2, weight: 0.7, room: 1.4),
            Antic(
                "doze", title: "한쪽 눈을 뜬 채 조는 중", seconds: 7.0...7.6, weight: 1.5, room: 0.7, headroom: 1.5,
                energy: 0...0.45),
            Antic(
                "threat", title: "날개를 펼쳐 위협하는 중", seconds: 4.4...4.8, occasion: .poked, facesViewer: true,
                room: 1.4, headroom: 1.4),
            Antic("branch", title: "나뭇가지인 척하는 중", seconds: 4.9...5.3, occasion: .poked, headroom: 1.35),
        ], eagerness: 0.5, lull: 9...18, answers: 0.8)
}
