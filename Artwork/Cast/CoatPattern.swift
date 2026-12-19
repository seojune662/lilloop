import CoreGraphics
import LoopCore
import simd

/// A set of measured sections for one pelt. A station on the back has
/// both a physical cross-section and a line on the colour study. In
/// particular, legs and tails in a picture never cut holes in the trunk.
/// Only evaluated while building a model, in the same units as its rig.
struct CoatPattern {
    let actor: DesktopActor
    private let rib, flank, fore, hind, ruff: [V]
    private let offset: UV

    static func photograph(_ actor: DesktopActor) -> CGImage? {
        let study = CoatPattern(actor)
        let sheet = Art.coats(house: [.tabby, .tuxedo, .siamese, .corgi].contains(actor))
        return sheet?.cropping(to: CGRect(x: CGFloat(study.offset.x), y: CGFloat(study.offset.y),
            width: 768, height: 512))
    }

    // Rib sections give dorsal height, ventral height and half breadth
    // in thousandths of a body length. Colour sections are in pixels on
    // HouseCoats or ForestCoats. Limb stations follow the marked centre
    // line, with the third channel giving the radius inside the hairline.
    init(_ actor: DesktopActor) {
        self.actor = actor
        switch actor {
        case .tabby:
            offset = UV(0,0)
            // A young cat, light and round: the chest is the deepest part,
            // just behind the elbows; the belly rises a little to the
            // thighs; the loin is the highest point of the back and the
            // croup rounds down past the root of the tail.
            rib = [V(98,-34,78), V(142,-86,114), V(168,-104,124),
                V(166,-96,112), V(154,-110,116), V(148,-124,122),
                V(154,-130,124), V(166,-102,108), V(150,-52,80)]
            flank = [V(190,188,240), V(235,149,279), V(294,127,284),
                V(355,128,298), V(409,134,299), V(472,139,295),
                V(528,130,295), V(584,100,250), V(624,77,182)]
            fore = [V(544,180,56), V(547,263,48), V(537,315,33), V(540,362,24), V(544,410,20), V(550,452,17)]
            hind = [V(249,177,48), V(258,262,51), V(251,310,41), V(215,367,18), V(224,402,17), V(239,451,14)]
            ruff = [V(545,210,78), V(586,184,68), V(600,152,56), V(625,130,39)]
        case .tuxedo:
            offset = UV(768,0)
            rib = [V(117,-37,80), V(159,-89,111), V(177,-100,119),
                V(174,-102,121), V(166,-115,116), V(158,-117,113),
                V(165,-115,116), V(181,-81,103), V(200,19,79)]
            flank = [V(966,180,258), V(1009,146,273), V(1061,132,286),
                V(1125,137,303), V(1175,145,310), V(1230,144,300),
                V(1288,137,295), V(1348,124,260), V(1397,79,197)]
            fore = [V(1325,196,52), V(1321,260,45), V(1313,320,30), V(1315,366,25), V(1321,408,19), V(1326,449,17)]
            hind = [V(1029,179,54), V(1028,253,60), V(1000,318,44), V(971,371,22), V(970,404,19), V(979,459,16)]
            ruff = [V(1320,213,84), V(1344,187,71), V(1372,156,57), V(1408,123,37)]
        case .siamese:
            offset = UV(0,512)
            rib = [V(95,-45,76), V(146,-98,105), V(158,-95,113),
                V(160,-93,109), V(159,-93,106), V(156,-102,108),
                V(160,-109,112), V(174,-77,97), V(201,33,74)]
            flank = [V(191,718,763), V(239,686,783), V(295,664,791),
                V(354,660,800), V(410,659,799), V(470,658,800),
                V(526,658,802), V(583,644,761), V(625,592,687)]
            fore = [V(546,708,61), V(552,766,45), V(550,820,29), V(547,883,21), V(552,928,16), V(559,978,17)]
            hind = [V(252,709,53), V(263,779,48), V(256,833,37), V(225,893,19), V(227,937,17), V(238,981,14)]
            ruff = [V(547,736,76), V(587,705,54), V(608,674,48), V(623,630,29)]
        case .corgi:
            offset = UV(768,512)
            rib = [V(101,-142,105), V(146,-143,132), V(151,-123,133),
                V(146,-127,128), V(141,-140,129), V(144,-152,138),
                V(168,-152,150), V(219,-104,135), V(225,24,99)]
            flank = [V(855,754,859), V(904,725,885), V(973,700,861),
                V(1043,701,895), V(1115,712,902), V(1184,707,901),
                V(1251,688,850), V(1317,639,855), V(1360,619,767)]
            fore = [V(1300,790,36), V(1292,840,34), V(1284,884,30), V(1268,920,28), V(1270,946,25), V(1275,975,20)]
            hind = [V(922,751,56), V(931,820,60), V(915,873,48), V(878,909,26), V(878,943,18), V(884,977,17)]
            ruff = [V(1356,820,38), V(1352,768,40), V(1350,720,44), V(1367,669,42)]
        case .fox:
            offset = UV(0,0)
            rib = [V(97,-74,89), V(130,-100,108), V(151,-86,116),
                V(161,-87,117), V(150,-97,108), V(139,-118,111),
                V(151,-132,125), V(188,-89,116), V(185,-6,87)]
            flank = [V(267,149,213), V(301,120,249), V(362,99,234),
                V(400,97,227), V(451,104,241), V(500,109,240),
                V(556,106,250), V(596,138,272), V(636,182,288)]
            fore = [V(523,150,42), V(536,225,37), V(524,275,21), V(521,333,16), V(516,379,13), V(522,416,11)]
            hind = [V(320,166,47), V(335,236,44), V(308,278,31), V(263,326,15), V(253,374,12), V(252,412,11)]
            ruff = [V(585,240,-50), V(595,228,-50), V(603,215,-46), V(610,205,-40)]
        case .raccoon:
            offset = UV(768,0)
            rib = [V(81,-86,83), V(174,-113,130), V(228,-114,160),
                V(245,-125,168), V(241,-131,168), V(224,-114,157),
                V(194,-100,140), V(163,-63,119), V(139,12,98)]
            flank = [V(1008,187,215), V(1040,132,241), V(1100,77,253),
                V(1152,52,267), V(1197,40,249), V(1241,54,240),
                V(1284,89,261), V(1310,110,250), V(1336,129,205)]
            fore = [V(1279,142,60), V(1281,221,51), V(1280,286,41), V(1313,332,21), V(1340,370,15), V(1372,406,16)]
            hind = [V(1115,129,69), V(1122,218,54), V(1142,290,38), V(1142,348,21), V(1146,384,20), V(1161,408,15)]
            ruff = [V(1271,166,80), V(1280,165,73), V(1301,166,60), V(1325,163,38)]
        case .rabbit:
            offset = UV(0,512)
            // Three quarters of the photographed breadth and 0.85 of its
            // back height: rolled onto its back in `flop`, the spine has to
            // stay within the floor allowance (PlayPropRenderTests).
            rib = [V(68,-106,83), V(142,-129,103), V(172,-135,115),
                V(176,-138,121), V(158,-140,118), V(128,-144,112),
                V(118,-144,100), V(132,-97,86), V(120,-3,72)]
            flank = [V(176,797,835), V(211,730,876), V(255,690,874),
                V(304,666,849), V(354,655,836), V(391,667,842),
                V(425,679,841), V(476,704,824), V(512,720,792)]
            fore = [V(433,736,43), V(443,793,45), V(438,849,33), V(447,886,22), V(462,908,15), V(474,937,11)]
            hind = [V(250,763,61), V(281,806,68), V(305,842,43), V(281,887,19), V(270,916,16), V(280,939,11)]
            ruff = [V(426,765,59), V(448,747,60), V(465,743,47), V(484,726,37)]
        case .panda:
            offset = UV(768,512)
            rib = [V(132,-97,141), V(220,-145,171), V(270,-169,195),
                V(296,-177,204), V(301,-155,201), V(287,-147,202),
                V(270,-117,193), V(231,-72,162), V(136,-12,132)]
            flank = [V(839,700,783), V(887,628,742), V(949,573,742),
                V(1017,535,801), V(1072,527,811), V(1129,526,783),
                V(1187,524,765), V(1245,528,724), V(1283,560,682)]
            fore = [V(1173,591,59), V(1178,693,63), V(1187,781,65), V(1192,857,63), V(1201,919,52), V(1219,968,43)]
            hind = [V(928,675,60), V(910,750,44), V(880,804,62), V(856,857,46), V(854,888,42), V(856,936,45)]
            ruff = [V(1204,631,92), V(1226,645,72), V(1255,656,57), V(1275,660,41)]
        default:
            preconditionFailure("Missing coat measurements")
        }
    }

    /// Tangents at a station are shared by its two adjacent cubics. This
    /// removes the ridges that show up at grazing angles on a linear loft.
    private func sample(_ keys: [V], _ t: Float) -> V {
        let u = sat(t) * Float(keys.count - 1)
        let i = min(Int(u), keys.count - 2), f = u - Float(i)
        let a = keys[i], b = keys[i + 1]
        let m = (b - keys[max(0, i - 1)]) * 0.5
        let n = (keys[min(keys.count - 1, i + 2)] - a) * 0.5
        return a + (b - a) * ease(f) + (m * (1 - f) - n * f) * (f * (1 - f))
    }

    private func local(_ at: UV) -> UV { (at - offset) / UV(768,512) }

    func torso(_ t: Float, _ angle: Float) -> (height: Float, width: Float, uv: UV) {
        let cut = sample(rib, t) * 0.001
        let color = sample(flank, t)
        // A young cat's chest and rump are round: their ends take longer
        // to close.
        let end = sat(min(t, 1 - t) / (actor == .tabby ? 0.17 : 0.139))
        let cap = sqrt(max(0.000001, end * (2 - end)))
        let rise = -cos(angle) * cap
        let v = 0.5 + 0.5 * rise
        // Slightly egg-shaped, with more room across the ribs than the loin.
        let z = sin(angle) * cap * cut.z * (1 - 0.072 * rise)
        let y = mixf(cut.y, cut.x, v)
        return (y, z, local(UV(color.x, mixf(color.z, color.y, v))))
    }

    func leg(front: Bool, t: Float, side: Float) -> UV {
        let shot = sample(front ? fore : hind, t)
        return local(UV(shot.x + shot.z * side, shot.y))
    }

    func collar(t: Float, side: Float) -> UV {
        // The neck segment's frame is turned half a revolution from the
        // way the stations are listed: its t = 0 is at the skull and its
        // side = -1 faces the throat. Ruff stations run from the chest up
        // to the jaw, and a positive radius puts the throat down and back.
        let shot = sample(ruff, 1 - t)
        return local(UV(shot.x + 0.42 * shot.z * side, shot.y - shot.z * side * 0.78))
    }
}
