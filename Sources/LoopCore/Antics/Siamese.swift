import CoreGraphics

/// The Siamese cat's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Siamese.swift. See Antics.swift.
extension Repertoire {
    static let siamese = Repertoire(
        [
            Antic(
                "serviceBell", title: "벨을 눌러 집사를 부르는 중", seconds: 6.0...6.8, room: 1.8, headroom: 1.15, energy: 0.1...1),
            // Sits down, throws its head back and cries, long and loud.
            Antic("yowl", title: "길게 우는 중", seconds: 4.8...4.8, weight: 1.3, room: 0.9, headroom: 1.25),
            // Sits facing the viewer and stares, the head slowly going over to one side.
            Antic(
                "stare", title: "빤히 쳐다보는 중", seconds: 6...6, facesViewer: true, room: 0.7, headroom: 1.2,
                energy: 0...1),
            // Sits, licks a forepaw and draws it over its ear and eye.
            Antic("wash", title: "앞발로 얼굴을 씻는 중", seconds: 5.7...5.7, room: 0.7, headroom: 1.1, energy: 0...0.8),
            // Bows down on its forelegs, rump in the air, and yawns.
            Antic("stretch", title: "기지개를 켜는 중", seconds: 4.6...4.6, weight: 1.4, room: 1.0, energy: 0...0.45),
            // A toy mouse is thrown in: crouch, wiggle, pounce, and it is carried off in the mouth.
            Antic(
                "pounce", title: "장난감 쥐를 덮치는 중", seconds: 5.6...5.6, weight: 1.4, room: 1.7, headroom: 1.5,
                energy: 0.5...1),
            // A feather floats down, and it leaps straight up to bat it away.
            Antic(
                "feather", title: "깃털을 향해 뛰어오르는 중", seconds: 4.6...4.6, weight: 1.2, room: 1.6, headroom: 1.85,
                energy: 0.5...1),
            // Poked: lifts the paw nearest the viewer and shakes it off.
            Antic("shakepaw", title: "앞발을 터는 중", seconds: 3...3, occasion: .poked, room: 0.7, energy: 0...1),
            // Poked: turns to the viewer and answers back, cry after cry.
            Antic(
                "backtalk", title: "말대꾸하는 중", seconds: 3...3, weight: 1.2, occasion: .poked, facesViewer: true,
                room: 0.7, headroom: 1.3, energy: 0...1),
        ], eagerness: 0.7, lull: 6...13, answers: 0.8)
}
