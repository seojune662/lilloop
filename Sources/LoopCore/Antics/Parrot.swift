import CoreGraphics

/// The parrot's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Parrot.swift. See Antics.swift.
extension Repertoire {
    static let parrot = Repertoire(
        [
            Antic(
                "perchBell", title: "횃대의 종을 부리로 흔드는 중", seconds: 6.2...7.0, room: 1.5, headroom: 1.05, energy: 0.3...1),
            Antic(
                "billWipe", title: "횃대에 부리를 문질러 닦는 중", seconds: 5.6...6.4, room: 1.5, headroom: 1.05, energy: 0.1...1),
            // Notes of music drift a body length above the ground.
            Antic(
                "dance", title: "리듬에 맞춰 고개를 흔드는 중", seconds: 4.6...7, weight: 1.2, room: 0.7, headroom: 1.25,
                energy: 0.5...1),
            // The pieces of shell land a little way off to either side.
            Antic("nut", title: "호두를 깨 먹는 중", seconds: 5.4...5.4, room: 0.9, headroom: 0.9),
            Antic(
                "squawk", title: "놀라서 날개를 퍼덕이는 중", seconds: 2.6...2.6, occasion: .poked, room: 0.8,
                headroom: 1.3),
            Antic("talk", title: "말풍선을 띄우며 재잘재잘 인사하는 중", seconds: 3.8...4.4,
                  occasion: .poked, facesViewer: true, room: 0.9, headroom: 1.25, energy: 0...1),
            Antic("doze", title: "한 발을 품고 부리를 갈며 졸고 있는 중", seconds: 7.4...8.6,
                  weight: 1.4, room: 0.85, headroom: 1.05, energy: 0...0.45),
        ], eagerness: 0.7, lull: 6...13, answers: 0.8)
}
