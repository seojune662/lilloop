import CoreGraphics

/// The ninja's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Ninja.swift. See Antics.swift.
extension Repertoire {
    static let ninja = Repertoire(
        [
            Antic(
                "smokeDecoy", title: "연막 구슬을 터뜨리고 눈치를 살피는 중", seconds: 5.2...6.0, occasion: .poked, facesViewer: true,
                room: 1.3, headroom: 1.25, energy: 0...1),
            Antic(
                "origami", title: "종이학을 접어 손끝에 올리는 중", seconds: 7.0...8.2, room: 1.1, headroom: 1.2, energy: 0.1...0.9),
            Antic(
                "bokkenCare", title: "목검을 헝겊으로 손질하는 중", seconds: 7.2...8.4, room: 1.4, headroom: 1.15, energy: 0.1...0.8
            ),
            Antic(
                "fanGuard", title: "접이 부채를 펼쳐 주변을 경계하는 중", seconds: 4.0...4.8, occasion: .poked, room: 1.1,
                headroom: 1.25, energy: 0...1),
            Antic("tea", title: "찻잔을 감싸 쥐고 천천히 마시는 중", seconds: 7.4...8.6, room: 1.0, headroom: 1.15, energy: 0...0.45),
            Antic(
                "scroll", title: "두루마리를 펴고 붓글씨를 쓰는 중", seconds: 7.4...8.2, room: 1.1, headroom: 1.15, energy: 0.1...1),
            Antic("ropeKnot", title: "등반 밧줄에 매듭을 묶는 중", seconds: 6.4...7.2, room: 1.1, headroom: 1.15, energy: 0.2...1),
            // From the cast sandbox. `headroom` is what each was measured to
            // reach above the soles on this body, rounded up; `room` is twice
            // what it reaches to its further side.
            // The star goes about 1.7 above the ground on its second flight.
            Antic("star", title: "표창을 던져 올렸다 받는 중", seconds: 4.1...4.3, room: 0.9, headroom: 1.8),
            // For a fresh body. The soles pass 1.55 up when he is upside down.
            Antic(
                "backflip", title: "뒤로 공중제비를 도는 중", seconds: 2.55...2.8, weight: 1.3, room: 1.0, headroom: 1.6,
                energy: 0.4...1),
            // The bokken from over the shoulder, a cut, and back again.
            Antic("sword", title: "칼을 뽑아 베고 다시 꽂는 중", seconds: 5.6...5.8, room: 1.4, headroom: 1.3),
            Antic("seals", title: "인을 맺는 중", seconds: 3.9...4.3, facesViewer: true, room: 0.9, headroom: 1.3),
            Antic("tiptoe", title: "살금살금 발끝으로 걷는 중", seconds: 5.2...5.5, room: 0.9, headroom: 1.1),
            // For a tired body: he sits down to it.
            Antic("nap", title: "가부좌로 명상하다 조는 중", seconds: 8.1...8.5, room: 0.9, headroom: 1.1, energy: 0...0.45),
            // Poked: the decoy's smoke, and a log where he stood.
            Antic("log", title: "통나무로 바꿔치기하는 중", seconds: 3.4...3.8, occasion: .poked, room: 1.0, headroom: 1.25),
            Antic(
                "guard", title: "자세를 낮추고 겨루기를 청하는 중", seconds: 3.2...3.5, occasion: .poked, facesViewer: true,
                room: 0.9, headroom: 1.2),
        ], eagerness: 0.7, lull: 6...12, answers: 0.8)
}
