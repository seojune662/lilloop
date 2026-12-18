import CoreGraphics

/// The robot's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Robot.swift. See Antics.swift.
extension Repertoire {
    static let robot = Repertoire(
        [
            Antic(
                "service", title: "팔 점검 덮개를 열고 볼트를 조이는 중", seconds: 7.4...8.4, room: 1.0, headroom: 1.15,
                energy: 0.1...1),
            // The head goes round in four clicks and locks home.
            Antic("headspin", title: "머리를 한 바퀴 돌리는 중", seconds: 3.3...3.7, energy: 0...1),
            // Fresh: the robot, arms at right angles, a move to every beat.
            Antic(
                "dance", title: "로봇 춤을 추는 중", seconds: 5.2...6.4, facesViewer: true, room: 0.9, headroom: 1.2,
                energy: 0.5...1),
            // Tired: it runs down, stands by with one lamp winking, and starts up again.
            Antic("powerdown", title: "전원을 껐다 다시 켜는 중", seconds: 6.4...7.2, weight: 1.4, energy: 0...0.45),
            // Something is loose: crosses for eyes, sparks, smoke, and a thump on its own head.
            Antic(
                "fault", title: "고장을 직접 고치는 중", seconds: 5.4...6.0, weight: 0.8, facesViewer: true, room: 0.9,
                headroom: 1.5),
            // A fan of red light from the visor, down the viewer and up again.
            Antic(
                "scan", title: "화면 밖을 스캔하는 중", seconds: 4.8...5.4, weight: 0.9, facesViewer: true, room: 0.7,
                headroom: 1.3),
            // The neck telescopes out for a look round and drops home.
            Antic("periscope", title: "목을 길게 빼고 둘러보는 중", seconds: 4.6...5.2, headroom: 1.5),
            // Answers to a poke.
            Antic(
                "wave", title: "손을 흔들어 인사하는 중", seconds: 3.1...3.7, occasion: .poked, facesViewer: true,
                room: 0.7, headroom: 1.2, energy: 0...1),
            Antic(
                "alarm", title: "경보를 울리는 중", seconds: 3.0...3.5, occasion: .poked, room: 0.7, headroom: 1.4,
                energy: 0...1),
            Antic(
                "finger", title: "손가락 욕을 하는 중", seconds: 3.6...4.0, occasion: .poked, facesViewer: true,
                room: 0.7, headroom: 1.2, energy: 0...1, cheeky: true),
        ], eagerness: 0.65, lull: 6...13, answers: 0.8)
}
