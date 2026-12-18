import CoreGraphics

/// The penguin's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Penguin.swift. See Antics.swift.
extension Repertoire {
    static let penguin = Repertoire(
        [
            Antic(
                "guardEgg", title: "알을 발등에 올리고 날개로 감싸는 중", seconds: 4.8...5.6, occasion: .poked, room: 1.0,
                headroom: 1.15, energy: 0...1),
            Antic(
                "warmFeet", title: "한 발을 품고 부리를 깃털에 묻는 중", seconds: 7.0...8.4, room: 0.9, headroom: 1.1,
                energy: 0...0.45),
            Antic("pebble", title: "둥지에 예쁜 조약돌을 놓는 중", seconds: 6.6...7.4, room: 1.5, headroom: 1.1, energy: 0.15...1),
            Antic("iceSlide", title: "얼음판에서 배로 미끄러지는 중", seconds: 5.6...6.4, room: 1.7, headroom: 1.1, energy: 0.5...1),
            Antic("flipperClap", title: "물갈퀴 날개를 마주치며 반기는 중", seconds: 3.8...4.5,
                  occasion: .poked, facesViewer: true, room: 1.15, headroom: 1.15, energy: 0...1),
            Antic("snowStack", title: "작은 눈덩이를 차곡차곡 쌓는 중", seconds: 6.6...7.5,
                  room: 1.3, headroom: 1.15, energy: 0.2...1),
            Antic("iceBalance", title: "부리 끝에 얼음 조각을 올려 균형 잡는 중", seconds: 4.8...5.5,
                  room: 1.0, headroom: 1.25, energy: 0.3...1),
        ], eagerness: 0.7, lull: 6...12, answers: 0.8)
}
