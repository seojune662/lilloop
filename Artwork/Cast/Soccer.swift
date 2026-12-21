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

    private enum Ink: Int { case shirt, trim, shorts, socks, number, skin, blush, hair, hairLight, black, white, sole, boot, seam, eye, lip, collar, sclera, nail, accent }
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
    /// The bands round the end of each sleeve, from the top.
    private var cuffs: [Int] {
        switch nation {
        case .eng: [0x18243C, 0xFFFFFF, 0xCF2638]
        case .fra: [0x193B83, 0xFFFFFF, 0xCF2638]
        case .mex: kit.away ? [0x155441, 0xF1EFE6] : [0xF1EFE6, 0xB72B37, 0x155441]
        case .ita: kit.away ? [0x315A83, 0xD5B46A] : [0x1765AC, 0xD5B46A]
        case .ger: kit.away ? [0x65C8CB, colors.shirt] : [0x111820, 0xD63A35, 0xE2B849]
        default: [collar, colors.shirt]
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
                         Self.colorMix(skin, 0xE6D0BF, 0.48), bootAccent])
    }
    /// The plate and studs of the boots: the kit's trim where it is a clear
    /// colour, otherwise an off-white.
    private var bootAccent: Int {
        let trim = colors.trim, l = Self.luma(trim)
        let c = tint(trim), spread = max(c.x, c.y, c.z) - min(c.x, c.y, c.z)
        return l > 0.08 && spread > 0.18 ? trim : 0xE9E8E1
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
        s.floor = 0.986; s.large = 0.94; s.shoulderSpan = 0.095
        s.thigh = 0.051; s.ankle = 0.023; s.pace = 3.15; s.span = 1.13
        // A whole model brings its own proportions (SoccerModel.swift).
        SoccerModel.tune(&s)
    }

    /// A cool edge light keeps the outline of a dark kit, and a little more
    /// contrast than the photographed cast gives the cloth and muscle form.
    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.066, 0.084, 0.112, 1)
        g.light = V4(1.6, 1.25, 1.75, 1.05)
        g.tone = V4(1.10, 0.95, 0.004, 1.0)
        return g
    }

    func pages() -> [CGImage] {
        let shortsNumber = Self.luma(colors.shorts) > 0.45 ? 0x17232C : 0xF9FAF5
        let pages = [swatches.page(), clothPage(.body), numberPage(colors.ink), clothPage(.sleeve),
                     clothPage(.shorts), clothPage(.sock), numberPage(shortsNumber),
                     skinPage(face: true), skinPage(face: false), hairPage(), equipmentPage()]
        // The whole model's texture in this kit comes last (SoccerModel.swift).
        guard SoccerModel.shared != nil else { return pages.compactMap { $0 } }
        return (pages + [modelPage(pages)]).compactMap { $0 }
    }

    /// This kit painted on the whole model's texture, from the same pages
    /// the kit made in code is drawn from.
    private func modelPage(_ pages: [CGImage?]) -> CGImage? {
        SoccerModel.page(SoccerModel.Kit(
            body: pages[1], number: pages[2], sleeve: pages[3], shorts: pages[4], sock: pages[5],
            shortsNumber: pages[6], collar: collar, cuffs: cuffs.count - (cuffs.count > 1 && cuffs.last == colors.shirt ? 1 : 0),
            skin: kit.tone.rgb, shaved: kit.hair == .shaved, id: kit.appearanceID))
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
                // Knitted ribs: a lit crest and a shaded furrow, finer than
                // the stripes of a woven shirt.
                for x in stride(from: 0.0, through: 1.0, by: 0.0125) {
                    c.setFillColor(Self.cg(Self.colorMix(base, 0xFFFFFF, 0.10)))
                    c.fill(CGRect(x: x, y: 0.19, width: 0.004, height: 0.81))
                    c.setFillColor(Self.cg(Self.colorMix(base, 0x000000, 0.16)))
                    c.fill(CGRect(x: x + 0.0065, y: 0.19, width: 0.0035, height: 0.81))
                }
                return
            }
            field(c, sleeve: area == .sleeve)
            if area == .sleeve {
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
        if face, let image = PortraitMaterial.page(.soccer, tone: kit.tone.rgb) { return livelier(image) }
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
                value = Self.daylight(value)
                let q = row * c.bytesPerRow + col * 4
                bytes[q] = UInt8(sat(value.x) * 255); bytes[q + 1] = UInt8(sat(value.y) * 255)
                bytes[q + 2] = UInt8(sat(value.z) * 255); bytes[q + 3] = 255
            } }
        }
    }

    /// The photographed face, a little less like painted plastic: blood
    /// under the thin skin of the cheeks and nose, a shaved beard's shadow
    /// along the jaw and upper lip, the soft dark under the eyes and a
    /// clearer mouth. Rows run from the crown (y 0.14) to the chin.
    private func livelier(_ image: CGImage) -> CGImage {
        let width = image.width, height = image.height
        return paintPage(width: width, height: height) { c in
            // `paintPage` turns the page so rows run down; undo that for the picture.
            c.saveGState()
            c.translateBy(x: 0, y: CGFloat(height)); c.scaleBy(x: 1, y: -1)
            c.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            c.restoreGState()
            guard let data = c.data else { return }
            let bytes = data.assumingMemoryBound(to: UInt8.self)
            let dark = Self.luma(kit.tone.rgb) < 0.35
            for row in 0..<height {
                let y = 0.14 - Float(row) / Float(height - 1) * 0.146
                guard y < 0.075 else { continue }
                for col in 0..<width {
                    let a = (Float(col) / Float(width - 1) - 0.5) * 2 * Float.pi
                    guard abs(a) < 1.7 else { continue }
                    let q = row * c.bytesPerRow + col * 4
                    var value = V(Float(bytes[q]), Float(bytes[q + 1]), Float(bytes[q + 2])) / 255
                    let front = max(0, cos(a))
                    let cheek = Self.bump(y - 0.047, 0.016) * (Self.bump(a - 0.66, 0.26) + Self.bump(a + 0.66, 0.26))
                    let nose = Self.bump(a, 0.13) * Self.bump(y - 0.045, 0.009)
                    let warmth = min(0.45, 0.36 * cheek + 0.28 * nose)
                    value = mix3(value, value * V(1.10, 0.89, 0.83), warmth)
                    let underEye = Self.bump(y - 0.0625, 0.0045) * (Self.bump(a - 0.43, 0.20) + Self.bump(a + 0.43, 0.20))
                    value = mix3(value, value * V(0.86, 0.83, 0.90), 0.55 * underEye)
                    // Stubble: along the jaw and chin, on the upper lip, not on the lips.
                    let lips = Self.bump(y - 0.0238, 0.0052) * Self.bump(a, 0.25)
                    let jaw = (1 - ease((y - 0.026) / 0.014)) * ease((1.45 - abs(a)) / 0.30)
                    let lip = Self.bump(y - 0.031, 0.0035) * Self.bump(a, 0.30)
                    let speck = 0.75 + 0.5 * Self.noise(col, row, salt: 71)
                    let beard = max(0, jaw + 0.8 * lip - 1.6 * lips) * speck * (dark ? 0.22 : 0.36)
                    value = mix3(value, value * V(0.70, 0.74, 0.79), min(0.42, beard))
                    // A clear line between the lips and a little more colour in them.
                    let line = Self.bump(y - 0.0240, 0.0011) * Self.bump(a, 0.16)
                    value *= 1 - 0.20 * line
                    value = mix3(value, value * V(1.07, 0.86, 0.86), 0.34 * lips * front)
                    let out = simd_clamp(value, .zero, V(repeating: 1)) * 255
                    bytes[q] = UInt8(out.x); bytes[q + 1] = UInt8(out.y); bytes[q + 2] = UInt8(out.z)
                }
            }
            for row in 0..<height { for col in 0..<width {
                let q = row * c.bytesPerRow + col * 4
                let value = Self.daylight(V(Float(bytes[q]), Float(bytes[q + 1]), Float(bytes[q + 2])) / 255)
                let out = simd_clamp(value, .zero, V(repeating: 1)) * 255
                bytes[q] = UInt8(out.x); bytes[q + 1] = UInt8(out.y); bytes[q + 2] = UInt8(out.z)
            } }
        } ?? image
    }

    /// Skin as it photographs in daylight rather than under a warm lamp:
    /// a little less saturated, the orange taken out of the mid tones.
    private static func daylight(_ value: V) -> V {
        let luma = simd_dot(value, V(0.2126, 0.7152, 0.0722))
        return mix3(value, V(repeating: luma), 0.12) * V(0.985, 1.0, 1.02)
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

    enum Part {
        /// Little finger to index: the near hand's, then the far one's.
        static let fingersL: [Bone] = [.prop0, .prop1, .prop2, .prop3]
        static let fingersR: [Bone] = [.prop4, .prop5, .prop6, .prop7]
        static let lids = Bone.prop8
        static let tail = Bone.prop9
        static let kneeL: [Bone] = [.prop10, .prop11, .prop12]
        static let kneeR: [Bone] = [.prop13, .prop14, .prop15]
        static let elbowL: [Bone] = [.prop16, .prop17, .prop18]
        static let elbowR: [Bone] = [.prop19, .prop20, .prop21]
        /// The top of each sleeve, in bands that follow the arm less the
        /// nearer they are to the shoulder seam.
        static let capL: [Bone] = [.tail0, .tail1, .tail2, .tail3, .tail4, .tail10, .prop22]
        static let capR: [Bone] = [.tail5, .tail6, .tail7, .tail8, .tail9, .tail11, .prop23]
        static let capFollow: [Float] = [0.12, 0.25, 0.38, 0.51, 0.64, 0.77, 0.90]
        /// How the arms hang from the chest when he simply stands, so a band
        /// only lags behind what the arm does beyond that.
        /// As the rig hangs them, and as `settleStance` lets them hang: about
        /// eleven degrees out from the side, a little behind it.
        static let hangL = simd_quatf(vector: SIMD4<Float>(-0.0611, -0.0194, -0.1107, 0.9918)).normalized
        static let hangR = simd_quatf(vector: SIMD4<Float>(0.0584, -0.0113, -0.0299, 0.9978)).normalized
        static let restL = simd_quatf(vector: SIMD4<Float>(-0.0941, -0.0126, -0.0312, 0.9950)).normalized
        static let restR = simd_quatf(vector: SIMD4<Float>(0.0932, -0.0130, -0.0336, 0.9950)).normalized
    }

    func build(_ mesh: inout Skin, paint: Int) {
        // Also works when routed through a rig which already built a study.
        if !mesh.indices.isEmpty { mesh.remove(Set(Bone.allCases)) }
        if let model = SoccerModel.styled(kit.hair) {
            // One whole model on the rig in place of everything below; the
            // ball stays ours.
            ball(&mesh, paint)
            if kit.hair == .tied, let tie = SoccerModel.tie {
                // Our knot and tail over the model's hair, as the head is.
                let hair = Paint(paint + 9, 0.5, 0.5, gloss: 0.10).finished(.hair)
                self.tie(&mesh, paint, hair: hair, bun: tie.bun, band: tie.band, size: Self.headScale)
            }
            AthleteTailoring.compact(&mesh)
            let rests = Biped(.soccer).pose(LiveMotion(), view: .wall).rests
            if let place = SoccerModel.place(model, rests: rests) {
                mesh.bind(model, page: mesh.textile.swatches.count - 1, follow: SoccerModel.follow(model), place: place,
                          finish: SoccerModel.finish(kit.hair))
            }
            return
        }
        head(&mesh, paint)
        shirt(&mesh, paint)
        for near in [true, false] { limbs(&mesh, paint, near: near) }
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

    /// How the relief of a muscle reads in the light: a point lower than
    /// the skin around it (a groove between two muscles, the hollow beside
    /// a tendon) is a little darker, one higher (the belly of a muscle) a
    /// little lighter. `d` is the relief alone, rows by `columns` around.
    private func relief(_ d: [Float], rows: Int, columns sides: Int, reach: Int = 3, strength: Float = 180) -> [Float] {
        let columns = sides + 1
        func at(_ j: Int, _ i: Int) -> Float { d[min(rows - 1, max(0, j)) * columns + ((i % sides) + sides) % sides] }
        var gain = [Float](repeating: 1, count: d.count)
        for j in 0..<rows { for i in 0...sides {
            let around = (at(j - reach, i) + at(j + reach, i) + at(j, i - reach) + at(j, i + reach)) / 4
            let lower = around - at(j, i)
            gain[j * columns + i] = 1 + max(-0.15, min(0.07, -strength * lower))
        } }
        return gain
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

    /// The shared sculpted head is made for figures seen at a larger head
    /// to body ratio. A footballer is about seven and a half heads tall,
    /// with a face a little broader for its height, so this player's head
    /// is drawn smaller and squarer about the top of the neck. Depth, height
    /// and width, applied to everything on the head, its eyelids and its tail.
    private static let headScale = V(0.935, 0.845, 0.955)

    /// Applies `headScale` (and a firmer jaw) to every point made since
    /// `start` that hangs on the head, the eyelids or the tied tail.
    private func reshapeHead(_ mesh: inout Skin, from start: Int) {
        let k = Self.headScale
        let bones: Set<Float> = [Float(Bone.head.rawValue), Float(Part.lids.rawValue), Float(Part.tail.rawValue)]
        for i in start..<mesh.vertices.count where bones.contains(mesh.vertices[i].point.w) {
            var p = V(mesh.vertices[i].point.x, mesh.vertices[i].point.y, mesh.vertices[i].point.z)
            let n = V(mesh.vertices[i].normal.x, mesh.vertices[i].normal.y, mesh.vertices[i].normal.z)
            var scale = k
            if mesh.vertices[i].point.w == Float(Bone.head.rawValue) {
                // The angle of the jaw stands out a little under the ear.
                let jaw = Self.bump(p.y - 0.017, 0.016) * ease((0.035 - p.x) / 0.04)
                scale.z *= 1 + 0.055 * jaw
            }
            p *= scale
            let normal = simd_length_squared(n) > 1e-12 ? simd_normalize(n / scale) : n
            mesh.vertices[i].point = V4(p, mesh.vertices[i].point.w)
            mesh.vertices[i].normal = V4(normal, mesh.vertices[i].normal.w)
        }
    }

    private func head(_ mesh: inout Skin, _ p: Int) {
        let start = mesh.vertices.count
        defer { reshapeHead(&mesh, from: start) }
        let skin = Paint(p + 8, 0.5, 0.5, gloss: 0.07).finished(.skin)
        let photographed = PortraitMaterial.available
        let portrait = Paint(p + 7, 0.5, 0.5, gloss: 0.09).finished(photographed ? .photograph : .plain)
        surface(&mesh, .head, portrait, rows: 72, sides: 96,
                uv: { v, u in UV(u, v) }) { v, u in
            skull(mixf(0.14, -0.006, v), (u - 0.5) * 2 * Float.pi)
        }
        surface(&mesh, .neck, skin, rows: 22, sides: 36, uv: { v, u in UV(u, v) }) { v, u in
            let y = mixf(0.008, -0.095, v), a = (u - 0.5) * 2 * Float.pi
            let r = 0.0318 + 0.0042 * pow(v, 3) + 0.0036 * pow(1 - v, 3)
            // The two long neck muscles run from behind the ears down and
            // forward to the top of the breastbone.
            let tendon = 0.0026 * Self.bump(abs(a) - 1.55 + 1.05 * v, 0.22) * sin(min(1, v * 1.15) * .pi)
            let tuck = ease((v - 0.67) / 0.33)
            return V(0.0015 * tuck + (r + tendon - 0.003 * tuck) * cos(a), y, (r + tendon) * sin(a))
        }
        do {
            // Light on each muscle, shade in front of it and in the notch
            // above the breastbone.
            let rows = 22, sides = 36, start = mesh.vertices.count - (rows + 1) * (sides + 1)
            for k in start..<mesh.vertices.count {
                let v = Float((k - start) / (sides + 1)) / Float(rows)
                let a = (Float((k - start) % (sides + 1)) / Float(sides) - 0.5) * 2 * Float.pi
                let line = 1.55 - 1.05 * v, along = sin(min(1, v * 1.15) * .pi)
                let crest = Self.bump(abs(a) - line, 0.16) * along
                let front = Self.bump(abs(a) - line + 0.30, 0.10) * along
                let notch = Self.bump(a, 0.28) * Self.bump(v - 0.92, 0.10)
                mesh.vertices[k].normal.w *= 1 + 0.05 * crest - 0.09 * front - 0.10 * notch
            }
        }
        // A soft nape/jaw transition bridges the independently moving head
        // and cervical bone, including a downward glance.
        mesh.ball(.head, skin, at: V(0.013, 0.011, 0), radii: V(0.027, 0.019, 0.027), rings: 24, sides: 32)
        if !photographed { mouth(&mesh, p) }
        for s: Float in [-1, 1] {
            HeadStudy(.soccer).ear(&mesh, side: s, skin: ink(.blush, p, gloss: 0.07).finished(.skin))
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
        let start = mesh.vertices.count
        HeadStudy(.soccer).hair(&mesh, cut: cut, paint: hair)
        if cut != .stubble {
            // The head is drawn shorter than the shared study, so give the
            // hair back some height on top: nothing at the nape, the sides
            // or the hairline, half a centimetre over the crown.
            let most: Float = cut == .curls ? 0.0020 : 0.0030
            for i in start..<mesh.vertices.count {
                let q = mesh.vertices[i].point, n = V(mesh.vertices[i].normal.x, mesh.vertices[i].normal.y, mesh.vertices[i].normal.z)
                guard simd_length_squared(n) > 1e-12 else { continue }
                let lift = most * ease((q.y - 0.084) / 0.046) * ease((q.x + 0.075) / 0.03)
                mesh.vertices[i].point = V4(V(q.x, q.y, q.z) + simd_normalize(n) * lift, q.w)
            }
        }
        if kit.hair == .tied {
            tie(&mesh, p, hair: hair, bun: V(-0.031, 0.108, 0), band: V(-0.048, 0.104, 0), size: V(1, 1, 1))
        }
    }

    /// Hair gathered into a knot at `bun` with a band round it at `band`,
    /// both on the head, and loose locks hanging from the swaying tail
    /// joint. `size` scales the knot and band as the head is scaled after.
    private func tie(_ mesh: inout Skin, _ p: Int, hair: Paint, bun: V, band: V, size: V) {
        mesh.ball(.head, hair, at: bun, radii: V(0.020, 0.022, 0.019) * size, patch: UV(0.35, 0.45), rings: 24, sides: 28)
        mesh.ball(.head, ink(.trim, p), at: band, radii: V(0.003, 0.013, 0.013) * size, rings: 12, sides: 18)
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

    /// A lean footballer's match shirt. The shoulders slope from the collar
    /// over the trapezius into the deltoids, the body narrows in a V to the
    /// waist and the untucked hem hangs straight over the hips and the seat.
    private func torso(_ y: Float, _ a: Float, out: Float = 0) -> V {
        // Hung from the chest: a slim cut pinches the waist only a little
        // and falls straight over the hips and the seat of the shorts.
        let front = profile([(-0.030, 0.0715), (0.0, 0.0705), (0.035, 0.0672), (0.075, 0.0650), (0.125, 0.0655),
            (0.17, 0.0685), (0.21, 0.0710), (0.245, 0.0680), (0.272, 0.058), (0.294, 0.045), (0.308, 0.036),
            (0.315, 0.0325), (0.320, 0.030)], y)
        let back = profile([(-0.030, 0.0805), (0.0, 0.0790), (0.035, 0.0735), (0.07, 0.0660), (0.11, 0.0625),
            (0.16, 0.0630), (0.205, 0.0660), (0.245, 0.0640), (0.275, 0.054), (0.297, 0.041), (0.31, 0.034),
            (0.315, 0.031), (0.320, 0.029)], y)
        // Over the top the trapezius slopes from the neck at fifteen to
        // twenty-five degrees, steepening toward the point of the shoulder,
        // where the sleeve takes over.
        let width = profile([(-0.030, 0.0995), (-0.010, 0.0985), (0.025, 0.0955), (0.065, 0.0928), (0.115, 0.0925),
            (0.165, 0.0945), (0.21, 0.0972), (0.245, 0.1003), (0.268, 0.1032), (0.282, 0.1045), (0.288, 0.1040),
            (0.293, 0.1020), (0.297, 0.0985), (0.3005, 0.0935), (0.304, 0.0860), (0.3085, 0.0740), (0.313, 0.0600),
            (0.317, 0.0460), (0.320, 0.0340)], y)
        let c = cos(a), s = sin(a), face = pow(max(0, c), 3)
        // Chest and shoulder blades show through a close cut.
        let pec = 0.0032 * Self.bump(y - 0.222, 0.034) * face * (0.35 + 0.65 * abs(s))
        let blades = 0.0022 * Self.bump(y - 0.235, 0.032) * pow(max(0, -c), 2) * Self.bump(abs(s) - 0.55, 0.30)
        let fold = shirtFold(y, a)
        return V(0.010 + ((c >= 0 ? front : back) + out + fold + pec + blades) * c, y, (width + out + fold) * s)
    }

    /// Where the cloth gathers, as an offset from the body: gathers where
    /// the shirt narrows at the waist, pulls from the armpits, a soft fold
    /// across the small of the back and the loose ripples of the hem.
    /// Negative is a hollow; the same value darkens it a little.
    private func shirtFold(_ y: Float, _ a: Float) -> Float {
        let c = cos(a), s = sin(a)
        let waist = 0.0016 * Self.bump(y - 0.072 - 0.014 * s - 0.008 * cos(2 * a), 0.012)
        let gather = -0.0016 * Self.bump(y - 0.052 + 0.012 * s, 0.007) * pow(abs(s), 2)
        let drag = -0.0021 * Self.bump(y - 0.185 + 0.07 * (1 - abs(s)), 0.010) * pow(abs(s), 4)
        let backFold = 0.0012 * Self.bump(y - 0.10 + 0.022 * cos(2 * a), 0.012) * pow(max(0, -c), 2)
        let hem = 0.0017 * sin(6 * a + 0.7) * Self.bump(y + 0.010, 0.026)
            + 0.0008 * sin(11 * a + 2.1) * Self.bump(y + 0.022, 0.012)
        let clavicle = -0.0012 * Self.bump(y - 0.290 + 0.014 * abs(s), 0.008) * pow(max(0, c), 3)
        // Soft folds hang down the sides from under the arms to the hem.
        let sides = 0.0011 * sin(10 * a + 0.4) * pow(abs(s), 3) * ease((0.17 - y) / 0.08)
        // Shallow ripples across the front of the waist: they close up into
        // folds when he bends at the hips and the waist joints crowd together.
        let crush = 0.0007 * sin(y * 330 + 0.5) * pow(max(0, c), 2) * Self.bump(y - 0.062, 0.030)
        // A loose diagonal drag from each armpit toward the middle of the
        // waist, which the light catches on a match shirt.
        let diagonal = -0.0012 * Self.bump(y - 0.150 - 0.10 * (abs(s) - 0.75), 0.016) * pow(max(0, c), 1.5)
            * Self.bump(abs(s) - 0.62, 0.22)
        return 1.35 * (waist + gather + drag + backFold + hem + clavicle + sides + crush) + diagonal
    }

    /// Where the hem falls: a soft curve, a little lower at the front and
    /// lower again at the back than at the sides.
    private func hemLine(_ a: Float) -> Float {
        let c = cos(a), s = sin(a)
        return -0.019 - 0.0040 * pow(max(0, c), 2) - 0.0100 * pow(max(0, -c), 2) + 0.003 * s * s
    }

    private func shirt(_ mesh: inout Skin, _ p: Int) {
        let rows = 64, sides = 72, first = mesh.vertices.count
        surface(&mesh, .trunk, Paint(p + 1, 0.5, 0.5, gloss: 0.10).finished(.woven), rows: rows, sides: sides,
                uv: { v, u in UV(u, v) }) { v, u in
            let a = (u - 0.5) * 2 * Float.pi
            return torso(mixf(0.320, hemLine(a), v), a)
        }
        // The hollow of each fold is a little darker than its crest.
        for k in first..<mesh.vertices.count {
            let j = (k - first) / (sides + 1), i = (k - first) % (sides + 1)
            let a = (Float(i) / Float(sides) - 0.5) * 2 * Float.pi
            let fold = shirtFold(mixf(0.320, hemLine(a), Float(j) / Float(rows)), a)
            mesh.vertices[k].normal.w *= 1 + 34 * min(0, fold) + 8 * max(0, fold)
        }
        // A turned-up hem, slightly thicker than the shirt.
        surface(&mesh, .trunk, Paint(p + 1, 0.5, 0.5, gloss: 0.10).finished(.woven), rows: 4, sides: sides,
                uv: { v, u in UV(u, 0.98 + 0.02 * v) }) { v, u in
            let turn = v * .pi, a = (u - 0.5) * 2 * Float.pi
            return torso(hemLine(a) + 0.006 * (1 - v) - 0.0012 * sin(turn), a, out: 0.0011 * cos(turn) + 0.0004)
        }
        neckline(&mesh, p)
        // A match shirt carries a small number on the middle of the chest
        // and a large one on the back.
        for back in [false, true] {
            let top: Float = back ? 0.261 : 0.236, bottom: Float = back ? 0.052 : 0.158, span: Float = back ? 1.65 : 0.66
            surface(&mesh, .trunk, Paint(p + 2, 0.5, 0.5), rows: 16, sides: 18, closed: false, uv: { v, u in UV(1 - u, v) }) { v, u in
                torso(mixf(top, bottom, v), (back ? Float.pi : 0) + (u - 0.5) * span, out: 0.0017)
            }
        }
        surface(&mesh, .pelvis, Paint(p + 4, 0.5, 0.5).finished(.woven), rows: 28, sides: 48,
                uv: { v, u in UV(u, 0.04 + v * 0.34) }) { v, u in
            let y = mixf(0.027, -0.062, v), a = (u - 0.5) * 2 * Float.pi
            // The crotch is a seam between the legs, not a pouch below them:
            // it rises toward the front and back and stays narrow across.
            let r = max(0.0005, profile([(-0.062, 0.004), (-0.050, 0.040), (-0.030, 0.060), (-0.015, 0.066), (0.012, 0.066), (0.027, 0.062)], y))
            let crease = 0.001 * Self.bump(y + 0.012 + 0.018 * cos(a), 0.008)
            let across = 1.22 - 0.20 * (1 - ease((y + 0.062) / 0.034))
            return V(0.004 + (r - crease) * cos(a), y, (r * across - crease) * sin(a))
        }
        for k in (mesh.vertices.count - 29 * 49)..<mesh.vertices.count {
            let y = mesh.vertices[k].point.y
            mesh.vertices[k].normal.w *= 1 - 0.30 * ease((-0.030 - y) / 0.024)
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
            let outerY = 0.317 - (vee ? 0.024 : 0.008) * front
            let outer = torso(outerY, a, out: 0.00045)
            let inner = V(0.010 + 0.0332 * cos(a), 0.328 - (vee ? 0.021 : 0.007) * front,
                          0.0338 * sin(a))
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
        let arm: Bone = near ? .armL : .armR
        let hand: Bone = near ? .handL : .handR
        let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR, foot: Bone = near ? .footL : .footR
        sleeve(&mesh, arm, p, side: s)
        bareArm(&mesh, p, near: near)
        palm(&mesh, hand, p, near: near)
        let cloth = Paint(p + 4, 0.5, 0.5, gloss: 0.16).finished(.woven)
        // Match shorts reach a hand's width above the knee.
        let hem = Self.shortsHem
        for section: (top: Float, bottom: Float, rows: Int) in [(0.028, -0.052, 3), (-0.052, hem, 32)] {
            let first = mesh.vertices.count
            surface(&mesh, thigh, cloth, rows: section.rows, sides: 48, uv: { v, u in
                UV(u, (0.028 - mixf(section.top, section.bottom, v)) / (0.028 - hem))
            }) { v, u in
                shortsPoint(mixf(section.top, section.bottom, v), (u - 0.5) * 2 * .pi, side: s)
            }
            for k in first..<mesh.vertices.count {
                let j = (k - first) / 49, i = (k - first) % 49
                let fold = shortsFold(mixf(section.top, section.bottom, Float(j) / Float(section.rows)),
                                      (Float(i) / 48 - 0.5) * 2 * .pi, side: s)
                mesh.vertices[k].normal.w *= 1 + 30 * min(0, fold)
            }
        }
        // A turned hem: out over the edge and back up inside.
        surface(&mesh, thigh, cloth, rows: 8, sides: 48, uv: { v, u in UV(u, 0.97 + v * 0.025) }) { v, u in
            let a = (u - 0.5) * 2 * Float.pi, turn = v * .pi
            return shortsPoint(hem - 0.0013 * sin(turn), a, side: s, out: 0.0010 * cos(turn) - 0.0006 * v)
        }
        // The lining just inside the opening, in the kit's own colour.
        surface(&mesh, thigh, ink(.shorts, p).finished(.woven), rows: 5, sides: 48) { v, u in
            let a = (u - 0.5) * 2 * Float.pi
            return shortsPoint(mixf(hem + 0.0005, hem - 0.006, v), a, side: s, out: -0.0024 - 0.0006 * v)
        }
        // The outward number wraps with the shorts, without a rectangular badge.
        surface(&mesh, thigh, Paint(p + 6, 0.5, 0.5), rows: 6, sides: 8, closed: false,
                uv: { v, u in UV(1 - u, v) }) { v, u in
            let y = mixf(-0.088, -0.146, v), a = s * Float.pi / 2 + (u - 0.5) * 0.7
            return shortsPoint(y, a, side: s, out: 0.0011)
        }
        bareLeg(&mesh, p, near: near)
        sock(&mesh, calf, p, side: s)
        boot(&mesh, p, bone: foot)
    }

    /// Where the shorts end on the thigh's own axis.
    private static let shortsHem: Float = -0.176

    private func shortsPoint(_ y: Float, _ a: Float, side: Float, out: Float = 0) -> V {
        let hem = Self.shortsHem
        let r = max(0.0005, profile([(hem, 0.0478), (-0.150, 0.0490), (-0.110, 0.0522), (-0.072, 0.0540),
            (-0.023, 0.0496), (0.010, 0.0446), (0.028, 0.016)], y))
        let c = cos(a), s = sin(a)
        let fold = shortsFold(y, a, side: side)
        let quad = 0.0018 * Self.bump(y + 0.080, 0.060) * pow(max(0, c), 3)
        // Loose at the hem, a touch longer at the back.
        let flare = 0.0016 * Self.bump(y - hem, 0.022)
        return V((r + fold + quad + flare + out) * c, y + 0.0025 * c * Self.bump(y - hem, 0.012),
                 (r * 0.95 + fold + flare + out) * s)
    }

    /// Light folds in the shorts: the pull of the crotch, a soft pleat at
    /// the side and a few ripples where the loose hem hangs.
    private func shortsFold(_ y: Float, _ a: Float, side: Float) -> Float {
        let c = cos(a), s = sin(a)
        let pull = Self.bump(y + 0.042 - 0.027 * c, 0.010) * pow(max(0, -side * s), 3)
        let pleat = Self.bump(a - side * 1.1, 0.18) * Self.bump(y + 0.085, 0.065)
        let hang = sin(5 * a + side * 1.3) * Self.bump(y - Self.shortsHem - 0.018, 0.022)
        return -0.0015 * pull - 0.0012 * pleat + 0.0009 * hang
    }

    /// Set in at the shoulder and cut close. The top of the sleeve is a
    /// closed cap that starts inside the shirt on the arm's own axis: from
    /// there it runs on at the slope of the shoulders and turns down over
    /// the round of the deltoid, so the outline goes from the neck to the
    /// arm in one curve and the seam is simply where the sleeve comes out
    /// of the body, at the point of the shoulder on the outside, lower round
    /// the front and the back and hidden under the arm. It never stands on
    /// the shoulder as a dome or a pad. Below the deltoid the cloth hangs on
    /// the arm, a little clear of it at the hem.
    private func sleeve(_ mesh: inout Skin, _ bone: Bone, _ p: Int, side: Float) {
        let top: Float = 0.0153, deltoid: Float = -0.0418, hem: Float = -0.090
        let shape: [(Float, Float)] = [(-0.090, 0.0353), (-0.075, 0.0357), (-0.060, 0.0364), (deltoid, 0.0371)]
        // The cap: from its top, just under the shirt, it falls at the slope
        // of the shoulders (the arm hangs out a little, so on the arm's own
        // axes it is steeper) and turns down over the deltoid until it runs
        // straight down the arm.
        let full = through(shape, deltoid)
        func capRadius(_ y: Float) -> Float { full * (1 - pow(sat((y - deltoid) / (top - deltoid)), 2.2)) }
        func at(_ y: Float, _ a: Float, out: Float = 0) -> V {
            let c = cos(a), s = sin(a), lat = side * s
            let base = y > deltoid ? capRadius(y) : through(shape, y)
            // The deltoid fills it out and a little forward; the cloth under
            // the arm gathers; the hem hangs in soft waves.
            let delt = 0.0014 * Self.bump(y + 0.030, 0.018) * pow(max(0, lat * 0.8 + c * 0.35), 2)
            let slack = -0.0010 * Self.bump(y + 0.056, 0.016) * pow(max(0, -lat), 3)
            let drape = 0.0010 * cos(3 * a + y * 80) * Self.bump(y + 0.080, 0.016)
                + 0.0006 * sin(5 * a + 1.3) * Self.bump(y + 0.086, 0.008)
            // The triceps fills the back of the sleeve toward the hem.
            let triceps = 0.0016 * pow(max(0, -c), 2) * ease((-0.058 - y) / 0.022)
            let radius = max(0, base + (out + delt + slack + drape + triceps) * min(1, base / 0.012))
            // The top of the arm is a little narrower front to back.
            let deep = 1 - 0.07 * Self.bump(y + 0.006, 0.024)
            return V(radius * c * deep, y, radius * s)
        }
        let cloth = Paint(p + 3, 0.5, 0.5, gloss: 0.10).finished(.woven)
        let start = mesh.vertices.count
        defer {
            // Rows near the seam hang on bands that lag behind the arm, so a
            // swing or a raised arm stretches the cap instead of carrying it
            // round like a pad.
            let bands = side > 0 ? Part.capL : Part.capR, last = Part.capFollow.count - 1
            for i in start..<mesh.vertices.count where mesh.vertices[i].point.w == Float(bone.rawValue) {
                let follow = 0.08 + 0.92 * ease((0.012 - mesh.vertices[i].point.y) / 0.076)
                guard follow < 0.955 else { continue }
                let band = Part.capFollow.indices.min { abs(Part.capFollow[$0] - follow) < abs(Part.capFollow[$1] - follow) } ?? last
                mesh.vertices[i].point.w = Float(bands[band].rawValue)
            }
        }
        // The page runs from the top of the cap to the hem, so the cuff
        // bands stay at the cuff.
        surface(&mesh, bone, cloth, rows: 40, sides: 48, uv: { v, u in UV(u, v) }) { v, u in
            at(mixf(top, hem, v), (u - 0.5) * 2 * Float.pi)
        }
        // A small turned-under hem retains each team's existing cuff bands.
        surface(&mesh, bone, cloth, rows: 8, sides: 48, uv: { v, u in UV(u, 0.97 + v * 0.025) }) { v, u in
            let a = (u - 0.5) * 2 * Float.pi, turn = v * .pi
            return at(hem + 0.001 - 0.0012 * sin(turn), a, out: 0.0009 * cos(turn) - 0.0005 * v)
        }
        for i in 0..<64 where i % 2 == 0 {
            let u = Float(i) / 64, a = (u - 0.5) * 2 * Float.pi, b = a + 2 * .pi / 64 * 0.65
            let thread = Paint(p + 3, u, 0.92).finished(.woven)
            mesh.rod(bone, thread, from: at(hem + 0.006, a, out: 0.0004), to: at(hem + 0.006, b, out: 0.0004), radius: 0.00024, sides: 5)
        }
    }

    /// One bare arm from under the sleeve to the wrist, as a single surface:
    /// biceps and triceps, the bony elbow, a forearm that is broad across
    /// near the elbow and broad from thumb to little finger at the wrist.
    /// Rows round the elbow hang on its three ring joints, so the arm bends
    /// without a seam. A lean player's arm: defined, never bulky.
    private func bareArm(_ mesh: inout Skin, _ p: Int, near: Bool) {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let rings = near ? Part.elbowL : Part.elbowR
        let side: Float = near ? 1 : -1, elbow: Float = 0.166, sides = 40
        func joint(_ s: Float) -> (Bone, Float) {
            if s <= 0.1435 { return (upper, 0) }
            if s <= 0.1585 { return (rings[0], 0.151) }
            if s <= 0.1735 { return (rings[1], elbow) }
            if s <= 0.1885 { return (rings[2], 0.181) }
            return (lower, elbow)
        }
        // Front to back, then across, along the arm: a lean player's arm,
        // about thirty-two centimetres round the biceps and nine across the
        // top of the forearm.
        let deep: [(Float, Float)] = [(0.060, 0.0302), (0.090, 0.0294), (0.116, 0.0281), (0.140, 0.0259), (0.166, 0.0236),
            (0.190, 0.0233), (0.215, 0.0230), (0.245, 0.0214), (0.275, 0.0192), (0.300, 0.0175), (0.318, 0.0166), (0.330, 0.0162)]
        let wide: [(Float, Float)] = [(0.060, 0.0286), (0.090, 0.0268), (0.116, 0.0256), (0.140, 0.0245), (0.166, 0.0251),
            (0.190, 0.0256), (0.215, 0.0248), (0.245, 0.0220), (0.275, 0.0183), (0.300, 0.0148), (0.318, 0.0130), (0.330, 0.0121)]
        func window(_ s: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            ease((s - a) / (b - a)) * (1 - ease((s - c) / (d - c)))
        }
        func shape(_ s: Float, _ a: Float) -> (p: V, dark: Float, d: Float) {
            func lobe(_ toward: Float, _ power: Float) -> Float { pow(max(0, cos(a - toward)), power) }
            let bump = Self.bump
            var d: Float = 0
            // The point of the deltoid comes down out of the sleeve on the outside.
            d += 0.0017 * bump(s - 0.090, 0.013) * lobe(side * 1.45, 5)
            d += 0.0026 * bump(s - 0.112, 0.026) * lobe(0, 2)                      // biceps
            d += 0.0024 * bump(s - 0.096, 0.028) * lobe(side * (.pi - 0.45), 2)    // triceps, long head
            d += 0.0016 * bump(s - 0.086, 0.024) * lobe(-side * (.pi - 0.6), 2)
            d -= 0.0018 * bump(s - 0.146, 0.016) * lobe(.pi, 3)
            let lateralGroove = bump(s - 0.120, 0.022) * lobe(side * 1.75, 6)
            let medialGroove = bump(s - 0.112, 0.030) * lobe(-side * 1.6, 6)
            d -= 0.0016 * lateralGroove + 0.0017 * medialGroove
            let point = bump(s - 0.170, 0.010) * lobe(.pi, 6)                      // olecranon
            d += 0.0024 * point
            d += 0.0016 * bump(s - 0.160, 0.010) * lobe(-side * 1.75, 6)           // medial epicondyle
            let fossa = bump(s - 0.172, 0.011) * lobe(-side * 0.2, 3)
            d -= 0.0022 * fossa
            // The muscle on the thumb side starts above the elbow.
            d += 0.0032 * window(s, 0.140, 0.192, 0.205, 0.280) * lobe(side * 0.85, 2)
            d += 0.0024 * window(s, 0.168, 0.212, 0.222, 0.295) * lobe(-side * 0.95, 2)
            // Grooves either side of the brachioradialis, down the forearm.
            d -= 0.0011 * window(s, 0.178, 0.205, 0.235, 0.275) * lobe(side * 0.05, 12)
            d -= 0.0008 * window(s, 0.175, 0.200, 0.225, 0.265) * lobe(side * 1.55, 12)
            // The ulna's ridge runs to the wrist on the little-finger side.
            d += 0.0008 * window(s, 0.230, 0.270, 0.300, 0.325) * lobe(-.pi * 0.5 * 1.6, 8)
            let veins = 0.00035 * window(s, 0.200, 0.240, 0.290, 0.320) * lobe(side * 0.3, 10)
                * (0.5 + 0.5 * sin(s * 210))
            d += veins
            // Inside the sleeve the arm stays clear of the cloth.
            d *= ease((s - 0.076) / 0.014)
            let close = s > 0.330 ? mixf(1, 0.45, ease((s - 0.330) / 0.006)) : 1
            let p = V((profile(deep, s) + d) * cos(a) * close, -s, (profile(wide, s) + d) * sin(a) * close)
            let dark = 0.65 * (1 - ease((s - 0.086) / 0.012)) + 0.5 * (lateralGroove + medialGroove) + 0.6 * fossa
            return (p, sat(dark), d)
        }
        var rows = [Float]()
        var s: Float = 0.060
        while s < 0.3295 { rows.append(s); s += 0.0040 }
        rows += [0.330, 0.3335, 0.336]
        let columns = sides + 1
        var grid = [(p: V, dark: Float, d: Float)]()
        for s in rows { for i in 0...sides { grid.append(shape(s, Float(i % sides) / Float(sides) * 2 * .pi)) } }
        let light = relief(grid.map(\.d), rows: rows.count, columns: sides)
        let first = UInt32(mesh.vertices.count)
        let paint = Paint(p + 8, 0.5, 0.5, gloss: 0.07).finished(.skin)
        for (j, s) in rows.enumerated() {
            let (bone, origin) = joint(s)
            var points = [(p: V, n: V, uv: UV?)]()
            for i in 0...sides {
                let left = i == 0 ? sides - 1 : i - 1, right = i == sides ? 1 : i + 1
                let du = grid[j * columns + right].p - grid[j * columns + left].p
                let dv = grid[min(rows.count - 1, j + 1) * columns + i].p - grid[max(0, j - 1) * columns + i].p
                let q = grid[j * columns + i]
                points.append((q.p + V(0, origin, 0), simd_cross(du, dv), UV(Float(i) / Float(sides), s / 0.34)))
            }
            let start = mesh.vertices.count
            mesh.add(bone, paint, points: points, triangles: [])
            for i in 0...sides {
                mesh.vertices[start + i].normal.w *= (1 - 0.20 * grid[j * columns + i].dark) * light[j * columns + i]
            }
        }
        for j in 0..<(rows.count - 1) { for i in 0..<sides {
            let a = first + UInt32(j * columns + i), b = a + 1, c = a + UInt32(columns), e = c + 1
            mesh.indices += [a, b, c, b, e, c]
        } }
    }

    /// The leg from inside the shorts to inside the sock, as one surface on
    /// the thigh, the three knee rings and the calf: the teardrop of the
    /// inner quadriceps, the outer quadriceps, the kneecap and its tendon,
    /// the hamstring tendons behind and the top of the calf.
    private func bareLeg(_ mesh: inout Skin, _ p: Int, near: Bool) {
        let upper: Bone = near ? .thighL : .thighR, lower: Bone = near ? .calfL : .calfR
        let rings = near ? Part.kneeL : Part.kneeR
        let side: Float = near ? 1 : -1, knee: Float = 0.226, sides = 44
        func joint(_ s: Float) -> (Bone, Float) {
            if s <= 0.202 { return (upper, 0) }
            if s <= 0.218 { return (rings[0], 0.210) }
            if s <= 0.234 { return (rings[1], knee) }
            if s <= 0.250 { return (rings[2], 0.242) }
            return (lower, knee)
        }
        // The knee is narrower than the thigh above it, about ten
        // centimetres across, so a bent knee is not a ball.
        let deep: [(Float, Float)] = [(0.118, 0.0418), (0.146, 0.0404), (0.172, 0.0374), (0.196, 0.0332), (0.214, 0.0304),
            (0.226, 0.0298), (0.240, 0.0291), (0.256, 0.0308), (0.272, 0.0336), (0.290, 0.0358)]
        let wide: [(Float, Float)] = [(0.118, 0.0408), (0.146, 0.0392), (0.172, 0.0360), (0.196, 0.0322), (0.214, 0.0297),
            (0.226, 0.0290), (0.240, 0.0283), (0.256, 0.0297), (0.272, 0.0320), (0.290, 0.0336)]
        func shape(_ s: Float, _ a: Float) -> (p: V, dark: Float, d: Float) {
            func lobe(_ toward: Float, _ power: Float) -> Float { pow(max(0, cos(a - toward)), power) }
            let bump = Self.bump
            var d: Float = 0
            d += 0.0024 * bump(s - 0.190, 0.018) * lobe(-side * 0.80, 2)   // vastus medialis, the teardrop
            // The line between the rectus and the outer quadriceps, and the
            // shallow dip where the teardrop meets the top of the kneecap.
            d -= 0.0010 * bump(s - 0.168, 0.032) * lobe(side * 0.50, 12)
            d -= 0.0007 * bump(s - 0.206, 0.007) * lobe(-side * 0.15, 3)
            d -= 0.0008 * bump(s - 0.175, 0.030) * lobe(side * 1.45, 10)  // the outer band down the thigh
            d += 0.0022 * bump(s - 0.160, 0.030) * lobe(side * 0.95, 2)    // vastus lateralis
            d += 0.0020 * bump(s - 0.150, 0.035) * lobe(0, 3)              // rectus femoris
            let patella = bump(s - 0.222, 0.011) * lobe(0, 5)
            d += 0.0017 * patella
            let tendon = bump(s - 0.241, 0.008) * lobe(0, 8)
            d += 0.0009 * tendon
            let beside = bump(s - 0.238, 0.010) * (lobe(0.75, 6) + lobe(-0.75, 6))
            d -= 0.0009 * beside
            d += 0.0012 * bump(s - 0.205, 0.016) * (lobe(.pi - 0.55, 8) + lobe(.pi + 0.55, 8))  // hamstring tendons
            let hollow = bump(s - 0.222, 0.012) * lobe(.pi, 4)
            d -= 0.0010 * hollow
            // The calf begins: two heads with a parting between them.
            d += 0.0030 * bump(s - 0.284, 0.024) * lobe(.pi + side * 0.45, 3)
            d += 0.0022 * bump(s - 0.276, 0.020) * lobe(.pi - side * 0.55, 3)
            d *= ease((s - 0.126) / 0.014)
            let p = V((profile(deep, s) + d) * cos(a), -s, (profile(wide, s) + d) * sin(a) * 0.97)
            let dark = 0.55 * (1 - ease((s - 0.150) / 0.012)) + 0.35 * beside + 0.35 * hollow
            return (p, sat(dark), d)
        }
        var rows = [Float]()
        var s: Float = 0.118
        while s < 0.2895 { rows.append(s); s += 0.0040 }
        rows.append(0.290)
        let columns = sides + 1
        var grid = [(p: V, dark: Float, d: Float)]()
        for s in rows { for i in 0...sides { grid.append(shape(s, Float(i % sides) / Float(sides) * 2 * .pi)) } }
        let light = relief(grid.map(\.d), rows: rows.count, columns: sides, reach: 4)
        let first = UInt32(mesh.vertices.count)
        let paint = Paint(p + 8, 0.5, 0.5, gloss: 0.07).finished(.skin)
        for (j, s) in rows.enumerated() {
            let (bone, origin) = joint(s)
            var points = [(p: V, n: V, uv: UV?)]()
            for i in 0...sides {
                let left = i == 0 ? sides - 1 : i - 1, right = i == sides ? 1 : i + 1
                let du = grid[j * columns + right].p - grid[j * columns + left].p
                let dv = grid[min(rows.count - 1, j + 1) * columns + i].p - grid[max(0, j - 1) * columns + i].p
                let q = grid[j * columns + i]
                points.append((q.p + V(0, origin, 0), simd_cross(du, dv), UV(Float(i) / Float(sides), (s - 0.1) / 0.2)))
            }
            let start = mesh.vertices.count
            mesh.add(bone, paint, points: points, triangles: [])
            for i in 0...sides {
                mesh.vertices[start + i].normal.w *= (1 - 0.18 * grid[j * columns + i].dark) * light[j * columns + i]
            }
        }
        for j in 0..<(rows.count - 1) { for i in 0..<sides {
            let a = first + UInt32(j * columns + i), b = a + 1, c = a + UInt32(columns), e = c + 1
            mesh.indices += [a, b, c, b, e, c]
        } }
    }

    /// A match sock pulled over a shin guard: a turned top, the flat plate
    /// of the guard down the front of the shin, the two heads of the calf
    /// behind, and fine ribs that run down to the boot.
    private func sock(_ mesh: inout Skin, _ calf: Bone, _ p: Int, side: Float) {
        let first = mesh.vertices.count, rows = 30, sides = 36
        func at(_ y: Float, _ a: Float, out: Float = 0) -> V {
            let c = cos(a), s = sin(a)
            let r = through([(-0.250, 0.0226), (-0.218, 0.0236), (-0.19, 0.0246), (-0.16, 0.0278), (-0.125, 0.0326),
                             (-0.095, 0.0366), (-0.072, 0.0384), (-0.055, 0.0378), (-0.045, 0.0372)], y)
            // The guard flattens the front and stands a little proud of it.
            let guardZone = ease((y + 0.172) / 0.02) * (1 - ease((y + 0.058) / 0.014))
            let plate = guardZone * pow(max(0, c), 6) * 0.0016 - guardZone * pow(max(0, c), 2) * Self.bump(abs(s) - 0.7, 0.25) * 0.0012
            // Gastrocnemius: the inner head lower and larger.
            let calfHeads = 0.0020 * Self.bump(y + 0.088, 0.026) * pow(max(0, cos(a - .pi + side * 0.45)), 2)
                + 0.0014 * Self.bump(y + 0.078, 0.022) * pow(max(0, cos(a - .pi - side * 0.55)), 2)
            let rib = 0.00055 * cos(22 * a)
            let rr = r + plate + calfHeads + rib + out
            return V(rr * c - 0.0025 * Self.bump(y + 0.13, 0.08), y, rr * s * 0.97)
        }
        let cloth = Paint(p + 5, 0.5, 0.5, gloss: 0.03).finished(.woven)
        // Down into the low boot, and closed at the foot.
        let foot: Float = -0.250
        surface(&mesh, calf, cloth, rows: rows, sides: sides, uv: { v, u in UV(u, min(1, v * 0.205 / 0.173)) }) { v, u in
            at(mixf(-0.045, foot, v), (u - 0.5) * 2 * .pi)
        }
        // Wrinkles gather at the ankle where the sock meets the boot.
        for k in first..<mesh.vertices.count {
            let j = (k - first) / (sides + 1)
            let y = mixf(-0.045, foot, Float(j) / Float(rows))
            let gather = Self.bump(y + 0.200, 0.014)
            let a = (Float((k - first) % (sides + 1)) / Float(sides) - 0.5) * 2 * Float.pi
            let heads = Self.bump(y + 0.085, 0.024) * (pow(max(0, cos(a - .pi + side * 0.45)), 4) + pow(max(0, cos(a - .pi - side * 0.55)), 4))
            let parting = Self.bump(y + 0.092, 0.022) * pow(max(0, -cos(a)), 24)
            let under = Self.bump(y + 0.128, 0.020) * pow(max(0, -cos(a)), 2)
            mesh.vertices[k].normal.w *= (1 - 0.08 * gather) * (1 + 0.05 * heads - 0.07 * parting - 0.05 * under)
        }
        surface(&mesh, calf, cloth, rows: 3, sides: sides, uv: { _, u in UV(u, 1) }) { v, u in
            let ring = at(foot, (u - 0.5) * 2 * .pi)
            return V(ring.x * (1 - v), foot - 0.006 * sin(v * .pi / 2), ring.z * (1 - v))
        }
        // The turned top of the sock, rolled once.
        surface(&mesh, calf, cloth, rows: 8, sides: sides, uv: { v, u in UV(u, 0.01 * v) }) { v, u in
            let turn = v * .pi
            return at(-0.045 + 0.0022 * sin(turn), (u - 0.5) * 2 * .pi, out: 0.0012 * cos(turn) + 0.0008)
        }
    }

    /// Metacarpal arch and thenar pad blend into four independently rigged
    /// fingers. Their existing attachment origins and curl remain unchanged.
    private func palm(_ mesh: inout Skin, _ bone: Bone, _ p: Int, near: Bool) {
        let s: Float = near ? 1 : -1
        let skin = Paint(p + 8, 0.5, 0.5, gloss: 0.07).finished(.skin)
        // Broader across the knuckles than at the wrist, thickest at the heel.
        let widths: [(Float, Float)] = [(-0.048, 0.003), (-0.045, 0.0120), (-0.040, 0.0188), (-0.030, 0.0201), (-0.016, 0.0195),
                                        (-0.004, 0.0181), (0.008, 0.0174), (0.018, 0.0178)]
        let depths: [(Float, Float)] = [(-0.048, 0.001), (-0.041, 0.0060), (-0.025, 0.0106), (-0.012, 0.0124), (-0.003, 0.0134),
                                        (0.008, 0.0138), (0.018, 0.0140)]
        surface(&mesh, bone, skin, rows: 36, sides: 36, uv: { v, u in UV(u, 0.55 + v * 0.4) }) { v, u in
            let y = mixf(0.018, -0.048, v), a = (u - 0.5) * 2 * Float.pi
            let arch = 0.0010 * pow(max(0, s * sin(a)), 2) * Self.bump(y + 0.026, 0.016)
            return V(0.001 + profile(widths, y) * cos(a), y, (profile(depths, y) + arch) * sin(a))
        }
        mesh.ball(bone, skin, at: V(0.012, -0.018, -s * 0.001), radii: V(0.0095, 0.016, 0.008), rings: 18, sides: 24)
        for (i, digit) in (near ? Part.fingersL : Part.fingersR).enumerated() {
            let length: Float = [0.029, 0.0355, 0.0375, 0.0345][i]
            let radius: Float = i == 0 ? 0.0037 : 0.0041
            // A relaxed finger is curled a little at both of its joints.
            let bends: (Float, Float) = [(0.78, 0.58), (0.70, 0.52), (0.62, 0.46), (0.50, 0.38)][i]
            func bend(_ t: Float) -> Float { bends.0 * ease((t - 0.40) / 0.12) + bends.1 * ease((t - 0.70) / 0.10) }
            func center(_ v: Float) -> V {
                var point = V((Float(i) - 1.5) * 0.00065 * v, 0.003, 0)
                let steps = 24, ds = (length + 0.003) * v / Float(steps)
                for k in 0..<steps {
                    let angle = bend((Float(k) + 0.5) / Float(steps) * v)
                    point += V(0, -cos(angle), -s * sin(angle)) * ds
                }
                return point
            }
            /// Across the finger, from its nail side, square to its length.
            func normal(_ v: Float) -> V { let b = bend(v); return V(0, -s * sin(b), cos(b)) }
            func breadth(_ v: Float) -> Float {
                let base = profile([(0, 0.24), (0.12, 1.05), (0.33, 1), (0.62, 0.89), (0.87, 0.78), (1, 0.035)], v)
                return radius * base + 0.00035 * (Self.bump(v - 0.30, 0.08) + Self.bump(v - 0.62, 0.07))
            }
            surface(&mesh, digit, skin, rows: 24, sides: 16, uv: { v, u in UV(u, 0.55 + v * 0.4) }) { v, u in
                let a = (u - 0.5) * 2 * Float.pi, r = breadth(v)
                return center(v) + V(r * cos(a), 0, 0) + normal(v) * (r * 0.83 * sin(a))
            }
            let tip = normal(0.80) * s
            let nail = center(0.80) + tip * (breadth(0.80) * 0.81)
            mesh.ball(digit, ink(.nail, p, gloss: 0.14), at: nail,
                      radii: V(radius * 0.58, 0.0037, 0.00045), rot: Skeleton.swing(from: front3, to: tip), rings: 10, sides: 14)
            // Low relief extensor tendons catch light without painted stripes.
            let x = -0.011 + Float(i) * 0.007
            mesh.rod(bone, skin, from: V(x * 0.45, -0.005, s * 0.0095), to: V(x, -0.030, s * 0.008), radius: 0.00045, end: 0.0003, sides: 6)
        }
        surface(&mesh, bone, skin, rows: 26, sides: 16, uv: { v, u in UV(u, 0.6 + v * 0.35) }) { v, u in
            let a = (u - 0.5) * 2 * Float.pi
            let center = V(mixf(0.011, 0.024, ease(v)), mixf(-0.011, -0.034, v), -s * (0.0020 * sin(v * .pi) + 0.0072 * v * v))
            let r = profile([(0, 0.003), (0.18, 0.0064), (0.55, 0.0052), (0.85, 0.004), (1, 0.0002)], v)
            return center + V(r * cos(a), r * 0.5 * cos(a), r * 0.86 * sin(a))
        }
        mesh.ball(bone, ink(.nail, p, gloss: 0.14), at: V(0.0228, -0.030, -s * 0.0040), radii: V(0.0028, 0.0038, 0.0005), rings: 10, sides: 14)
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

    private func jointSkin(_ sk: inout Skeleton, _ m: LiveMotion) {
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
        func cap(_ arm: Bone, _ bands: [Bone], rest: simd_quatf) {
            let chest = simd_quatf(sk.turn(.trunk)), limb = simd_quatf(sk.turn(arm))
            var beyond = chest.inverse * limb
            if simd_dot(beyond.vector, rest.vector) < 0 { beyond = simd_quatf(vector: -beyond.vector) }
            // An arm swung far back, forward or up pulls the cloth at the
            // top of the sleeve down and close over the shoulder; it does not
            // stand above the shoulder line like a pad.
            let swung = acos(max(-1, min(1, simd_dot(beyond.act(V(0, -1, 0)), rest.act(V(0, -1, 0))))))
            let pulled = ease((swung - 0.35) / 0.65)
            let down = sk.turn(.trunk) * V(0, -1, 0)
            for (bone, follow) in zip(bands, Part.capFollow) {
                // Far round, the cloth goes with the arm rather than folding at the seam.
                let turn = Rotation(chest * simd_slerp(rest, beyond, mixf(follow, 1, 0.6 * pulled)))
                let w = pulled * (1 - follow)
                sk.set(bone, sk.origin(arm) + down * (0.022 * w), rot: turn, scale: V(1 - 0.30 * w, 1, 1 - 0.30 * w),
                       gain: mixf(sk.brightness(.trunk), sk.brightness(arm), follow))
            }
        }
        let still = atEase(m)
        cap(.armL, Part.capL, rest: simd_slerp(Part.hangL, Part.restL, still))
        cap(.armR, Part.capR, rest: simd_slerp(Part.hangR, Part.restR, still))
    }

    /// A modern low boot on the last of `Footwear(.cleat)`, which the ball
    /// play measures against, and inside its outline: a narrow heel cupped
    /// by a low counter, an instep laced in the colour of the boot, a long
    /// slim toe and a thin plate on small studs in a brighter colour. No
    /// maker's marks.
    private func boot(_ mesh: inout Skin, _ p: Int, bone: Bone) {
        let last = Footwear(.cleat), plate: Float = 0.0075
        func station(_ v: Float) -> (x: Float, w: Float, h: Float) {
            let w = profile([(0, 0.0001), (0.035, 0.50), (0.12, 0.60), (0.28, 0.62), (0.45, 0.68), (0.62, 0.83),
                             (0.73, 0.86), (0.85, 0.78), (0.95, 0.50), (1, 0.0001)], v)
            let h = profile([(0, 0.03), (0.04, 0.42), (0.10, 0.54), (0.20, 0.60), (0.30, 0.70), (0.42, 0.62),
                             (0.55, 0.45), (0.70, 0.33), (0.84, 0.26), (0.94, 0.17), (1, 0.03)], v)
            return (mixf(last.heel, last.toe, v), last.width * max(0.0001, w), last.height * max(0.01, h))
        }
        func floorAt(_ v: Float) -> Float {
            last.floor + 0.004 * ease((v - 0.73) / 0.27) + 0.0018 * ease((0.08 - v) / 0.08)
        }
        func upper(_ v: Float, _ a: Float, out: Float = 0) -> V {
            let s = station(v), c = cos(a)
            return V(s.x, floorAt(v) + plate * 0.55 + s.h * pow(max(0, c), 0.95), s.w * sin(a)) + V(0, c, sin(a)) * out
        }
        let leather = Paint(p + 10, 0.25, 0.25, gloss: 0.30)
        let accent = ink(.accent, p, gloss: 0.30).finished(.rubber)
        surface(&mesh, bone, leather, rows: 40, sides: 30, closed: false,
                uv: { v, u in UV(0.02 + 0.46 * u, 0.02 + 0.46 * v) }) { v, u in upper(v, (u - 0.5) * .pi) }
        // A firmer counter cups the heel, a shade glossier than the upper.
        surface(&mesh, bone, Paint(p + 10, 0.25, 0.25, gloss: 0.42), rows: 8, sides: 24, closed: false,
                uv: { v, u in UV(0.02 + 0.46 * u, 0.02 + 0.1 * v) }) { v, u in
            let a = (u - 0.5) * 2.9
            let q = upper(0.17 * v, a, out: 0.0006)
            return V(q.x, min(q.y, floorAt(0) + plate * 0.7 + 0.020 + 0.006 * cos(a)), q.z)
        }
        // The plate: thin, a little proud of the upper all round, sitting a
        // little into the ground with the studs.
        surface(&mesh, bone, accent, rows: 44, sides: 22) { v, u in
            let a = 2 * Float.pi * u, s = station(v)
            let y = floorAt(v) - 0.003 + plate * (0.5 + 0.5 * copysign(pow(abs(cos(a)), 0.48), cos(a)))
            return V(s.x, y, s.w * 1.06 * copysign(pow(abs(sin(a)), 0.42), sin(a)))
        }
        // Small conical studs: four under the heel, seven under the ball of
        // the foot and the toes. Their tips stay where the old ones stood.
        let studs = ink(.sole, p, gloss: 0.2).finished(.rubber)
        let stud: [(y: Float, r: Float)] = [(0, 0.0001), (0.0005, 0.0024), (0.002, 0.0031), (0.007, 0.0046)]
        for (v, across) in [(Float(0.10), Float(0.58)), (0.23, 0.60), (0.57, 0.64), (0.69, 0.66), (0.81, 0.60)] {
            let s = station(v)
            for side: Float in [-1, 1] {
                mesh.lathe(bone, studs, at: V(s.x, floorAt(v) - 0.008, s.w * side * across), profile: stud, sides: 8)
            }
        }
        mesh.lathe(bone, studs, at: V(station(0.92).x, floorAt(0.92) - 0.008, 0), profile: stud, sides: 8)
        // Laces in the colour of the boot, across the instep.
        let thread = ink(.sole, p, gloss: 0.12).finished(.woven), rows = 5
        for side: Float in [-1, 1] {
            for i in 0..<rows {
                let v = 0.37 + 0.20 * Float(i) / Float(rows), step: Float = 0.20 / Float(rows)
                let path = (0...10).map { j -> V in
                    let q = Float(j) / 10
                    return upper(v + q * step, side * 0.50 * (1 - 2 * q), out: 0.0007 + (side > 0 ? 0.0010 * sin(q * .pi) : 0))
                }
                mesh.aerialTube(bone, thread, path, radius: 0.00085)
            }
        }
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

    /// How much he is simply standing: not stepping, in the air, holding
    /// on, sitting, in a turn or busy with the ball.
    private func atEase(_ m: LiveMotion) -> Float {
        let grip = Float(m.grip), air = Float(m.air) * (1 - grip)
        let planted = (1 - air) * (1 - grip)
        let moving = Float(m.pace) * planted
        let idle = (1 - moving) * planted * (1 - Float(m.sit) * planted)
        let handle = Float(max(abs(m.ballGesture), m.catching, m.pass?.presence ?? 0))
        let busy = max(Take(m)?.w ?? 0, sat(handle), sat(Float(m.load)), sat(Float(m.touch)), sat(Float(m.poleGrip)))
        return ease(idle) * (1 - busy)
    }

    /// Shoulder to wrist of an arm hanging at rest: the elbow bent by
    /// about fifteen degrees.
    private static let restReach: Float = 0.326

    /// A footballer at rest stands with the feet a little apart, under the
    /// edges of the shoulders, the soles flat, not with the heels together.
    /// Call first in `finish`, before anything reads where the feet are.
    private func settleStance(_ sk: inout Skeleton, _ m: LiveMotion) {
        let still = atEase(m)
        guard still > 0.001 else { return }
        for (sign, leg) in [(Float(1), [Bone.thighL, .calfL, .footL]), (-1, [.thighR, .calfR, .footR])] {
            let out = rx(-sign * 0.046 * still)
            sk.move(leg, turn: out, about: sk.origin(leg[0]))
            sk.swivel(leg[2], out.transpose)
        }
        // The arms hang as a fit player's do in the photographs: nearly
        // straight from the shoulder, the elbow a little behind the side of
        // the ribs and just clear of the shirt, softly bent, so the hand
        // hangs beside the thigh at the height of the shorts, the palm to
        // the thigh and turned a little back, the thumb in front.
        let chest = sk.turn(.trunk)
        for arm in [Limb.armL, .armR] {
            let sign = arm.side, shoulder = sk.origin(arm.upper)
            let wrist = shoulder + chest * V(0.020, -Self.restReach, sign * 0.036)
            hand(&sk, arm, at: wrist, pole: chest * V(-1, 0.05, sign * 0.62), w: still)
            let elbow = sk.origin(arm.lower), forearm = sk.turn(arm.lower)
            sk.move([arm.lower, arm.end], turn: forearm * ry(sign * 0.30 * still) * forearm.transpose, about: elbow)
            // The relaxed wrist lets the hand fall a little in toward the leg.
            sk.swivel(arm.end, chest * rx(sign * 0.10 * still) * rz(-0.06 * still) * chest.transpose)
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
        // Over the ball to keep a pass or a shot low, eyes on it until it
        // goes. A receiver gets his body behind the ball, knees giving.
        let windup = m.hasLooseBall ? 0 : kick
        m.lean += 0.12 * windup + 0.14 * collect
        m.load += 0.24 * collect
        m.gaze -= 0.5 * windup + 0.35 * collect
        // Dribbling, the eyes drop to the ball, more at a walk than at a run.
        let moving = min(1, max(0, m.pace)) * (1 - m.air)
        let run = min(1, max(0, m.speed / 3.15))
        if !m.hasLooseBall { m.gaze -= 0.26 * moving * (1 - 0.6 * run) }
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
        settleStance(&sk, m)
        let t = Float(m.seconds), air = Float(m.air), grip = Float(m.grip), seated = Float(m.sit)
        let moving = sat(Float(m.pace)) * (1 - air)
        let phase = Float(m.stride) * 2 * Float.pi
        let kick = sat(Float(m.ballGesture)), collect = receivingWeight(m)
        var act: Take?
        if !m.hasLooseBall && abs(m.ballGesture) < 0.02, let take = take(m), take.w > 0.001 { act = take }
        // How much of the body is left for the ball at its feet.
        let free = (1 - (act?.w ?? 0)) * (1 - kick) * (1 - collect)
        var (ballAt, spin) = dribble(m, moving: moving)
        var curl: Float = mixf(0.3, 0.95, moving)
        if !m.hasLooseBall {
            // At rest, and through a turn, the sole sits on the ball.
            let planted = (1 - air) * (1 - grip) * (1 - seated)
            let lull = 0.5 + 0.5 * sin(t * 0.57 + 1.3)
            let turning = pow(sin(Float(m.heading)), 2) * (1 - 0.6 * moving)
            // Not on landing from a jump still carrying speed.
            let still = (1 - moving) * (1 - sat(Float(m.speed) / 0.4))
            let rest = max(still * ease((lull - 0.3) / 0.35), turning) * planted * free
            soleRest(&sk, ball: ballAt, w: rest)
        }
        if let take = act {
            switch take.name {
            case "keepups": keepups(&sk, take, &ballAt, &spin)
            case "thigh": thigh(&sk, take, &ballAt, &spin)
            case "sole": sole(&sk, take, &ballAt, &spin)
            case "chip": chip(&sk, take, &ballAt, &spin)
            case "balance": balance(&sk, take, &ballAt, &spin)
            case "around": around(&sk, take, &ballAt, &spin)
            case "goal": goal(&sk, take, &ballAt, &spin); curl = mixf(curl, 1.6, take.w)
            case "salute": salute(&sk, take, &ballAt)
            case "wave": wave(&sk, take, &ballAt, &spin); curl = mixf(curl, 0.12, take.w)
            case "breather": breather(&sk, take, &ballAt); curl = mixf(curl, 0.2, take.w)
            default: break
            }
        }
        if kick > 0.001 { strike(&sk, m, kick: kick, ball: &ballAt, spin: &spin) }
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
            // Off the ground the feet take the ball between the insteps;
            // sitting, it goes up into the lap under a hand.
            let clamp = sat(max(air, grip)) * (1 - seated)
            if clamp > 0.001 { clampBall(&sk, m, ball: &ballAt, spin: &spin, w: clamp) }
            if seated > 0.001 { lap(&sk, ball: &ballAt, spin: &spin, w: seated) }
            // Nothing passes through a boot: a shoe that catches the ball up
            // pushes it on ahead of itself.
            let ground = free * (1 - ease(kick / 0.12)) * (1 - clamp) * (1 - seated)
            if ground > 0.001 { clear(sk, ball: &ballAt, spin: &spin, w: ground) }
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
                // The sphere's material comes round to RoundShot's first
                // spinning frame while the boot is on it.
                let release = sk.view.transpose * ry(0.15) * rx(0.20)
                turn = Rotation(simd_slerp(simd_quatf(turn), simd_quatf(release), ease((kick - 0.82) / 0.18)))
            }
            sk.put(.ball, at: ballAt, rot: turn)
        }
        jointSkin(&sk, m)
        AthleteTailoring.poseWaist(&sk)
        AthleteTailoring.poseHips(&sk)
        PortraitMaterial.connectNeck(&sk, collar: V(0.008, 0.290, 0))
        // Quiet secondary animation follows the completed pose.
        let blinkPart = (t / 4.3 + 0.13 * sin(t * 0.17)).truncatingRemainder(dividingBy: 1)
        let blink = blinkPart < 0.045 ? sin(Float.pi * blinkPart / 0.045) : 0
        let lid = max(blink, Float(m.tired) * 0.36)
        if lid > 0.005 { sk.attach(Part.lids, to: .head, at: V(0, 0.071, 0) * Self.headScale, scale: V(1, lid, 1)) }
        else { sk.hide(Part.lids, at: sk.origin(.head)) }
        if kit.hair == .tied {
            sk.attach(Part.tail, to: .head, at: SoccerModel.tie?.root ?? V(-0.047, 0.103, 0) * Self.headScale,
                      rot: rz(0.13 * sin(t * 3.1) + 0.15 * moving * cos(phase)))
        }
        fingers(&sk, near: true, curl: curl); fingers(&sk, near: false, curl: curl)
    }

    private func fingers(_ sk: inout Skeleton, near: Bool, curl: Float) {
        let parent: Bone = near ? .handL : .handR
        let toPalm: Float = near ? 1 : -1
        if let knuckles = SoccerModel.knuckles.map({ near ? $0.near : $0.far }) {
            // The whole model's fingers hang loose as it was made
            // (MixamoBinding.relaxed), each one stiff piece: they turn at
            // its own knuckles, from there, to open or to close.
            let turn = SoccerModel.fingerTurn(curl)
            for (bone, knuckle) in zip(near ? Part.fingersL : Part.fingersR, knuckles) {
                sk.attach(bone, to: parent, at: knuckle, rot: rx(toPalm * turn))
            }
            return
        }
        for (i, bone) in (near ? Part.fingersL : Part.fingersR).enumerated() {
            sk.attach(bone, to: parent, at: V(-0.011 + Float(i) * 0.007, -0.039 + Float(i == 3 ? 1 : 0) * 0.004, 0), rot: rx(toPalm * curl))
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
        let t = take.t, w = take.w
        // Popped up off the toe, then one instep after the other, each
        // sending it up as far as gravity brings it back in a period.
        let period: Float = 0.72, low = Self.radius + 0.162
        let pop: Float = 0.62, first: Float = 0.94
        let touches = max(2, Int((take.length - first - 1.55) / period))
        let last = first + Float(touches) * period
        let on = ease((t - 0.2) / 0.35) * (1 - ease((t - last - 0.45) / 0.45))
        let cycle = (t - first) / period, part = cycle - floor(cycle)
        let side = cos(cycle * .pi)
        weight(&sk, by: V(-0.025, -0.012, -side * 0.024) * (w * on), twist: side * 0.055 * on * w)
        let juggling = ease((t - pop - 0.05) / 0.14) * (1 - ease((t - last - 0.12) / 0.35))
        for leg in [Limb.left, .right] {
            let tap = contact(cycle, side: leg.side, width: 0.27)
            foot(&sk, leg, at: V(0.04 + 0.15 * tap, 0.067 + 0.113 * tap, leg.side * 0.058), pitch: 0.17 * tap, w: w * juggling)
        }
        counterarms(&sk, spread: 0.15, sway: side * 0.03, w: w * on)
        var at = V(0.26, Self.radius, 0.032)
        if t < first {
            at = popUp(&sk, t: t, x: 0.26, pop: pop, meet: first, height: low, w: w)
        } else if t < last {
            at = V(0.26, low + Self.gravity * period * period / 2 * part * (1 - part), 0.035 * side)
        } else {
            // The last one is let fall: it lands in front and bounces out.
            let gone = t - last
            let drift = ease(gone / (period + 0.25))
            at = V(mixf(0.26, 0.32, drift), fall(gone, from: low, rising: Self.gravity * period / 2),
                   mixf(0.035 * side, 0.032, drift))
        }
        if t > pop - 0.02 { at = perch(sk, at) }
        putBall(&ball, at, w)
        spin = airSpin(t, pop: pop, landed: last + period + 0.4, ball: at)
    }

    private func thigh(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let t = take.t, w = take.w
        // Flicked up to the near thigh, then thigh to thigh: a short hop
        // above the knee each time, at the speed gravity allows.
        let period: Float = 0.64, low: Float = 0.535
        let pop: Float = 0.6, first: Float = 1.05
        let touches = max(2, Int((take.length - first - 1.6) / period))
        let last = first + Float(touches) * period
        let on = ease((t - 0.2) / 0.4) * (1 - ease((t - last - 0.45) / 0.45))
        let cycle = (t - first) / period, u = cycle - floor(cycle)
        let side = cos(cycle * .pi)
        weight(&sk, by: V(-0.025, -0.018, -side * 0.032) * on * w, bend: 0.06 * on * w)
        let juggling = ease((t - pop - 0.05) / 0.16) * (1 - ease((t - last - 0.12) / 0.4))
        for leg in [Limb.left, .right] {
            let tap = contact(cycle, side: leg.side, width: 0.42)
            foot(&sk, leg, at: V(0.035 + 0.105 * tap, 0.067 + 0.208 * tap, leg.side * 0.078), pitch: -0.45 * tap, w: w * juggling)
        }
        var at = V(0.245, Self.radius, 0.032)
        if t < first {
            at = popUp(&sk, t: t, x: 0.245, pop: pop, meet: first, height: low, w: w)
        } else if t < last {
            at = V(0.245, low + Self.gravity * period * period / 2 * u * (1 - u), 0.05 * side)
        } else {
            let gone = t - last
            let drift = ease(gone / (period + 0.3))
            at = V(mixf(0.245, 0.32, drift), fall(gone, from: low, rising: Self.gravity * period / 2),
                   mixf(0.05 * side, 0.032, drift))
        }
        if t > pop - 0.02 { at = perch(sk, at) }
        putBall(&ball, at, w)
        counterarms(&sk, spread: 0.17, sway: -side * 0.04, w: w * on)
        spin = airSpin(t, pop: pop, landed: last + period + 0.5, ball: at)
    }

    private func sole(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let active = take.ramp(0.05, 0.18) * (1 - take.ramp(0.82, 0.96)), w = take.w * active
        let a = (take.t - 0.6) * 3.1, x = 0.3 + 0.075 * sin(a), z = 0.032 + 0.05 * cos(a)
        weight(&sk, by: V(0.02 * sin(a), -0.025, -0.025) * w, twist: -0.08 * sin(a) * w)
        putBall(&ball, V(x, Self.radius, z), take.w)
        // The sole stays on top as it rolls the ball round.
        foot(&sk, .left, at: ball + V(-0.05, 0.137, 0.004), pitch: -0.17, yaw: -0.2 * cos(a), w: w)
        over(&sk, .left, ball: ball, w: 1)
        counterarms(&sk, spread: 0.11, sway: 0.025 * cos(a), w: w)
        spin = V((ball.z - 0.032) / Self.radius, 0, -(ball.x - 0.32) / Self.radius)
    }

    private func chip(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let w = take.w, r = Self.radius, wind = take.ramp(0.10, 0.27), strike = take.ramp(0.27, 0.32)
        // Up 0.95 of his height and down again takes what gravity gives it,
        // whatever the length of the turn; he goes after it in two steps,
        // takes it under the sole as it lands and rolls it home.
        let rise: Float = 0.95, airborne = 2 * sqrt(2 * rise / Self.gravity)
        let land = 0.32 + airborne / max(1, take.length)
        let spot: Float = 0.32, carry: Float = 0.40, stride: Float = 0.37
        let recover = take.ramp(0.37, 0.44), home = take.ramp(0.80, 0.96)
        let travel = stride * take.ramp(0.37, land) * (1 - home)
        let swing = wind * (1 - strike), follow = take.ramp(0.32, 0.37) * (1 - recover)
        weight(&sk, by: V(-0.025 * swing + 0.025 * follow, -0.03 * wind * (1 - recover), -0.026) * w,
               twist: (0.16 * swing - 0.20 * follow) * w, bend: (0.10 * swing - 0.05 * follow) * w)
        weight(&sk, by: V(travel * w, 0, 0))
        // The kicking foot comes down first as the opening step, the other
        // follows; going home the far foot steps back while the near sole
        // rolls the ball back with him.
        let mid = (0.37 + land) / 2
        let stepL = take.ramp(0.37, mid), stepR = take.ramp(mid, land), backR = take.ramp(0.80, 0.90)
        let feet = take.ramp(0.33, 0.37) * w
        foot(&sk, .right, at: V(-0.045 + stride * stepR * (1 - backR), 0.067 + 0.065 * (arc(stepR) + arc(backR)), -0.058),
             pitch: 0.18 * (arc(stepR) - arc(backR)), w: feet)
        foot(&sk, .left, at: V(0.045 + stride * stepL, 0.067 + 0.065 * arc(stepL), 0.058), pitch: 0.18 * arc(stepL), w: feet)
        let hit = strike * (1 - recover)
        foot(&sk, .left, at: V(spot - 0.24 - 0.16 * swing + 0.09 * hit + 0.28 * follow, 0.067 + 0.06 * swing + 0.23 * follow, 0.055),
             pitch: -0.55 * follow + 0.23 * swing, w: wind * (1 - recover) * w)
        counterarms(&sk, spread: 0.17, sway: -0.07 * follow + 0.04 * swing, w: w * wind * (1 - home))
        let flight = sat((take.u - 0.32) / (land - 0.32))
        var target = V(spot, r, 0.032)
        if take.u >= 0.32 && take.u <= land { target = V(spot + carry * flight, r + rise * arc(flight), 0.032) }
        else if take.u > land { target = V((spot + carry) * (1 - home) + spot * home, r, 0.032) }
        putBall(&ball, target, w)
        // The sole comes over it from behind just as it lands.
        let trap = take.ramp(land - 0.004, land + 0.03)
        foot(&sk, .left, at: ball + V(-0.05, 0.137, 0.004), pitch: -0.16, w: trap * w)
        if take.u < 0.27 || take.u > land - 0.01 { over(&sk, .left, ball: ball, w: 1) }
        sk.swivel(.head, rz(0.16 * sin(flight * .pi) * w))
        // Back-spin off the chip; rolled home under the sole after.
        spin = V(0.2, 0.15, 9 * airborne * flight - (target.x - spot - carry * flight) / r)
    }

    private func balance(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let t = take.t, w = take.w
        // Flicked up and caught on the laces, held there, then lowered to
        // the grass and rolled off the toe.
        let pop: Float = 0.6, meet: Float = 0.98
        let lower = take.length - 1.45, off = lower + 0.5
        let hold = ease((t - pop - 0.04) / 0.22) * (1 - ease((t - off - 0.15) / 0.3))
        let wobble = (sin(t * 5.1) * 0.008 + sin(t * 8.7) * 0.003) * ease((t - meet) / 0.4) * (1 - ease((t - lower) / 0.3))
        // The foot gives a little as the ball lands on it.
        let give = 0.035 * exp(-pow((t - meet - 0.07) / 0.08, 2))
        let down = ease((t - lower) / 0.45)
        weight(&sk, by: V(-0.035, -0.018, -0.036) * w * hold, bend: 0.045 * w * hold)
        let ankle = V(mixf(0.18, 0.205, down), mixf(0.22 + wobble - give, 0.07, down), 0.065)
        let tip = ease((t - off) / 0.2)
        foot(&sk, .left, at: ankle, pitch: mixf(0.07, -0.18, tip), w: w * hold)
        var at = V(0.25, Self.radius, 0.032)
        if t < meet {
            at = popUp(&sk, t: t, x: 0.249, pop: pop, meet: meet, height: 0.279, w: w)
        } else {
            let laces = sk.origin(.footL) + sk.turn(.footL) * V(0.073, Self.radius - 0.017, 0)
            at = mix3(V(0.249, 0.279, 0.065), laces, ease((t - meet) / 0.06))
            at = rollOff(at, t - off)
        }
        if t > pop - 0.02 { at = perch(sk, at) }
        putBall(&ball, at, w)
        counterarms(&sk, spread: 0.25, sway: wobble * 3, w: w * hold)
        sk.swivel(.head, rz(-0.10 * w * hold) * rx(-wobble * 2 * w))
        spin = V(wobble, 0.2, 0.1 + wobble * 2 - (at.x - 0.25) / Self.radius)
    }

    private func around(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let t = take.t, w = take.w, r = Self.radius
        // Around the world: popped to knee height, the near foot goes
        // inside, over and round the outside of it before it drops, then
        // takes it on the laces, sets it down and rolls it off the toe.
        let pop: Float = 0.62, apex: Float = 0.33, catchY: Float = 0.24
        let up = sqrt(2 * Self.gravity * (apex - r))
        let meet = pop + (up + sqrt(up * up - 2 * Self.gravity * (catchY - r))) / Self.gravity
        let lower = meet + 0.75, off = lower + 0.45
        let on = ease((t - 0.25) / 0.3) * (1 - ease((t - off - 0.2) / 0.35))
        let x: Float = 0.26
        weight(&sk, by: V(-0.035, -0.025, -0.035) * w * on)
        var at = V(x, r, 0.032)
        let flying = t - pop
        if t < meet { at = popUp(&sk, t: t, x: x, pop: pop, meet: meet, height: catchY, w: w) }
        // The loop, round the ball's centre, while it is up.
        let loopStart: Float = 0.1, loopEnd = meet - pop - 0.06
        let a = 2 * Float.pi * ease((flying - loopStart) / (loopEnd - loopStart))
        let looping = ease((flying - 0.03) / 0.07) * (1 - ease((flying - loopEnd) / 0.05))
        let reach: Float = 0.135
        let ring = at + V(-0.06, -reach * cos(a), -reach * sin(a))
        foot(&sk, .left, at: ring, pitch: 0.12 * sin(a / 2), w: w * looping)
        // Caught on the laces, held a moment, lowered and rolled off.
        let give = 0.03 * exp(-pow((t - meet - 0.07) / 0.08, 2))
        let down = ease((t - lower) / 0.4)
        let carry = ease((t - meet + 0.12) / 0.1) * (1 - ease((t - off - 0.1) / 0.3))
        let tip = ease((t - off) / 0.2)
        let held = V(mixf(x - 0.073, x - 0.05, down), mixf(catchY - 0.054 - give, 0.07, down), 0.032)
        foot(&sk, .left, at: held, pitch: mixf(0, -0.18, tip), w: w * carry * (1 - looping))
        if t >= meet {
            let laces = sk.origin(.footL) + sk.turn(.footL) * V(0.073, r - 0.017, 0)
            at = rollOff(mix3(V(x, catchY, 0.032), laces, ease((t - meet) / 0.06)), t - off)
        }
        if t > pop - 0.02 { at = perch(sk, at) }
        putBall(&ball, at, w)
        counterarms(&sk, spread: 0.22, sway: 0.05 * sin(a), w: w * on)
        spin = V(0.1, 0, 3 * min(max(0, flying), meet - pop) - (at.x - x) / r)
    }

    private func goal(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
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
        // He slides after it: the ball rolls on ahead of his knees.
        roll(&ball, &spin, to: V(0.24 + glide, Self.radius, -0.12), w)
    }

    private func salute(_ sk: inout Skeleton, _ take: Take, _ ball: inout V) {
        let hold = take.ramp(0.08, 0.27) * (1 - take.ramp(0.72, 0.94)), w = hold * take.w
        weight(&sk, by: V(-0.016, -0.018, -0.025) * w)
        // The ball stays where it lay, under the sole.
        let lay = V(0.32, Self.radius, 0.032)
        foot(&sk, .left, at: lay + V(-0.05, 0.137, 0.004), pitch: -0.16, w: w)
        putBall(&ball, lay, take.w)
        over(&sk, .left, ball: ball, w: 1)
        let chest = sk.point(.trunk, V(0.079, 0.184, 0.026))
        hand(&sk, .armL, at: chest, pole: V(0, -1, 0.7), w: w, palm: rz(-1.25) * ry(-0.4))
        hand(&sk, .armR, at: sk.origin(.pelvis) + V(0.02, 0.035, -0.12), w: w)
        sk.swivel(.head, rz(-0.12 * sin(take.ramp(0.35, 0.66) * .pi) * w))
    }

    private func wave(_ sk: inout Skeleton, _ take: Take, _ ball: inout V, _ spin: inout V) {
        let on = take.ramp(0.06, 0.20), home = take.ramp(0.73, 0.95), w = take.w
        // A flick of the toe sends it straight up 0.4; it drops back where
        // it was and bounces itself out while he waves.
        let launchAt = 0.26 * take.length, rise: Float = 0.40
        let gone = take.t - launchAt
        weight(&sk, by: V(-0.024, -0.014, -0.027) * on * (1 - home) * w)
        let up = sqrt(2 * Self.gravity * rise)
        var at = popUp(&sk, t: take.t, x: 0.32, pop: launchAt, meet: launchAt + 2 * up / Self.gravity,
                       height: Self.radius, w: w)
        if gone > 0 { at.y = fall(gone, from: Self.radius, rising: up) }
        if gone > -0.02 { at = perch(sk, at) }
        putBall(&ball, at, w)
        let hello = take.ramp(0.27, 0.42) * (1 - home) * w
        hand(&sk, .armL, at: sk.origin(.armL) + V(0.05, 0.17, 0.14), pole: V(-0.7, -0.5, 1), w: hello,
             palm: rz(.pi + 0.3 * sin(take.t * 10)) * rx(-0.45))
        hand(&sk, .armR, at: sk.origin(.pelvis) + V(0.015, 0.03, -0.12), w: on * (1 - home) * w)
        sk.swivel(.head, rz(-0.06 * sin(take.t * 3) * hello))
        spin = V(0.1, 0.3, 5 * min(max(0, gone), 1.0))
    }

    private func breather(_ sk: inout Skeleton, _ take: Take, _ ball: inout V) {
        let rest = take.ramp(0.08, 0.27) * (1 - take.ramp(0.76, 0.96)), w = take.w * rest
        let breath = sin(take.t * 2.0)
        weight(&sk, by: V(-0.006, -0.035 + 0.004 * breath, -0.025) * w, bend: -0.12 * w)
        let lay = V(0.32, Self.radius, 0.032)
        foot(&sk, .left, at: lay + V(-0.05, 0.137, 0.004), pitch: -0.16, w: w)
        putBall(&ball, lay, take.w)
        over(&sk, .left, ball: ball, w: 1)
        hand(&sk, .armL, at: sk.point(.thighL, V(0.045, -0.065, 0.020)), pole: V(0.2, -0.6, 1), w: w)
        hand(&sk, .armR, at: sk.point(.thighR, V(0.045, -0.065, -0.020)), pole: V(0.2, -0.6, -1), w: w)
        sk.swivel(.head, rz((-0.055 + 0.012 * breath) * w))
    }

    // MARK: - A ball in the air

    /// Gravity on a ball he plays with, in his heights a second squared:
    /// 9.8 m/s² for a player about 1.75 m tall.
    private static let gravity: Float = 5.6

    /// Height of a ball let go at `y0` rising at `v0`, `t` seconds later,
    /// each bounce off the grass keeping `e` of the speed.
    private func fall(_ t: Float, from y0: Float, rising v0: Float, e: Float = 0.5) -> Float {
        let g = Self.gravity, r = Self.radius
        guard t > 0 else { return y0 }
        let first = (v0 + sqrt(max(0, v0 * v0 + 2 * g * (y0 - r)))) / g
        if t < first { return y0 + v0 * t - 0.5 * g * t * t }
        var left = t - first, v = e * sqrt(max(0, v0 * v0 + 2 * g * (y0 - r)))
        while v > 0.06 {
            let hop = 2 * v / g
            if left < hop { return r + v * left - 0.5 * g * left * left }
            left -= hop; v *= e
        }
        return r
    }

    /// The way into a trick in the air. The sole on the ball draws it back
    /// to `x`; the foot comes off the top and down behind it, the toe slips
    /// under and flicks it up at `pop`, to come down to `height` at `meet`.
    /// Poses the near foot until just after the flick; returns the ball.
    private func popUp(_ sk: inout Skeleton, t: Float, x: Float, pop: Float, meet: Float, height: Float, w: Float) -> V {
        let r = Self.radius, g = Self.gravity
        let drawn = ease((t - (pop - 0.55)) / 0.3)
        var at = V(mixf(0.32, x, drawn), r, 0.032)
        if t > pop {
            let flown = t - pop, span = max(0.05, meet - pop)
            let v = (height - r + 0.5 * g * span * span) / span
            at.y = r + v * flown - 0.5 * g * flown * flown
        }
        // Sole on top, then up and back off it, down behind it with the
        // toe wedged under its back, and the flick.
        let top = at + V(-0.05, 0.137, 0.004)
        let back = V(x - 0.2, 0.2, 0.034), under = V(x - 0.15, 0.07, 0.034)
        let leave = ease((t - (pop - 0.3)) / 0.14), drop = ease((t - (pop - 0.16)) / 0.14)
        var ankle = mix3(mix3(top, back, leave), under, drop)
        var pitch = mixf(mixf(-0.16, -0.05, leave), -0.3, drop)
        let flick = ease((t - pop + 0.02) / 0.1)
        ankle += V(0.04, 0.1, 0) * flick
        pitch = mixf(pitch, 0.25, flick)
        let mine = w * (1 - ease((t - pop - 0.05) / 0.12)) * ease(t / 0.25)
        foot(&sk, .left, at: ankle, pitch: pitch, w: mine)
        if t < pop { over(&sk, .left, ball: at, w: 1) }
        return at
    }

    /// A ball in the air rests on a boot rather than sinking into it: it
    /// is carried up by whatever part of a boot is under it.
    private func perch(_ sk: Skeleton, _ ball: V) -> V {
        let r = Self.radius
        guard ball.y > r + 0.002 else { return ball }
        var need: Float = 0
        for bone in [Bone.footL, .footR] {
            let o = sk.origin(bone), b = sk.basis(bone)
            guard simd_length(o - ball) < r + 0.2 else { continue }
            for q in Self.cleat {
                let p = o + b * q
                let dx = p.x - ball.x, dz = p.z - ball.z
                let flat = dx * dx + dz * dz
                guard flat < r * r, p.y < ball.y else { continue }
                need = max(need, p.y + sqrt(r * r - flat) - ball.y)
            }
        }
        return ball + V(0, need, 0)
    }

    /// A ball that came down onto the laces, carried as the foot lowers;
    /// from `since` zero the toe dips and it rolls off onto the grass, on
    /// to where it lies at his feet.
    private func rollOff(_ held: V, _ since: Float) -> V {
        guard since > 0 else { return held }
        let s = ease(since / 0.32)
        return V(mixf(held.x, 0.32, s), max(Self.radius, mixf(held.y, Self.radius, s * s)), mixf(held.z, 0.032, s))
    }

    /// Spin of a ball popped at `pop`: still before, turning back on itself
    /// in the air, rolling where it lands. Anchored where it rests at his
    /// feet so that nothing turns when the trick hands it back.
    private func airSpin(_ t: Float, pop: Float, landed: Float, ball: V) -> V {
        let flown = min(max(0, t - pop), max(0, landed - pop))
        return V(0.2, 0.15, 4 * flown - (ball.x - 0.32) / Self.radius)
    }

    // MARK: - The ball at his feet

    /// The ball rolls ahead from a touch of the near boot, once a stride
    /// at the end of that boot's swing, slows on the ground while he
    /// catches it up, and meets the boot again. At a walk it stays within a
    /// short step; running, each touch sends it further. What the touch
    /// itself does is `clear`: the boot that reaches the ball pushes it.
    /// The rotation is the distance rolled over the radius, so it never
    /// slides: the ground he has covered, as the motor counts it
    /// (`LiveMotion.travel`), and the ball's own lead on him.
    private func dribble(_ m: LiveMotion, moving: Float) -> (V, V) {
        let run = sat(Float(m.speed) / 3.15)
        let cycles = Float(m.stride.truncatingRemainder(dividingBy: 1024))
        let touch = mixf(0.925, 0.88, run)
        let u = cycles - touch - floor(cycles - touch)
        // Constant rolling resistance makes the lead a parabola in time; a
        // ball that has just been struck skids first and slows faster, so
        // it leans early. At a walk it leaves the boot as fast as the boot
        // reaches it, so the boot never has to shove it on.
        let skid = (1 - pow(1 - u, 4) - u) / 0.4725
        let even = 4 * u * (1 - u) * (1 + 0.6 * (0.5 - u))
        let out = mixf(0.2, 0.19, run) * mixf(skid, even, run)
        // Rolled out from under the sole as the first steps get going, no
        // faster than any later touch sends it: pace rises about evenly.
        // Turning round he draws it in under the sole first, so it comes
        // round close to him instead of swinging wide.
        let w = moving * (1 - pow(sin(Float(m.heading)), 2))
        let x = mixf(0.32, mixf(0.44, 0.40, run) + out, w), z = mixf(0.032, 0.062, w)
        let lap = 2 * Double.pi * Double(Self.radius)
        let rolled = Float(Double(m.travel).truncatingRemainder(dividingBy: lap)) + x
        // Turning round with it rolls the ball sideways under the sole.
        let swung = Float(m.heading) * 0.24
        return (V(x, Self.radius, z), V(0.2 + swung / Self.radius, 0.15, -rolled / Self.radius))
    }

    /// Standing with the ball, and through a turn on the spot, the near
    /// sole rests on top of it and the weight is on the other leg.
    private func soleRest(_ sk: inout Skeleton, ball: V, w: Float) {
        guard w > 0.001 else { return }
        weight(&sk, by: V(-0.01, -0.012, -0.018) * w)
        foot(&sk, .left, at: ball + V(-0.05, 0.137, 0.004), pitch: -0.16, w: w)
        // Coming off it, the sole lifts clear rather than scraping down
        // its back.
        over(&sk, .left, ball: ball, w: 1)
    }

    /// Points around the outside of the cleat, in the foot's own axes.
    private static let cleat: [V] = {
        let shoe = Footwear(.cleat)
        var points = [V]()
        for j in 0...14 {
            let v = Float(j) / 14
            for i in 0...10 { points.append(shoe.point(v, (Float(i) / 10 - 0.5) * .pi)) }
            for s: Float in [-1, 0, 1] { points.append(V(mixf(shoe.heel, shoe.toe, v), shoe.floor, s * shoe.width * 0.8)) }
        }
        return points
    }()

    /// A ball on the ground can only be where no boot is. Where one
    /// reaches it from behind it goes on ahead of the boot, rolling; a boot
    /// planted in front stops it.
    private func clear(_ sk: Skeleton, ball: inout V, spin: inout V, w: Float) {
        let r = Self.radius
        var ahead: Float = 0, back: Float = 0
        for bone in [Bone.footL, .footR] {
            let o = sk.origin(bone), b = sk.basis(bone)
            // Far from the ball: nothing to do for this boot.
            guard simd_length(o - ball) < r + 0.2 else { continue }
            for q in Self.cleat {
                let p = o + b * q
                // A sole on top of the ball rests on it; only a boot
                // against its side moves it along the ground. Between the
                // two the push fades, so a sole sliding down the back of
                // the ball rolls it on rather than knocking it away.
                let side = ease((0.6 * r - (p.y - ball.y)) / (0.4 * r))
                if side <= 0 { continue }
                let dy = ball.y - p.y, dz = ball.z - p.z
                let across = dy * dy + dz * dz
                guard across < r * r else { continue }
                let reach = sqrt(r * r - across)
                if p.x <= ball.x { ahead = max(ahead, (p.x + reach - ball.x) * side) }
                else { back = max(back, (ball.x - (p.x - reach)) * side) }
            }
        }
        let dx = (ahead > 0 ? ahead : -back) * w
        ball.x += dx
        spin.z -= dx / r
    }

    /// A ground ball moved by a boot rolls the whole way.
    private func roll(_ ball: inout V, _ spin: inout V, to target: V, _ w: Float) {
        let next = mix3(ball, target, w)
        spin.z -= (next.x - ball.x) / Self.radius
        spin.x += (next.z - ball.z) / Self.radius
        ball = next
    }

    /// A pass with the inside of the near boot: plant foot beside the
    /// ball, hips open, the boot turned out and the ankle firm, swung
    /// through the middle of the ball and on towards the target. With
    /// `m.strike` it is a shot instead: a longer backswing with the heel
    /// up, the toe pointed, the laces through the ball and a high finish.
    /// `kick` rises to 1 as the ball leaves and falls back through the
    /// follow-through, as PlaySimulation drives it.
    private func strike(_ sk: inout Skeleton, _ m: LiveMotion, kick: Float, ball: inout V, spin: inout V) {
        let laces = sat(Float(m.strike))
        let gone = m.hasLooseBall
        let k = gone ? 1 : kick, p = gone ? 1 - kick : 0
        // The leg: drawn back to -1, through the ball at 0, up to +1.
        var s: Float
        if gone { s = 0.15 + 0.85 * (1 - pow(1 - min(1, p / 0.45), 2)) }
        else if k < 0.55 { s = -ease(k / 0.55) }
        else if k < 0.95 { let u = (k - 0.55) / 0.40; s = -1 + u * u }
        else { s = 0.15 * (k - 0.95) / 0.05 }
        let body = ease(k / 0.5) * (1 - ease((p - 0.4) / 0.6))
        let leg = ease(k / 0.22) * (1 - ease((p - 0.45) / 0.55))
        // Over the plant foot, low, hips turned open and coming through.
        weight(&sk, by: V(0.05, -0.03 - 0.012 * laces, -0.045) * body, twist: -0.24 * s * leg, bend: (0.05 + 0.03 * laces) * body)
        let ahead = cos(Float(m.heading)), across = sin(Float(m.heading))
        let releaseX = (0.36 + across * (ahead >= 0 ? 0.032 : -0.032)) / max(0.75, abs(ahead))
        // Struck where it lies at his feet, not dragged back first.
        let spot = V(0.32, Self.radius, 0.032)
        // The standing foot steps in beside the ball and stays until the
        // follow-through has carried the weight.
        let plantIn = ease((k - 0.05) / 0.35), plantOut = ease((p - 0.5) / 0.5)
        let plant = V(spot.x - 0.05 - 0.02 * laces, 0.066 + 0.05 * sin(.pi * plantIn) * (1 - plantOut), spot.z - 0.15)
        foot(&sk, .right, at: plant, w: plantIn * (1 - plantOut))
        // The kicking ankle: an arc, lowest through the ball.
        let contact = V(spot.x, 0, 0) + mix3(V(-0.11, 0.096, 0.043), V(-0.10, 0.11, 0.032), laces)
        let back = mix3(V(-0.29, 0.11, -0.03), V(-0.27, 0.23, -0.01), laces)
        let high = mix3(V(0.30, 0.10, -0.03), V(0.33, 0.30, -0.01), laces)
        let reach = s < 0 ? back : high, a = abs(s)
        let ankle = contact + V(reach.x * a, reach.y * a * a, reach.z * a)
        let pitch = s < 0
            ? mixf(mixf(0.10, -0.95, laces), mixf(-0.45, -1.25, laces), ease(-s))
            : mixf(mixf(0.10, -0.95, laces), mixf(0.20, -0.55, laces), ease(s))
        let yaw = mixf(s < 0 ? mixf(-1.0, -0.55, ease(-s)) : -1.0, -0.15, laces)
        foot(&sk, .left, at: ankle, pitch: pitch, yaw: yaw, w: leg)
        // Drawing back, the boot comes up off the ball and over it.
        if !gone && s < 0 { over(&sk, .left, ball: ball, w: 1) }
        // Arms out for balance; the far one comes across as the leg goes through.
        for arm in [Limb.armL, .armR] {
            let near = arm.side > 0
            let reachOut = near
                ? V(-0.04 - 0.05 * s, -0.12 + 0.05 * laces, 0.21 + 0.04 * laces)
                : V(0.09 + 0.06 * s + 0.03 * laces, -0.11 + 0.04 * laces, -0.17 - 0.05 * laces)
            hand(&sk, arm, at: sk.origin(arm.upper) + reachOut, w: body)
        }
        if !gone {
            // Set on the ground by the plant foot, then carried off the boot
            // to where the free ball takes over.
            roll(&ball, &spin, to: spot, ease(k / 0.35))
            putBall(&ball, V(releaseX, 0.155, 0.032), ease((k - 0.95) / 0.05))
        }
    }

    /// Where a boot would sink into the ball it rides up over it instead,
    /// its angle kept.
    private func over(_ sk: inout Skeleton, _ leg: Limb, ball: V, w: Float) {
        let r = Self.radius + 0.003
        let o = sk.origin(leg.end), b = sk.basis(leg.end)
        guard w > 0.001, simd_length(o - ball) < r + 0.2 else { return }
        var rise: Float = 0
        for q in Self.cleat {
            let p = o + b * q
            let dx = p.x - ball.x, dz = p.z - ball.z
            let flat = dx * dx + dz * dz
            guard flat < r * r else { continue }
            let half = sqrt(r * r - flat)
            if abs(p.y - ball.y) < half { rise = max(rise, ball.y + half - p.y) }
        }
        guard rise > 0 else { return }
        let hip = sk.origin(leg.upper), turn = sk.turn(leg.end)
        let natural = sk.origin(leg.lower) - (hip + o) * 0.5
        let r2 = sk.limb(leg.upper, leg.lower, from: hip, to: o + V(0, rise * sat(w), 0),
                         pole: simd_length_squared(natural) > 1e-10 ? natural : right3)
        sk.put(leg.end, at: r2.end, rot: turn)
    }

    /// Off the ground the ball is held between the insteps, the feet
    /// turned in on it, its middle level with the boots.
    private func clampBall(_ sk: inout Skeleton, _ m: LiveMotion, ball: inout V, spin: inout V, w: Float) {
        var center = (sk.origin(.footL) + sk.origin(.footR)) * 0.5 + V(0.055, 0, 0)
        // A strong pole grip must retain the rig's measured foot
        // clearance. Lower only when the ball stays above the soles.
        let gripDrop = 0.045 * ease((Float(m.grip) - 0.55) / 0.45)
        center.y -= min(gripDrop, max(0, center.y - Self.radius))
        for leg in [Limb.left, .right] {
            foot(&sk, leg, at: center + V(-0.05, 0, leg.side * 0.1), pitch: -0.15, yaw: leg.side * 0.25, w: w)
        }
        // Gripped at the ankles: the boots cover its lower half, so from
        // the side it shows above them and never under the soles.
        let held = (sk.point(.footL, V(0.045, 0.022, -0.035 - Self.radius))
                    + sk.point(.footR, V(0.045, 0.022, 0.035 + Self.radius))) * 0.5
        putBall(&ball, held, w)
        // On the way in and out the feet part round it rather than
        // passing through it.
        for leg in [Limb.left, .right] { apart(&sk, leg, ball: ball) }
    }

    /// A boot that would cut into the ball moves out sideways from it,
    /// its angle kept. Only for feet that are free in the air.
    private func apart(_ sk: inout Skeleton, _ leg: Limb, ball: V) {
        let r = Self.radius + 0.003
        let o = sk.origin(leg.end), b = sk.basis(leg.end)
        guard simd_length(o - ball) < r + 0.2 else { return }
        var need: Float = 0
        for q in Self.cleat {
            let p = o + b * q
            let dx = p.x - ball.x, dy = p.y - ball.y
            let flat = dx * dx + dy * dy
            guard flat < r * r else { continue }
            let half = sqrt(r * r - flat)
            let edge = ball.z + leg.side * half
            if abs(p.z - ball.z) < half { need = max(need, (edge - p.z) * leg.side) }
        }
        guard need > 0 else { return }
        let hip = sk.origin(leg.upper), turn = sk.turn(leg.end)
        let natural = sk.origin(leg.lower) - (hip + o) * 0.5
        let r2 = sk.limb(leg.upper, leg.lower, from: hip, to: o + V(0, 0, leg.side * need),
                         pole: simd_length_squared(natural) > 1e-10 ? natural : right3)
        sk.put(leg.end, at: r2.end, rot: turn)
    }

    /// Sitting, the ball comes up into the lap, a hand on it.
    private func lap(_ sk: inout Skeleton, ball: inout V, spin: inout V, w: Float) {
        let knees = (sk.origin(.calfL) + sk.origin(.calfR)) * 0.5
        let hips = (sk.origin(.thighL) + sk.origin(.thighR)) * 0.5
        let rest = mix3(hips, knees, 0.62) + V(0, 0.105, 0)
        let u = ease((w - 0.2) / 0.6)
        putBall(&ball, rest, u)
        hand(&sk, .armL, at: ball + V(-0.01, 0.05, 0.055), w: u)
        hand(&sk, .armR, at: ball + V(0.01, 0.045, -0.065), w: 0.7 * u)
    }
}
