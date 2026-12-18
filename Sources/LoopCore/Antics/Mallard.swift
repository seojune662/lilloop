import CoreGraphics

/// The mallard's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Mallard.swift. See Antics.swift.
extension Repertoire {
    static let mallard = Repertoire(
        [
            Antic(
                "reedNest", title: "갈대를 뽑아 날개 밑에 챙기는 중", seconds: 7.0...8.0, room: 1.5, headroom: 1.15, energy: 0.2...1),
            // The wing tips go well over the head.
            Antic(
                "flap", title: "날개를 활짝 펴고 터는 중", seconds: 3.8...4.6, room: 1.3, headroom: 1.5,
                energy: 0.55...1),
            Antic(
                "nap", title: "부리를 등에 묻고 조는 중", seconds: 8...11, weight: 1.4, room: 0.9, headroom: 1.0,
                energy: 0...0.45),
            Antic(
                "scold", title: "꽥꽥거리며 따지는 중", seconds: 3.1...3.7, occasion: .poked, facesViewer: true,
                room: 1.0, headroom: 1.3),
            // The drops fly a body length behind it.
            Antic("shake", title: "꼬리를 흔들어 물기를 터는 중", seconds: 3.2...4.0, room: 0.9, headroom: 1.2),
            Antic("march", title: "제자리에서 행진하는 중", seconds: 3.7...4.5, room: 0.7, headroom: 1.2, energy: 0.4...1),
            Antic("bubbleReply", title: "물거품을 톡 띄우며 다정하게 답하는 중", seconds: 4.1...4.8,
                  occasion: .poked, facesViewer: true, room: 1.1, headroom: 1.25, energy: 0...1),
        ], eagerness: 0.7, lull: 6...12, answers: 0.8)
}
