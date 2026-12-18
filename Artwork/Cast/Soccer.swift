import CoreGraphics
import CoreText
import Foundation
import LoopCore
import simd

/// An original, lean athlete. All surfaces are constructed here; Biped only
/// supplies locomotion and joint lengths. Local x is forward, y up, z near.
struct SoccerCast: CastMember {
    let kit: SportsKit
    init(kit: SportsKit = SportsKit()) { self.kit = kit }

    private enum Ink: Int { case shirt, trim, shorts, socks, number, skin, blush, hair, hairLight, black, white, sole, boot, seam, eye, lip, collar, sclera, nail }
    private enum Nation: String { case kor, bra, arg, eng, fra, ger, esp, ita, jpn, mex }
    private var nation: Nation {
        guard let id = kit.teamID, id.hasPrefix("soccer-") else { return .kor }
        return Nation(rawValue: String(id.dropFirst("soccer-".count))) ?? .kor
    }
    private var colors: KitColors {
        var c = kit.colors(for: .soccer)
        // The 2026 Korea home combination uses black shorts, including the
        // default unselected team. Keep the correction local to this cast.
        // https://www.nike.com/us/es/t/shorts-de-f%C3%BAtbol-dri-fit-replica-de-corea-local-2026stadium-xTGEM3Qu/IB5419-010
        if nation == .kor && !kit.away { c.shorts = 0x181A25 }
        return c
    }
    private var collar: Int {
        switch nation {
        case .arg: kit.away ? 0x6CA8C9 : 0x182431
        case .fra: kit.away ? colors.shirt : 0xEDF3F1
        case .ita: kit.away ? 0x315A83 : 0xD5B46A
        case .jpn: kit.away ? 0x172642 : 0xE9EDF1
        case .mex: kit.away ? 0x155441 : 0xF5F1E7
        default: colors.trim
        }
    }
    private var edge: Int {
        switch nation {
        case .kor: kit.away ? 0x8F7DB5 : 0x8A1527
        case .bra: kit.away ? 0x70C3B8 : 0x50A67C
        case .arg: kit.away ? 0xDFEAF2 : 0x294A61
        case .eng: 0xCF2638
        case .fra: 0xCF2638
        case .ger: kit.away ? 0x65C8CB : 0xD63A35
        case .esp: kit.away ? 0x671F32 : 0xE8C64A
        case .ita: kit.away ? 0xC3D8E8 : 0x89AECB
        case .jpn: 0xBB2638
        case .mex: kit.away ? 0xA3ABA8 : 0xB72B37
        }
    }
    private var swatches: Swatches {
        let c = colors, skin = kit.tone.rgb
        return Swatches([c.shirt, c.trim, c.shorts, c.socks, c.ink, skin,
                         Self.colorMix(skin, 0x9c5447, 0.16), 0x211C18, 0x382D25,
                         0x11171e, 0xf9faf5, 0x29323a, 0x17232c, 0x63707b, 0x34281f,
                         Self.colorMix(skin, 0x743e36, 0.25), collar, 0xBDB9AE,
                         Self.colorMix(skin, 0xE6D0BF, 0.48)])
    }
    private func ink(_ i: Ink, _ page: Int, gloss: Float = 0) -> Paint {
        swatches.paint(i.rawValue, on: page, gloss: gloss)
    }
    private static func colorMix(_ a: Int, _ b: Int, _ t: Float) -> Int {
        func channel(_ shift: Int) -> Int { Int(mixf(Float(a >> shift & 255), Float(b >> shift & 255), t)) }
        return channel(16) << 16 | channel(8) << 8 | channel(0)
    }
    private static func cg(_ rgb: Int, alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    func tune(_ s: inout Biped.Study) {
        s.head = xy(0.55, 0.157); s.hat = 0.144
        s.shoulder = xy(0.53, 0.215); s.elbow = xy(0.53, 0.381)
        s.wrist = xy(0.54, 0.542); s.palm = xy(0.55, 0.574)
        s.hip = xy(0.526, 0.500); s.knee = xy(0.526, 0.720); s.heel = xy(0.526, 0.934)
        s.floor = 0.986; s.large = 0.94; s.shoulderSpan = 0.092
        s.thigh = 0.051; s.ankle = 0.023; s.pace = 3.15; s.span = 1.13
    }

    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.023, 0.031, 0.041, 0.65)
        g.light = V4(3.25, 1.35, 2.15, 1.15)
        g.tone = V4(1.02, 0.92, 0.015, 0.97)
        return g
    }

    func pages() -> [CGImage] {
        let shortsNumber = Self.luma(colors.shorts) > 0.45 ? 0x17232C : 0xF9FAF5
        return [swatches.page(), clothPage(.body), numberPage(colors.ink), clothPage(.sleeve),
                clothPage(.shorts), clothPage(.sock), numberPage(shortsNumber),
                skinPage(face: true), skinPage(face: false), hairPage(), equipmentPage()].compactMap { $0 }
    }

    private static func luma(_ rgb: Int) -> Float {
        let c = tint(rgb)
        return simd_dot(c * c, V(0.2126, 0.7152, 0.0722))
    }

    /// Transparent numerals preserve the full shirt pattern beneath them.
    /// A restrained outline keeps two digits readable at 100 body pixels.
    private func numberPage(_ rgb: Int) -> CGImage? {
        paintPage(width: 256, height: 320) { c in
            let number = String(min(99, max(0, kit.number)))
            let font = CTFontCreateWithName("HelveticaNeue-CondensedBlack" as CFString, number.count == 1 ? 252 : 214, nil)
            let attrs = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: Self.cg(rgb)] as CFDictionary
            let text = CFAttributedStringCreate(nil, number as CFString, attrs)!
            let line = CTLineCreateWithAttributedString(text)
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            c.saveGState(); c.translateBy(x: 0, y: 320); c.scaleBy(x: 1, y: -1)
            c.textPosition = CGPoint(x: (256 - bounds.width) / 2 - bounds.minX, y: (320 - bounds.height) / 2 - bounds.minY)
            let outline = Self.luma(rgb) > 0.5 || (nation == .fra && kit.away) ? 0x14202B : 0xF9FAF5
            c.setStrokeColor(Self.cg(outline)); c.setLineWidth(9); c.setLineJoin(.round)
            c.setTextDrawingMode(.stroke); CTLineDraw(line, c)
            c.textPosition = CGPoint(x: (256 - bounds.width) / 2 - bounds.minX, y: (320 - bounds.height) / 2 - bounds.minY)
            c.setTextDrawingMode(.fill)
            CTLineDraw(line, c); c.restoreGState()
        }
    }

    private enum ClothArea { case body, sleeve, shorts, sock }

    /// Original woven motifs and broad colour blocking, based on the 2026
    /// official references below. Manufacturer stripes, crests and logos are
    /// deliberately omitted. The representative combinations can vary from
    /// individual match-day shirt/shorts/sock combinations.
    private func clothPage(_ area: ClothArea) -> CGImage? {
        let width = area == .body ? 1024 : 256, height = area == .body ? 512 : 256
        return paintPage(width: width, height: height) { c in
            defer { fabric(c, area: area, width: width, height: height) }
            c.scaleBy(x: CGFloat(width), y: CGFloat(height))
            let base = area == .sock ? colors.socks : area == .shorts ? colors.shorts : colors.shirt
            c.setFillColor(Self.cg(base)); c.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            func band(_ y: CGFloat, _ h: CGFloat, _ rgb: Int) {
                c.setFillColor(Self.cg(rgb)); c.fill(CGRect(x: 0, y: y, width: 1, height: h))
            }
            if area == .shorts {
                for x: CGFloat in [0.25, 0.75] {
                    let seam = nation == .kor && !kit.away ? colors.shirt : collar
                    c.setFillColor(Self.cg(seam)); c.fill(CGRect(x: x - 0.032, y: 0.06, width: 0.064, height: 0.94))
                    c.setFillColor(Self.cg(edge)); c.fill(CGRect(x: x + 0.025, y: 0.1, width: 0.012, height: 0.9))
                }
                band(0.94, 0.025, collar)
                return
            }
            if area == .sock {
                let bands: [Int]
                switch nation {
                case .kor: bands = kit.away ? [colors.trim, colors.socks] : [0x181A25, colors.socks]
                case .bra: bands = kit.away ? [0xF7D54A, 0x70C3B8] : [0x16764C, 0x2145A0]
                case .arg: bands = kit.away ? [0x6CA8C9, 0xDFEAF2] : [0x75B6E5, 0xFFFFFF, 0x182431]
                case .eng: bands = [0x18243C, 0xFFFFFF, 0xCF2638]
                case .fra: bands = [0x193B83, 0xFFFFFF, 0xCF2638]
                case .ger: bands = kit.away ? [0x65C8CB, 0x192B43] : [0x111820, 0xD63A35, 0xE2B849]
                case .esp: bands = kit.away ? [0x671F32, 0xA89A58] : [0x173663, 0xB91D33, 0xE8C64A]
                case .ita: bands = [0xD5B46A, 0x315A83, 0xE9F2F5]
                case .jpn: bands = [0x172642, 0xFFFFFF, 0xBB2638]
                case .mex: bands = [0x155441, 0xF1EFE6, 0xB72B37]
                }
                for (i, color) in bands.enumerated() { band(CGFloat(i) * 0.038, 0.034, color) }
                c.setFillColor(Self.cg(Self.colorMix(base, 0xFFFFFF, 0.13)))
                for x in stride(from: 0.0, through: 1.0, by: 0.025) {
                    c.fill(CGRect(x: x, y: 0.19, width: 0.004, height: 0.81))
                }
                return
            }
            field(c, sleeve: area == .sleeve)
            if area == .sleeve {
                let cuffs: [Int]
                switch nation {
                case .eng: cuffs = [0x18243C, 0xFFFFFF, 0xCF2638]
                case .fra: cuffs = [0x193B83, 0xFFFFFF, 0xCF2638]
                case .mex: cuffs = kit.away ? [0x155441, 0xF1EFE6] : [0xF1EFE6, 0xB72B37, 0x155441]
                case .ita: cuffs = kit.away ? [0x315A83, 0xD5B46A] : [0x1765AC, 0xD5B46A]
                case .ger: cuffs = kit.away ? [0x65C8CB, colors.shirt] : [0x111820, 0xD63A35, 0xE2B849]
                default: cuffs = [collar, colors.shirt]
                }
                for (i, color) in cuffs.enumerated() { band(0.82 + CGFloat(i) * 0.048, 0.048, color) }
                // A single inset shoulder panel is original tailoring rather
                // than a reproduction of a manufacturer's trademark stripes.
                if [.arg, .esp, .ita, .jpn, .mex].contains(nation) {
                    c.setFillColor(Self.cg(nation == .ita ? colors.trim : collar))
                    c.fill(CGRect(x: 0.42, y: 0.04, width: 0.16, height: 0.54))
                }
            } else {
                for x: CGFloat in [0.25, 0.75] {
                    let seam = nation == .eng ? edge : nation == .bra && kit.away ? 0x70C3B8 : colors.trim
                    c.setFillColor(Self.cg(seam)); c.fill(CGRect(x: x - 0.009, y: 0.18, width: 0.018, height: 0.82))
                }
            }
        }
    }

    private func field(_ c: CGContext, sleeve: Bool) {
        func polygon(_ points: [(CGFloat, CGFloat)], _ rgb: Int, _ alpha: CGFloat = 1) {
            c.setFillColor(Self.cg(rgb, alpha: alpha)); c.beginPath()
            c.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) }); c.closePath(); c.fillPath()
        }
        func line(_ points: [(CGFloat, CGFloat)], _ rgb: Int, width: CGFloat, alpha: CGFloat = 1) {
            c.setStrokeColor(Self.cg(rgb, alpha: alpha)); c.setLineWidth(width); c.setLineJoin(.round)
            c.beginPath(); c.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) }); c.strokePath()
        }
        let base = colors.shirt
        switch nation {
        case .kor:
            // Red tiger-camouflage / purple floral print; black home cuffs.
            // https://www.nike.com/t/south-korea-national-team-2026-match-home-mens-nike-aero-fit-soccer-jersey-ev2gV30e
            // https://www.nike.com/at/en/t/korea-2026-stadium-away-dri-fit-football-replica-jersey-p5ubZqET/IB5386-567
            if kit.away { flowers(c, color: 0x9985BC, stems: 0x365F9B, sleeve: sleeve) }
            else {
                for row in 0..<9 { for col in 0..<10 {
                    let x = CGFloat(col) * 0.11 + CGFloat(row % 2) * 0.035, y = CGFloat(row) * 0.13
                    polygon([(x, y), (x + 0.085, y + 0.045), (x + 0.028, y + 0.06), (x + 0.103, y + 0.12), (x + 0.013, y + 0.083)], 0x7D1828, 0.43)
                } }
            }
        case .bra:
            // Canary/green home; blue-black away with teal panels and yellow seams.
            // https://www.nike.com/t/brazil-2026-stadium-home-mens-dri-fit-soccer-replica-jersey-GLz3n7bY/IF7054-724
            // https://www.nike.com/nl/en/t/brazil-national-team-2026-match-away-aero-fit-football-shirt-xW60BHM1/IU1074-417
            for i in 0..<15 {
                let x = CGFloat(i) / 14
                if kit.away {
                    polygon([(x - 0.035, 0), (x + 0.025, 0.25), (x - 0.016, 0.58), (x + 0.024, 1), (x - 0.025, 1), (x - 0.045, 0.48)], 0x101820, 0.88)
                } else {
                    for row in 0..<6 { let y = CGFloat(row) * 0.2
                        line([(x, y), (x + 0.028, y + 0.09), (x, y + 0.17), (x - 0.028, y + 0.09), (x, y)], 0xCCB842, width: 0.003, alpha: 0.48)
                    }
                }
            }
        case .arg:
            // Both official adidas collections: three blue tones in white
            // vertical home stripes; blue flowing ornament on a dark away.
            // https://news.adidas.com/world-cup-2026/adidas-reveals-largest-ever-collection-of-home-kits-ahead-of-fifa-world-cup-2026-/s/a62a06a3-ea5a-4cb7-a585-0379b40ab18f
            // https://news.adidas.com/world-cup-2026/adidas-returns-the-trefoil-to-the-fifa-world-cup--for-the-first-time-in-36-years-with-launch-of-away/s/7e665ee4-0c98-4d79-85f7-1fe089e0e56c
            if kit.away { flowers(c, color: 0x6CA8C9, stems: 0x365B78, sleeve: sleeve, petals: false) }
            else {
                c.setFillColor(Self.cg(0xFFFFFF)); c.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
                for i in 0..<14 where i % 2 == 0 {
                    let x = CGFloat(i) / 14
                    c.saveGState(); c.clip(to: CGRect(x: x, y: 0, width: 1.0 / 14, height: 1))
                    let colors = [Self.cg(0xA0D3EF), Self.cg(0x75B6E5), Self.cg(0x4C95C7)] as CFArray
                    if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.58, 1]) {
                        c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 1), options: [])
                    }
                    c.restoreGState()
                }
            }
        case .eng:
            // White/red editions share textured cloth and navy/red collar trim.
            // https://www.englandfootball.com/articles/2026/Mar/20/new-three-lions-england-kit-revealed-20262003
            // https://www.nike.com/gb/t/england-national-team-2026-stadium-home-dri-fit-football-shirt-UkzrxF5r/IB5290-100
            for row in 0..<9 { for col in 0..<18 {
                let x = CGFloat(col) / 18, y = CGFloat(row) / 9
                line([(x, y + 0.1), (x + 0.025, y), (x + 0.05, y + 0.1)], Self.colorMix(base, 0x18243C, 0.15), width: 0.003, alpha: 0.55)
            } }
        case .fra:
            // Blue/copper home with a pale fold collar; mint/copper away.
            // https://www.nike.com/fr/t/maillot-de-foot-nike-dri-fit-france-2026-stadium-domicile-pour-homme-SBiElzli/IB5300-480
            // https://www.nike.com/at/en/w/football-france-away-1gdj0z6p0slz9wree
            for x in stride(from: 0.0, through: 1.0, by: kit.away ? 0.035 : 0.07) {
                line([(x, 0), (x, 1)], kit.away ? 0xEFF8F3 : 0x122B64, width: kit.away ? 0.003 : 0.025, alpha: kit.away ? 0.7 : 0.38)
            }
        case .ger:
            // Official home chevrons / interlocking navy-away chevrons.
            // https://news.adidas.com/world-cup-2026/adidas-reveals-largest-ever-collection-of-home-kits-ahead-of-fifa-world-cup-2026-/s/a62a06a3-ea5a-4cb7-a585-0379b40ab18f
            // https://news.adidas.com/world-cup-2026/adidas-returns-the-trefoil-to-the-fifa-world-cup--for-the-first-time-in-36-years-with-launch-of-away/s/7e665ee4-0c98-4d79-85f7-1fe089e0e56c
            if kit.away {
                for row in 0..<7 { for col in 0..<7 {
                    let x = CGFloat(col) * 0.16, y = CGFloat(row) * 0.17
                    line([(x - 0.08, y), (x, y + 0.09), (x + 0.08, y)], 0x35506B, width: 0.027, alpha: 0.76)
                } }
            } else if !sleeve {
                for center: CGFloat in [0, 0.5, 1] {
                    for (i, color) in [0x111820, 0xD63A35, 0xE2B849].enumerated() {
                        let y = 0.06 + CGFloat(i) * 0.035
                        line([(center - 0.19, y), (center, y + 0.16), (center + 0.19, y)], color, width: i == 0 ? 0.037 : 0.022)
                    }
                }
            }
        case .esp:
            // Yellow home pinstripes / warm manuscript-like away texture.
            // https://news.adidas.com/world-cup-2026/adidas-reveals-largest-ever-collection-of-home-kits-ahead-of-fifa-world-cup-2026-/s/a62a06a3-ea5a-4cb7-a585-0379b40ab18f
            // https://news.adidas.com/world-cup-2026/adidas-returns-the-trefoil-to-the-fifa-world-cup--for-the-first-time-in-36-years-with-launch-of-away/s/7e665ee4-0c98-4d79-85f7-1fe089e0e56c
            if kit.away { flowers(c, color: 0xBCAF83, stems: 0xD6CEB5, sleeve: sleeve, petals: false) }
            else { for x in stride(from: 0.0, through: 1.0, by: 0.045) { line([(x, 0), (x, 1)], 0xE8C64A, width: 0.004, alpha: 0.85) } }
        case .ita:
            // Laurel-like tonal home weave and gold trim; tailored away weave.
            // https://www.adidas.ie/italy
            // https://news.adidas.com/world-cup-2026/adidas-returns-the-trefoil-to-the-fifa-world-cup--for-the-first-time-in-36-years-with-launch-of-away/s/7e665ee4-0c98-4d79-85f7-1fe089e0e56c
            if kit.away {
                for x in stride(from: -1.0, through: 1.0, by: 0.025) {
                    line([(x, 0), (x + 1, 1)], 0xA7C1D4, width: 0.004, alpha: 0.65)
                    line([(x + 1, 0), (x, 1)], 0xFFFFFF, width: 0.006)
                }
            } else { flowers(c, color: 0x4C8BB8, stems: 0x296995, sleeve: sleeve, petals: false) }
        case .jpn:
            // Ash-blue horizon lines / twelve-colour away rain stripe graphic.
            // https://news.adidas.com/world-cup-2026/adidas-reveals-largest-ever-collection-of-home-kits-ahead-of-fifa-world-cup-2026-/s/a62a06a3-ea5a-4cb7-a585-0379b40ab18f
            // https://news.adidas.com/world-cup-2026/adidas-returns-the-trefoil-to-the-fifa-world-cup--for-the-first-time-in-36-years-with-launch-of-away/s/7e665ee4-0c98-4d79-85f7-1fe089e0e56c
            if kit.away {
                let rainbow = [0x77B3C9, 0x8AAA98, 0xB5AF75, 0xD4A17F, 0xD28B96, 0x9E91B4, 0x7FA7C6, 0x8BC2B7, 0xB9C77F, 0xD5B07B, 0xBBA0B4, 0x9CB5CA]
                for center: CGFloat in [0, 0.5, 1] {
                    for (i, color) in rainbow.enumerated() {
                        let x = center + (CGFloat(i) - 5.5) * 0.021
                        line([(x, 0), (x, 0.98)], color, width: 0.004, alpha: 0.8)
                    }
                    line([(center, 0), (center, 1)], 0xBB2638, width: 0.012)
                }
            } else {
                for row in 0..<10 {
                    let y = CGFloat(row) * 0.108
                    line([(0, y), (0.18, y + 0.035), (0.39, y - 0.025), (0.6, y + 0.018), (0.82, y - 0.03), (1, y)], 0x95B8CF, width: row % 3 == 0 ? 0.012 : 0.005, alpha: 0.6)
                }
            }
        case .mex:
            // Abstract original stepped geometry, never a copied historic glyph.
            // https://www.adidas.co.za/KA6061.html
            // https://news.adidas.com/world-cup-2026/adidas-returns-the-trefoil-to-the-fifa-world-cup--for-the-first-time-in-36-years-with-launch-of-away/s/7e665ee4-0c98-4d79-85f7-1fe089e0e56c
            if kit.away {
                for row in 0..<8 { for col in 0..<14 {
                    let x = CGFloat(col) * 0.08, y = CGFloat(row) * 0.14
                    line([(x, y), (x + 0.02, y), (x + 0.02, y + 0.04), (x + 0.04, y + 0.04), (x + 0.04, y + 0.08), (x + 0.06, y + 0.08)], 0xA3ABA8, width: 0.008, alpha: 0.7)
                } }
            } else {
                for center: CGFloat in [0, 0.5, 1] { for ring in 1...5 {
                    let x = CGFloat(ring) * 0.033, y = CGFloat(ring) * 0.084
                    line([(center - x, 0.5), (center - x, 0.5 - y / 2), (center - x / 2, 0.5 - y / 2), (center - x / 2, 0.5 - y), (center + x / 2, 0.5 - y), (center + x / 2, 0.5 - y / 2), (center + x, 0.5 - y / 2), (center + x, 0.5 + y / 2), (center + x / 2, 0.5 + y / 2), (center + x / 2, 0.5 + y), (center - x / 2, 0.5 + y), (center - x, 0.5)], 0x073F2C, width: 0.014, alpha: 0.66)
                } }
            }
        }
    }

    /// A deterministic botanical weave; the curves are constructed here and
    /// are not traced from any team's artwork.
    private func flowers(_ c: CGContext, color: Int, stems: Int, sleeve: Bool, petals: Bool = true) {
        let columns = sleeve ? 4 : 10
        c.setLineWidth(0.004)
        for col in 0..<columns { for row in 0..<5 {
            let x = CGFloat(col) / CGFloat(columns) + 0.025 * CGFloat(row % 2), y = CGFloat(row) * 0.23
            c.setStrokeColor(Self.cg(stems, alpha: 0.7)); c.beginPath()
            c.move(to: CGPoint(x: x, y: y + 0.24)); c.addCurve(to: CGPoint(x: x + 0.025, y: y), control1: CGPoint(x: x - 0.025, y: y + 0.15), control2: CGPoint(x: x + 0.055, y: y + 0.09)); c.strokePath()
            c.setFillColor(Self.cg(color, alpha: 0.55))
            for i in 0..<(petals ? 5 : 3) {
                c.saveGState(); c.translateBy(x: x + 0.015, y: y + 0.07 + CGFloat(petals ? 0 : i) * 0.055)
                c.rotate(by: CGFloat(i) * (petals ? 1.2566 : 1.7))
                c.fillEllipse(in: CGRect(x: -0.009, y: -0.055, width: 0.018, height: petals ? 0.07 : 0.045)); c.restoreGState()
            }
        } }
    }

    /// A fixed integer noise field avoids texture shimmer between appearances.
    private static func noise(_ x: Int, _ y: Int, salt: UInt32 = 0) -> Float {
        var h = UInt32(truncatingIfNeeded: x) &* 374_761_393
        h = h &+ UInt32(truncatingIfNeeded: y) &* 668_265_263 &+ salt
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return Float((h ^ (h >> 16)) & 0xFFFF) / 65535
    }

    private static func bump(_ x: Float, _ width: Float) -> Float { exp(-pow(x / width, 2)) }

    /// Material maps are painted from anatomy and small-scale structure,
    /// without photographic assets or a face tied to a real player.
    private func skinPage(face: Bool) -> CGImage? {
        if face, let image = PortraitMaterial.page(.soccer, tone: kit.tone.rgb) { return image }
        let width = 512, height = 512, base = tint(kit.tone.rgb)
        return paintPage(width: width, height: height) { c in
            guard let data = c.data else { return }
            let bytes = data.assumingMemoryBound(to: UInt8.self)
            for row in 0..<height { for col in 0..<width {
                let u = Float(col) / Float(width - 1), v = Float(row) / Float(height - 1)
                let a = (u - 0.5) * 2 * Float.pi, y = 0.14 - v * 0.145
                var value = base
                let pore = Self.noise(col, row) - 0.5
                let soft = Self.noise(col / 8, row / 8, salt: 19) - 0.5
                value *= 1 + pore * 0.032 + soft * 0.015
                if face {
                    let front = max(0, cos(a))
                    let cheek = Self.bump(y - 0.049, 0.023) * (Self.bump(a - 0.66, 0.35) + Self.bump(a + 0.66, 0.35))
                    let nose = Self.bump(a, 0.20) * Self.bump(y - 0.044, 0.017)
                    let ears = Self.bump(abs(a) - 1.55, 0.26) * Self.bump(y - 0.06, 0.028)
                    let warmth = min(0.18, 0.11 * cheek + 0.09 * nose + 0.14 * ears)
                    value = mix3(value, value * V(1.12, 0.86, 0.78), warmth)
                    let socket = Self.bump(y - 0.074, 0.008) * (Self.bump(a - 0.43, 0.23) + Self.bump(a + 0.43, 0.23))
                    let underEye = Self.bump(y - 0.062, 0.005) * (Self.bump(a - 0.43, 0.25) + Self.bump(a + 0.43, 0.25))
                    let jaw = Self.bump(y - 0.008, 0.013) * front
                    let temples = Self.bump(abs(a) - 1.04, 0.26) * Self.bump(y - 0.079, 0.026)
                    let eyeLight: Float = 1 - 0.13 * socket - 0.045 * underEye
                    let faceLight: Float = eyeLight - 0.055 * jaw - 0.06 * temples
                    value *= faceLight
                    let beard = Self.bump(y - 0.017, 0.024) * front * 0.07
                    value = mix3(value, value * V(0.65, 0.71, 0.76), beard)
                    let forehead = Self.bump(y - 0.105, 0.026) * front
                    value *= 1 + 0.025 * forehead
                    let browU = sat((abs(a) - 0.18) / 0.62)
                    let browY = 0.0825 + 0.0017 * sin(browU * .pi) - 0.0018 * browU
                    let brow = Self.bump(y - browY, 0.0012) * ease((abs(a) - 0.14) / 0.09) * ease((0.86 - abs(a)) / 0.12)
                    value = mix3(value, tint(0x2B211B), 0.43 * brow)
                    let foldAngle = 0.19 + (0.047 - y) * 7
                    let fold = Self.bump(abs(a) - foldAngle, 0.035) * ease((y - 0.017) / 0.01) * ease((0.051 - y) / 0.01)
                    value *= 1 - 0.04 * fold
                    if cheek > 0.2 && Self.noise(col, row, salt: 197) > 0.995 { value *= 0.84 }
                } else {
                    let tendon = Self.bump(u - 0.23, 0.028) + Self.bump(u - 0.78, 0.028)
                    value *= 1 - 0.025 * tendon
                    value = mix3(value, value * V(0.81, 0.96, 0.91), 0.025 * Self.bump(u - 0.60 - 0.05 * sin(v * 9), 0.007))
                }
                let q = row * c.bytesPerRow + col * 4
                bytes[q] = UInt8(sat(value.x) * 255); bytes[q + 1] = UInt8(sat(value.y) * 255)
                bytes[q + 2] = UInt8(sat(value.z) * 255); bytes[q + 3] = 255
            } }
        }
    }

    private var cut: HeadStudy.Cut {
        switch kit.hair {
        case .shaved: .stubble
        case .cropped: .crop
        case .curls: .curls
        case .tied: .tied
        }
    }

    private func hairPage() -> CGImage? {
        if let image = PortraitMaterial.hair(cut, tone: kit.tone.rgb) { return image }
        let width = 512, height = 256
        let shaved = kit.hair == .shaved
        let base = shaved ? blend(tint(kit.tone.rgb), tint(0x211C18), 0.15) : tint(0x211C18)
        return paintPage(width: width, height: height) { c in
            guard let data = c.data else { return }
            let bytes = data.assumingMemoryBound(to: UInt8.self)
            for row in 0..<height { for col in 0..<width {
                let u = Float(col) / Float(width), v = Float(row) / Float(height)
                let strand = sin(2 * .pi * (u * 115 + 0.5 * sin(v * 3.7)))
                let n = Self.noise(col, row, salt: 12)
                let fiber = shaved ? (n > 0.88 ? -0.14 : 0.01) : 0.14 * strand + 0.12 * (n - 0.5)
                let color = base * (1 + fiber) + (shaved ? V.zero : V(repeating: 0.014 * max(0, strand)))
                let q = row * c.bytesPerRow + col * 4
                bytes[q] = UInt8(sat(color.x) * 255); bytes[q + 1] = UInt8(sat(color.y) * 255)
                bytes[q + 2] = UInt8(sat(color.z) * 255); bytes[q + 3] = 255
            } }
        }
    }

    private func equipmentPage() -> CGImage? {
        paintPage(width: 512, height: 512) { c in
            guard let data = c.data else { return }
            let bytes = data.assumingMemoryBound(to: UInt8.self)
            for row in 0..<512 { for col in 0..<512 {
                let top = row < 256, right = col >= 256
                let rgb = top ? (right ? 0xECEDE6 : 0x142129) : (right ? 0x293137 : 0x15191B)
                let n = Self.noise(col, row, salt: 981)
                let pebble = sin(Float(col) * 1.7) * cos(Float(row) * 1.3)
                let value = tint(rgb) * (0.98 + 0.025 * n + 0.018 * pebble)
                let q = row * c.bytesPerRow + col * 4
                bytes[q] = UInt8(sat(value.x) * 255); bytes[q + 1] = UInt8(sat(value.y) * 255)
                bytes[q + 2] = UInt8(sat(value.z) * 255); bytes[q + 3] = 255
            } }
        }
    }

    private func fabric(_ c: CGContext, area: ClothArea, width: Int, height: Int) {
        c.flush()
        guard let bytes = c.data?.assumingMemoryBound(to: UInt8.self) else { return }
        let w = Float(width), h = Float(height)
        let warp = KitWeave.coverage(width, pitch: w / 250, width: w * 0.0009)
        let weft = KitWeave.coverage(height, pitch: h / 125, width: h * 0.0012)
        let seams = area == .body || area == .shorts
            ? KitWeave.coverage(width, pitch: w / 2, width: w * 0.004, phase: w * 0.238)
            : nil
        let stride = c.bytesPerRow
        for row in 0..<height {
            let horizontal = 1 - weft[row] * 0.07 * (1 - 0.73)
            let seamWeight: Float = sat(Float(row + 1) - h * 0.16) * 0.12 * (1 - 0.28)
            for col in 0..<width {
                let vertical = 1 - warp[col] * 0.09 * (1 - 0.65)
                let seam = 1 - (seams?[col] ?? 0) * seamWeight
                let fiber = 1 + (Self.noise(col, row, salt: 61) - 0.5) * 0.026
                let gain = horizontal * vertical * seam * fiber
                let q = row * stride + col * 4
                for i in q..<(q + 3) { bytes[i] = UInt8(min(255, (Float(bytes[i]) * gain).rounded())) }
            }
        }
    }

    private enum Part {
        static let fingersL: [Bone] = [.prop0, .prop1, .prop2, .prop3]
        static let fingersR: [Bone] = [.prop4, .prop5, .prop6, .prop7]
        static let lids = Bone.prop8
        static let tail = Bone.prop9
        static let kneeL: [Bone] = [.prop10, .prop11, .prop12]
        static let kneeR: [Bone] = [.prop13, .prop14, .prop15]
        static let elbowL: [Bone] = [.prop16, .prop17, .prop18]
        static let elbowR: [Bone] = [.prop19, .prop20, .prop21]
    }

    func build(_ mesh: inout Skin, paint: Int) {
        // Also works when routed through a rig which already built a study.
        if !mesh.indices.isEmpty { mesh.remove(Set(Bone.allCases)) }
        head(&mesh, paint)
        shirt(&mesh, paint)
        for near in [true, false] { limbs(&mesh, paint, near: near) }
        jointSkin(&mesh, paint, upper: .thighL, lower: .calfL, rings: Part.kneeL, length: 0.226, radii: (0.034, 0.030), span: 0.032)
        jointSkin(&mesh, paint, upper: .thighR, lower: .calfR, rings: Part.kneeR, length: 0.226, radii: (0.034, 0.030), span: 0.032)
        jointSkin(&mesh, paint, upper: .armL, lower: .elbowL, rings: Part.elbowL, length: 0.166, radii: (0.029, 0.026), span: 0.030)
        jointSkin(&mesh, paint, upper: .armR, lower: .elbowR, rings: Part.elbowR, length: 0.166, radii: (0.029, 0.026), span: 0.030)
        ball(&mesh, paint)
        AthleteTailoring.bindWaist(&mesh)
        AthleteTailoring.bindHips(&mesh)
        AthleteTailoring.compact(&mesh)
    }

    /// Surface normals are computed from the actual grid, including folds.
    private func surface(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint,
                         rows: Int = 16, sides: Int = 24, closed: Bool = true,
                         uv: ((Float, Float) -> UV)? = nil, at: (Float, Float) -> V) {
        let cols = sides + 1
        var grid = [V](), points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows {
            for i in 0...sides { grid.append(at(Float(j) / Float(rows), Float(closed && i == sides ? 0 : i) / Float(sides))) }
        }
        let center = grid.reduce(V.zero, +) / Float(grid.count)
        var normals = [V](), outward: Float = 0
        for j in 0...rows {
            for i in 0...sides {
                let l = closed ? (i == 0 ? sides - 1 : i - 1) : max(0, i - 1)
                let r = closed ? (i == sides ? 1 : i + 1) : min(sides, i + 1)
                let du = grid[j * cols + r] - grid[j * cols + l]
                let dv = grid[min(rows, j + 1) * cols + i] - grid[max(0, j - 1) * cols + i]
                let n = simd_cross(dv, du)
                let unit = simd_length_squared(n) > 1e-21 ? simd_normalize(n) : (j == 0 ? up3 : -up3)
                normals.append(unit); outward += simd_dot(unit, grid[j * cols + i] - center)
            }
        }
        for j in 0...rows {
            for i in 0...sides {
                let q = j * cols + i
                points.append((grid[q], normals[q] * (outward < 0 ? -1 : 1), uv?(Float(j) / Float(rows), Float(i) / Float(sides))))
                if j < rows && i < sides {
                    let a = UInt32(q), b = a + UInt32(cols)
                    triangles += [a, a + 1, b, a + 1, b + 1, b]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    private func through(_ keys: [(Float, Float)], _ x: Float) -> Float {
        guard let first = keys.first, let last = keys.last else { return 0 }
        if x <= first.0 { return first.1 }; if x >= last.0 { return last.1 }
        for i in 1..<keys.count where x <= keys[i].0 {
            let a = keys[i - 1], b = keys[i]
            return mixf(a.1, b.1, ease((x - a.0) / (b.0 - a.0)))
        }
        return last.1
    }

    private func profile(_ keys: [(Float, Float)], _ x: Float) -> Float {
        guard let first = keys.first, let last = keys.last else { return 0 }
        if x <= first.0 { return first.1 }; if x >= last.0 { return last.1 }
        var i = 0
        while i < keys.count - 2 && keys[i + 1].0 < x { i += 1 }
        let a = keys[i], b = keys[i + 1], before = keys[max(0, i - 1)], after = keys[min(keys.count - 1, i + 2)]
        let width = b.0 - a.0, t = (x - a.0) / width, t2 = t * t, t3 = t2 * t
        let m0 = (b.1 - before.1) / max(0.00001, b.0 - before.0) * width
        let m1 = (after.1 - a.1) / max(0.00001, after.0 - a.0) * width
        return (2 * t3 - 3 * t2 + 1) * a.1 + (t3 - 2 * t2 + t) * m0
            + (-2 * t3 + 3 * t2) * b.1 + (t3 - t2) * m1
    }

    private func skull(_ y: Float, _ a: Float) -> V {
        HeadStudy(.soccer).point(y, a)
    }

    private func faceAt(_ y: Float, z: Float) -> V {
        let half = max(0.001, HeadStudy(.soccer).width(y))
        return skull(y, asin(max(-0.99, min(0.99, z / half))))
    }

    private func head(_ mesh: inout Skin, _ p: Int) {
        let skin = Paint(p + 8, 0.5, 0.5, gloss: 0.07).finished(.skin)
        let photographed = PortraitMaterial.available
        let portrait = Paint(p + 7, 0.5, 0.5, gloss: 0.09).finished(photographed ? .photograph : .plain)
        surface(&mesh, .head, portrait, rows: 72, sides: 96,
                uv: { v, u in UV(u, v) }) { v, u in
            skull(mixf(0.14, -0.006, v), (u - 0.5) * 2 * Float.pi)
        }
        surface(&mesh, .neck, skin, rows: 22, sides: 36, uv: { v, u in UV(u, v) }) { v, u in
            let y = mixf(0.008, -0.095, v), a = (u - 0.5) * 2 * Float.pi
            let r = 0.028 + 0.0035 * pow(v, 3) + 0.0045 * pow(1 - v, 3)
            let tendon = 0.0015 * Self.bump(abs(a) - 0.9 - 0.4 * v, 0.22) * sin(v * .pi)
            let tuck = ease((v - 0.67) / 0.33)
            return V(0.0015 * tuck + (r + tendon - 0.003 * tuck) * cos(a), y, (r + tendon) * sin(a))
        }
        // A soft nape/jaw transition bridges the independently moving head
        // and cervical bone, including a downward glance.
        mesh.ball(.head, skin, at: V(0.013, 0.011, 0), radii: V(0.027, 0.019, 0.027), rings: 24, sides: 32)
        if !photographed { mouth(&mesh, p) }
        for s: Float in [-1, 1] {
            HeadStudy(.soccer).ear(&mesh, side: s, skin: skin)
            if photographed {
                let centre = faceAt(0.0713, z: s * 0.019)
                mesh.ball(Part.lids, skin, at: V(centre.x + 0.0016, 0, centre.z),
                          radii: V(0.0025, 0.0043, 0.012), rings: 12, sides: 20)
                continue
            }
            mesh.ball(.head, skin, at: V(0.082, 0.039, s * 0.008), radii: V(0.005, 0.004, 0.005), rings: 12, sides: 16)
            mesh.ball(.head, ink(.lip, p), at: V(0.085, 0.0366, s * 0.0065), radii: V(0.0015, 0.0008, 0.0018), rings: 8, sides: 10)
            func eyePoint(_ u: Float, _ v: Float) -> V {
                let z = s * mixf(0.008, 0.030, u), h = pow(max(0, sin(u * .pi)), 0.72)
                let y = 0.0707 + u * 0.0013 + mixf(-0.0027, 0.0034, v) * h
                return faceAt(y, z: z) + V(0.0011 + 0.0012 * sin(u * .pi) * sin(v * .pi), 0, 0)
            }
            surface(&mesh, .head, ink(.sclera, p, gloss: 0.19), rows: 8, sides: 24, closed: false) { v, u in eyePoint(u, v) }
            for upper in [false, true] {
                for i in 1...20 {
                    let a = eyePoint(Float(i - 1) / 20, upper ? 1 : 0) + V(0.0004, 0, 0)
                    let b = eyePoint(Float(i) / 20, upper ? 1 : 0) + V(0.0004, 0, 0)
                    mesh.rod(.head, skin, from: a, to: b, radius: upper ? 0.0011 : 0.0008, sides: 7)
                }
            }
            let iris = eyePoint(0.49, 0.47) + V(0.0007, 0, 0)
            mesh.ball(.head, ink(.eye, p, gloss: 0.24), at: iris, radii: V(0.0008, 0.0027, 0.0032), rings: 14, sides: 20)
            mesh.ball(.head, ink(.black, p, gloss: 0.26), at: iris + V(0.0006, 0, 0), radii: V(0.0005, 0.0015, 0.0016), rings: 12, sides: 16)
            mesh.ball(.head, ink(.sclera, p), at: iris + V(0.001, 0.001, s * 0.0006), radii: V(0.0003, 0.00045, 0.00045), rings: 6, sides: 8)
            mesh.ball(Part.lids, skin, at: V(iris.x + 0.0004, 0, iris.z), radii: V(0.0025, 0.0043, 0.012), rings: 12, sides: 20)
            for i in 0..<45 {
                let u = Float(i) / 44, z = s * mixf(0.008, 0.033, u)
                let y = 0.0825 + 0.0017 * sin(u * .pi) - 0.0018 * u
                let a = faceAt(y - 0.001, z: z) + V(0.00065, 0, 0)
                let b = faceAt(y + 0.0008, z: z + s * 0.0007) + V(0.00065, 0, 0)
                mesh.rod(.head, ink(i % 5 == 0 ? .hairLight : .hair, p), from: a, to: b, radius: 0.0002 + 0.00012 * sin(u * .pi), end: 0.00012, sides: 5)
            }
        }
        hair(&mesh, p)
    }

    private func mouth(_ mesh: inout Skin, _ p: Int) {
        surface(&mesh, .head, ink(.lip, p, gloss: 0.12), rows: 5, sides: 24, closed: false) { v, u in
            let z = mixf(-0.015, 0.015, u), bow = 0.0006 * cos(u * 4 * .pi)
            let y = 0.024 + bow + (v - 0.5) * 0.005 * sin(u * .pi)
            return faceAt(y, z: z) + V(0.0014 * sin(u * .pi) * sin(v * .pi), 0, 0)
        }
        var lastMouth: V?
        for i in 0...16 {
            let u = Float(i) / 16, z = mixf(-0.014, 0.014, u)
            let point = faceAt(0.0238 + 0.0005 * cos(u * 4 * .pi), z: z) + V(0.0015, 0, 0)
            if let lastMouth { mesh.rod(.head, ink(.lip, p), from: lastMouth, to: point, radius: 0.00045, sides: 6) }
            lastMouth = point
        }
    }

    private func hair(_ mesh: inout Skin, _ p: Int) {
        let hair = Paint(p + 9, 0.5, 0.5, gloss: cut == .stubble ? 0.03 : 0.10).finished(.hair)
        HeadStudy(.soccer).hair(&mesh, cut: cut, paint: hair)
        if kit.hair == .tied {
            mesh.ball(.head, hair, at: V(-0.031, 0.108, 0), radii: V(0.020, 0.022, 0.019), patch: UV(0.35, 0.45), rings: 24, sides: 28)
            mesh.ball(.head, ink(.trim, p), at: V(-0.048, 0.104, 0), radii: V(0.003, 0.013, 0.013), rings: 12, sides: 18)
            // Loosely gathered locks follow the existing swaying tail joint.
            func flow(_ t: Float, angle: Float, scale: Float) -> V {
                let arc = sin(.pi * t)
                let wave = 1 + 0.07 * sin(9 * angle + 5 * t) + 0.053 * cos(15 * angle - 7 * t)
                let r: Float = scale * (0.008 + 0.009 * arc) * (1 - 0.67 * pow(t, 2)) * wave
                let x: Float = -0.026 * t - 0.019 * arc + 0.005 * sin(.pi * 2 * t)
                return V(x + r * cos(angle), -0.077 * t + 0.011 * arc, 0.005 * arc + r * sin(angle))
            }
            for lock in 0...17 {
                let a = Float(lock) * 2 * Float.pi / 17
                let end = lock == 0 ? 0.93 : 0.88 + 0.12 * Self.noise(lock, 159, salt: 87)
                let thick: Float = lock == 0 ? 1 : 0.16 + 0.09 * sin(a * 4)
                surface(&mesh, Part.tail, hair, rows: lock == 0 ? 28 : 14, sides: lock == 0 ? 40 : 6,
                        uv: { v, u in UV(u, 0.15 + v * 0.80) }) { v, u in
                    let t = v * end
                    let off = lock == 0 ? V.zero : flow(t, angle: a + 0.56 * t, scale: 0.97) - flow(t, angle: 0, scale: 0)
                    let taper = 1 - ease((v - 0.74) / 0.26)
                    return flow(t, angle: u * 2 * .pi, scale: thick * taper) + off
                }
            }
        }
    }

    private func torso(_ y: Float, _ a: Float, out: Float = 0) -> V {
        let front = profile([(-0.028, 0.071), (0.025, 0.067), (0.10, 0.059), (0.18, 0.068),
            (0.228, 0.069), (0.267, 0.055), (0.293, 0.041), (0.315, 0.030)], y)
        let back = profile([(-0.028, 0.062), (0.04, 0.059), (0.11, 0.054), (0.20, 0.061),
            (0.26, 0.055), (0.293, 0.039), (0.315, 0.030)], y)
        let width = profile([(-0.028, 0.085), (0.035, 0.081), (0.105, 0.075), (0.19, 0.087),
            (0.249, 0.100), (0.270, 0.098), (0.291, 0.081), (0.307, 0.049), (0.315, 0.033)], y)
        let c = cos(a), s = sin(a), face = pow(max(0, c), 3)
        let pec = 0.0030 * Self.bump(y - 0.225, 0.036) * face * (0.35 + 0.65 * abs(s))
        // Broad folds have a source: the tucked waist, side seam and the
        // pull of the sleeve. The chest stays calm enough to read the print.
        let waist = 0.0027 * Self.bump(y - 0.026 - 0.018 * s - 0.008 * cos(2 * a), 0.012)
        let tucked = -0.0015 * Self.bump(y - 0.003 + 0.013 * s, 0.007)
        let drag = -0.0018 * Self.bump(y - 0.16 - 0.055 * abs(s), 0.010) * pow(abs(s), 5)
        let backFold = 0.0013 * Self.bump(y - 0.09 + 0.026 * cos(2 * a), 0.012) * pow(max(0, -c), 2)
        let clavicle = -0.0014 * Self.bump(y - 0.282 + 0.016 * abs(s), 0.009) * face
        let fold = waist + tucked + drag + backFold + clavicle
        return V(0.010 + ((c >= 0 ? front : back) + out + fold + pec) * c, y, (width + out + fold) * s)
    }

    private func shirt(_ mesh: inout Skin, _ p: Int) {
        surface(&mesh, .trunk, Paint(p + 1, 0.5, 0.5).finished(.woven), rows: 52, sides: 68, uv: { v, u in UV(u, v) }) { v, u in
            torso(mixf(0.315, -0.025, v), (u - 0.5) * 2 * .pi)
        }
        surface(&mesh, .trunk, Paint(p + 1, 0.5, 0.5), rows: 3, sides: 48, uv: { v, u in UV(u, 0.98 + 0.02 * v) }) { v, u in
            torso(mixf(-0.019, -0.028, v), (u - 0.5) * 2 * .pi, out: 0.0015)
        }
        neckline(&mesh, p)
        for back in [false, true] {
            surface(&mesh, .trunk, Paint(p + 2, 0.5, 0.5), rows: 16, sides: 18, closed: false, uv: { v, u in UV(1 - u, v) }) { v, u in
                torso(mixf(back ? 0.261 : 0.248, 0.052, v), (back ? Float.pi : 0) + (u - 0.5) * 1.65, out: 0.0017)
            }
        }
        surface(&mesh, .pelvis, Paint(p + 4, 0.5, 0.5).finished(.woven), rows: 28, sides: 48,
                uv: { v, u in UV(u, 0.04 + v * 0.34) }) { v, u in
            let y = mixf(0.027, -0.067, v), a = (u - 0.5) * 2 * Float.pi
            let r = max(0.0005, profile([(-0.067, 0.005), (-0.049, 0.047), (-0.015, 0.066), (0.012, 0.066), (0.027, 0.062)], y))
            let crease = 0.001 * Self.bump(y + 0.012 + 0.018 * cos(a), 0.008)
            return V(0.004 + (r - crease) * cos(a), y, (r * 1.22 - crease) * sin(a))
        }
    }

    /// A turned rib-knit band follows the neck opening, with an actual rolled
    /// edge and fine topstitching rather than a flat disk around the throat.
    private func neckline(_ mesh: inout Skin, _ p: Int) {
        let vee = [.bra, .eng, .esp, .ita, .jpn].contains(nation) || (nation == .fra && kit.away)
        let cloth = ink(.collar, p).finished(.woven)
        func edge(_ t: Float, _ a: Float) -> V {
            let front = pow(max(0, cos(a)), 6)
            let rib = 0.00025 * cos(a * 84) * sin(t * .pi)
            let outerY = 0.311 - (vee ? 0.021 : 0.007) * front
            let outer = torso(outerY, a, out: 0.00045)
            let inner = V(0.010 + 0.0308 * cos(a), 0.328 - (vee ? 0.021 : 0.007) * front,
                          0.0312 * sin(a))
            return mix3(outer, inner, t) + V(cos(a) * rib, 0.00065 * sin(t * .pi), sin(a) * rib)
        }
        surface(&mesh, .trunk, cloth, rows: 12, sides: 84) { v, u in edge(v, (u - 0.5) * 2 * .pi) }
        for inner in [false, true] {
            let t: Float = inner ? 1 : 0
            for i in 0..<84 {
                let a = (Float(i) / 84 - 0.5) * 2 * Float.pi
                let b = (Float(i + 1) / 84 - 0.5) * 2 * Float.pi
                mesh.rod(.trunk, cloth, from: edge(t, a), to: edge(t, b), radius: inner ? 0.00095 : 0.0007, sides: 6)
                if i % 2 == 0 {
                    let offset = V(cos(a), 0.6, sin(a)) * 0.00045
                    mesh.rod(.trunk, ink(.shirt, p).finished(.woven), from: edge(0.15, a) + offset,
                             to: edge(0.15, mixf(a, b, 0.65)) + offset, radius: 0.00022, sides: 5)
                }
            }
        }
        if nation == .fra && !kit.away {
            for side: Float in [-1, 1] {
                func fold(_ v: Float, _ u: Float) -> V {
                    let root = mix3(V(0.037, 0.327, side * 0.021), V(0.022, 0.314, side * 0.047), u)
                    let lip = mix3(V(0.071, 0.285, side * 0.026), V(0.045, 0.297, side * 0.056), u)
                    return mix3(root, lip, v) + V(0.004 * sin(v * .pi) * sin(u * .pi), 0.001 * sin(u * .pi), 0)
                }
                surface(&mesh, .trunk, cloth, rows: 12, sides: 16, closed: false) { v, u in fold(v, u) }
                for i in 0..<20 {
                    let a = Float(i) / 20, b = Float(i + 1) / 20
                    mesh.rod(.trunk, cloth, from: fold(1, a), to: fold(1, b), radius: 0.0008, sides: 6)
                    if i % 2 == 0 {
                        mesh.rod(.trunk, ink(.shirt, p).finished(.woven), from: fold(0.93, a) + V(0.0005, 0, 0),
                                 to: fold(0.93, mixf(a, b, 0.65)) + V(0.0005, 0, 0), radius: 0.00022, sides: 5)
                    }
                }
            }
        }
    }

    private func limbs(_ mesh: inout Skin, _ p: Int, near: Bool) {
        let s: Float = near ? 1 : -1
        let arm: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR, foot: Bone = near ? .footL : .footR
        athleteArm(&mesh, arm, p, side: s, upper: true)
        sleeve(&mesh, arm, p)
        athleteArm(&mesh, fore, p, side: s, upper: false)
        palm(&mesh, hand, p, near: near)
        // Shorts end high enough to show a defined lower quadriceps and kneecap.
        flesh(&mesh, thigh, p, keys: [(-0.198, 0.034), (-0.192, 0.034), (-0.166, 0.039),
                                     (-0.143, 0.043), (-0.132, 0.045)], muscle: 0.0030)
        let cloth = Paint(p + 4, 0.5, 0.5).finished(.woven)
        for section: (top: Float, bottom: Float, rows: Int) in [(0.028, -0.052, 3), (-0.052, -0.146, 26)] {
            surface(&mesh, thigh, cloth, rows: section.rows, sides: 48, uv: { v, u in
                UV(u, (0.028 - mixf(section.top, section.bottom, v)) / 0.174)
            }) { v, u in
                shortsPoint(mixf(section.top, section.bottom, v), (u - 0.5) * 2 * .pi, side: s)
            }
        }
        surface(&mesh, thigh, cloth, rows: 6, sides: 48, uv: { v, u in UV(u, 0.97 + v * 0.025) }) { v, u in
            let a = (u - 0.5) * 2 * Float.pi
            return shortsPoint(-0.146 - 0.0012 * sin(v * .pi), a, side: s, out: 0.0008 * cos(v * .pi))
        }
        // The short lining sits against the quadriceps inside the free
        // cloth opening. It is the kit's own colour, without a floating cuff.
        surface(&mesh, thigh, ink(.shorts, p).finished(.woven), rows: 5, sides: 36) { v, u in
            let y = mixf(-0.145, -0.153, v), a = u * 2 * Float.pi
            let r: Float = 0.0432 - v * 0.0018
            return V(r * cos(a), y, r * 0.95 * sin(a))
        }
        // The outward number wraps with the shorts, without a rectangular badge.
        surface(&mesh, thigh, Paint(p + 6, 0.5, 0.5), rows: 6, sides: 8, closed: false,
                uv: { v, u in UV(1 - u, v) }) { v, u in
            let y = mixf(-0.065, -0.123, v), a = s * Float.pi / 2 + (u - 0.5) * 0.7
            return shortsPoint(y, a, side: s, out: 0.0011)
        }
        // Only exposed skin is made above the sock. Hidden skin on a full
        // shin can protrude when the two differently sampled profiles bend.
        flesh(&mesh, calf, p, keys: [(-0.062, 0.025), (-0.045, 0.029), (-0.029, 0.030)], muscle: 0.0007)
        surface(&mesh, calf, Paint(p + 5, 0.5, 0.5), rows: 20, sides: 28, uv: { v, u in UV(u, v) }) { v, u in
            let y = mixf(-0.045, -0.218, v), a = u * 2 * Float.pi
            let r = through([(-0.218, 0.024), (-0.17, 0.026), (-0.10, 0.036), (-0.065, 0.039), (-0.045, 0.035)], y)
            let rib = 0.00065 * cos(18 * a)
            return V((r + rib) * cos(a) - 0.003 * sin(v * .pi), y, (r + rib) * sin(a) * 0.97)
        }
        boot(&mesh, p, bone: foot)
    }

    private func shortsPoint(_ y: Float, _ a: Float, side: Float, out: Float = 0) -> V {
        let r = max(0.0005, profile([(-0.146, 0.0455), (-0.122, 0.049), (-0.072, 0.055),
            (-0.023, 0.054), (0.010, 0.048), (0.028, 0.016)], y))
        let c = cos(a), s = sin(a)
        let pull = Self.bump(y + 0.042 - 0.027 * c, 0.010) * pow(max(0, -side * s), 3)
        let pleat = Self.bump(a - side * 1.1, 0.18) * Self.bump(y + 0.07, 0.055)
        let hem = Self.bump(y + 0.124 + 0.011 * c, 0.008)
        let fold = -0.0016 * pull - 0.0015 * pleat + 0.0010 * hem
        let quad = 0.0020 * Self.bump(y + 0.075, 0.055) * pow(max(0, c), 3)
        return V((r + fold + quad + out) * c, y + 0.002 * c * Self.bump(y + 0.146, 0.012),
                 (r * 0.94 + fold + out) * s)
    }

    /// The deltoid has a round cap; the sleeve hangs over it and returns at the
    /// cuff. These are cloth folds, not a box attached over the shoulder joint.
    private func sleeve(_ mesh: inout Skin, _ bone: Bone, _ p: Int) {
        let shape: [(Float, Float)] = [(-0.086, 0.0355), (-0.073, 0.037), (-0.044, 0.039), (-0.018, 0.0385), (0.002, 0.032), (0.016, 0.022), (0.026, 0.001)]
        func at(_ y: Float, _ a: Float, out: Float = 0) -> V {
            let cap = Self.bump(y + 0.020, 0.036)
            let drape = 0.0013 * cos(3 * a + y * 80) * Self.bump(y + 0.072, 0.019)
            let radius = max(0.0005, profile(shape, y)) + out + drape
            return V((radius + 0.0015 * cap * max(0, cos(a))) * cos(a), y, radius * sin(a))
        }
        let cloth = Paint(p + 3, 0.5, 0.5).finished(.woven)
        surface(&mesh, bone, cloth, rows: 36, sides: 44, uv: { v, u in UV(u, v) }) { v, u in
            at(mixf(0.026, -0.086, v), (u - 0.5) * 2 * .pi)
        }
        // A small turned-under hem retains each team's existing cuff bands.
        surface(&mesh, bone, cloth, rows: 8, sides: 44, uv: { v, u in UV(u, 0.97 + v * 0.025) }) { v, u in
            let a = (u - 0.5) * 2 * Float.pi, turn = v * .pi
            return at(-0.085 - 0.0012 * sin(turn), a, out: 0.0009 * cos(turn))
        }
        for i in 0..<64 where i % 2 == 0 {
            let u = Float(i) / 64, a = (u - 0.5) * 2 * Float.pi, b = a + 2 * .pi / 64 * 0.65
            let thread = Paint(p + 3, u, 0.92).finished(.woven)
            mesh.rod(bone, thread, from: at(-0.080, a, out: 0.0004), to: at(-0.080, b, out: 0.0004), radius: 0.00024, sides: 5)
            let y = -0.005 - 0.010 * cos(a)
            mesh.rod(bone, Paint(p + 3, u, 0.13).finished(.woven), from: at(y, a, out: 0.0004), to: at(-0.005 - 0.010 * cos(b), b, out: 0.0004), radius: 0.00022, sides: 5)
        }
    }

    /// Oval, offset sections describe the flexor mass, ulna ridge and wrist
    /// taper. The end rings retain the existing interpolated elbow skin.
    private func athleteArm(_ mesh: inout Skin, _ bone: Bone, _ p: Int, side: Float, upper: Bool) {
        let keys: [(Float, Float)] = upper
            ? [(-0.139, 0.029), (-0.125, 0.029), (-0.100, 0.032), (-0.064, 0.033), (-0.023, 0.031), (0.018, 0.004)]
            : [(-0.171, 0.004), (-0.160, 0.014), (-0.139, 0.016), (-0.107, 0.021), (-0.066, 0.028), (-0.043, 0.0275), (-0.027, 0.026)]
        let top = keys.last!.0, bottom = keys.first!.0
        surface(&mesh, bone, Paint(p + 8, 0.5, 0.5, gloss: 0.055), rows: 44, sides: 48,
                uv: { v, u in UV(u, v) }) { v, u in
            let y = mixf(top, bottom, v), a = (u - 0.5) * 2 * Float.pi
            let r = max(0.0005, profile(keys, y)), envelope = pow(sin(v * .pi), 2)
            let flexor = (upper ? 0.0025 : 0.0028) * Self.bump(v - (upper ? 0.54 : 0.32), 0.27) * pow(max(0, cos(a + side * 0.30)), 3)
            let ulna = upper ? 0 : 0.0009 * envelope * pow(max(0, -side * sin(a)), 8)
            let flatten = upper ? 1 : mixf(0.99, 0.78, ease((v - 0.45) / 0.55))
            return V((r + flexor) * cos(a) + (upper ? 0 : -0.0016 * envelope), y,
                     (r * flatten + ulna) * sin(a) + side * 0.0012 * envelope)
        }
    }

    /// Metacarpal arch and thenar pad blend into four independently rigged
    /// fingers. Their existing attachment origins and curl remain unchanged.
    private func palm(_ mesh: inout Skin, _ bone: Bone, _ p: Int, near: Bool) {
        let s: Float = near ? 1 : -1
        let skin = Paint(p + 8, 0.5, 0.5, gloss: 0.055)
        let widths: [(Float, Float)] = [(-0.046, 0.003), (-0.041, 0.014), (-0.031, 0.0175), (-0.019, 0.017), (-0.006, 0.013), (0.012, 0.010)]
        let depths: [(Float, Float)] = [(-0.046, 0.001), (-0.039, 0.005), (-0.025, 0.0095), (-0.005, 0.010), (0.012, 0.008)]
        surface(&mesh, bone, skin, rows: 32, sides: 36, uv: { v, u in UV(u, 0.55 + v * 0.4) }) { v, u in
            let y = mixf(0.012, -0.046, v), a = (u - 0.5) * 2 * Float.pi
            let arch = 0.0010 * pow(max(0, s * sin(a)), 2) * Self.bump(y + 0.026, 0.016)
            return V(0.001 + profile(widths, y) * cos(a), y, (profile(depths, y) + arch) * sin(a))
        }
        mesh.ball(bone, skin, at: V(0.012, -0.018, -s * 0.001), radii: V(0.0095, 0.016, 0.008), rings: 18, sides: 24)
        for (i, digit) in (near ? Part.fingersL : Part.fingersR).enumerated() {
            let length: Float = [0.023, 0.0285, 0.030, 0.0275][i]
            let radius: Float = i == 0 ? 0.0037 : 0.0041
            func center(_ v: Float) -> V {
                V((Float(i) - 1.5) * 0.00065 * v, mixf(0.003, -length, v), -s * 0.0022 * v * v)
            }
            func breadth(_ v: Float) -> Float {
                let base = profile([(0, 0.24), (0.12, 1.05), (0.33, 1), (0.62, 0.89), (0.87, 0.78), (1, 0.035)], v)
                return radius * base + 0.00035 * (Self.bump(v - 0.30, 0.08) + Self.bump(v - 0.62, 0.07))
            }
            surface(&mesh, digit, skin, rows: 24, sides: 16, uv: { v, u in UV(u, 0.55 + v * 0.4) }) { v, u in
                let a = (u - 0.5) * 2 * Float.pi, r = breadth(v)
                return center(v) + V(r * cos(a), 0, r * 0.83 * sin(a))
            }
            let nail = center(0.80) + V(0, 0, s * breadth(0.80) * 0.81)
            mesh.ball(digit, ink(.nail, p, gloss: 0.14), at: nail,
                      radii: V(radius * 0.58, 0.0037, 0.00045), rings: 10, sides: 14)
            // Low relief extensor tendons catch light without painted stripes.
            let x = -0.011 + Float(i) * 0.007
            mesh.rod(bone, skin, from: V(x * 0.45, -0.005, s * 0.0095), to: V(x, -0.030, s * 0.008), radius: 0.00045, end: 0.0003, sides: 6)
        }
        surface(&mesh, bone, skin, rows: 26, sides: 16, uv: { v, u in UV(u, 0.6 + v * 0.35) }) { v, u in
            let a = (u - 0.5) * 2 * Float.pi
            let center = V(mixf(0.011, 0.027, ease(v)), mixf(-0.011, -0.034, v), -s * 0.0015 * sin(v * .pi))
            let r = profile([(0, 0.003), (0.18, 0.0064), (0.55, 0.0052), (0.85, 0.004), (1, 0.0002)], v)
            return center + V(r * cos(a), r * 0.5 * cos(a), r * 0.86 * sin(a))
        }
        mesh.ball(bone, ink(.nail, p, gloss: 0.14), at: V(0.0255, -0.029, s * 0.0023), radii: V(0.0028, 0.0038, 0.0005), rings: 10, sides: 14)
    }

    private func flesh(_ mesh: inout Skin, _ bone: Bone, _ p: Int, keys: [(Float, Float)], muscle: Float) {
        let bottom = keys[0].0, top = keys[keys.count - 1].0
        surface(&mesh, bone, Paint(p + 8, 0.5, 0.5, gloss: 0.055), rows: 36, sides: 40,
                uv: { v, u in UV(u, v) }) { v, u in
            let y = mixf(top, bottom, v), a = (u - 0.5) * 2 * Float.pi
            let r = max(0.0005, profile(keys, y))
            let front = muscle * pow(max(0, cos(a)), 3) * pow(sin(v * .pi), 2)
            let flank = muscle * 0.45 * sin(2 * a) * pow(sin(v * .pi), 2)
            return V((r + front) * cos(a), y, (r + flank) * sin(a) * 0.95)
        }
    }

    /// Connected rings carry the knee/elbow skin continuously through a bend.
    /// Each ring has its own frame; triangles between them interpolate the
    /// surface, avoiding a separate spherical joint or a rigid tube end cap.
    private func jointSkin(_ mesh: inout Skin, _ p: Int, upper: Bone, lower: Bone, rings: [Bone],
                           length: Float, radii: (Float, Float), span: Float) {
        let sides = 48, first = UInt32(mesh.vertices.count)
        for row in 0..<5 {
            let t = Float(row) / 4, bone = row == 0 ? upper : row == 4 ? lower : rings[row - 1]
            let y: Float = row == 0 ? -length + span : row == 4 ? -span : 0
            let radius = mixf(radii.0, radii.1, t)
            var points = [(p: V, n: V, uv: UV?)]()
            for i in 0..<sides {
                let u = Float(i) / Float(sides), a = (u - 0.5) * 2 * Float.pi
                let patella = span > 0.031 ? 0.0015 * sin(t * .pi) * pow(max(0, cos(a)), 4) : 0
                let r = radius + patella
                points.append((V(r * cos(a), y, r * sin(a) * 0.95), V(cos(a), 0, sin(a)), UV(u, 0.3 + t * 0.3)))
            }
            mesh.add(bone, Paint(p + 8, 0.5, 0.5, gloss: 0.055), points: points, triangles: [])
        }
        for row in 0..<4 { for i in 0..<sides {
            let a = first + UInt32(row * sides + i), b = first + UInt32(row * sides + (i + 1) % sides)
            let c = a + UInt32(sides), d = b + UInt32(sides)
            mesh.indices += [a, b, c, b, d, c]
        } }
    }

    private func jointSkin(_ sk: inout Skeleton) {
        func pose(_ upper: Bone, _ lower: Bone, _ rings: [Bone], _ length: Float, _ span: Float) {
            let a = sk.origin(upper) + sk.basis(upper) * V(0, -length + span, 0), b = sk.origin(lower)
            let c = sk.origin(lower) + sk.basis(lower) * V(0, -span, 0), r0 = simd_quatf(sk.turn(upper)), r1 = simd_quatf(sk.turn(lower))
            for (i, bone) in rings.enumerated() {
                let t = Float(i + 1) / 4, s = 1 - t
                let point = s * s * a + 2 * s * t * b + t * t * c
                let rotation = Rotation(simd_slerp(r0, r1, t))
                sk.set(bone, point, rot: rotation, gain: mixf(sk.brightness(upper), sk.brightness(lower), t))
            }
        }
        pose(.thighL, .calfL, Part.kneeL, 0.226, 0.032)
        pose(.thighR, .calfR, Part.kneeR, 0.226, 0.032)
        pose(.armL, .elbowL, Part.elbowL, 0.166, 0.030)
        pose(.armR, .elbowR, Part.elbowR, 0.166, 0.030)
    }

    private func boot(_ mesh: inout Skin, _ p: Int, bone: Bone) {
        let shoe = Footwear(.cleat)
        let black = Paint(p + 10, 0.25, 0.25, gloss: 0.22)
        surface(&mesh, bone, black, rows: 38, sides: 32, closed: false,
                uv: { v, u in UV(0.02 + 0.46 * u, 0.02 + 0.46 * v) }) { v, u in
            shoe.point(v, (u - 0.5) * .pi)
        }
        shoe.build(&mesh, bone, upper: black, sole: ink(.sole, p, gloss: 0.25).finished(.rubber),
            thread: ink(.white, p).finished(.woven), trim: ink(.trim, p))
    }

    private static let radius: Float = 0.071

    /// A spherical truncated icosahedron: twelve black pentagons, twenty
    /// white hexagons and narrow recessed seams. No image asset is involved.
    private func ball(_ mesh: inout Skin, _ p: Int) {
        let r = Self.radius, phi = (1 + sqrt(Float(5))) / 2
        var ico = [V]()
        for a: Float in [-1, 1] { for b: Float in [-1, 1] {
            ico += [V(0, a, b * phi), V(a, b * phi, 0), V(b * phi, 0, a)]
        } }
        ico = ico.map { simd_normalize($0) }
        let edge = simd_length(ico[0] - ico[2])
        func adjacent(_ a: Int, _ b: Int) -> Bool { abs(simd_length(ico[a] - ico[b]) - edge) < 0.01 }
        func cut(_ a: Int, _ b: Int) -> V { simd_normalize(mix3(ico[a], ico[b], 1 / 3)) }
        mesh.ball(.ball, ink(.seam, p), radii: V(repeating: r - 0.0007), rings: 32, sides: 48)
        func panel(_ corners: [V], black: Bool) {
            let n = simd_normalize(corners.reduce(V.zero, +))
            let u = simd_normalize(corners[0] - simd_dot(corners[0], n) * n), v = simd_cross(n, u)
            let ordered = corners.sorted { atan2(simd_dot($0, v), simd_dot($0, u)) < atan2(simd_dot($1, v), simd_dot($1, u)) }
            let rim = ordered.map { simd_normalize(mix3(n, $0, 0.982)) }
            var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
            for i in rim.indices {
                // A straight chord across an entire rim cuts through the
                // seam lining. Subdivide in both directions on the sphere.
                let a = rim[i], b = rim[(i + 1) % rim.count]
                let steps = 5
                for row in 0...steps {
                    let rowStart = UInt32(points.count)
                    for column in 0...row {
                        let unit = simd_normalize(n * Float(steps - row) + a * Float(row - column) + b * Float(column))
                        // Each panel has its own tangent plane. Longitude
                        // would wrap through another swatch at the seam.
                        let origin = black ? UV(0.25, 0.75) : UV(0.75, 0.25)
                        let uv = origin + 0.36 * UV(simd_dot(unit, u), simd_dot(unit, v))
                        let depth: Float = row == steps ? 0.00014 : 0
                        points.append((unit * (r - depth), unit, uv))
                        guard row < steps else { continue }
                        let top = rowStart + UInt32(column), next = top + UInt32(row + 1)
                        triangles += [top, next, next + 1]
                        if column < row { triangles += [top, next + 1, top + 1] }
                    }
                }
            }
            mesh.add(.ball, Paint(p + 10, black ? 0.25 : 0.75, black ? 0.75 : 0.25, gloss: 0.19), points: points, triangles: triangles)
        }
        for a in ico.indices { panel(ico.indices.filter { adjacent(a, $0) }.map { cut(a, $0) }, black: true) }
        for a in 0..<ico.count { for b in (a + 1)..<ico.count where adjacent(a, b) {
            for c in (b + 1)..<ico.count where adjacent(a, c) && adjacent(b, c) {
                panel([cut(a, b), cut(b, a), cut(b, c), cut(c, b), cut(c, a), cut(a, c)], black: false)
            }
        } }
    }

    private struct Limb {
        let upper, lower, end: Bone
        let side: Float
        static let left = Limb(upper: .thighL, lower: .calfL, end: .footL, side: 1)
        static let right = Limb(upper: .thighR, lower: .calfR, end: .footR, side: -1)
        static let armL = Limb(upper: .armL, lower: .elbowL, end: .handL, side: 1)
        static let armR = Limb(upper: .armR, lower: .elbowR, end: .handR, side: -1)
    }

    private func foot(_ sk: inout Skeleton, _ leg: Limb, at target: V, pitch: Float = 0, yaw: Float = 0, w: Float) {
        guard w > 0.00001 else { return }
        let hip = sk.origin(leg.upper), was = sk.origin(leg.end)
        let natural = sk.origin(leg.lower) - (hip + was) * 0.5
        let desired = simd_normalize(V(1, 0.12, leg.side * 0.12))
        let pole = mix3(simd_length_squared(natural) > 1e-8 ? simd_normalize(natural) : desired, desired, sat(w))
        let end = mix3(sk.origin(leg.end), target, sat(w))
        let r = sk.limb(leg.upper, leg.lower, from: hip, to: end, pole: pole)
        let turn = Rotation(simd_slerp(simd_quatf(sk.turn(leg.end)), simd_quatf(rz(pitch) * ry(yaw)), sat(w)))
        sk.put(leg.end, at: r.end, rot: turn)
    }

    private func hand(_ sk: inout Skeleton, _ arm: Limb, at target: V, pole: V? = nil, w: Float, palm: Rotation? = nil) {
        guard w > 0.00001 else { return }
        let shoulder = sk.origin(arm.upper), was = sk.origin(arm.end)
        let natural = sk.origin(arm.lower) - (shoulder + was) * 0.5
        let desired = simd_normalize(pole ?? V(-0.6, -0.3, arm.side))
        let bend = mix3(simd_length_squared(natural) > 1e-8 ? simd_normalize(natural) : desired, desired, sat(w))
        let target = mix3(sk.origin(arm.end), target, sat(w))
        let r = sk.limb(arm.upper, arm.lower, from: shoulder, to: target, pole: bend)
        let rot = palm ?? sk.turn(arm.lower)
        sk.put(arm.end, at: r.end, rot: Rotation(simd_slerp(simd_quatf(sk.turn(arm.end)), simd_quatf(rot), sat(w))))
    }

    /// Hips and torso transfer weight while the supporting cleat stays planted.
    private func weight(_ sk: inout Skeleton, by shift: V, twist: Float = 0, bend: Float = 0) {
        guard simd_length_squared(shift) > 1e-12 || abs(twist) + abs(bend) > 0.000001 else { return }
        let legs = [Limb.left, .right], feet = legs.map { sk.origin($0.end) }
        let root = sk.origin(.pelvis)
        sk.move(Bone.allCases.filter { $0 != .footL && $0 != .footR && $0 != .ball }, by: shift, turn: rz(bend) * ry(twist), about: root)
        for (leg, ankle) in zip(legs, feet) {
            let hip = sk.origin(leg.upper)
            let natural = sk.origin(leg.lower) - (hip + ankle) * 0.5
            sk.limb(leg.upper, leg.lower, from: hip, to: ankle, pole: simd_length_squared(natural) > 1e-10 ? natural : right3)
        }
    }

    private func take(_ m: LiveMotion) -> Take? {
        var showing = m
        if var act = showing.act {
            act.presence *= (1 - m.air) * (1 - m.grip)
            showing.act = act
        }
        return Take(showing)
    }

    private func receivingWeight(_ m: LiveMotion) -> Float {
        let ready = sat(Float(m.catching))
        // The signed gesture already mixes the kick with reception. Use
        // the independent readiness cue to avoid easing that blend twice.
        return mixf(sat(-Float(m.ballGesture)), ready, ease(ready / 0.10))
    }

    private func gatheredBallTurn(_ m: LiveMotion, _ ball: BallGather, spin: V) -> Rotation {
        let start: Float = ball.caught ? 0 : 0.41
        let p = sat((Float(ball.phase) - start) / (1 - start)), edge: Float = 0.10
        let u: Float
        // Spread the turn over contact, with soft starts and stops rather
        // than concentrating the angular speed halfway through the lift.
        if p < edge { u = p * p / (2 * edge * (1 - edge)) }
        else if p > 1 - edge { let end = 1 - p; u = 1 - end * end / (2 * edge * (1 - edge)) }
        else { u = (p - edge * 0.5) / (1 - edge) }

        // Separate the bounded body heading from the ball's axial twist.
        // A shortest-arc slerp changes branches when the body reaches pi.
        let twist = simd_quatf(angle: Float(ball.angle) - spin.z, axis: front3)
        let bridge = V4(sin(.pi * u) * sqrt(max(0, (1 - twist.real) * 0.5)), 0, 0, 0)
        // The bridge is orthogonal to both endpoints (the w/z plane),
        // keeping the path continuous even for antipodal quaternions.
        let q = simd_normalize(twist.vector * (1 - u) + V4(0, 0, 0, 1) * u + bridge)
        return ry(Float(m.heading) * (1 - u)) * rz(spin.z) * Rotation(simd_quatf(vector: q))
            * ry(spin.y) * rx(spin.x + Float(ball.roll) * (1 - u))
    }

    func direct(_ m: inout LiveMotion) {
        let kick = max(0, m.ballGesture), collect = CGFloat(receivingWeight(m))
        m.lean += -0.3 * kick + 0.22 * collect
        m.load += 0.24 * collect
        guard !m.hasLooseBall, abs(m.ballGesture) < 0.02, let take = take(m) else { return }
        switch take.name {
        case "keepups", "thigh", "around", "balance": m.gaze -= CGFloat(0.55 * take.w); m.load += CGFloat(0.08 * take.w)
        case "sole": m.gaze -= CGFloat(0.6 * take.w); m.load += CGFloat(0.12 * take.w)
        case "chip": m.lean -= CGFloat(0.35 * take.during(0.25, 0.46) * take.w)
        case "goal": m.gaze += CGFloat(0.5 * take.w)
        case "wave": m.gaze -= CGFloat(0.3 * take.w)
        case "breather":
            m.load += CGFloat(0.16 * take.w)
            m.lean += CGFloat(0.18 * take.w)
            m.gaze -= CGFloat(0.45 * take.w)
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        let t = Float(m.seconds), moving = sat(Float(m.pace)) * (1 - Float(m.air))
        let phase = Float(m.stride) * 2 * Float.pi
        let frontFoot = max(sk.origin(.footL).x, sk.origin(.footR).x)
        var ballAt = V(mixf(0.24, max(0.20, frontFoot + 0.16), moving), Self.radius + moving * (0.018 + 0.024 * sin(phase) * sin(phase)), 0.032)
        // Keep the panel phase when the player stops. Multiplying
        // elapsed time by the current pace unwinds it at every stop.
        var spin = V(0.2, 0.15, -2 * phase)
        var curl: Float = mixf(0.3, 0.95, moving)
        if !m.hasLooseBall && abs(m.ballGesture) < 0.02, let take = take(m), take.w > 0.001 {
            switch take.name {
            case "keepups": keepups(&sk, take, &ballAt, &spin)
            case "thigh": thigh(&sk, take, &ballAt, &spin)
            case "sole": sole(&sk, take, &ballAt, &spin)
            case "chip": chip(&sk, take, &ballAt, &spin)
            case "balance": balance(&sk, take, &ballAt, &spin)
            case "around": around(&sk, take, &ballAt, &spin)
            case "goal": goal(&sk, take, &ballAt); curl = mixf(curl, 1.6, take.w)
            case "salute": salute(&sk, take, &ballAt)
            case "wave": wave(&sk, take, &ballAt, &spin); curl = mixf(curl, 0.12, take.w)
            case "breather": breather(&sk, take, &ballAt); curl = mixf(curl, 0.2, take.w)
            default: break
            }
        }
        // A short rebound can arrive before follow-through has finished.
        // Keep the receiving foot raised as the signed gesture crosses zero.
        let kick = sat(Float(m.ballGesture)), collect = receivingWeight(m)
        if kick > 0.001 {
            weight(&sk, by: V(-0.035, -0.025, -0.022) * kick, twist: -0.18 * kick, bend: 0.10 * kick)
            // The toe meets the back of the ball, then travels beyond it
            // after release. This arc starts at zero on the handoff frame.
            let follow = m.hasLooseBall ? arc(1 - kick) : 0
            let ahead = cos(Float(m.heading)), across = sin(Float(m.heading))
            let releaseX = (0.36 + across * (ahead >= 0 ? 0.032 : -0.032)) / max(0.75, abs(ahead))
            foot(&sk, .left, at: V(0.07 + 0.134 * kick + (releaseX - 0.36) * kick + 0.17 * follow,
                                   0.067 + 0.146 * kick + 0.10 * follow, 0.058), pitch: -0.36 * kick, w: kick)
            counterarms(&sk, spread: 0.12, sway: -0.12, w: kick)
            // Roll on the floor until the toe lifts it. Interpolating to the
            // release point throughout the windup left the ball floating
            // ahead of the shoe before there was any contact.
            var controlled = sk.point(.footL, V(0.105, -0.034, 0)) + V(0.070, 0.011, 0)
            controlled.y = max(Self.radius, controlled.y)
            controlled.z = 0.032
            putBall(&ballAt, controlled, ease(kick / 0.18))
            // Heading is still easing on a quick pass. Preserve the screen
            // release point while keeping the ball in the foot's depth plane.
            putBall(&ballAt, V(releaseX, 0.155, 0.032), ease((kick - 0.88) / 0.12))
        }
        if collect > 0.001 {
            weight(&sk, by: V(0.015, -0.025, -0.024) * collect, bend: -0.08 * collect)
            // Lift over the sphere on the way in and out. A straight blend
            // back to standing would drag the toe through the stopped ball.
            let arc = sin(.pi * collect) / max(0.001, collect)
            foot(&sk, .left, at: V(0.20 - 0.09 * arc, 0.20 + 0.07 * arc, 0.035), pitch: 0.64, w: collect)
            counterarms(&sk, spread: 0.13, sway: 0.025, w: collect)
            sk.swivel(.head, rz(-0.12 * collect))
            curl = mixf(curl, 0.15, collect)
        }
        if !m.hasLooseBall {
            let tucked = sat(max(Float(m.air), Float(m.grip), Float(m.sit)))
            if tucked > 0.001 {
                // Keep the ball pinched between the insteps while jumping,
                // hanging or sitting. It follows actual ankle positions,
                // rather than a fictitious floor below an airborne body.
                var center = (sk.origin(.footL) + sk.origin(.footR)) * 0.5 + V(0.06, -0.012, 0)
                // A strong pole grip must retain the rig's measured foot
                // clearance. Lower only when the ball stays above the soles.
                let gripDrop = 0.045 * ease((Float(m.grip) - 0.55) / 0.45)
                center.y -= min(gripDrop, max(0, center.y - Self.radius))
                for leg in [Limb.left, .right] {
                    foot(&sk, leg, at: center + V(-0.06, 0.012, leg.side * 0.116), pitch: 0.06,
                         yaw: leg.side * 0.18, w: tucked)
                }
                let held = (sk.point(.footL, V(0.06, -0.012, 0)) + sk.point(.footR, V(0.06, -0.012, 0))) * 0.5
                putBall(&ballAt, held, tucked)
                spin = mix3(spin, V(0.05, 0.12, 0.1), tucked)
            }
        }
        if m.hasLooseBall, let ball = m.gather, ball.attached {
            // Match the incoming RoundShot at contact. The boot can now
            // occlude the ball while it rolls into the controlled pose.
            let local = ry(Float(m.heading))
            let axis = local * right3
            let z: Float = 0.032
            let center = V(0, Float(ball.center.y), z) + axis * (Float(ball.center.x) - axis.z * z)
            let u = ease((Float(ball.phase) - 0.54) / 0.46)
            let turn = gatheredBallTurn(m, ball, spin: spin)
            sk.put(.ball, at: mix3(center, ballAt, u), rot: turn)
        } else if m.hasLooseBall {
            sk.hide(.ball)
        } else {
            var turn = rz(spin.z) * ry(spin.y) * rx(spin.x)
            if kick > 0.001 {
                // The sphere's material keeps its orientation while the body
                // finishes turning, ready for RoundShot's first spinning frame.
                let release = sk.view.transpose * ry(0.15) * rx(0.20)
                turn = Rotation(simd_slerp(simd_quatf(turn), simd_quatf(release), kick))
            }
            sk.put(.ball, at: ballAt, rot: turn)
        }
        jointSkin(&sk)
        AthleteTailoring.poseWaist(&sk)
        AthleteTailoring.poseHips(&sk)
        PortraitMaterial.connectNeck(&sk, collar: V(0.008, 0.290, 0))
        // Quiet secondary animation follows the completed pose.
        let blinkPart = (t / 4.3 + 0.13 * sin(t * 0.17)).truncatingRemainder(dividingBy: 1)
        let blink = blinkPart < 0.045 ? sin(Float.pi * blinkPart / 0.045) : 0
        let lid = max(blink, Float(m.tired) * 0.36)
        if lid > 0.005 { sk.attach(Part.lids, to: .head, at: V(0, 0.071, 0), scale: V(1, lid, 1)) }
        else { sk.hide(Part.lids, at: sk.origin(.head)) }
        if kit.hair == .tied {
            sk.attach(Part.tail, to: .head, at: V(-0.047, 0.103, 0), rot: rz(0.13 * sin(t * 3.1) + 0.15 * moving * cos(phase)))
        }
        fingers(&sk, near: true, curl: curl); fingers(&sk, near: false, curl: curl)
    }

    private func fingers(_ sk: inout Skeleton, near: Bool, curl: Float) {
        let parent: Bone = near ? .handL : .handR
        for (i, bone) in (near ? Part.fingersL : Part.fingersR).enumerated() {
            sk.attach(bone, to: parent, at: V(-0.011 + Float(i) * 0.007, -0.039 + Float(i == 3 ? 1 : 0) * 0.004, 0), rot: rx((near ? 1 : -1) * curl))
        }
    }

    private func counterarms(_ sk: inout Skeleton, spread: Float, sway: Float, w: Float) {
        for arm in [Limb.armL, .armR] {
            hand(&sk, arm, at: sk.origin(arm.upper) + V(-0.02 + arm.side * sway, -0.16, arm.side * spread), w: w)
        }
    }

    private func putBall(_ at: inout V, _ target: V, _ w: Float) { at = mix3(at, target, w) }
    private func arc(_ x: Float) -> Float { 4 * sat(x) * (1 - sat(x)) }

    /// A smooth two-beat contact envelope, including the preparation before
    /// contact. Both feet are solved every frame, avoiding a change of pose
    /// when the ball passes from one foot to the other.
    private func contact(_ cycle: Float, side: Float, width: Float) -> Float {
        let offset: Float = side > 0 ? 0 : 1
        let nearest = round((cycle - offset) / 2) * 2 + offset
        return exp(-pow((cycle - nearest) / width, 2))
    }

    private func keepups(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let w = take.w, active = take.ramp(0.04, 0.14) * (1 - take.ramp(0.83, 0.97))
        let cycle = max(0, take.t - 0.45) / 0.72, part = cycle - floor(cycle)
        let side = cos(cycle * .pi), h = 0.38 * arc(part)
        weight(&sk, by: V(-0.025, -0.012, -side * 0.024) * (w * active), twist: side * 0.055 * active * w)
        for leg in [Limb.left, .right] {
            let tap = contact(cycle, side: leg.side, width: 0.27)
            foot(&sk, leg, at: V(0.04 + 0.15 * tap, 0.067 + 0.113 * tap, leg.side * 0.058), pitch: 0.17 * tap, w: w * active)
        }
        counterarms(&sk, spread: 0.15, sway: side * 0.03, w: w * active)
        putBall(&ball, V(0.26, Self.radius + 0.162 + h, 0.035 * side), w * active)
        spin = V(take.t * 2.3, 0.2, -take.t * 4.8)
    }

    private func thigh(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let w = take.w, active = take.ramp(0.06, 0.18) * (1 - take.ramp(0.82, 0.97))
        let cycle = max(0, take.t - 0.6) / 0.95, u = cycle - floor(cycle)
        let side = cos(cycle * .pi)
        weight(&sk, by: V(-0.025, -0.018, -side * 0.032) * active * w, bend: 0.06 * active * w)
        for leg in [Limb.left, .right] {
            let tap = contact(cycle, side: leg.side, width: 0.42)
            foot(&sk, leg, at: V(0.035 + 0.105 * tap, 0.067 + 0.208 * tap, leg.side * 0.078), pitch: -0.45 * tap, w: w * active)
        }
        putBall(&ball, V(0.245, 0.535 + 0.29 * arc(u), 0.05 * side), w * active)
        counterarms(&sk, spread: 0.17, sway: -side * 0.04, w: w * active)
        spin = V(take.t * 1.2, take.t, -take.t * 2.4)
    }

    private func sole(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let active = take.ramp(0.05, 0.18) * (1 - take.ramp(0.82, 0.96)), w = take.w * active
        let a = (take.t - 0.6) * 3.1, x = 0.23 + 0.075 * sin(a), z = 0.05 * cos(a)
        weight(&sk, by: V(0.02 * sin(a), -0.025, -0.025) * w, twist: -0.08 * sin(a) * w)
        foot(&sk, .left, at: V(x - 0.045, 0.19, z + 0.01), pitch: -0.19, yaw: -0.2 * cos(a), w: w)
        counterarms(&sk, spread: 0.11, sway: 0.025 * cos(a), w: w)
        putBall(&ball, V(x, Self.radius, z), w)
        spin = V(z / Self.radius, 0, -(x - 0.23) / Self.radius)
    }

    private func chip(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let w = take.w, wind = take.ramp(0.10, 0.27), strike = take.ramp(0.27, 0.32), recover = take.ramp(0.43, 0.59)
        let returnHome = take.ramp(0.80, 0.96), travel = 0.37 * take.ramp(0.43, 0.66) * (1 - returnHome)
        let swing = wind * (1 - strike), follow = take.ramp(0.32, 0.43) * (1 - recover)
        weight(&sk, by: V(-0.025 * swing + 0.025 * follow, -0.03 * wind * (1 - recover), -0.026) * w,
               twist: (0.16 * swing - 0.20 * follow) * w, bend: (0.10 * swing - 0.05 * follow) * w)
        // Two small steps carry the hips beneath the descending ball. The
        // cleats lift, plant and then step back instead of sliding together.
        weight(&sk, by: V(travel * w, 0, 0))
        let stepR = take.ramp(0.43, 0.56), stepL = take.ramp(0.56, 0.69)
        let backR = take.ramp(0.79, 0.87), backL = take.ramp(0.87, 0.96)
        for leg in [Limb.left, .right] {
            let advance = leg.side > 0 ? stepL : stepR, back = leg.side > 0 ? backL : backR
            let lift = 0.065 * (arc(advance) + arc(back))
            foot(&sk, leg, at: V(leg.side * 0.045 + 0.37 * advance * (1 - back), 0.067 + lift, leg.side * 0.058),
                 pitch: 0.18 * (arc(advance) - arc(back)), w: take.ramp(0.42, 0.48) * w)
        }
        let hit = strike * (1 - recover)
        foot(&sk, .left, at: V(-0.16 * swing + 0.15 * hit + 0.22 * follow, 0.067 + 0.06 * swing + 0.23 * follow, 0.055),
             pitch: -0.55 * follow + 0.23 * swing, w: wind * (1 - recover) * w)
        counterarms(&sk, spread: 0.17, sway: -0.07 * follow + 0.04 * swing, w: w * wind * (1 - returnHome))
        let flight = sat((take.u - 0.32) / 0.37)
        var target = V(0.24, Self.radius, 0.03)
        if take.u >= 0.32 && take.u <= 0.69 { target = V(0.24 + 0.40 * flight, Self.radius + 0.95 * arc(flight), 0.03) }
        else if take.u > 0.69 { target = V(0.64 * (1 - returnHome) + 0.24 * returnHome, Self.radius, 0.03) }
        let trap = take.during(0.67, 0.80, soft: 0.035)
        foot(&sk, .left, at: V(travel + 0.19, 0.19, 0.04), pitch: -0.16, w: trap * w)
        putBall(&ball, target, w)
        sk.swivel(.head, rz(0.16 * sin(flight * .pi) * w))
        spin = V(0.2, take.t * 0.6, -take.t * 6)
    }

    private func balance(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let hold = take.ramp(0.08, 0.28) * (1 - take.ramp(0.76, 0.95)), w = take.w * hold
        let wobble = sin(take.t * 5.1) * 0.008 + sin(take.t * 8.7) * 0.003
        weight(&sk, by: V(-0.035, -0.018, -0.036) * w, bend: 0.045 * w)
        foot(&sk, .left, at: V(0.18, 0.22 + wobble, 0.065), pitch: 0.07, w: w)
        let shoe = sk.origin(.footL)
        putBall(&ball, shoe + sk.turn(.footL) * V(0.073, Self.radius - 0.017, 0), w)
        counterarms(&sk, spread: 0.25, sway: wobble * 3, w: w)
        sk.swivel(.head, rz(-0.10 * w) * rx(-wobble * 2 * w))
        spin = V(wobble, 0.2, 0.1 + wobble * 2)
    }

    private func around(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let lift = take.ramp(0.05, 0.23), drop = take.ramp(0.69, 0.92), on = lift * (1 - drop), w = take.w
        let circle = take.ramp(0.29, 0.62), a = circle * 2 * Float.pi
        weight(&sk, by: V(-0.035, -0.025, -0.035) * w * on, twist: -0.10 * sin(a) * w * on)
        let ankle = V(0.19 + 0.11 * sin(a), 0.16 + 0.20 * sin(a / 2), 0.04 + 0.12 * (1 - cos(a)))
        foot(&sk, .left, at: ankle, pitch: -0.22 * sin(a / 2), yaw: 0.65 * sin(a), w: w * on)
        putBall(&ball, V(0.26, Self.radius + 0.22 * on + 0.17 * sin(circle * .pi), 0.035), w)
        counterarms(&sk, spread: 0.22, sway: 0.05 * sin(a), w: w * on)
        spin = V(take.t * 2, 0, -take.t * 4)
    }

    private func goal(_ sk: inout Skeleton, _ take: Take, _ ball: inout V) {
        let w = take.w, down = take.ramp(0.12, 0.29), up = take.ramp(0.64, 0.86)
        let kneel = down * (1 - up), glide = 0.28 * take.ramp(0.15, 0.42) * (1 - take.ramp(0.78, 0.97))
        weight(&sk, by: V(-0.03, -0.20, 0) * kneel * w, bend: 0.18 * kneel * w)
        sk.moveAll(by: V(glide * w, 0, 0))
        for leg in [Limb.left, .right] {
            foot(&sk, leg, at: V(glide - 0.12, 0.15, leg.side * 0.075), pitch: -1.1, w: kneel * w)
        }
        let arms = take.ramp(0.08, 0.26) * (1 - take.ramp(0.80, 0.96)), pump = take.ramp(0.58, 0.72)
        for arm in [Limb.armL, .armR] {
            let shoulder = sk.origin(arm.upper)
            hand(&sk, arm, at: shoulder + V(0.015, 0.035 + pump * 0.14, arm.side * (0.27 - pump * 0.16)), pole: V(-0.5, -0.7, arm.side), w: w * arms)
        }
        sk.swivel(.head, rz(0.17 * kneel * w))
        putBall(&ball, V(0.24 + glide, Self.radius, -0.12), w)
    }

    private func salute(_ sk: inout Skeleton, _ take: Take, _ ball: inout V) {
        let hold = take.ramp(0.08, 0.27) * (1 - take.ramp(0.72, 0.94)), w = hold * take.w
        weight(&sk, by: V(-0.016, -0.018, -0.025) * w)
        foot(&sk, .left, at: V(0.19, 0.19, 0.035), pitch: -0.2, w: w)
        putBall(&ball, V(0.24, Self.radius, 0.025), take.w)
        let chest = sk.point(.trunk, V(0.079, 0.184, 0.026))
        hand(&sk, .armL, at: chest, pole: V(0, -1, 0.7), w: w, palm: rz(-1.25) * ry(-0.4))
        hand(&sk, .armR, at: sk.origin(.pelvis) + V(0.02, 0.035, -0.12), w: w)
        sk.swivel(.head, rz(-0.12 * sin(take.ramp(0.35, 0.66) * .pi) * w))
    }

    private func wave(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let on = take.ramp(0.06, 0.20), home = take.ramp(0.73, 0.95), w = take.w
        let flight = sat((take.u - 0.26) / 0.34), flick = sin(take.ramp(0.17, 0.35) * .pi)
        weight(&sk, by: V(-0.024, -0.014, -0.027) * on * (1 - home) * w)
        foot(&sk, .left, at: V(0.15, 0.067 + 0.12 * flick, 0.055), pitch: 0.17 * flick,
             w: on * (1 - take.ramp(0.52, 0.68)) * w)
        putBall(&ball, V(0.24, Self.radius + 0.40 * arc(flight), 0.035), w)
        let hello = take.ramp(0.27, 0.42) * (1 - home) * w
        hand(&sk, .armL, at: sk.origin(.armL) + V(0.05, 0.17, 0.14), pole: V(-0.7, -0.5, 1), w: hello,
             palm: rz(.pi + 0.3 * sin(take.t * 10)) * rx(-0.45))
        hand(&sk, .armR, at: sk.origin(.pelvis) + V(0.015, 0.03, -0.12), w: on * (1 - home) * w)
        sk.swivel(.head, rz(-0.06 * sin(take.t * 3) * hello))
        spin = V(0.1, 0.3, -take.t * 3 * sin(flight * .pi))
    }

    private func breather(_ sk: inout Skeleton, _ take: Take, _ ball: inout V) {
        let rest = take.ramp(0.08, 0.27) * (1 - take.ramp(0.76, 0.96)), w = take.w * rest
        let breath = sin(take.t * 2.0)
        weight(&sk, by: V(-0.006, -0.035 + 0.004 * breath, -0.025) * w, bend: -0.12 * w)
        foot(&sk, .left, at: V(0.19, 0.19, 0.035), pitch: -0.16, w: w)
        putBall(&ball, V(0.24, Self.radius, 0.035), take.w)
        hand(&sk, .armL, at: sk.point(.thighL, V(0.045, -0.065, 0.020)), pole: V(0.2, -0.6, 1), w: w)
        hand(&sk, .armR, at: sk.point(.thighR, V(0.045, -0.065, -0.020)), pole: V(0.2, -0.6, -1), w: w)
        sk.swivel(.head, rz((-0.055 + 0.012 * breath) * w))
    }
}
