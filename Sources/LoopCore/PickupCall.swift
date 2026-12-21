import Foundation

/// The sound each character makes the moment a hand lifts it: the football
/// player shouts "Hey!", a cat meows, the duck quacks, the robot beeps.
/// Everything is synthesized here from a handful of curves — a small
/// source-and-formant voice, tones, filtered noise and struck metal — with no
/// recording, voice service or downloaded sound bank. The baby keeps the
/// original vowel glide (`nil` here).
package enum PickupCall {
    package static let rate = 44_100

    package static func wave(for actor: DesktopActor) -> Data? {
        samples(for: actor).map { pcm16($0, rate: rate) }
    }

    package static func samples(for actor: DesktopActor) -> [Float]? {
        var s = Score(rate: Double(rate))
        var trim = 1.0
        switch actor {
        case .original: return nil
        case .football: s.add(hey)
        case .soccer: s.add(whoa)
        case .silk: s.add(hup)
        case .jet: s.add(spool)
        case .astronaut: radio(&s); trim = 0.5
        case .robot: beepBoop(&s); trim = 0.55
        case .knight: clank(&s)
        case .ninja: s.add(swish); trim = 0.85
        case .firefighter: s.add(whoop); trim = 0.6
        case .tabby: s.add(meow)
        case .tuxedo: s.add(mrrp)
        case .siamese: s.add(yowl)
        case .corgi: s.add(bark(520), at: 0); s.add(bark(460), at: 0.19)
        case .fox: for (i, f) in [960.0, 1040, 900].enumerated() { s.add(yip(f), at: 0.105 * Double(i)) }
        case .rabbit: thump(&s)
        case .panda: s.add(bleat)
        case .raccoon: chitter(&s); trim = 0.7
        case .penguin: s.add(bray.inhale, at: 0); s.add(bray.honk, at: 0.15)
        case .chick: s.add(peep(1), at: 0); s.add(peep(1.06), at: 0.13); trim = 0.45
        case .mallard: s.add(quack(290), at: 0); s.add(quack(250), at: 0.21)
        case .owl: s.add(hoot(390, 0.2), at: 0); s.add(hoot(372, 0.1), at: 0.3); s.add(hoot(360, 0.22), at: 0.43)
        case .parrot: s.add(hello)
        case .puffin: s.add(growl)
        case .gamst: honk(&s)
        }
        return s.master(trim: trim)
    }

    // MARK: People

    /// "Hey!" — breath, then /e/ sliding to /i/ on a rising, pressed shout.
    private static var hey: Voice {
        Voice(
            length: 0.46,
            pitch: Line((0, 165), (0.07, 178), (0.14, 228), (0.3, 205), (0.46, 158)),
            voicing: Line((0, 0), (0.065, 0), (0.105, 1), (0.3, 0.95), (0.46, 0)),
            breath: Line((0, 0), (0.025, 1), (0.07, 1), (0.11, 0.12), (0.46, 0.04)),
            formants: [
                Line((0, 520), (0.14, 520), (0.34, 330)), Line((0, 1850), (0.14, 1880), (0.34, 2250)),
                Line((0, 2550), (0.14, 2580), (0.34, 2950)), 3500,
            ],
            widths: [80, 100, 160, 250], tilt: 0.85, jitter: 0.01)
    }

    /// "Whoa!" — lips rounded at first, opening to a long /a/.
    private static var whoa: Voice {
        Voice(
            length: 0.58,
            pitch: Line((0, 190), (0.12, 250), (0.25, 236), (0.58, 165)),
            voicing: Line((0, 0), (0.02, 0), (0.08, 1), (0.38, 0.9), (0.58, 0)),
            breath: Line((0, 0), (0.02, 0.5), (0.06, 0.3), (0.12, 0.05)),
            formants: [
                Line((0, 300), (0.07, 330), (0.2, 560), (0.35, 660)), Line((0, 620), (0.07, 680), (0.2, 900), (0.35, 1080)),
                Line((0, 2200), (0.2, 2450), (0.35, 2500)), 3400,
            ],
            widths: [80, 100, 160, 250], jitter: 0.01)
    }

    /// The acrobat's "Hup!" — short /ʌ/ cut by closing lips.
    private static var hup: Voice {
        Voice(
            length: 0.24,
            pitch: Line((0, 230), (0.06, 240), (0.12, 278), (0.2, 255)),
            voicing: Line((0, 0), (0.05, 0), (0.075, 1), (0.165, 1), (0.19, 0)),
            breath: Line((0, 0), (0.02, 1), (0.055, 0.9), (0.08, 0.1), (0.2, 0)),
            formants: [
                Line((0, 680), (0.15, 700), (0.19, 320)), Line((0, 1250), (0.15, 1230), (0.19, 850)),
                Line((0, 2650), (0.19, 2300)), 3600,
            ],
            widths: [90, 110, 170, 250], tilt: 0.9, jitter: 0.01)
    }

    /// A jet engine spooling up: a rising turbine whine over a swelling rush.
    private static var spool: [Float] {
        let r = Double(rate), length = 0.62
        let pitch = Line((0, 430), (0.15, 880), (0.3, 1650), (0.46, 2450), (0.62, 2700))
        let whine = Tone(
            length: length, pitch: pitch, level: Line((0, 0), (0.08, 0.3), (0.42, 0.6), (0.62, 0)),
            harmonics: [1, 0.25, 0.1]
        ).render(rate: r)
        let blade = Tone(
            length: length, pitch: pitch.scaled(1.5), level: Line((0, 0), (0.15, 0.08), (0.45, 0.18), (0.62, 0))
        ).render(rate: r)
        let rush = Hiss(
            length: length, center: Line((0, 500), (0.45, 2800), (0.62, 3300)), q: 0.9,
            level: Line((0, 0), (0.1, 0.5), (0.44, 1), (0.62, 0))
        ).render(rate: r, seed: 11)
        return zip(zip(whine, blade), rush).map { $0.0 + $0.1 + 0.55 * $1 }
    }

    /// The astronaut keys the radio: a burst of static and the 2525 Hz tone.
    private static func radio(_ s: inout Score) {
        let r = Double(rate)
        s.add(
            Hiss(length: 0.07, center: 1800, q: 0.7, level: Line((0, 0), (0.005, 1), (0.06, 0.8), (0.07, 0)), crackle: 0.6)
                .render(rate: r, seed: 3), gain: 0.5)
        s.add(
            Tone(length: 0.22, pitch: 2525, level: Line((0, 0), (0.004, 1), (0.215, 1), (0.22, 0))).render(rate: r),
            at: 0.07)
        s.add(
            Hiss(length: 0.09, center: 1700, q: 0.7, level: Line((0, 0), (0.005, 0.7), (0.09, 0)), crackle: 0.6)
                .render(rate: r, seed: 5), at: 0.3, gain: 0.4)
    }

    /// Three square-wave notes: beep, boop, beep.
    private static func beepBoop(_ s: inout Score) {
        let square: [Double] = [1, 0, 1.0 / 3, 0, 1.0 / 5, 0, 1.0 / 7, 0, 1.0 / 9]
        for (at, pitch, length) in [(0.0, Line(1047), 0.075), (0.095, Line(784), 0.075), (0.19, Line((0, 1500), (0.12, 1620)), 0.12)] {
            let level = Line((0, 0), (0.004, 1), (length - 0.006, 1), (length, 0))
            s.add(Tone(length: length, pitch: pitch, level: level, harmonics: square).render(rate: Double(rate)), at: at)
        }
    }

    /// "빵빵": the little electric horn of 감스트's scooter, twice, two
    /// buzzy tones together. Not his voice: his own recorded lines play
    /// while he rides (the app's GamstVoice).
    private static func honk(_ s: inout Score) {
        let buzz: [Double] = [1, 0.5, 1.0 / 3, 0.25, 1.0 / 5, 1.0 / 6, 1.0 / 7]
        for at in [0.0, 0.2] {
            let length = 0.13
            let level = Line((0, 0), (0.006, 1), (length - 0.012, 0.9), (length, 0))
            s.add(Tone(length: length, pitch: Line(415), level: level, harmonics: buzz).render(rate: Double(rate)), at: at, gain: 0.6)
            s.add(Tone(length: length, pitch: Line(523), level: level, harmonics: buzz).render(rate: Double(rate)), at: at, gain: 0.45)
        }
    }

    /// Plate armour rattling: three strikes of the same inharmonic metal.
    private static func clank(_ s: inout Score) {
        let plate: [Partial] = [
            Partial(470, 0.22, 1), Partial(1130, 0.16, 0.7), Partial(1990, 0.12, 0.55),
            Partial(2870, 0.09, 0.45), Partial(4100, 0.06, 0.35), Partial(5350, 0.045, 0.25),
        ]
        for (i, (at, ratio, gain)) in [(0.0, 1.0, 1.0), (0.085, 1.07, 0.7), (0.16, 0.94, 0.4)].enumerated() {
            s.add(Strike(partials: plate, ratio: ratio, length: 0.34).render(rate: Double(rate), seed: UInt64(20 + i)), at: at, gain: gain)
        }
    }

    /// A blade of air: noise through a narrow band that sweeps up and back.
    private static var swish: [Float] {
        Hiss(
            length: 0.34, center: Line((0, 600), (0.1, 2600), (0.2, 4300), (0.34, 1800)), q: 2.2,
            level: Line((0, 0), (0.09, 0.35), (0.15, 1), (0.21, 0.6), (0.34, 0))
        ).render(rate: Double(rate), seed: 7)
    }

    /// One siren whoop, rising.
    private static var whoop: [Float] {
        Tone(
            length: 0.52, pitch: Line((0, 520), (0.3, 1350), (0.42, 1420), (0.52, 1300)),
            level: Line((0, 0), (0.03, 0.8), (0.4, 1), (0.52, 0)), harmonics: [1, 0.5, 0.3, 0.15, 0.08]
        ).render(rate: Double(rate))
    }

    // MARK: Animals

    /// "Mi-a-ow": closed mouth, /i/, wide /a/, rounding off.
    private static var meow: Voice {
        Voice(
            length: 0.62,
            pitch: Line((0, 520), (0.08, 600), (0.22, 760), (0.36, 700), (0.62, 430)),
            voicing: Line((0, 0), (0.03, 0.35), (0.08, 0.5), (0.14, 1), (0.42, 0.85), (0.62, 0)),
            breath: Line((0, 0.05), (0.62, 0.08)),
            formants: [
                Line((0, 350), (0.07, 420), (0.22, 1050), (0.38, 900), (0.55, 600)),
                Line((0, 1500), (0.07, 2400), (0.22, 1900), (0.38, 1500), (0.55, 1150)),
                Line((0, 3200), (0.22, 3300), (0.55, 3000)), 4400,
            ],
            widths: [120, 160, 250, 350], tilt: 1.3, flutter: (6, 0.015), jitter: 0.01)
    }

    /// The rolled chirrup a cat gives when it's picked up.
    private static var mrrp: Voice {
        Voice(
            length: 0.34,
            pitch: Line((0, 430), (0.12, 520), (0.26, 720), (0.34, 760)),
            voicing: Line((0, 0), (0.03, 0.6), (0.2, 1), (0.28, 0.9), (0.34, 0)),
            breath: 0.04,
            formants: [
                Line((0, 380), (0.15, 760), (0.28, 640), (0.34, 400)), Line((0, 1300), (0.15, 1650), (0.28, 1500), (0.34, 1100)),
                3100, 4300,
            ],
            widths: [120, 160, 250, 350], tilt: 1.2, trill: (30, Line((0, 0.85), (0.18, 0.8), (0.24, 0))))
    }

    /// The Siamese "mrraaow": lower, longer, raspy and loud.
    private static var yowl: Voice {
        Voice(
            length: 0.85,
            pitch: Line((0, 360), (0.1, 420), (0.35, 560), (0.55, 520), (0.85, 320)),
            voicing: Line((0, 0), (0.05, 0.4), (0.15, 1), (0.6, 0.9), (0.85, 0)),
            breath: Line((0, 0.1), (0.85, 0.15)),
            formants: [
                Line((0, 340), (0.1, 520), (0.3, 1000), (0.55, 950), (0.75, 600)),
                Line((0, 1400), (0.1, 1350), (0.3, 1750), (0.55, 1500), (0.75, 1050)),
                Line((0, 2900), (0.3, 3200), (0.75, 2900)), 4200,
            ],
            widths: [120, 160, 250, 350], tilt: 0.95, rough: 0.35, flutter: (5.5, 0.02), jitter: 0.025,
            trill: (26, Line((0, 0.5), (0.12, 0.5), (0.18, 0))))
    }

    /// "Arf": a gust of breath and a falling, rough /a/.
    private static func bark(_ f0: Double) -> Voice {
        Voice(
            length: 0.14,
            pitch: Line((0, f0 * 1.1), (0.03, f0 * 1.15), (0.14, f0 * 0.8)),
            voicing: Line((0, 0), (0.012, 1), (0.06, 0.9), (0.14, 0)),
            breath: Line((0, 0), (0.006, 1), (0.03, 0.35), (0.14, 0.1)),
            formants: [Line((0, 700), (0.03, 950), (0.14, 700)), Line((0, 1500), (0.03, 1650), (0.14, 1400)), 2800, 3900],
            widths: [110, 150, 220, 320], tilt: 0.75, rough: 0.35, jitter: 0.02)
    }

    /// A fox's short high yip.
    private static func yip(_ f0: Double) -> Voice {
        Voice(
            length: 0.085,
            pitch: Line((0, f0 * 0.9), (0.025, f0 * 1.15), (0.085, f0 * 0.85)),
            voicing: Line((0, 0), (0.01, 1), (0.05, 0.8), (0.085, 0)),
            breath: Line((0, 0.3), (0.02, 0.1)),
            formants: [Line((0, 1000), (0.03, 1300), (0.085, 1000)), Line((0, 2100), (0.03, 2400)), 3500, 4600],
            widths: [130, 170, 250, 350], rough: 0.2)
    }

    /// Two sniffs, then a hind foot drums the floor.
    private static func thump(_ s: inout Score) {
        let r = Double(rate)
        for (i, at) in [0.0, 0.075].enumerated() {
            let sniff = Hiss(length: 0.05, center: 4200, q: 1.3, level: Line((0, 0), (0.012, 1), (0.05, 0)))
            s.add(sniff.render(rate: r, seed: UInt64(30 + i)), at: at, gain: 0.3)
        }
        s.add(Thud(from: 210, to: 120, decay: 0.07).render(rate: r, seed: 33), at: 0.18)
    }

    /// A bleat that shakes: "meh-eh-eh-eh".
    private static var bleat: Voice {
        Voice(
            length: 0.6,
            pitch: Line((0, 380), (0.08, 430), (0.3, 420), (0.6, 350)),
            voicing: Line((0, 0), (0.03, 0.5), (0.1, 1), (0.45, 0.85), (0.6, 0)),
            breath: 0.05,
            formants: [Line((0, 350), (0.08, 650), (0.6, 600)), Line((0, 1300), (0.08, 1900), (0.6, 1750)), 2800, 3900],
            widths: [100, 140, 220, 320], rough: 0.15, flutter: (8.5, 0.035), jitter: 0.015,
            trill: (8.5, Line((0, 0), (0.08, 0.45), (0.5, 0.55))))
    }

    /// A raccoon's chatter: a quick run of small falling chirps.
    private static func chitter(_ s: inout Score) {
        var random = Noise(seed: 41)
        for i in 0..<8 {
            let f = 1550 + 200 * random.next(), gain = 0.8 + 0.2 * random.next()
            let chirp = Tone(
                length: 0.032, pitch: Line((0, f * 1.12), (0.032, f * 0.85)),
                level: Line((0, 0), (0.004, 1), (0.032, 0)), harmonics: [1, 0.35, 0.15])
            s.add(chirp.render(rate: Double(rate)), at: 0.052 * Double(i), gain: gain)
        }
    }

    /// The penguin's bray: a short reedy intake and a harsh honk.
    private static var bray: (inhale: Voice, honk: Voice) {
        (
            Voice(
                length: 0.14, pitch: Line((0, 620), (0.14, 700)), voicing: Line((0, 0), (0.03, 0.6), (0.14, 0)),
                breath: 0.4, formants: [800, 1500, 2700, 3800], widths: [110, 150, 220, 320], tilt: 0.9, rough: 0.3),
            Voice(
                length: 0.38, pitch: Line((0, 330), (0.08, 360), (0.38, 280)),
                voicing: Line((0, 0), (0.025, 1), (0.28, 0.9), (0.38, 0)), breath: 0.15,
                formants: [Line((0, 600), (0.06, 820), (0.38, 750)), Line((0, 1100), (0.06, 1250), (0.38, 1150)), 2500, 3600],
                widths: [90, 120, 200, 300], tilt: 0.7, rough: 0.55, jitter: 0.03)
        )
    }

    /// A chick's falling peep.
    private static func peep(_ ratio: Double) -> [Float] {
        Tone(
            length: 0.085, pitch: Line((0, 4300 * ratio), (0.02, 4500 * ratio), (0.085, 3300 * ratio)),
            level: Line((0, 0), (0.01, 1), (0.06, 0.8), (0.085, 0)), harmonics: [1, 0.12]
        ).render(rate: Double(rate))
    }

    /// "Quack": a click, a nasal buzzing /æ/, clipped short.
    private static func quack(_ f0: Double) -> Voice {
        Voice(
            length: 0.17,
            pitch: Line((0, f0 * 1.05), (0.04, f0 * 1.1), (0.17, f0 * 0.85)),
            voicing: Line((0, 0), (0.008, 0), (0.03, 1), (0.11, 0.9), (0.17, 0)),
            breath: Line((0, 0), (0.004, 1.2), (0.012, 0.1), (0.17, 0.08)),
            formants: [
                Line((0, 400), (0.035, 700), (0.15, 650), (0.17, 450)), Line((0, 900), (0.035, 1500), (0.15, 1550), (0.17, 1800)),
                2500, 3500,
            ],
            widths: [60, 70, 110, 200], tilt: 0.6, rough: 0.55, jitter: 0.03)
    }

    /// One soft, round hoot.
    private static func hoot(_ f0: Double, _ length: Double) -> Voice {
        Voice(
            length: length,
            pitch: Line((0, f0 * 0.92), (0.05, f0), (length, f0 * 0.95)),
            voicing: Line((0, 0), (0.05, 1), (length - 0.06, 0.9), (length, 0)),
            breath: Line((0, 0.15), (length, 0.1)),
            formants: [300, 650, 2400, 3300], widths: [70, 90, 200, 300], tilt: 1.3)
    }

    /// The parrot's "Hello!", squawky, with the stress on "lo". Any higher
    /// and the harmonics would fall between the vowels and lose them.
    private static var hello: Voice {
        Voice(
            length: 0.52,
            pitch: Line((0, 380), (0.05, 400), (0.14, 420), (0.24, 540), (0.34, 510), (0.52, 400)),
            voicing: Line((0, 0), (0.045, 0), (0.07, 1), (0.13, 1), (0.16, 0.55), (0.2, 0.6), (0.24, 1), (0.4, 0.9), (0.52, 0)),
            breath: Line((0, 0), (0.02, 0.8), (0.05, 0.7), (0.075, 0.08), (0.52, 0.05)),
            formants: [
                Line((0, 600), (0.12, 620), (0.16, 380), (0.2, 380), (0.26, 560), (0.36, 520), (0.5, 420)),
                Line((0, 1950), (0.12, 1900), (0.16, 1150), (0.2, 1050), (0.26, 980), (0.36, 900), (0.5, 820)),
                Line((0, 2750), (0.12, 2750), (0.16, 2900), (0.2, 2800), (0.36, 2600)), 3700,
            ],
            widths: [90, 110, 170, 260], tilt: 0.8, rough: 0.2, jitter: 0.015, scale: 1.12)
    }

    /// A puffin's low, pulsing growl, like a small engine idling.
    private static var growl: Voice {
        Voice(
            length: 0.62,
            pitch: Line((0, 125), (0.2, 160), (0.45, 150), (0.62, 115)),
            voicing: Line((0, 0), (0.04, 1), (0.5, 0.9), (0.62, 0)),
            breath: 0.1,
            formants: [Line((0, 550), (0.3, 650), (0.62, 500)), Line((0, 1000), (0.3, 1150), (0.62, 950)), 2500, 3500],
            widths: [90, 120, 200, 300], tilt: 0.8, rough: 0.5, jitter: 0.04, trill: (13, 0.75))
    }

    // MARK: File

    package static func pcm16(_ samples: [Float], rate: Int) -> Data {
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: s.utf8) }
        func u16(_ x: Int) { data.append(UInt8(truncatingIfNeeded: x)); data.append(UInt8(truncatingIfNeeded: x >> 8)) }
        func u32(_ x: Int) { u16(x & 0xFFFF); u16(x >> 16) }
        let bytes = samples.count * 2
        text("RIFF"); u32(36 + bytes); text("WAVEfmt "); u32(16); u16(1); u16(1)
        u32(rate); u32(rate * 2); u16(2); u16(16); text("data"); u32(bytes)
        for x in samples { u16(Int(Int16((max(-1, min(1, x)) * 32767).rounded()))) }
        return data
    }
}

// MARK: - Building blocks

/// A value that moves between keyframes (seconds, value) with eased corners.
private struct Line: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    var points: [(Double, Double)]
    init(_ points: (Double, Double)...) { self.points = points }
    init(_ value: Double) { points = [(0, value)] }
    init(floatLiteral value: Double) { self.init(value) }
    init(integerLiteral value: Int) { self.init(Double(value)) }
    func scaled(_ k: Double) -> Line { var l = self; l.points = points.map { ($0.0, $0.1 * k) }; return l }
    func callAsFunction(_ t: Double) -> Double {
        guard let first = points.first else { return 0 }
        if t <= first.0 { return first.1 }
        for (a, b) in zip(points, points.dropFirst()) where t <= b.0 {
            let u = (t - a.0) / max(1e-9, b.0 - a.0)
            return a.1 + (b.1 - a.1) * u * u * (3 - 2 * u)
        }
        return points[points.count - 1].1
    }
}

/// Deterministic white noise in -1...1, so a call sounds the same every time.
private struct Noise {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> Double {
        state ^= state >> 12; state ^= state << 25; state ^= state >> 27
        return Double((state &* 0x2545_F491_4F6C_DD1D) >> 11) / Double(1 << 52) - 1
    }
}

/// A two-pole formant resonator with unity gain at DC (Klatt's cascade).
private struct Resonator {
    var y1 = 0.0, y2 = 0.0
    mutating func run(_ x: Double, f: Double, width: Double, rate: Double) -> Double {
        let r = exp(-Double.pi * width / rate)
        let c = -r * r, b = 2 * r * cos(2 * Double.pi * min(f, rate * 0.45) / rate)
        let y = (1 - b - c) * x + b * y1 + c * y2
        y2 = y1; y1 = y
        return y
    }
}

/// A band-pass with 0 dB at its centre, for noise that sweeps.
private struct Band {
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
    mutating func run(_ x: Double, f: Double, q: Double, rate: Double) -> Double {
        let w = 2 * Double.pi * min(f, rate * 0.45) / rate, alpha = sin(w) / (2 * q), a0 = 1 + alpha
        let y = (alpha * x - alpha * x2 + 2 * cos(w) * y1 - (1 - alpha) * y2) / a0
        x2 = x1; x1 = x; y2 = y1; y1 = y
        return y
    }
}

/// A buzzing source shaped by four moving formants: speech, meows, barks.
private struct Voice {
    var length: Double
    var pitch: Line
    var voicing: Line
    var breath: Line = 0
    var formants: [Line]
    var widths: [Double] = [90, 120, 180, 260]
    /// Harmonic roll-off; lower is brighter and more pressed.
    var tilt = 1.0
    /// Pulsing at half the pitch: harsh, duck-like.
    var rough = 0.0
    var flutter: (rate: Double, depth: Double) = (0, 0)
    var jitter = 0.0
    /// Fast pulses in loudness: a rolled r, a growl.
    var trill: (rate: Double, depth: Line) = (0, 0)
    /// Multiplies every formant: a smaller head sounds higher.
    var scale = 1.0

    func render(rate: Double, seed: UInt64) -> [Float] {
        let n = Int(length * rate)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise(seed: seed)
        // One fixed formant above the last keeps the top end open; four
        // stacked resonators alone roll off so steeply the voice sounds muffled.
        var tract = [Resonator](repeating: Resonator(), count: formants.count + 1)
        let weights = (0...240).map { $0 == 0 ? 0 : 1 / pow(Double($0), tilt) }
        let ceiling = min(rate * 0.45, 9000)
        let smooth = exp(-2 * Double.pi * 30 / rate)
        var phase = 0.0, half = 0.0, wobble = 0.0, last = 0.0
        for i in 0..<n {
            let t = Double(i) / rate
            wobble = smooth * wobble + (1 - smooth) * noise.next()
            let vibrato = 1 + flutter.depth * sin(2 * Double.pi * flutter.rate * t)
            let f0 = max(40, pitch(t) * vibrato * (1 + jitter * 37 * wobble))
            phase += 2 * Double.pi * f0 / rate
            if phase > 2 * Double.pi { phase -= 2 * Double.pi }
            half += Double.pi * f0 / rate
            if half > 2 * Double.pi { half -= 2 * Double.pi }
            // Band-limited buzz: sin(hθ) by recurrence, faded out near the ceiling.
            let c1 = cos(phase)
            var previous = 0.0, current = sin(phase), buzz = 0.0
            let count = min(240, Int(ceiling / f0))
            if count >= 1 {
                for h in 1...count {
                    let edge = min(1, (ceiling - Double(h) * f0) / (ceiling * 0.2))
                    buzz += weights[h] * edge * current
                    let next = 2 * c1 * current - previous
                    previous = current; current = next
                }
            }
            buzz *= 1 - rough * (0.5 + 0.5 * cos(half))
            let pulse = 0.5 + 0.5 * sin(2 * Double.pi * trill.rate * t)
            let depth = trill.depth(t)
            let roll = (1 - depth) + depth * pulse * pulse
            var x = voicing(t) * roll * buzz + breath(t) * noise.next()
            for k in formants.indices {
                x = tract[k].run(x, f: formants[k](t) * scale, width: widths[min(k, widths.count - 1)] * scale, rate: rate)
            }
            let top = ((formants.last?(t) ?? 3500) + 1000) * scale
            x = tract[formants.count].run(x, f: top, width: 350 * scale, rate: rate)
            // A little of the slope, as the open mouth radiates the highs.
            out[i] = Float(x + 3 * (x - last))
            last = x
        }
        return out
    }
}

/// A pitched tone with a few harmonics: beeps, peeps, sirens, whines.
private struct Tone {
    var length: Double
    var pitch: Line
    var level: Line
    var harmonics: [Double] = [1]

    func render(rate: Double) -> [Float] {
        let n = Int(length * rate)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / rate, f = pitch(t)
            phase += 2 * Double.pi * f / rate
            if phase > 2 * Double.pi { phase -= 2 * Double.pi }
            var x = 0.0
            for (h, a) in harmonics.enumerated() where a != 0 && Double(h + 1) * f < rate * 0.45 {
                x += a * sin(Double(h + 1) * phase)
            }
            out[i] = Float(level(t) * x)
        }
        return out
    }
}

/// Noise through a moving band: air, static, sniffs.
private struct Hiss {
    var length: Double
    var center: Line
    var q: Double
    var level: Line
    /// Random dropouts and pops, like a radio squelch.
    var crackle = 0.0

    func render(rate: Double, seed: UInt64) -> [Float] {
        let n = Int(length * rate)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise(seed: seed), band = Band(), gate = 1.0
        for i in 0..<n {
            let t = Double(i) / rate
            if crackle > 0, i % 64 == 0 { gate = abs(noise.next()) < crackle ? 0.25 + 1.5 * abs(noise.next()) : 1 }
            out[i] = Float(level(t) * gate * band.run(noise.next(), f: center(t), q: q, rate: rate) * 2.5)
        }
        return out
    }
}

private struct Partial {
    var frequency, decay, amplitude: Double
    init(_ frequency: Double, _ decay: Double, _ amplitude: Double) {
        self.frequency = frequency; self.decay = decay; self.amplitude = amplitude
    }
}

/// Struck metal: inharmonic partials ringing down after a click.
private struct Strike {
    var partials: [Partial]
    var ratio = 1.0
    var length: Double

    func render(rate: Double, seed: UInt64) -> [Float] {
        let n = Int(length * rate)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise(seed: seed)
        let phases = partials.map { _ in Double.pi * noise.next() }
        for i in 0..<n {
            let t = Double(i) / rate
            var x = 0.0
            for (p, start) in zip(partials, phases) {
                x += p.amplitude * exp(-t / p.decay) * sin(2 * Double.pi * p.frequency * ratio * t + start)
            }
            x += 1.2 * exp(-t / 0.0025) * noise.next()
            out[i] = Float(x * min(1, t / 0.0008))
        }
        return out
    }
}

/// A soft body hitting the floor: a pitch-dropping knock and a dull click.
private struct Thud {
    var from: Double, to: Double, decay: Double

    func render(rate: Double, seed: UInt64) -> [Float] {
        let n = Int((decay * 5) * rate)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise(seed: seed), phase = 0.0, body = 0.0, click = 0.0
        let low = exp(-2 * Double.pi * 1400 / rate)
        for i in 0..<n {
            let t = Double(i) / rate
            phase += 2 * Double.pi * (to + (from - to) * exp(-t / 0.03)) / rate
            body += 2 * Double.pi * 470 / rate
            click = low * click + (1 - low) * noise.next()
            let attack = min(1, t / 0.0015)
            let x = sin(phase) * exp(-t / decay) + 0.45 * sin(body) * exp(-t / 0.035) + 3 * click * exp(-t / 0.006)
            out[i] = Float(attack * x)
        }
        return out
    }
}

/// Pieces placed on a timeline, then levelled so every character is about as loud.
private struct Score {
    let rate: Double
    var buffer: [Float] = []

    mutating func add(_ voice: Voice, at time: Double = 0, gain: Double = 1) {
        add(voice.render(rate: rate, seed: UInt64(time * 1000) + UInt64(voice.length * 997)), at: time, gain: gain)
    }

    mutating func add(_ samples: [Float], at time: Double = 0, gain: Double = 1) {
        let start = Int(time * rate)
        if buffer.count < start + samples.count { buffer += [Float](repeating: 0, count: start + samples.count - buffer.count) }
        for (i, x) in samples.enumerated() { buffer[start + i] += Float(gain) * x }
    }

    func master(trim: Double) -> [Float] {
        guard !buffer.isEmpty else { return [] }
        // Block DC and the rumble a laptop speaker can't play.
        var out = [Float](repeating: 0, count: buffer.count)
        let pole = exp(-2 * Double.pi * 70 / rate)
        var x1 = 0.0, y1 = 0.0
        for i in buffer.indices {
            let x = Double(buffer[i])
            y1 = pole * (y1 + x - x1); x1 = x
            out[i] = Float(y1)
        }
        // Loudness of the sounding part only, so a short call isn't boosted by its gaps.
        let block = Int(rate * 0.01)
        let energy = stride(from: 0, to: out.count, by: block).map { start in
            out[start..<min(out.count, start + block)].reduce(0.0) { $0 + Double($1 * $1) } / Double(block)
        }
        let loudest = energy.max() ?? 0
        let sounding = energy.filter { $0 >= loudest * 0.03 }
        let rms = sqrt(sounding.reduce(0, +) / Double(max(1, sounding.count)))
        guard rms > 0 else { return out }
        let gain = 0.22 * trim / rms
        let fade = Int(rate * 0.003)
        for i in out.indices {
            var y = Double(out[i]) * gain
            let m = abs(y)
            if m > 0.8 { y = (y < 0 ? -1 : 1) * (0.8 + 0.18 * tanh((m - 0.8) / 0.18)) }
            let edge = min(1, Double(min(i, out.count - 1 - i)) / Double(fade))
            out[i] = Float(y * edge)
        }
        return out
    }
}
